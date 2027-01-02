#!/bin/bash
# run.sh BINARY [SUITE...]: our own tests, each in a container of its own, as many at a time as there are processors.
# Needs Docker and python3.
cd "$(dirname "$0")/.."; bin=$1; shift; t=/pgrattle/tests; o=run/out; mkdir -p $o; failed=0
suite() {
    case $1 in
        compat | protocol | concurrency | limits) tests/box.sh "$bin" bash $t/with.sh /server $t/$1.sh ;;
        expected | login | again | prepared | inverted | spill | settings | replication | backup | standby | archive | tls | foreign | access | failover | network | incremental | rewind | spaces | extensions | vectors) tests/box.sh "$bin" bash $t/$1.sh /server ;;
        heavy) BOX_MEMORY=3g tests/box.sh "$bin" bash $t/with.sh /server $t/heavy.sh ;;
        crash) tests/box.sh "$bin" bash $t/crash.sh /server 5505 "${ROUNDS:-3}" ;;
        crash-16mb) MEMORY=16 tests/box.sh "$bin" bash $t/crash.sh /server 5505 "${ROUNDS:-3}" ;;
        power) docker build -q -t pgrattle-power tests/power > /dev/null && CUTS=${CUTS:-20} PG_IMAGE=pgrattle-power tests/box.sh "$bin" bash $t/crash.sh /server 5505 ;;
        fuzz) tests/box.sh "$bin" bash $t/with.sh /server $t/fuzz.sh > $o/fuzz.got && python3 tests/cmp.py tests/fuzz.want $o/fuzz.got 20 ;;
        changes-*) tests/changes.sh "$bin" "${1#changes-}" ;;
        *) echo "There is no suite $1."; false ;;
    esac
}
suites=${*:-changes-1 changes-2 changes-3 expected compat protocol concurrency limits heavy login again prepared inverted spill fuzz settings replication backup standby archive tls foreign access failover network incremental rewind spaces extensions vectors crash crash-16mb}
for s in $suites; do while (( $(jobs -rp | wc -l) >= $(nproc) )); do wait -n; done; (suite "$s" > "$o/$s.txt" 2>&1; echo $? > "$o/$s.code") & done; wait
for s in $suites; do
    echo "== $s: $([[ $(< "$o/$s.code") == 0 ]] && echo passed || echo FAILED)"; tail -n "${LINES_MAX:-6}" "$o/$s.txt" | sed 's/^/   /'
    [[ $(< "$o/$s.code") == 0 ]] || { failed=1; echo "   What failed:"; grep -a -A 12 FAILED "$o/$s.txt" | head -n 80 | cut -c1-300 | sed 's/^/   /'; }
done
[[ $failed == 0 ]] && echo "All passed." || { echo "Some FAILED. run/out has all that each of them said."; exit 1; }
