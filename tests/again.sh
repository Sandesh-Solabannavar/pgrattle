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
# A checkpoint while a table is written anew has what is there of the new one, as the log from before it isn't read again.
q -qc 'create table anew as select g, md5(g::text) m from generate_series(1, 50000) g'
q -qc 'alter table anew alter g type bigint using case g when 40000 then g + length(pg_sleep(2)::text) else g end' & c=$!; sleep 1; q -qc checkpoint; wait $c; down; up "$1"
[[ $(q -XAtc 'select count(*), sum(g), count(distinct m), pg_typeof(min(g)) from anew') == '50000|1250025000|50000|bigint' ]] || { echo "a table that was written anew: FAILED"; bad=1; }
# Rows whose columns changed stay where they are, by the log, by a base file, and by one together with the other.
q -qc 'create extension if not exists amcheck; create table moved as select g, md5(g::text) m, g % 7 k from generate_series(1, 50000) g; create index on moved(m); create index on moved(k)'
moved() { [[ $(q -XAtc "select count(*), sum(length(moved::text)), (select count(bt_index_check(indexrelid, true)) from pg_index where indrelid = 'moved'::regclass) from moved") == "$2" ]] || { echo "changed columns, $1: FAILED"; q -c 'select * from moved limit 3'; bad=1; }; }
q -qc 'alter table moved add x int default 5, drop g' -c 'update moved set x = 16 where k = 1'; down; up "$1"; moved log '50000|1907143|2'
q -qc checkpoint; down; up "$1"; moved base '50000|1907143|2'
q -qc "alter table moved add y text default 'long'" -c 'alter table moved drop k' -c "update moved set y = 'short' where x = 16"; down; up "$1"; moved both '50000|2064286|1'
q -qc checkpoint -c 'begin; alter table moved drop y; update moved set m = null; rollback' -c 'delete from moved where x = 16' -c 'alter table moved add z int[]' -c checkpoint -c 'vacuum moved'; down; up "$1"; moved last '42857|1799994|1'
# An unlogged table keeps its rows over an orderly stop, and is empty after a crash.
q -qc 'create unlogged table unlogged as select g, md5(g::text) m from generate_series(1, 20000) g; create index on unlogged(g); create index on unlogged(m)'
unlogged() { local got; got=$(q -XAtc "select count(*), (select count(bt_index_check(indexrelid, true)) from pg_index where indrelid = 'unlogged'::regclass) from unlogged" -c 'set enable_seqscan = off' -c 'select count(*) from unlogged where g > 0' | tr '\n' ' '); [[ $got == "$2|2 SET $2 " ]] || { echo "unlogged table, $1: FAILED: $got"; bad=1; }; }
stop() { "$1" -D $d/data stop > /dev/null; wait $s 2> /dev/null; }
stop "$1"; up "$1"; unlogged 'stop' 20000; q -qc 'delete from unlogged where g > 5000'; stop "$1"; up "$1"; unlogged 'second stop' 5000
q -qc checkpoint -c 'insert into unlogged values (5001)'; down; up "$1"; unlogged 'crash' 0
q -qc 'insert into unlogged select g from generate_series(1, 100) g' -c 'alter table unlogged set logged'; down; up "$1"; unlogged 'set logged' 100
# What a page lost since the checkpoint isn't in an index either that is read without the table.
q -qc 'create table gone(id int primary key); insert into gone select generate_series(1, 3000)' -c 'vacuum gone' -c checkpoint -c 'delete from gone where id % 100 = 0'; down; up "$1"
[[ $(q -XAt -c 'set enable_seqscan = off; set enable_bitmapscan = off; select count(*) from gone where id > 0' | tail -1) == 2970 ]] || { echo "deleted rows in an index: FAILED"; bad=1; }
# Rows over 1 MB have room of their own in the data file.
q -qf large.sql | grep -E 'ERROR|FATAL'
for r in $(seq 0 15); do q -qc "call change($r)" -c 'vacuum large' -c checkpoint -c checkpoint; done
whole() { q -XAtq -c "select count(*), count(*) filter (where sha256(data) = sum) from large" -c "select count(*), sum(length(t)) from small" \
    -c "select count(bt_index_check(indexrelid, true)) from pg_index where indexrelid >= 16384 and indrelid::regclass::text ~ '^(s[0-9]|small|large)'" \
    $(for r in $(seq 0 15); do echo "-c select(count(*))from(s$r)"; done); }
q -qc 'alter table large alter data set storage external' -c "insert into large select -1, sha256(b), b from bytes(70000000, 'x') b" -c checkpoint | grep ERROR
q -qc 'create extension if not exists amcheck'; want=$(whole); down; up "$1"; [[ $(whole) == "$want" && $want == *'|'* && $want != *ERROR* ]] || { echo "large rows: FAILED"; whole | head -5; bad=1; }
q -qc "alter table large add more text default repeat('m', 1000)" -c 'update large set more = null where id % 3 = 0' -c checkpoint -c 'alter table large drop more'; down; up "$1"; [[ $(whole) == "$want" ]] || { echo "large rows with changed columns: FAILED"; whole | head -5; bad=1; }
# A damaged page of an index is made again, and one of a table is only given up if that is asked for. That also holds if the table got a column.
for change in 'select 1' 'alter table hurt add z int default 1'; do
  q -qc 'drop table if exists hurt' -c 'create table hurt as select g, case g when 500 then md5($$x$$) || $$ is here$$ end t from generate_series(1, 100000) g; create index on hurt (g); create index on hurt (t)' -c checkpoint -c "$change" -c checkpoint > /dev/null
  down; perl -0777 -i -pe '$n = s/9dd4e461268c8034f5c8564e155c67a6 is here/"z" x 40/ge; print STDERR "$n places\n"' $d/data/pages 2> $d/places
  "$1" -D $d/data -p 5521 -c zero_damaged_pages=on 2> $d/damaged & s=$!; for i in $(seq 100); do q -c 'select 1' > /dev/null && break; sleep .1; done
  got=$(q -XAtqc "set enable_seqscan = off; select count(*) from hurt where g > 0; set enable_seqscan = on; select count(*) from hurt; select count(bt_index_check(i::regclass)) from unnest(array['hurt_g_idx', 'hurt_t_idx']) i" | tr '\n' ' ')
  read -r by_index by_scan checked <<< "$got"
  [[ $by_index == "$by_scan" && $by_scan -gt 99000 && $by_scan -lt 100000 && $checked == 2 ]] && grep -q 'given up: table "hurt"' $d/damaged || { echo "damaged pages after $change: FAILED: $got, $(< $d/places)"; bad=1; }
done
# A page that VACUUM found seen by all is noted as that, and isn't written for it. What became of its transactions is forgotten then,
# so the note has to stay when someone reads the page. With little memory most pages are only in the file. An older table
# would keep the transactions known, so this has a new folder.
lines=$(wc -l < $d/before); down; d=$d/new; mkdir $d; up "$1"; q -qc "alter system set shared_buffers = '16MB'" -c 'create extension amcheck'; down; up "$1"
q -qc "create table noted(id int, v int, s text) with (autovacuum_enabled = off); create table other(s text); insert into noted select g, 0, repeat(md5(g::text), 8) from generate_series(1, 200000) g; insert into other select repeat(md5(g::text), 8) from generate_series(1, 100000) g" \
  -c 'create index on noted(id)' -c 'update noted set v = 1 where id % 100 = 0' -c 'vacuum noted' -c 'select count(*) from other' -c checkpoint > /dev/null
noted() { local got; got=$(q -XAtc 'select count(*), sum(v), count(distinct id) from noted'); [[ $got == '200000|2000|200000' ]] || { echo "noted pages, $1: FAILED: $got"; bad=1; }; }
for i in 1 2 3; do
  down; up "$1"; noted "restart $i"; q -qc 'begin; delete from noted where id < 3000; rollback' -c 'do $$ begin for i in 1..500 loop insert into other values (1); commit; end loop; end $$' -c checkpoint -c 'select count(*) from other' -c 'select count(*) from noted' -c checkpoint > /dev/null
done
q -qc 'alter table noted add c int default 5' -c checkpoint; down; up "$1"; noted 'new column'; q -qc 'vacuum noted' -c 'select count(*) from other' -c checkpoint > /dev/null; down; up "$1"; noted 'new column, vacuumed'
[[ $(q -XAtc "select count(*) from verify_heapam('noted')" -c "select bt_index_check('noted_id_idx', true)") == 0 ]] || { echo "noted pages, check: FAILED"; bad=1; }
[[ $bad == 0 ]] && echo "again: passed, $lines lines" || exit 1
