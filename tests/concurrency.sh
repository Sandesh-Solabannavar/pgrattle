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
# Many sessions look for deadlocks at once, and each has to end.
printf '%s\n' 'begin; lock table d in access exclusive mode; lock table e in access exclusive mode; commit;' > /tmp/dl.1.$$
printf '%s\n' 'begin; lock table e in share mode; lock table d in share mode; commit;' > /tmp/dl.2.$$
printf '%s\n' 'begin; select pg_advisory_xact_lock(1); lock table d in share mode; select pg_advisory_xact_lock_shared(2); commit;' > /tmp/dl.3.$$
got=$(PGOPTIONS='-c deadlock_timeout=1ms' timeout 30 pgbench -n -h 127.0.0.1 -p "$port" -U postgres -c 16 -j 16 -T 5 --max-tries=0 -f /tmp/dl.1.$$ -f /tmp/dl.2.$$ -f /tmp/dl.3.$$ postgres 2>&1 | grep -cE '^number of failed transactions: 0 |^latency average' || true)
is 'sixteen that keep running into deadlocks get done' "$got" 2
rm -f /tmp/dl.?.$$
(db -c 'begin; lock table d; select pg_sleep(2.5); commit' > /dev/null) & sleep 0.3
is 'a long wait is no deadlock' "$(db -c 'select count(*) from d')" 1; wait
db -c 'drop table d, e'

# Two that want the same name at once: the second waits, and gets it if the first gives it back.
db -c 'drop schema if exists n cascade' 2> /dev/null; db -c 'create schema n'
for what in "type n.t as enum ('a')" 'domain n.t as int' "function n.t() returns int language sql return 1" 'table n.t ()' 'schema nn' 'role nr' 'extension citext schema n' 'collation n.t from "C"' 'publication np'; do
  for end in commit rollback; do
    (printf '%s\n' 'begin;' "create $what;" '\! sleep 0.6' "$end;" | db > /dev/null 2>&1) & sleep 0.2
    got=$(db -v VERBOSITY=sqlstate -c "create $what" 2>&1 | grep -oE '23505|42P07|4....$' || true); got=${got:-made}; wait
    db -c "drop $(cut -d' ' -f1,2 <<< "${what/()/}")" > /dev/null
    case $end:$got in commit:23505 | commit:42P07 | rollback:made) ;; *) is "create $what after a $end" "$got" '';; esac
  done
done
echo 'ok: a name goes to one of two'
db -c 'drop schema n cascade' 2> /dev/null

# Which of the eight table locks keep which others out.
db -c 'drop table if exists w, w2' 2> /dev/null; db -c 'create table w (a int)' -c 'insert into w values (1)' -c 'create table w2 (a int)'
modes=('access share' 'row share' 'row exclusive' 'share update exclusive' share 'share row exclusive' exclusive 'access exclusive')
for has in 0 1 2 3 4 5 6 7; do
  (db -c "begin; lock table w in ${modes[has]} mode; select pg_sleep(0.8)" -c commit > /dev/null) & sleep 0.3
  for want in 0 1 2 3 4 5 6 7; do
    printf 'begin; lock table w in %s mode nowait; rollback;\n' "${modes[want]}"
  done | db 2>&1 | grep -c 'could not obtain lock' || true
  wait
done > /tmp/locks.$$
is 'each lock keeps out as many as it should' "$(paste -sd' ' /tmp/locks.$$)" '1 2 4 5 5 6 7 8'
held=/tmp/held.$$
awaited() { for _ in $(seq 500); do [ -e "$held" ] && return; sleep 0.02; done; }
tried() { # What someone holds, and what another then does: `ok` if it doesn't wait.
  rm -f "$held"
  (printf '%s\n' 'begin;' "$1;" "\\! touch $held; sleep 0.8" 'commit;' | db > /dev/null) &
  awaited
  db -c "set lock_timeout = '100ms'" -c "$2" 2>&1 | grep -c 'lock timeout' | sed 's/0/ok/; s/1/waits/' || true; wait
}
is 'reading goes on beside a new index' "$(tried 'create index on w (a)' 'select a from w')" ok
is 'writing waits for it' "$(tried 'create index on w (a)' 'insert into w values (2)')" waits
is 'reading goes on beside a new trigger' "$(tried 'create trigger t before update on w for each row execute function suppress_redundant_updates_trigger()' 'select a from w')" ok
is 'and beside a new foreign key' "$(tried 'alter table w2 add primary key (a); alter table w add foreign key (a) references w2 not valid' 'select a from w')" ok
is 'writing goes on beside a changed setting' "$(tried 'alter table w alter a set statistics 10' 'insert into w values (3)')" ok
is 'a new column keeps readers out' "$(tried 'alter table w add b int' 'select a from w')" waits
is 'a savepoint gives its locks back' "$(tried 'select from w; savepoint s; lock table w; select pg_advisory_xact_lock(7); rollback to s' 'select pg_advisory_xact_lock(7); insert into w values (null)')" ok
is 'but keeps those from before' "$(tried 'lock table w in share mode; savepoint s; lock table w; rollback to s' 'insert into w values (null)')" waits
is 'a row lock keeps out a truncate' "$(tried 'select from w for update' 'truncate w')" waits
is 'a reader lets an index be made' "$(tried 'select from w' 'create index on w (a)')" ok
is 'one that waits keeps later ones out' "$( (db -c 'begin; select from w; select pg_sleep(1); commit' > /dev/null) & sleep 0.2; (db -c 'begin; lock table w; commit' > /dev/null 2>&1 || true) & sleep 0.2
  db -c "set lock_timeout = '100ms'" -c 'select count(*) from w' 2>&1 | grep -c 'lock timeout' || true
  db -c "select mode, granted, cardinality(pg_blocking_pids(pid)) from pg_locks where relation = 'w'::regclass order by 1"; wait)" "$(printf '1\nAccessExclusiveLock|f|1\nAccessShareLock|t|0')"
db -c 'create table ws (a int)' -c 'insert into ws values (7)' -c 'create materialized view wm as select a, a % 3 as b from generate_series(1, 5) a union all select max(a), null from ws' -c 'create unique index on wm (a)'
is 'a view refreshed concurrently goes on being read' "$(tried 'refresh materialized view concurrently wm' 'select from wm')" ok
is 'but not one refreshed at once' "$(tried 'refresh materialized view wm' 'select from wm')" waits
db -c 'create table wk as select ctid as at, * from wm' -c 'insert into ws values (8)' -c 'refresh materialized view concurrently wm'
is 'only the rows that differ are written' "$(db -c 'select count(*), count(*) filter (where wm.ctid = at) from wm left join wk using (a)')" '6|5'
is 'two equal rows are refused' "$(db -c 'create table wd as select 1 as a' -c 'create materialized view we as select * from wd' -c 'create unique index on we (a)' -c 'insert into wd values (1)' -c 'refresh materialized view concurrently we' 2>&1 | paste -sd' ')" \
  'ERROR:  new data for materialized view "we" contains duplicate rows without any null columns DETAIL:  Row: (1)'
db -c 'drop materialized view wm, we' -c 'drop table wk, wd, ws'
# Rows that another session changes while a query waits to lock them are looked at again, and no others are.
db -c 'drop table if exists ra, rb' 2> /dev/null; db -c 'create table ra (id int primary key, n int)' -c 'create table rb (id int primary key, n int)' -c 'insert into ra select i, 0 from generate_series(1, 4) i' -c 'insert into rb select i, 0 from generate_series(1, 4) i'
locked() { # What a query gives that waits for these changes.
  rm -f "$held"
  (printf '%s\n' 'begin;' "$1" "\\! touch $held; sleep 0.6" 'commit;' | db > /dev/null) & awaited
  db -c "$2" | paste -sd' '; wait
}
is 'a changed row keeps its place, beside others as they were' "$(locked 'update ra set n = 7 where id = 2; update rb set n = 9;' 'select a.id, a.n, b.n from ra a join rb b using (id) order by id for update of a')" '1|0|0 2|7|0 3|0|0 4|0|0'
is 'one that fits no more is left out, and so is one that is gone' "$(locked 'update ra set n = 8 where id = 1; delete from ra where id = 3;' 'select id, n from ra where n < 8 order by id for update')" '2|7 4|0'
is 'an outer join finds no partner for a new value' "$(locked 'update ra set n = 2 where id = 4;' 'select a.id, a.n, b.id from ra a left join rb b on b.id = a.id and a.n = 0 order by 1 for update of a')" '1|8| 2|7| 4|2|'
is 'a limit goes on behind a row that fits no more' "$(locked 'update ra set n = 50 where id = 1;' 'select id, n from ra where n < 10 order by id limit 1 for update')" '2|7'
db -c 'drop table ra, rb'
# Indexes made and made again while others write have all rows in the end.
db -c 'drop table if exists ci' 2> /dev/null; db -c 'create table ci (id int primary key, a int, b text, u int)' -c "insert into ci select i, i % 1000, repeat('x', i % 50), i from generate_series(1, 60000) i"
write() {
  local i=$1
  while [ ! -e /tmp/stop.$$ ]; do
    for _ in $(seq 20); do
      i=$((i + 8)) r=$((RANDOM * 2 % 60000 + 1))
      echo "update ci set a = $((RANDOM % 1000)) where id = $r; update ci set b = b || 'y' where id = $r + 1; delete from ci where id = $r + 2; insert into ci values (100000 + $i, $((RANDOM % 1000)), 'new', 100000 + $i); begin; update ci set a = -1, u = -$i where id = $r + 3; rollback; update ci set u = u where id = $r + 4;"
    done | db
    i=$((i + 160))
  done
}
rm -f /tmp/stop.$$; for i in $(seq 8); do write "$i" & done
sleep 0.3
db -c 'create index concurrently ci_a on ci (a)' -c 'create unique index concurrently ci_u on ci (u)' -c "create index concurrently ci_b on ci (b) where a < 500" -c 'create index concurrently ci_g on ci using gin (string_to_array(b, null))' -c 'reindex table concurrently ci' -c 'reindex index concurrently ci_a'
is 'indexes are made beside others that write' "$(db -c "select string_agg(relname, ',' order by relname) from pg_index join pg_class c on c.oid = indexrelid where indrelid = 'ci'::regclass and indisvalid")" ci_a,ci_b,ci_g,ci_pkey,ci_u
touch /tmp/stop.$$; wait; rm /tmp/stop.$$
for q in 'a >= -5' 'u >= -1000000' "b >= '' and a < 500" 'id > 0'; do
  sums="select count(*), sum(hashtext(ci::text)::bigint) from ci where $q"
  is "all rows are there by $q" "$(db -c 'set enable_seqscan = off' -c "$sums")" "$(db -c 'set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off' -c "$sums")"
  db -c 'set enable_seqscan = off' -c "explain $sums" | grep -q 'Index.* on ci' || { echo "FAILED: no index for $q"; exit 1; }
done
is 'writers go on while an index waits for one of them' "$( (db -c 'begin; insert into ci values (1000000, 1, null, 1000000); select pg_sleep(1); commit' > /dev/null) & sleep 0.2; (db -c 'create index concurrently ci_late on ci (a, b)') & sleep 0.2
  db -c "set lock_timeout = '100ms'" -c 'insert into ci values (1000001, 1, null, 1000001) returning id'; wait; db -c 'set enable_seqscan = off' -c 'select count(*) from ci where a = 1 and b is null')" "$(printf '1000001\n2')"
is 'an index that fails stays without being used' "$(db -c 'insert into ci values (1000002, 1, null, 1000001)' 2>&1 | grep -c 'duplicate key'; db -c 'drop index concurrently ci_u' -c 'insert into ci values (1000002, 1, null, 1000001)' -c 'create unique index concurrently ci_u on ci (u)' 2>&1 | paste -sd' '; db -c "select indisvalid from pg_index where indexrelid = 'ci_u'::regclass" -c 'delete from ci where id = 1000002' -c 'reindex index concurrently ci_u' -c "select indisvalid from pg_index where indexrelid = 'ci_u'::regclass")" \
  "$(printf '1\nERROR:  could not create unique index "ci_u" DETAIL:  Key (u)=(1000001) is duplicated.\nf\nt')"
is 'readers go on beside a dropped index' "$(tried 'select from ci limit 1' 'drop index concurrently ci_late')" ok
db -c 'drop table ci'
# An index made meanwhile lacks what an older snapshot sees.
db -c 'create table w3 (a int, b int)' -c 'insert into w3 select i, i from generate_series(1, 20000) i'
(printf '%s\n' 'begin isolation level repeatable read;' 'select count(*) from w3;' '\! sleep 1' 'set enable_seqscan = off; select b from w3 where a = 7;' 'commit;' 'select count(*) from w3 where a = 7;' | db > /tmp/old.$$) & sleep 0.4
db -c 'update w3 set a = 0 where a = 7' -c 'create index on w3 (a)'; wait
is 'an old snapshot does without a new index' "$(paste -sd, /tmp/old.$$)" 20000,7,0
# A table that is written again, or twice, still has what an older snapshot sees, as pg_dump's is one.
db -c 'create table w4 (id int primary key, b int)' -c 'insert into w4 select i, i from generate_series(1, 5000) i' -c 'delete from w4 where id > 4000'
(printf '%s\n' 'begin isolation level repeatable read;' 'select count(*) from w2;' "\\! touch /tmp/began.$$; until [ -e /tmp/go.$$ ]; do sleep 0.05; done" 'select count(*), sum(b) from w4;' 'set enable_seqscan = off; select b from w4 where id = 7;' \
  'update w4 set b = 1 where id = 8;' 'rollback; set enable_seqscan = off;' 'select count(*), sum(b) from w4 where id > 0; select b from w4 where id = 7;' | db > /tmp/old.$$) & until [ -e /tmp/began.$$ ]; do sleep 0.05; done
db -c 'update w4 set b = 0 where id < 10' -c 'delete from w4 where id > 100' -c 'vacuum full w4' -c 'cluster w4 using w4_pkey' -c 'insert into w4 values (9000, 0)'; touch /tmp/go.$$; wait
is 'an old snapshot sees a table that was written again' "$(paste -sd, /tmp/old.$$)" '0,4000|8002000,7,101|5005,0'
rm -f /tmp/locks.$$ /tmp/old.$$ /tmp/began.$$ /tmp/go.$$; db -c 'drop table w, w2, w3, w4'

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

# Drivers know by the constraint's name that somebody else was faster to create an extension.
(printf '%s\n' 'begin;' 'create extension citext;' '\! sleep 1' 'commit;' | db) &
sleep 0.4; got=$(db -v VERBOSITY=verbose -c 'create extension if not exists citext' 2>&1 | grep -c 'CONSTRAINT NAME:  pg_extension_name_index' || true); wait
is 'the second to create an extension fails for its name' "$got $(db -c "select 'A'::citext = 'a'" -c 'drop extension citext' | paste -sd' ')" '1 t'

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
# A row's partition is locked when it goes there, and what has become of it meanwhile counts.
db -c 'create table pp (a int, n int) partition by range (a)' -c 'create table pp1 partition of pp for values from (0) to (10)' -c 'create table pp_rest partition of pp default'
(printf '%s\n' 'begin;' 'alter table pp1 add constraint low check (n < 5);' 'create index late on pp1 (n);' '\! sleep 1' 'commit;' | db) & sleep 0.4
is 'a row waits only for its partition' "$(db -c "set lock_timeout = '200ms'" -c 'insert into pp values (50, 9)' 2>&1)" ''
is 'and meets the checks that it has then' "$(db -c 'insert into pp values (1, 9)' 2>&1 | grep -c '"low"')" 1; wait
db -c 'insert into pp values (1, 4)'
is 'and goes into new indexes' "$(db -c 'set enable_seqscan = off' -c 'select a from pp1 where n = 4')" 1
(printf '%s\n' 'begin;' 'insert into pp values (2, 2);' '\! sleep 1' 'savepoint s;' 'insert into pp values (60, 1);' 'rollback to s;' '\! sleep 1' 'commit;' | db) & sleep 0.4
is 'a transaction keeps that lock' "$(db -c "set lock_timeout = '200ms'" -c begin -c 'lock table pp1 in share mode' 2>&1 | grep -c 'lock timeout')" 1; sleep 1.1
is 'but not one from after a savepoint' "$(db -c "set lock_timeout = '200ms'" -c begin -c 'lock table pp_rest in share mode' -c commit 2>&1)" ''; wait
is 'and lets go of it at its end' "$(db -c "set lock_timeout = '200ms'" -c 'begin' -c 'lock table pp1' -c 'commit' 2>&1)" ''
db -c 'drop table pp'
# A session ends even while its client takes nothing of a long answer, and with its client if that is asked for.
gone() { for _ in $(seq ${2:-40}); do [ "$(db -c "select count(*) from pg_stat_activity where application_name = '$1'")" = 0 ] && { echo 0; return; }; sleep 0.1; done; echo 1; }
stuck() { (PGAPPNAME=stuck db "$@" -c "copy (select repeat('x', 1000) from generate_series(1, 200000)) to stdout" 2> /dev/null | sleep 7) & sleep 1; }
stuck; is 'a client that takes nothing keeps its session' "$(gone stuck 10)" 1
is 'but not one that is terminated' "$(db -c "select pg_terminate_backend(pid) from pg_stat_activity where application_name = 'stuck'"; gone stuck)" "$(printf 't\n0')"; wait
PGAPPNAME=left psql -X -qAt -h 127.0.0.1 -p "$port" -U postgres postgres -c 'set client_connection_check_interval = 100' -c 'select pg_sleep(9)' > /dev/null 2>&1 & left=$!; disown; sleep 0.6; kill -9 $left
is 'one that is gone is noticed while its statement runs' "$(gone left)" 0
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
rm -f /tmp/pair.$$ "$held"
db -c 'drop table w, y'
echo 'concurrency: passed'
