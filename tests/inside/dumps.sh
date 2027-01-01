#!/bin/bash
# What dumps.sh runs in its container.
R=/postgres/src/test/regress; o=/out/dumps; mkdir -p $o /tmp/results; ulimit -c 0; failed=0
export PGHOST=127.0.0.1 PGPORT=5504 PG_ABS_SRCDIR=$R PG_LIBDIR=/none PG_DLSUFFIX=.so PG_ABS_BUILDDIR=/tmp
/server -D /tmp/d -p 5504 2> $o/log & for _ in $(seq 100); do psql -c 'select 1' > /dev/null 2>&1 && break; sleep .1; done
createdb -T template0 first
for t in $(sed -n 's/^test: //p' $R/parallel_schedule); do
    PGOPTIONS="-c intervalstyle=postgres_verbose" PGTZ=America/Los_Angeles PGDATESTYLE="Postgres, MDY" timeout 30 psql -X -a -q -d first < $R/sql/"$t".sql > /tmp/results/"$t".out 2>&1
done
echo "$(psql -XAtc "select count(*) from pg_class where relkind in ('r', 'v', 'm', 'p', 'S', 'i', 'I') and relnamespace <> 11" first) tables, views, sequences and indexes"
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; head -5 <<< "$2"; failed=1; }; }
# move FROM TO [OPTION...]: dumps a database and restores that as another.
move() {
    is "dump of $1 ${*:3}" "$(pg_dump "${@:3}" -f $o/$1.dump "$1" 2>&1)" ""; createdb -T template0 "$2"
    if [[ $3 == -F* ]]; then is "restore of $2" "$(pg_restore -d "$2" $o/$1.dump 2>&1)" ""; else is "restore of $2" "$(psql -XqAt -o /dev/null -f $o/$1.dump "$2" 2>&1 | grep -v 'NOTICE\|WARNING\|DETAIL\|HINT')" ""; fi
}
move first second; move second third; move first fourth -Fc
for d in second third fourth; do pg_dump "$d" | grep -v '^\\\(un\)\?restrict' > $o/$d.sql; done
is "the second is as the third" "$(diff $o/second.sql $o/third.sql)" ""
is "the second is as the fourth" "$(diff $o/second.sql $o/fourth.sql)" ""
kill %1; exit $failed
