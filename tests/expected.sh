#!/bin/bash
# expected.sh BIN: what roles may do, and changes of views. Each file's output has to be what PostgreSQL 18 gave for it, which is in the file next to it.
bin=$1; here=$(cd "$(dirname "$0")" && pwd); d=$(mktemp -d); failed=0
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
for f in "$here"/expected/*.sql; do
    n=$(basename "$f" .sql); port=$((5710 + n))
    "$bin" -D "$d/$n" -p $port -m 128 > "$d/log$n" 2>&1 &
    for _ in $(seq 100); do psql -X -h 127.0.0.1 -p $port -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.05; done
    timeout 120 psql -X -h 127.0.0.1 -p $port -U postgres postgres < "$f" > "$d/$n.out" 2> "$d/$n.err"
    # Each stream by itself, as their lines mix as they like.
    for part in out err; do
        diff "$here/expected/$n.$part" "$d/$n.$part" > "$d/diff" && echo "ok $n.$part" || { failed=1; echo "FAILED $n.$part"; head -${LINES_MAX:-30} "$d/diff"; }
    done
    kill -INT $!; wait $! 2>/dev/null
done
[[ $failed == 0 ]] && echo "expected: passed" || { echo "expected: FAILED"; exit 1; }
