#!/bin/bash
# train.sh SERVER OUT, in a container: has a counting server do three kinds of work, each with a fresh one, and leaves
# what ran in OUT/small, OUT/large and OUT/tests. It takes about ten minutes.
set -uo pipefail
here=$(dirname "$(realpath "$0")"); server=$1 out=$2
export PGUSER=postgres PGHOST=127.0.0.1 PGPORT=5504 PGDATABASE=postgres
run() { # NAME: starts a server, and does what the function of this name says
    local data=/dev/shm/$1 pid; "$server" -D "$data" -p 5504 > /tmp/log 2>&1 & pid=$!
    until psql -qc 'select 1' > /dev/null 2>&1; do sleep 0.2; done
    "$1"; sleep 6; mkdir -p "$out/$1"; cp "$data"/profile_{table,counts} "$out/$1/"; kill $pid; wait $pid
}
quiet() { timeout "${MOST:-300}" psql -X -q -o /dev/null "$@" > /dev/null 2>&1; }
small() { # Short statements, by one client and by several
    quiet -f "$here/tables.sql"
    for how in simple extended prepared; do for clients in 1 8; do
        pgbench -n -M $how -c $clients -j 2 -T 12 -f "$here/shop.pgb@4" -f "$here/look.pgb@4" -f "$here/note.pgb@1" 2>&1 | grep ^tps
    done; done
}
large() { # Statements that read or change much
    quiet -f "$here/tables.sql"; quiet -f "$here/reports.sql"; quiet -f "$here/functions.sql"
}
tests() { # Everything else: our tests, and PostgreSQL's
    for f in "$here"/../../tests/expected/*.sql; do createdb "t$(basename "$f" .sql)"; MOST=60 quiet -d "t$(basename "$f" .sql)" -f "$f"; done
    local r=/postgres/src/test/regress; export PG_ABS_SRCDIR=$r PG_ABS_BUILDDIR=/tmp/results PG_LIBDIR=/tmp PG_DLSUFFIX=.so; mkdir -p /tmp/results/results; chmod -R a+rwx /tmp/results
    createdb regression
    for t in $(sed -n 's/^test: //p' $r/parallel_schedule); do MOST=40 quiet -d regression -v HIDE_TOAST_COMPRESSION=on -f $r/sql/$t.sql; done
}
for w in small large tests; do echo "$w: $(date +%T)"; run $w; done; chmod -R a+rwX "$out"
