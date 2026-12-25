#!/bin/bash
# with.sh SERVER SCRIPT [ARGUMENT]...: starts a new server, and runs a script with its port. It fails if the server ends.
d=$(mktemp -d); port=${PORT:-5504}; trap 'kill $s 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
"$1" -D "$d/data" -p "$port" 2> "$d/log" & s=$!
for _ in $(seq 100); do psql -X -h 127.0.0.1 -p "$port" -U postgres postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.1; done
bash "$2" "$port" "${@:3}"; result=$?
kill -0 $s 2> /dev/null || { echo "The server has stopped:"; tail -3 "$d/log"; exit 1; }
! grep -aE 'LOSSY|panicked' "$d/log" || exit 1  # The build of dev/checked.py says these.
exit $result
