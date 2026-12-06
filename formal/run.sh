#!/usr/bin/env bash
# TLA+ 모델 검사(TLC)를 실행한다.
# 사용법: formal/run.sh <모델 폴더> <모듈 이름> <구성 이름>
# 예:     formal/run.sh cm-hazard CmHazard C1
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
jar="$here/.tools/tla2tools.jar"
if [ ! -s "$jar" ]; then
    mkdir -p "$here/.tools"
    curl -sSfL -o "$jar" https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar
fi
cd "$here/$1"
exec java -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers auto \
    -metadir "$here/.tools/states/$1-$3" -config "$3.cfg" "$2.tla"
