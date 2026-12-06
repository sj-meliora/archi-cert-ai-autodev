---------------------------- MODULE CmHazard ----------------------------
(* CM의 hazard 처리(WAW, RAW)를 설계 수준에서 검증하는 모델.            *)
(* 도메인 사실의 근거는 sj-meliora/archi-cert의 kb/ 카드다.              *)
(* 모델의 설명과 가정은 같은 폴더의 README.md에 있다.                    *)
EXTENDS Naturals, Sequences

CONSTANTS
    NumCores,    \* CMCore의 수
    NumLpns,     \* LPN의 수
    MaxW,        \* write 명령의 최대 수
    MaxR,        \* read 명령의 최대 수
    Dispatch,    \* hit 통지를 나눠 주는 방식: "any"(LPN 무관) 또는 "byLpn"
    InheritDep   \* source를 취소할 때 source의 선행 조건을 dest가 물려받는가

Cores   == 1..NumCores
LPNs    == 1..NumLpns
Sectors == {1, 2}                 \* 4KB를 앞 절반과 뒤 절반으로 줄였다
Masks   == {{1}, {2}, {1, 2}}     \* write가 덮는 sector의 조합
Ents    == 1..MaxW                \* cache entry의 id는 write가 받아들여진 순번이다
Rds     == 1..MaxR
Zero    == [s \in Sectors |-> 0]  \* 값 0은 아무 write도 없던 초기 데이터다

VARIABLES
    nw,      \* 받아들여진 write의 수
    nr,      \* 받아들여진 read의 수
    latest,  \* 기준값: LPN의 sector마다 가장 나중에 받아들여진 write의 순번
    nand,    \* NAND에 저장된 값
    hash,    \* CM HW IP의 hash table: LPN마다 가장 최근 cache entry의 id (없으면 0)
    ent,     \* cache entry
    rd,      \* read 명령
    q,       \* CMCore마다의 hit 통지 queue
    job      \* CMCore마다 처리 중인 hit 통지

vars == <<nw, nr, latest, nand, hash, ent, rd, q, job>>

NoEnt == [lpn |-> 0, mask |-> {}, data |-> Zero, st |-> "None",
          rel |-> FALSE, dep |-> 0, page |-> Zero]
NoRd  == [lpn |-> 0, exp |-> Zero, res |-> Zero, st |-> "None"]
Idle  == [pc |-> "idle", t |-> "-", src |-> 0, dst |-> 0]

Init ==
    /\ nw = 0
    /\ nr = 0
    /\ latest = [l \in LPNs |-> Zero]
    /\ nand = [l \in LPNs |-> Zero]
    /\ hash = [l \in LPNs |-> 0]
    /\ ent = [e \in Ents |-> NoEnt]
    /\ rd = [r \in Rds |-> NoRd]
    /\ q = [c \in Cores |-> <<>>]
    /\ job = [c \in Cores |-> Idle]

\* hit 통지를 받을 수 있는 CMCore
Target(l) == IF Dispatch = "any" THEN Cores ELSE {((l - 1) % NumCores) + 1}

\* program이 끝났거나 program할 필요가 없어진 상태
Settled(e) == ent[e].st \in {"Written", "Cancelled", "Deleted"}

\* entry e의 선행 write가 없거나 끝났다
DepSettled(e) == IF ent[e].dep = 0 THEN TRUE ELSE Settled(ent[e].dep)

-------------------------------------------------------------------------
(* 호스트, NVMe IP, CM HW IP: 조회와 cache entry 추가는 한 단계다.       *)

IssueWrite(l, m) ==
    /\ nw < MaxW
    /\ LET k == nw + 1
           h == hash[l]
           new == [lpn  |-> l,
                   mask |-> m,
                   data |-> [s \in Sectors |-> IF s \in m THEN k ELSE 0],
                   st   |-> "NotStarted",
                   rel  |-> (h = 0),       \* miss이면 바로 LW로 넘어간다
                   dep  |-> 0,
                   page |-> Zero]
       IN /\ ent' = [ent EXCEPT ![k] = new]
          /\ hash' = [hash EXCEPT ![l] = k]
          /\ latest' = [latest EXCEPT ![l] =
                          [s \in Sectors |-> IF s \in m THEN k ELSE latest[l][s]]]
          /\ nw' = k
          /\ IF h = 0
             THEN q' = q
             ELSE \E c \in Target(l) :
                    q' = [q EXCEPT ![c] = Append(@, [t |-> "W", src |-> h, dst |-> k])]
    /\ UNCHANGED <<nr, nand, rd, job>>

IssueRead(l) ==
    /\ nr < MaxR
    /\ LET r == nr + 1
           h == hash[l]
       IN /\ nr' = r
          /\ rd' = [rd EXCEPT ![r] = [lpn |-> l, exp |-> latest[l], res |-> Zero,
                                      st |-> IF h = 0 THEN "NandWait" ELSE "Held"]]
          /\ IF h = 0
             THEN q' = q
             ELSE \E c \in Target(l) :
                    q' = [q EXCEPT ![c] = Append(@, [t |-> "R", src |-> h, dst |-> r])]
    /\ UNCHANGED <<nw, latest, nand, hash, ent, job>>

-------------------------------------------------------------------------
(* LR: miss인 read는 NAND에서 읽는다.                                    *)

LRRead(r) ==
    /\ rd[r].st = "NandWait"
    /\ rd' = [rd EXCEPT ![r].res = nand[rd[r].lpn], ![r].st = "Done"]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, ent, q, job>>

-------------------------------------------------------------------------
(* LW와 NAND: 4KB 단위로 program한다. entry가 가지지 않은 sector는       *)
(* program을 시작할 때 NAND의 값으로 채운다.                             *)

LWStart(e) ==
    /\ ent[e].st = "NotStarted"
    /\ ent[e].rel
    /\ DepSettled(e)
    /\ ent' = [ent EXCEPT ![e].st = "Programming",
                          ![e].page = [s \in Sectors |->
                                         IF s \in ent[e].mask THEN ent[e].data[s]
                                         ELSE nand[ent[e].lpn][s]]]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, rd, q, job>>

LWFinish(e) ==
    /\ ent[e].st = "Programming"
    /\ ent' = [ent EXCEPT ![e].st = "Written"]
    /\ nand' = [nand EXCEPT ![ent[e].lpn] = ent[e].page]
    /\ UNCHANGED <<nw, nr, latest, hash, rd, q, job>>

-------------------------------------------------------------------------
(* CMCore: hit 통지를 하나씩 꺼내 끝까지 처리한다.                       *)

Fetch(c) ==
    /\ job[c].pc = "idle"
    /\ q[c] /= <<>>
    /\ job' = [job EXCEPT ![c] = [pc |-> "check", t |-> Head(q[c]).t,
                                  src |-> Head(q[c]).src, dst |-> Head(q[c]).dst]]
    /\ q' = [q EXCEPT ![c] = Tail(@)]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, ent, rd>>

\* WAW: source의 상태와 hit 범위에 따라 처리한다.
CheckW(c) ==
    /\ job[c].pc = "check"
    /\ job[c].t = "W"
    /\ LET s == job[c].src
           d == job[c].dst
           inherited == IF InheritDep THEN ent[s].dep ELSE 0
       IN CASE ent[s].st \in {"Written", "Cancelled", "Deleted"} ->
                 \* source가 이미 끝났다. dest를 그대로 진행시킨다.
                 /\ ent' = [ent EXCEPT ![d].rel = TRUE]
                 /\ job' = [job EXCEPT ![c] = Idle]
            [] ent[s].st = "Programming" ->
                 \* 이미 늦었다. dest의 program을 source가 끝난 뒤로 미룬다.
                 /\ ent' = [ent EXCEPT ![d].dep = s, ![d].rel = TRUE]
                 /\ job' = [job EXCEPT ![c] = Idle]
            [] ent[s].st = "NotStarted" /\ ent[d].mask = Sectors ->
                 \* full hit: source를 취소한다.
                 /\ ent' = [ent EXCEPT ![s].st = "Cancelled",
                                       ![d].dep = inherited, ![d].rel = TRUE]
                 /\ job' = [job EXCEPT ![c] = Idle]
            [] ent[s].st = "NotStarted" /\ ent[d].mask /= Sectors ->
                 \* partial hit: source를 취소하고 CDMA에 merge를 요청한다.
                 /\ ent' = [ent EXCEPT ![s].st = "Cancelled"]
                 /\ job' = [job EXCEPT ![c].pc = "cdma"]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, rd, q>>

\* CDMA의 결과가 돌아온다. source의 유효한 부분과 dest를 합친 entry만 남긴다.
CdmaDone(c) ==
    /\ job[c].pc = "cdma"
    /\ LET s == job[c].src
           d == job[c].dst
       IN ent' = [ent EXCEPT
                    ![d].data = [x \in Sectors |-> IF x \in ent[d].mask THEN ent[d].data[x]
                                                   ELSE ent[s].data[x]],
                    ![d].mask = ent[d].mask \cup ent[s].mask,
                    ![d].dep  = IF InheritDep THEN ent[s].dep ELSE 0,
                    ![d].rel  = TRUE]
    /\ job' = [job EXCEPT ![c] = Idle]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, rd, q>>

\* RAW: source의 buffer에 있는 데이터를 돌려준다. source가 가지지 않은
\* sector는 NAND에서 읽으며, source의 선행 write가 끝난 뒤에 읽는다.
CheckR(c) ==
    /\ job[c].pc = "check"
    /\ job[c].t = "R"
    /\ LET s == job[c].src
           r == job[c].dst
       IN /\ IF ent[s].mask = Sectors THEN TRUE ELSE DepSettled(s)
          /\ rd' = [rd EXCEPT ![r].res = [x \in Sectors |->
                                            IF x \in ent[s].mask THEN ent[s].data[x]
                                            ELSE nand[ent[s].lpn][x]],
                              ![r].st = "Done"]
    /\ job' = [job EXCEPT ![c] = Idle]
    /\ UNCHANGED <<nw, nr, latest, nand, hash, ent, q>>

-------------------------------------------------------------------------
(* CM HW IP: 끝난 cache entry를 hash table에서 지우고 buffer를 돌려준다. *)

InNotif(n, e) == n.src = e \/ (n.t = "W" /\ n.dst = e)

Referenced(e) ==
    \E c \in Cores :
        \/ job[c].pc /= "idle" /\ InNotif(job[c], e)
        \/ \E i \in 1..Len(q[c]) : InNotif(q[c][i], e)

Delete(e) ==
    /\ ent[e].st \in {"Written", "Cancelled"}
    /\ ~Referenced(e)
    /\ ent' = [ent EXCEPT ![e].st = "Deleted"]
    /\ hash' = [hash EXCEPT ![ent[e].lpn] = IF @ = e THEN 0 ELSE @]
    /\ UNCHANGED <<nw, nr, latest, nand, rd, q, job>>

-------------------------------------------------------------------------

Terminated ==
    /\ nw = MaxW
    /\ nr = MaxR
    /\ \A e \in Ents : ent[e].st = "Deleted"
    /\ \A r \in Rds : rd[r].st = "Done"
    /\ \A c \in Cores : q[c] = <<>> /\ job[c].pc = "idle"

\* 모든 처리가 끝난 상태는 데드락으로 세지 않는다.
Done == Terminated /\ UNCHANGED vars

Next ==
    \/ \E l \in LPNs, m \in Masks : IssueWrite(l, m)
    \/ \E l \in LPNs : IssueRead(l)
    \/ \E r \in Rds : LRRead(r)
    \/ \E e \in Ents : LWStart(e) \/ LWFinish(e) \/ Delete(e)
    \/ \E c \in Cores : Fetch(c) \/ CheckW(c) \/ CdmaDone(c) \/ CheckR(c)
    \/ Done

Spec == Init /\ [][Next]_vars

-------------------------------------------------------------------------
(* 확인할 조건                                                           *)

\* 최신 데이터 읽기: read는 자신보다 먼저 받아들여진 write의 값보다
\* 오래된 값을 돌려주지 않는다.
ReadOK ==
    \A r \in Rds : rd[r].st = "Done" =>
        \A s \in Sectors : rd[r].res[s] >= rd[r].exp[s]

\* 최종 저장: 모든 처리가 끝나면 NAND에는 가장 나중에 받아들여진 write의
\* 값이 있다.
FinalOK == Terminated => nand = latest

\* entry 회수와 데드락 없음은 TLC의 데드락 검사로 확인한다. 회수되지 않은
\* entry나 끝나지 않은 명령이 남은 채 멈추면 데드락으로 보고된다.
=========================================================================
