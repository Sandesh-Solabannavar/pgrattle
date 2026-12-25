#!/bin/bash
# again.sh BIN: whether a server knows all that it did after it was killed, from its log and from a base file.
cd "$(dirname "$0")/again"; ulimit -c 0; d=/tmp/again; rm -rf $d; mkdir $d
q() { psql -X -h 127.0.0.1 -p 5521 -U postgres postgres "$@" 2>&1; }
up() { "$1" -D $d/data -p 5521 2>> $d/log & s=$!; for i in $(seq 100); do q -c 'select 1' > /dev/null && return; sleep .1; done; echo "does not start"; tail -3 $d/log; exit 1; }
down() { kill -9 $s; wait $s 2> /dev/null; }
up "$1"; q -f make.sql | grep -E 'ERROR|FATAL'; q -f look.sql > $d/before; down
up "$1"; q -f look.sql > $d/log1; q -c checkpoint > /dev/null; down
up "$1"; q -f look.sql > $d/base; down
# A sequence that a look has moved goes on, and so do the places of rows.
bad=0; for t in log1 base; do diff <(sed 's/^\( *\)[0-9]* |  *[0-9]* | t$/SEQ/' $d/before) <(sed 's/^\( *\)[0-9]* |  *[0-9]* | t$/SEQ/' $d/$t) || { echo "$t: FAILED"; bad=1; }; done
# One that is killed while it copies a database has either all of it or nothing.
up "$1"; q -c 'create table big as select g, md5(g::text) as m from generate_series(1, 200000) g' > /dev/null
for wait in .02 .1 .2 .4 .8; do
  createdb -h 127.0.0.1 -p 5521 -U postgres -T postgres half 2> /dev/null & c=$!; sleep $wait; down; wait $c 2> /dev/null; up "$1"
  if q -Atc "select 'there' from pg_database where datname = 'half'" | grep -q there; then
    [[ $(psql -h 127.0.0.1 -p 5521 -U postgres half -XAtc 'select count(*), count(distinct m) from big' 2>&1) == '200000|200000' ]] || { echo "half a database after $wait: FAILED"; bad=1; }
    dropdb -h 127.0.0.1 -p 5521 -U postgres half
  fi
done
[[ $bad == 0 ]] && echo "again: passed, $(wc -l < $d/before) lines" || exit 1
