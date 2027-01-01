#!/bin/bash
# restart.sh BIN FILE: whether what pg_dump and the catalogs say after the statements of a file is the same once the server has been
# stopped and started again, and once more after it was killed.
d=$(mktemp -d); ulimit -c 0; bad=0
q() { psql -X -h 127.0.0.1 -p 5521 -U postgres postgres "$@"; }
up() { "$1" -D $d/data -p 5521 -c autovacuum=off 2>> $d/log & s=$!; for _ in $(seq 100); do q -c 'select 1' > /dev/null 2>&1 && return; sleep .1; done; echo "FAILED: it does not start"; tail -n 3 $d/log; exit 1; }
look() {
    { pg_dump -h 127.0.0.1 -p 5521 -U postgres postgres | grep -v '^.\(un\)\?restrict'
      for c in class attribute attrdef constraint index inherits trigger rewrite type proc sequence policy partitioned_table depend description statistic_ext; do
          q -qAt -c "select 'pg_$c', to_jsonb(c) - 'relfrozenxid' - 'relminmxid' from pg_$c c order by c::text"
      done; } > $d/$1 2>&1
}
up "$1"; q -q -f "$2" > /dev/null 2>&1; look before
"$1" -D $d/data stop fast > /dev/null; wait $s; up "$1"; look stopped
kill -9 $s; wait $s 2> /dev/null; up "$1"; look killed
for t in stopped killed; do diff $d/before $d/$t > $d/diff || { echo "FAILED: $(grep -c '^[<>]' $d/diff) lines differ once it was $t"; head -n 20 $d/diff | cut -c1-300; bad=1; }; done
[[ $bad == 0 ]] && echo "$(wc -l < $d/before) lines about it are the same after restarts" || exit 1
