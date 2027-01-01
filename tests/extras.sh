#!/bin/bash
# extras.sh BINARY [pgtap] [pg_partman] [pgmq]: runs the tests that extensions made of SQL have of their own, with PostgreSQL 18.7
# and with pgrattle, and compares all that each prints, but for times of day. Run dev/fetch.sh pgtap pg_partman pgmq first.
cd "$(dirname "$0")/.."; b=$1; shift
for e in pgtap pg_partman pgmq; do [[ -d run/deps/$e ]] || { echo "Run dev/fetch.sh pgtap pg_partman pgmq first."; exit 1; }; done
rm -rf run/out/extras; tests/box.sh "$b" bash /pgrattle/tests/inside/extras.sh "${@:-pgtap pg_partman pgmq}"
