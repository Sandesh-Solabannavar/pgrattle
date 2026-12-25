#!/bin/bash
# regress.sh BINARY [-v] [-c] [TEST...]: runs PostgreSQL's own regression tests, all of them if none is named, in four groups at the same time.
# It prints for each test how many of its statements gave the expected output. -v shows the others, -c counts their errors.
# Run dev/fetch.sh postgres first. T is after how many seconds a test is stopped.
cd "$(dirname "$0")/.."; b=$1; shift; o=(); while [[ $1 == -* ]]; do o+=("$1"); shift; done; rm -rf run/out/regress; mkdir -p run/out/regress
all=${*:-$(sed -n 's/^test: //p' run/deps/postgres/src/test/regress/parallel_schedule | tr '\n' ' ')}; [[ $all ]] || exit 1
i=0; g=("" "" "" ""); for t in $all; do g[$((i % 4))]+=" $t"; i=$((i + 1)); done
for i in 0 1 2 3; do T=${T:-9} FIRST=$([[ $i == 0 ]] && echo y) tests/box.sh "$b" bash /pgrattle/tests/inside/regress.sh ${g[$i]} & done; wait
python3 tests/regress.py "${o[@]}" $all
