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
# Rows over 1 MB have room of their own in the data file.
q -qf large.sql | grep -E 'ERROR|FATAL'
for r in $(seq 0 15); do q -qc "call change($r)" -c 'vacuum large' -c checkpoint -c checkpoint; done
whole() { q -XAtq -c "select count(*), count(*) filter (where sha256(data) = sum) from large" -c "select count(*), sum(length(t)) from small" \
    -c "select count(bt_index_check(indexrelid, true)) from pg_index where indexrelid >= 16384 and indrelid::regclass::text ~ '^(s[0-9]|small|large)'" \
    $(for r in $(seq 0 15); do echo "-c select(count(*))from(s$r)"; done); }
q -qc 'alter table large alter data set storage external' -c "insert into large select -1, sha256(b), b from bytes(70000000, 'x') b" -c checkpoint | grep ERROR
q -qc 'create extension if not exists amcheck'; want=$(whole); down; up "$1"; [[ $(whole) == "$want" && $want == *'|'* && $want != *ERROR* ]] || { echo "large rows: FAILED"; whole | head -5; bad=1; }
# A damaged page of an index is made again, and one of a table is only given up if that is asked for.
q -qc 'create table hurt as select g, case g when 500 then md5($$x$$) || $$ is here$$ end t from generate_series(1, 100000) g; create index on hurt (g); create index on hurt (t)' -c checkpoint
down; perl -0777 -i -pe '$n = s/9dd4e461268c8034f5c8564e155c67a6 is here/"z" x 40/ge; print STDERR "$n places\n"' $d/data/pages 2> $d/places
"$1" -D $d/data -p 5521 -c zero_damaged_pages=on 2>> $d/log & s=$!; for i in $(seq 100); do q -c 'select 1' > /dev/null && break; sleep .1; done
got=$(q -XAtqc "set enable_seqscan = off; select count(*) from hurt where g > 0; set enable_seqscan = on; select count(*) from hurt; select count(bt_index_check(i::regclass)) from unnest(array['hurt_g_idx', 'hurt_t_idx']) i" | tr '\n' ' ')
read -r by_index by_scan checked <<< "$got"
[[ $by_index == "$by_scan" && $by_scan -gt 99000 && $by_scan -lt 100000 && $checked == 2 ]] && grep -q 'given up: table "hurt"' $d/log || { echo "damaged pages: FAILED: $got, $(< $d/places)"; bad=1; }
[[ $bad == 0 ]] && echo "again: passed, $(wc -l < $d/before) lines" || exit 1
