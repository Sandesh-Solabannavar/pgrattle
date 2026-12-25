#!/bin/bash
# spill.sh SERVER: statements whose data doesn't fit in 16 MB give the same as with 4000 MB.
d=$(mktemp -d); p=5530; trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
for m in 16 4000; do "$1" -D "$d/$m" -p $p -m $m 2> "$d/log.$m" & [[ $m == 16 ]] && s=$!; p=$((p + 1)); done
q() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
for p in 5530 5531; do for _ in $(seq 100); do q $p -c 'select 1' > /dev/null && break; sleep 0.1; done; done
q 5530 -f "$(dirname "$0")/spill.sql" > "$d/small" & small=$!; q 5531 -f "$(dirname "$0")/spill.sql" > "$d/large"; wait $small
diff "$d/small" "$d/large" && ! grep -E 'ERROR|FATAL|connection' "$d/small" && echo "spill: same results, $(wc -l < "$d/small") lines; $(awk '/VmHWM/ { print int($2 / 1024) }' /proc/$s/status) MB at most with -m 16"
