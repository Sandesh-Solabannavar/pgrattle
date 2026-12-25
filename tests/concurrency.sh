#!/bin/bash
# Checks isolation between sessions: lost updates, deadlocks, repeatable reads and unique keys.
# usage: concurrency.sh PORT
set -euo pipefail
port=$1
db() { psql -X -qAt -h 127.0.0.1 -p "$port" -U postgres postgres "$@"; }
is() { [ "$2" = "$3" ] && echo "ok: $1" || { echo "FAILED: $1: got '$2', wanted '$3'"; exit 1; }; }
db -c 'drop table if exists c' 2> /dev/null
db -c 'create table c (id int primary key, n int)' -c 'insert into c values (1,0),(2,0)'

for _ in $(seq 8); do (for _ in $(seq 50); do echo 'update c set n = n + 1 where id = 1;'; done | db) & done; wait
is 'no update is lost' "$(db -c 'select n from c where id = 1')" 400

(printf '%s\n' 'begin;' 'update c set n = 1 where id = 1;' '\! sleep 1' 'update c set n = 1 where id = 2;' 'commit;' | db 2>&1 | grep -c deadlock > /tmp/dl.1.$$ || true) &
(printf '%s\n' 'begin;' 'update c set n = 2 where id = 2;' '\! sleep 1' 'update c set n = 2 where id = 1;' 'commit;' | db 2>&1 | grep -c deadlock > /tmp/dl.2.$$ || true) &
wait
is 'one side of a deadlock fails' "$(( $(cat /tmp/dl.1.$$) + $(cat /tmp/dl.2.$$) ))" 1
rm -f /tmp/dl.?.$$

# What two sessions each do first and then want of the other. One of them has to fail, and the other goes on.
cross() {
  local name=$1; shift
  (printf '%s\n' 'begin;' "$1;" '\! sleep 0.5' "$2;" 'commit;' | db 2>&1 | grep -c 'deadlock detected' > /tmp/dl.1.$$ || true) &
  (printf '%s\n' 'begin;' "$3;" '\! sleep 0.5' "$4;" 'commit;' | db 2>&1 | grep -c 'deadlock detected' > /tmp/dl.2.$$ || true) &
  wait
  is "one side of a deadlock of $name fails" "$(( $(cat /tmp/dl.1.$$) + $(cat /tmp/dl.2.$$) ))" 1
  rm -f /tmp/dl.?.$$
}
db -c 'drop table if exists d, e' 2> /dev/null
db -c 'create table d (id int primary key, n int)' -c 'create table e (id int)' -c 'insert into d values (1, 0)'
cross tables 'lock table d' 'select from e' 'lock table e' 'select from d'
cross 'two that change one table' 'select from d' 'alter table d add a int' 'select from d' 'alter table d add b int'
cross 'a table and a row' 'update d set n = 1' 'lock table e' 'lock table e' 'update d set n = 2'
cross 'advisory locks' 'select from pg_advisory_xact_lock(1)' 'select from pg_advisory_xact_lock(2)' 'select from pg_advisory_xact_lock(2)' 'select from pg_advisory_xact_lock(1)'
cross 'an advisory lock and a row' 'select from pg_advisory_xact_lock(1)' 'update d set n = 3' 'update d set n = 4' 'select from pg_advisory_xact_lock(1)'
(db -c 'begin; lock table d; select pg_sleep(2.5); commit' > /dev/null) & sleep 0.3
is 'a long wait is no deadlock' "$(db -c 'select count(*) from d')" 1; wait
db -c 'drop table d, e'

# What a transaction makes, changes and drops is there for others once it has committed, and not before.
db -c 'create table old_one (a int); insert into old_one values (1)' -c 'create view old_view as select 1 as a' -c 'create function old_f() returns int language sql as $$ select 1 $$'
look() { db -c "select concat_ws(',', to_regclass('new_one'), to_regclass('old_view'), old_f(), (select count(*) from pg_attribute where attrelid = to_regclass('old_one') and attnum > 0),
  (select count(*) from pg_roles where rolname = 'new_role'), to_regtype('new_type'), to_regnamespace('new_schema'))" 2>&1; }
changes='create table new_one (a int); insert into new_one values (7); drop view old_view; create or replace function old_f() returns int language sql as $$ select 2 $$;
  create role new_role; create type new_type as enum (); create schema new_schema; alter table old_one add b int;'
for end in rollback commit; do
  (printf '%s\n' 'begin;' "$changes" "select 'own: ' || old_f() || (select a from new_one) || (select count(*) from old_one where b is null);" '\! sleep 1' "$end;" | db > /tmp/own.$$) & sleep 0.5
  is "others don't see DDL before a $end" "$(look)" 'old_view,1,1,0'; wait
  is 'but its own transaction does' "$(cat /tmp/own.$$)" 'own: 271'
  [ $end = rollback ] && is "and it is gone after a rollback" "$(look)" 'old_view,1,1,0'
done
is 'and all do after the commit' "$(look),$(db -c 'select a from new_one')" 'new_one,2,2,1,new_type,new_schema,7'
db -c 'drop table old_one, new_one' -c 'drop function old_f' -c 'drop role new_role' -c 'drop type new_type' -c 'drop schema new_schema'; rm /tmp/own.$$

reads() { printf '%s\n' "begin isolation level $1;" 'select n from c where id = 2;' '\! sleep 1' 'select n from c where id = 2;' 'commit;' | db; }
db -c 'update c set n = 10 where id = 2'
(sleep 0.4; db -c 'update c set n = 20 where id = 2') & got=$(reads 'repeatable read' | paste -sd,); wait
is 'a repeatable read repeats' "$got" 10,10
db -c 'update c set n = 10 where id = 2'
(sleep 0.4; db -c 'update c set n = 20 where id = 2') & got=$(reads 'read committed' | paste -sd,); wait
is 'a committed read moves on' "$got" 10,20

got=$(for i in $(seq 8); do (db -c "insert into c values (100, $i)" 2>&1 || true) & done | grep -c 'duplicate key' || true); wait
is 'one of eight equal keys gets in' "$got,$(db -c 'select count(*) from c where id = 100')" 7,1

(printf '%s\n' 'begin;' 'insert into c values (200, 1);' '\! sleep 1' 'rollback;' | db) &
sleep 0.4; db -c 'insert into c values (200, 2)'; wait
is 'a key is free after a rollback' "$(db -c 'select n from c where id = 200')" 2

(printf '%s\n' 'begin;' 'update c set n = 5 where id = 2;' '\! sleep 1' 'commit;' | db) &
sleep 0.4; got=$(db -c 'update c set n = 99 where id = 2 and n = 20 returning n'); wait
is 'a condition is checked again after a wait' "$got|$(db -c 'select n from c where id = 2')" '|5'
db -c 'drop table c'

# Transfers among a few rows of a large table, while others add it all up. Each writer also reads what it built on.
db -c 'drop table if exists m' 2> /dev/null
db -c 'create table m (id int primary key, n int, t text)' -c "insert into m select i, 0, repeat('x', 100) from generate_series(1, 80000) i"
transfer() {
  local i a b
  for i in $(seq 150); do
    a=$((RANDOM % 5 * 16000 + 1)) b=$((RANDOM % 5 * 16000 + 2))
    echo "begin; update m set n = n - $i where id = $a; update m set n = n + $i where id = $b;"
    [ $((i % 5)) != 0 ] || echo 'select sum(n), count(*) from m where id > 0;'
    [ $((i % 7)) = 0 ] && echo 'rollback;' || echo 'commit;'
  done | db
}
for _ in $(seq 6); do transfer & done > /tmp/sums.$$
for _ in 1 2; do (for _ in $(seq 60); do echo 'select sum(n), count(*) from m; select sum(n), count(*) from (select id % 9 as k, sum(n) as n from m where id % 16000 in (1, 2) group by id % 9) q;'; done | db) & done > /tmp/reads.$$
wait
is 'writers see each row once' "$(sort /tmp/sums.$$ | uniq -c | xargs)" '180 0|80000'
is 'readers do too' "$(grep -c '^0|80000$' /tmp/reads.$$) $(grep -vc '^0|' /tmp/reads.$$)" '120 0'
rm -f /tmp/sums.$$ /tmp/reads.$$
db -c 'drop table m'
# Constraints that one session can't check alone.
db -c 'drop table if exists x, u, k, s cascade' 2> /dev/null
db -c "create table x (a int4range, r int4range, n int, exclude using gist (a with =, r with &&))"
got=$(for i in $(seq 8); do (for j in $(seq 25); do echo "insert into x values ('[1,2)', int4range($((RANDOM % 200)), 200 + $i), $i);"; done | db 2>&1 || true) & done | grep -vc 'conflicting key value\|DETAIL\|^$' || true); wait
is 'one of 200 overlapping ranges gets in' "$got,$(db -c 'select count(*) from x')" 0,1
db -c 'truncate x'
for i in $(seq 8); do (for j in $(seq 100); do a=$((RANDOM % 300)); echo "insert into x values ('[1,2)', int4range($a, $a + 1 + $((RANDOM % 5))), $i) on conflict do nothing; update x set r = int4range($a, $a + 4) where n = $i and lower(r) = $((RANDOM % 300)); delete from x where n = $i and lower(r) = $((RANDOM % 300));"; done | db 2>&1 | grep -v 'conflicting key\|DETAIL\|deadlock\|HINT\|CONTEXT\|Process' || true) & done; wait
is 'no ranges overlap in the end' "$(db -c "select count(*) from x a join x b on a.r && b.r and a.ctid <> b.ctid") $(db -c 'select count(*) > 5 from x')" '0 t'

db -c 'create table u (id int unique deferrable initially deferred, n int)'
got=$(for i in $(seq 8); do (db -c "begin; insert into u values (1, $i); select pg_sleep(0.1); commit" 2>&1 || true) & done | grep -c 'duplicate key\|deadlock detected' || true); wait
is 'one of eight late keys gets in' "$got,$(db -c 'select count(*) from u')" 7,1

db -c 'create table k (id int4range, at int4range, primary key (id, at without overlaps))' -c 'create table s (id int4range, at int4range, foreign key (id, period at) references k (id, period at))'
db -c "insert into k values ('[1,2)','[1,10)'),('[1,2)','[10,20)')"
(printf '%s\n' 'begin;' "insert into s values ('[1,2)','[5,15)');" '\! sleep 1' 'commit;' | db) &
sleep 0.4; got=$(db -c "delete from k where at = '[10,20)'" 2>&1 | grep -c 'violates foreign key' || true); wait
is 'a range in use stays' "$got,$(db -c 'select count(*) from k')" 1,2

db -c 'drop table if exists c2' 2> /dev/null; db -c 'create table c2 (id int primary key, n int)' -c 'insert into c2 values (1, 0)'
for i in $(seq 8); do (for j in $(seq 50); do echo 'merge into c2 using (values (1)) v(id) on c2.id = v.id when matched then update set n = c2.n + 1 when not matched then insert values (1, 0);'; done | db) & done; wait
is 'no merge is lost' "$(db -c 'select n from c2')" 400
db -c 'drop table x, u, k, s, c2'

# Rows are locked through views and subqueries, but only those that are asked for.
db -c "drop table if exists l cascade" 2> /dev/null
db -c 'create table l (id int primary key, n int)' -c 'insert into l select i, i from generate_series(1, 5) i' -c 'create view lv as select id as i, n from l where n < 5' -c 'create view lw as select * from lv'
for q in 'lw' '(select * from lv order by n) q' '(select id as i from l) q join (values (1)) v on true'; do
  (printf '%s\n' 'begin;' "select from $q where i = 2 for update;" '\! sleep 1' 'rollback;' | db > /dev/null) &
  sleep 0.4; got=$(db -c 'select string_agg(id::text, null order by id) from (select id from l for update skip locked) q' -c 'update lw set n = n where i = 3 returning n' | paste -sd,); wait
  is "a row is locked through $q" "$got" 1345,3
done

(printf '%s\n' 'begin;' 'lock table l;' '\! sleep 1' 'rollback;' | db > /dev/null) &
sleep 0.4; got=$(db -c "set lock_timeout = '100ms'" -c 'select 1 from l' -c 'begin; lock table l in share mode nowait' 2>&1 | cut -d: -f2- | paste -sd, || true); wait
is 'a table lock is waited for only so long' "$got" '  canceling statement due to lock timeout,  could not obtain lock on relation "l"'
(printf '%s\n' 'begin;' 'update l set n = 0 where id = 1;' '\! sleep 1' 'rollback;' | db > /dev/null) &
sleep 0.4; got=$(db -c "set lock_timeout = '100ms'" -c 'update l set n = 1 where id = 1' 2>&1 | cut -d: -f2- || true); wait
is 'and so is a row' "$got" '  canceling statement due to lock timeout'
db -c 'drop table l cascade' 2> /dev/null
# Rows move to other keys and die while vacuums free their places, which new rows then take.
db -c 'drop table if exists v' 2> /dev/null
db -c 'create table v (id int primary key, k int unique, g int, t text)' -c 'create index on v (g)' -c "insert into v select i, i * 10, i % 5, 'v' || i * 10 from generate_series(1, 5000) i"
move() {
  local i id
  for i in $(seq 1200); do
    id=$((RANDOM % 500 * 8 + $1 + 1))
    echo "update v set k = -k, t = 'v' || -k, g = g + 5 where id = $id;"
    echo "begin; delete from v where id = $id; insert into v values ($id, $id * 10, $id % 5, 'v' || $id * 10) on conflict (k) do nothing; commit;"
    [ $((i % 10)) != 0 ] || echo "begin; insert into v values (100000 + $id, 100000 + $id, 1, 'x'); rollback;"
    [ $((i % 20)) != 0 ] || echo "begin; declare c cursor for select * from v where id = $id; fetch c; select 1 where false; update v set g = g + 5 where current of c; commit;" 
  done | db
}
movers=()
for n in $(seq 0 7); do move "$n" >> /tmp/moves.$$ 2>&1 & movers+=($!); done
(while [ ! -e /tmp/moved.$$ ]; do db -c 'vacuum v' -c 'select 1' -c 'vacuum v'; done > /tmp/vacuums.$$) &
(for _ in $(seq 80); do echo "select count(*), count(*) filter (where t <> 'v' || k), count(distinct id) from v where k > -1000000; select count(*) from v where g % 5 = 3 and g >= 0;"; done | db) > /tmp/looks.$$ &
wait "${movers[@]}"; touch /tmp/moved.$$; wait
[ "$(wc -l < /tmp/vacuums.$$)" -gt 9 ] || { echo 'FAILED: too few vacuums ran meanwhile'; exit 1; }
is 'a vacuum disturbs nobody' "$(grep -c ERROR /tmp/moves.$$ || true) $(sort -u /tmp/looks.$$ | xargs)" '0 1000 5000|0|5000'
db -c 'vacuum v'
is 'nor any index' "$(db -c 'set enable_seqscan = off' -c 'select (select count(*) from v where k > -1000000), (select count(*) from v where g >= 0), (select count(*) from v where id > 0)')" '5000|5000|5000'
rm -f /tmp/moves.$$ /tmp/looks.$$ /tmp/moved.$$ /tmp/vacuums.$$
db -c 'drop table v'
# A foreign key relies on a row whose update leaves the key alone, wherever the new version goes.
db -c 'create table fp (id int primary key, v int)' -c 'create index on fp (v)' -c 'insert into fp select i, i from generate_series(1, 100) i' -c 'create table fc (id int references fp)'
(printf '%s\n' 'begin;' 'update fp set v = 0 where id = 5;' '\! sleep 1' 'commit;' | db) & sleep 0.4
is 'a foreign key needn'"'"'t wait for other columns' "$(db -c "set lock_timeout = '200ms'" -c 'insert into fc values (5)' 2>&1)" ''; wait
(printf '%s\n' 'begin;' 'update fp set id = 206 where id = 6;' '\! sleep 1' 'commit;' | db) & sleep 0.4
is 'but it does for the key' "$(db -c 'insert into fc values (6)' 2>&1 | grep -c 'violates foreign key')" 1; wait
db -c 'drop table fc, fp'
# Whoever wants a name that an open transaction has taken, or given up, has to see how that ends.
for end in commit rollback; do
  db -c 'create table given (a int)'
  (printf '%s\n' 'begin;' 'create table wanted (a int);' 'drop table given;' '\! sleep 1' "$end;" | db) & sleep 0.4
  got=$( (db -c 'create table wanted (b int)' 2>&1 | grep -c exists) & (db -c 'create table given (b int)' 2>&1 | grep -c exists | sed 's/$/ given/') & wait); wait
  is "names after a $end" "$(sort <<< "$got" | paste -sd,)" "$([[ $end == commit ]] && echo '0 given,1' || echo '0,1 given')"
  db -c 'drop table wanted, given'
done
# Serializable transactions: each of two reads what the other changes, so that only one may commit.
db -c 'drop table if exists w' 2> /dev/null
db -c 'create table w (id int primary key, g int, n int)' -c 'create index on w (g)' -c 'insert into w select i, i % 10, 100 from generate_series(1, 2000) i'
pair() { # what the first reads and does, and then the second
  (printf '%s\n' 'begin isolation level serializable;' "$1;" '\! sleep 0.6' "$2;" '\! sleep 0.6' 'commit;' | db 2>&1 | grep -c 'could not serialize' > /tmp/pair.$$ || true) &
  sleep 0.2; got=$(printf '%s\n' 'begin isolation level serializable;' "$3;" '\! sleep 0.6' "$4;" '\! sleep 0.6' 'commit;' | db 2>&1 | grep -c 'could not serialize' || true); wait
  got=$((got + $(cat /tmp/pair.$$)))
}
pair 'select sum(n) from w where id in (1, 2)' 'update w set n = n - 150 where id = 1' 'select sum(n) from w where id in (1, 2)' 'update w set n = n - 150 where id = 2'
is 'a write skew fails' "$got" 1
pair 'select n from w where id = 11' 'update w set n = 1 where id = 12' 'select n from w where id = 13' 'update w set n = 1 where id = 14'
is 'transactions on other rows both commit' "$got" 0
pair 'select count(*) from w where g = 3' 'insert into w values (5001, 4, 0)' 'select count(*) from w where g = 4' 'insert into w values (5002, 3, 0)'
is 'new rows in a range that was read count' "$got" 1
pair 'select count(*) from w where n = 77' 'insert into w values (5003, 5, 77)' 'select count(*) from w where n = 77' 'insert into w values (5004, 6, 77)'
is 'and in a table that was read' "$got" 1
pair 'select id from w order by id desc limit 1' 'insert into w values (6001, 5, 7)' 'select max(id) from w' 'insert into w values (6002, 6, 7)'
is 'and those behind the end of an index' "$got" 1
pair 'select a.n from w a join w b on b.id = a.g + 20 where a.id = 31' 'update w set n = 5 where id = 32' 'select n from w where id = 32' 'update w set n = 6 where id = 21'
is 'and what a join looks up' "$got" 1
pair 'select n from w where id = 41' 'delete from w where id = 42' 'select n from w where id = 42' 'select 1'
is 'one that only reads always commits' "$got" 0
# One that is prepared can't fail any more, so the other has to.
for end in commit rollback; do
  db -c 'begin isolation level serializable' -c 'select n from w where id = 52' -c 'update w set n = 1 where id = 51' -c "prepare transaction 'one'" > /dev/null
  got=$(db -c 'begin isolation level serializable' -c 'select n from w where id = 51' -c 'update w set n = 1 where id = 52' -c commit 2>&1 | grep -c 'could not serialize' || true)
  got+=$(db -c 'begin isolation level serializable' -c 'select n from w where id = 53' -c 'update w set n = 1 where id = 54' -c commit 2>&1 | grep -c 'could not serialize' || true)
  db -c "$end prepared 'one'"; is "a prepared one, before its $end" "$got" 10
done
# Each adds one more than the greatest number there is, so that none may be there twice, and a gap means a lost one.
db -c 'drop table if exists y' 2> /dev/null; db -c 'create table y (n int, c int)' -c 'insert into y values (0, 0)'
add() {
  local i
  for i in $(seq 40); do
    until db -v ON_ERROR_STOP=1 -c 'begin isolation level serializable' -c "insert into y select max(n) + 1, $1 from y" -c 'commit' > /dev/null 2>&1; do :; done
  done
}
for n in 1 2 3 4 5 6; do add "$n" & done; wait
is 'numbers follow each other' "$(db -c 'select count(*), count(distinct n), min(n), max(n) from y')" '241|241|0|240'
rm -f /tmp/pair.$$
db -c 'drop table w, y'
echo 'concurrency: passed'
