#!/bin/bash
# isolation.sh BINARY [-v] [TEST...]: runs PostgreSQL's own tests of sessions that work at the same time, with its own program for
# them, and compares with what PostgreSQL gives. Run dev/fetch.sh postgres first.
cd "$(dirname "$0")/.."; b=$1; shift; [[ $1 == -v ]] && { v=$1; shift; }; I=run/deps/postgres/src/test/isolation
rm -rf run/out/isolation; mkdir -p run/out/isolation
all=(${*:-$(sed -n 's/^test: *//p' $I/isolation_schedule)})
# Four servers, each with a quarter of them.
for n in 0 1 2 3; do
    mine=(); for i in "${!all[@]}"; do (( i % 4 == n )) && mine+=("${all[i]}"); done
    (( ${#mine[@]} )) && tests/box.sh "$b" bash /pgrattle/tests/inside/isolation.sh "${mine[@]}" &
done; wait
python3 tests/isolation.py $v $I/expected run/out/isolation "${all[@]}"
