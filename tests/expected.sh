#!/bin/bash
# expected.sh BIN: what roles may do, and changes of views. Each file's output has to be what PostgreSQL 18 gave for it, which is in the file next to it.
# JOBS files run at once, each on a server of its own.
bin=$1; here=$(cd "$(dirname "$0")" && pwd); d=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
one() {
    local f=$1 n port pid part
    n=$(basename "$f" .sql); port=$((5710 + n))
    "$bin" -D "$d/$n" -p $port -m 128 > "$d/log$n" 2>&1 & pid=$!
    for _ in $(seq 200); do psql -X -h 127.0.0.1 -p $port -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.05; done
    timeout 120 psql -X -h 127.0.0.1 -p $port -U postgres postgres < "$f" > "$d/$n.out" 2> "$d/$n.err"
    # Each stream by itself, as their lines mix as they like.
    for part in out err; do
        if diff "$here/expected/$n.$part" "$d/$n.$part" > "$d/diff$n"; then echo "ok $n.$part"; else touch "$d/failed"; echo "FAILED $n.$part"; head -${LINES_MAX:-30} "$d/diff$n"; fi
    done > "$d/told$n"
    kill -INT $pid; wait $pid 2>/dev/null
    cat "$d/told$n"; rm -rf "$d/${n:?}"
}
for f in "$here"/expected/*.sql; do
    while [[ $(jobs -rp | wc -l) -ge ${JOBS:-4} ]]; do wait -n; done
    one "$f" &
done
wait
[[ ! -e $d/failed ]] && echo "expected: passed" || { echo "expected: FAILED"; exit 1; }
