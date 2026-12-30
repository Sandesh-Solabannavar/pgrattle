#!/bin/bash
# replication.sh SERVER: logical replication between two servers, each way that pgrattle and PostgreSQL can be paired, with
# the same checks. One of them is killed and restarted on the way. Then the lines of test_decoding, against PostgreSQL's.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-replication.XXXXXX") failed=0
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -QUIT $(cat "$d"/*.pid 2>/dev/null) 2>/dev/null; sleep 1; kill -9 $(cat "$d"/*.pid 2>/dev/null) 2>/dev/null; rm -rf "$d"' EXIT
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
# start KIND PORT: a server with a folder of its own, new or not.
start() {
  if [[ $1 == postgres ]]; then
    [[ -d $d/$2 ]] || "$bin/initdb" -A trust -U postgres --locale C.UTF-8 "$d/$2" > /dev/null
    "$bin/postgres" -D "$d/$2" -p "$2" -c wal_level=logical -c wal_retrieve_retry_interval=1s -c max_prepared_transactions=9 -k /tmp >> "$d/$2.log" 2>&1 &
  else
    "$binary" -D "$d/$2" -p "$2" -c wal_level=logical >> "$d/$2.log" 2>&1 &
  fi
  echo $! > "$d/$2.pid"; disown
  for _ in $(seq 150); do [[ $(at "$2" -c 'select 1') == 1 ]] && return; sleep 0.1; done
  echo "$1 didn't start"; tail -5 "$d/$2.log"; exit 1
}
# PostgreSQL's processes all end at once with SIGQUIT, and go through recovery later.
stop() { local how=KILL; [[ $1 == postgres ]] && how=QUIT; kill -$how "$(cat "$d/$2.pid")"; while kill -0 "$(cat "$d/$2.pid")" 2> /dev/null; do sleep 0.05; done; }
# same WHAT QUERY [QUERY]: waits until both servers say the same. The second query is for the subscriber.
same() {
  local want got
  for _ in $(seq 300); do
    want=$(at $a -c "$2") got=$(at $b -c "${3:-$2}")
    [[ $want == "$got" && $want != *ERROR* ]] && { echo "  $1: ok"; return; }; sleep 0.1
  done
  echo "  $1: FAILED"; diff <(echo "$want") <(echo "$got") | head -10; grep -a "ERROR\|panick\|FATAL" "$d/$b.log" "$d/$a.log" | tail -4; failed=1
}
is() { [[ $2 == "$3" ]] && echo "  $1: ok" || { echo "  $1: FAILED"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }

pair() {
  a=$3 b=$4; echo "$1 to $2"; start "$1" $a; start "$2" $b
  local tables="create type mood as enum('sad', 'ok'); create domain small as int check (value < 1000);
    create table kinds(id bigint primary key, i int2, n numeric(12,3), f float8, t text, v varchar(9), c char(4), b bytea, d date, ts timestamptz, iv interval, u uuid, j jsonb, x json,
      a int[], ta text[], m mood, s small, r int4range, ip inet, bo bool, bi bit(3), g int generated always as (i * 2) stored);
    create table load(id int generated always as identity primary key, v int, t text); create table keyless(a int, b text); alter table keyless replica identity full;
    create table picked(id int primary key, v int not null, hidden text, unique (id, v)); alter table picked replica identity using index picked_id_v_key; create table parts(id int, v text, primary key (id)) partition by range (id);
    create table twice(id int primary key, x int, y int generated always as (x * 2) virtual); create table other(id int primary key); create table late(id int primary key); create schema \"My s\"; create table \"My s\".\"T 1\"(\"Id\" int primary key, \"Va l\" text);"
  at $a -c "$tables create table parts_1 partition of parts for values from (0) to (100); create table parts_2 partition of parts for values from (100) to (1000);
    insert into kinds select g, g, g / 7.0, g / 3.0, repeat('ü', g), 'v' || g, 'c', '\\x00ff', '2024-01-01'::date + g, '2024-01-01 10:00+02'::timestamptz + g * interval '1 hour',
      g * interval '1 day 2 hours', '00000000-0000-0000-0000-000000000001', '{\"a\": [1, null]}', '{\"b\":  1}', array[g, null], array['x,y', '\"', ''], 'ok', g, int4range(g, g + 5), '10.0.0.1/8', true, b'101' from generate_series(1, 20) g;
    insert into kinds(id) values (100); insert into load(v, t) select g, repeat('x', g % 300) from generate_series(1, 20000) g;
    insert into keyless values (1, 'a'), (1, 'a'), (2, null); insert into picked select g, g, 'secret' from generate_series(1, 20) g; insert into parts select g, 'p' || g from generate_series(1, 200) g;
    insert into \"My s\".\"T 1\" values (1, 'eins'); insert into twice values (1, 1), (2, 9);
    create publication most for table kinds, load, keyless, \"My s\".\"T 1\"; create publication few for table picked (id, v) where (v > 5), twice where (y > 10), parts with (publish_via_partition_root = true);" | grep ERROR
  at $b -c "$tables alter table picked drop column hidden; alter table picked add extra int default 7; create table parts_all partition of parts default;" | grep ERROR
  # Something writes while the tables are copied.
  (for i in $(seq 40); do at $a -c "insert into load(v, t) select $i, 'during'; update load set v = v + 1 where id % 1000 = $i; delete from load where id = $((i + 5000))"; done > /dev/null) & local writer=$!
  local said; said=$(at $b -c "create subscription sub connection 'host=127.0.0.1 port=$a user=postgres dbname=postgres' publication most, few")
  is "making it" "$said" 'NOTICE:  created replication slot "sub" on publisher'
  local kinds='select * from kinds order by id' load='select count(*), sum(v), sum(id::bigint), md5(string_agg(t, id::text order by id)) from load'
  local picked_a='select id, v, 7 from picked where v > 5 order by id' picked_b='select * from picked order by id' parts='select * from parts order by id'
  same "all types" "$kinds"; wait $writer; same "a table that changes meanwhile" "$load"
  same "conditions and columns" "$picked_a" "$picked_b"; same "partitions" "$parts"; same "quoted names" 'select * from "My s"."T 1"'
  at $a -c "insert into twice values (3, 5), (4, 6)"; same "conditions on virtual columns" "select * from twice where y > 10 order by id" "select * from twice order by id"
  at $a -c "begin; update kinds set id = id + 1000, t = 'new' where id < 5; update kinds set t = null, a = null, m = 'sad' where id = 7; delete from kinds where id = 9; savepoint x; delete from kinds; rollback to x;
      insert into kinds(id, i) values (200, 3); commit; begin; insert into kinds(id) values (201); rollback;
    update keyless set b = 'c' where a = 2; delete from keyless where ctid = (select min(ctid) from keyless where a = 1); update picked set v = 1 where id = 10; update picked set v = 50 where id = 2; update picked set v = v + 1 where id = 15;
    update parts set id = 150 where id = 50 and not exists (select from parts where id = 150); update parts set v = 'q' where id > 190; update parts set id = id + 500 where id between 90 and 95; delete from parts where id = 101;
    update \"My s\".\"T 1\" set \"Id\" = 5, \"Va l\" = null; insert into load(v, t) values (1, repeat('long', 100000));" | grep ERROR
  same "changes" "$kinds"; same "changes without a key" 'select * from keyless order by a, b'; same "rows that come and go" "$picked_a" "$picked_b"
  same "changes of partitions" "$parts"; same "changes of quoted names" 'select * from "My s"."T 1"'; same "a long value" "$load"
  at $a -c "begin; insert into load(v) values (77); prepare transaction 'p'" | grep ERROR; at $a -c "insert into load(v) values (78)"; same "beside a prepared transaction" "$load"; at $a -c "commit prepared 'p'"; same "a prepared transaction" "$load"
  at $a -c "truncate keyless, \"My s\".\"T 1\"; insert into keyless values (9, 'after')"; same "truncate" 'select *, (select count(*) from "My s"."T 1") from keyless'
  # Neither server may lose anything or do it twice when one is killed.
  (for i in $(seq 150); do at $a -c "insert into load(v, t) select g, 'kill $i' from generate_series(1, 50) g; update load set v = v + 1 where id = $i"; done > /dev/null) & writer=$!
  sleep 0.7; stop "$2" $b; sleep 0.3; start "$2" $b; wait $writer; same "after the subscriber was killed" "$load"
  (for i in $(seq 100); do at $a -c "insert into load(v, t) select g, 'kill $i' from generate_series(1, 50) g; update load set v = v + 1 where id = $i"; done > /dev/null) & writer=$!
  sleep 0.7; stop "$1" $a; start "$1" $a; wait $writer; same "after the publisher was killed" "$load"
  at $a -c "alter publication most add table other; insert into other values (1), (2)"; at $b -c "alter subscription sub refresh publication"; at $a -c "insert into other values (3)"; same "another table" 'select * from other order by 1'
  # Rows are published as the publication was when they were written.
  at $a -c "insert into other values (4)" -c "alter publication most drop table other" -c "insert into other values (5)" -c "alter publication most add table other" -c "insert into other values (6)" | grep ERROR
  is "a publication that changes" "$(for _ in $(seq 100); do got=$(at $b -c "select string_agg(id::text, ' ' order by id) from other"); [[ $got == *6 ]] && break; sleep 0.1; done; echo "$got")" "1 2 3 4 6"; at $b -c "insert into other values (5)"
  # One is added while the subscriber is in the middle of a transaction with a row for it, which has to wait for a lock.
  at $a -c "alter publication most add table late"; at $b -c "begin; lock table keyless; select pg_sleep(1.5); commit" > /dev/null & local holder=$!
  sleep 0.5; at $a -c "begin; insert into keyless values (10, 'held'); insert into late values (1); commit"; sleep 0.5; at $b -c "alter subscription sub refresh publication"
  wait $holder; at $a -c "insert into late values (2)"; same "a table added in the middle" 'select * from late order by 1'
  # A checkpoint goes on with another file of the log. Whoever has read all of the one before has to follow.
  local i; for i in 3 4 5; do sleep 0.3; at $a -c checkpoint -c "insert into late values ($i)"; same "after a checkpoint" 'select * from late order by 1'; done
  is "all of the log" "$(grep -ac 'could not read the write-ahead log' "$d/$a.log" "$d/$b.log" | cut -d: -f2)" $'0\n0'
  # A clash stops it until someone steps in.
  at $b -c "insert into other values (10); alter subscription sub set (disable_on_error = true)" | grep ERROR; sleep 0.5; at $a -c "insert into other values (10), (11)"
  for _ in $(seq 100); do [[ $(at $b -c 'select subenabled from pg_subscription') == f ]] && break; sleep 0.1; done
  is "a clash" "$(at $b -c 'select subenabled, (select apply_error_count > 0 from pg_stat_subscription_stats), (select count(*) from other where id > 9) from pg_subscription')" 'f|t|1'
  at $b -c "delete from other where id = 10; alter subscription sub enable"; same "after a clash" 'select * from other order by 1'
  # Or the subscriber is told to leave that transaction out.
  at $b -c "insert into other values (20)"; at $a -c "insert into other values (20), (22)"
  for _ in $(seq 100); do [[ $(at $b -c 'select subenabled from pg_subscription') == f ]] && break; sleep 0.1; done
  at $b -c "alter subscription sub skip (lsn = '$(grep -ao 'finished at [0-9A-F/]*' "$d/$b.log" | tail -1 | cut -d ' ' -f 3)'); alter subscription sub enable" | grep ERROR
  at $a -c "insert into other values (23)"; same "a transaction left out" 'select * from other where id <> 22 order by 1'
  is "it was left out" "$(at $b -c "select count(*) from other where id = 22; select subskiplsn from pg_subscription")" $'0\n0/0'
  # Transactions that are sent when they are prepared, and large ones that are sent before their end.
  at $b -c "alter subscription sub disable"; for _ in $(seq 100); do [[ $(at $a -c 'select active from pg_replication_slots') == f ]] && break; sleep 0.1; done
  at $b -c "alter subscription sub set (two_phase = true, streaming = parallel)" -c "alter subscription sub enable" | grep ERROR
  at $a -c "alter system set logical_decoding_work_mem = '64kB'" -c "select pg_reload_conf()" > /dev/null
  at $a -c "begin; insert into load(v) values (90); prepare transaction 'one'" -c "begin; insert into load(v) values (91); prepare transaction 'two'"
  is "prepared on both" "$(for _ in $(seq 100); do got=$(at $b -c "select count(*) from pg_prepared_xacts"); [[ $got == 2 ]] && break; sleep 0.1; done; echo "$got")" 2
  at $a -c "commit prepared 'one'" -c "rollback prepared 'two'"; same "ended on both" "$load"; is "none is left" "$(for _ in $(seq 100); do got=$(at $b -c "select count(*) from pg_prepared_xacts"); [[ $got == 0 ]] && break; sleep 0.1; done; echo "$got")" 0
  at $a -c "begin; insert into load(v, t) select g, 'large' from generate_series(1, 3000) g; savepoint a; insert into load(v, t) select g, 'gone' from generate_series(1, 3000) g; savepoint b; update load set v = v + 1 where t = 'large'; rollback to a;
    insert into load(v, t) select g, 'more' from generate_series(1, 3000) g; release a; delete from load where t = 'large' and v < 9; commit; begin; insert into load(v, t) select g, 'never' from generate_series(1, 5000) g; rollback"
  same "large ones" "$load"; is "they were streamed" "$(for _ in $(seq 100); do got=$(at $a -c "select stream_txns > 0 from pg_stat_replication_slots"); [[ $got == t ]] && break; sleep 0.1; done; echo "$got"; [[ $got == t ]] || at $a -c "select * from pg_stat_replication_slots" -c "show logical_decoding_work_mem")" t
  # Two at once, whose table is locked there until more of them waits than is kept in memory.
  at $b -c "begin; lock table load in share mode; select pg_sleep(3); commit" > /dev/null & sleep 0.3
  at $a -c "begin; insert into load(v, t) select g, 'huge' || repeat('x', 2000) from generate_series(1, 12000) g; savepoint a; insert into load(v, t) values (1, 'huge no'); rollback to a; insert into load(v, t) values (2, 'huge yes'); commit" &
  local two=$!; at $a -c "begin; insert into load(v, t) select g, 'huge' || g from generate_series(1, 9000) g; select pg_sleep(1); delete from load where t like 'huge%' and v % 3 = 0; commit" > /dev/null; wait $two
  same "two huge ones" "select count(*), sum(v), sum(length(t)), min(t), count(distinct t) from load"; at $a -c "delete from load where t like 'huge%'"; same "gone again" "$load"
  [[ $2 != pgrattle ]] || is "through a file" "$(grep -c 'will serialize the remaining changes' "$d/$b.log")" 1
  is "states" "$(at $b -c 'select srsubstate, count(*) from pg_subscription_rel group by 1')" 'r|9'
  is "the slot" "$(at $a -c "select slot_name, plugin, slot_type, database, temporary, active from pg_replication_slots; select application_name, state from pg_stat_replication")" $'sub|pgoutput|logical|postgres|f|t\nsub|streaming'
  is "dropping it" "$(at $b -c 'drop subscription sub'; at $a -c 'select count(*) from pg_replication_slots')" $'NOTICE:  dropped replication slot "sub" on publisher\n0'
  # Each follows the other, without sending back what came from there.
  local p; for p in $a $b; do at $p -c "create table ways(id int primary key, v text); create publication ways for table ways" | grep ERROR; done
  at $a -c "create subscription from_$b connection 'host=127.0.0.1 port=$b user=postgres dbname=postgres' publication ways with (origin = none, copy_data = false)" | grep ERROR
  at $b -c "create subscription from_$a connection 'host=127.0.0.1 port=$a user=postgres dbname=postgres' publication ways with (origin = none, copy_data = false)" | grep ERROR
  at $a -c "insert into ways select g, 'a' from generate_series(1, 9) g"; at $b -c "insert into ways select g, 'b' from generate_series(11, 19) g"
  same "both ways" "select count(*) filter (where v = 'a') = 9, count(*) filter (where v = 'b') = 9 from ways"
  at $a -c "update ways set v = 'c' where id > 10"; at $b -c "delete from ways where id < 10"; same "both ways, changes" "select count(*) = 9, min(v) = 'c' from ways"
  is "both ways, no loop" "$(sleep 1; at $a -c 'select sum(apply_error_count) from pg_stat_subscription_stats'; at $b -c 'select sum(apply_error_count) from pg_stat_subscription_stats')" $'0\n0'
}
pair pgrattle pgrattle 5511 5512
echo "slots that are made while others write"
at 5511 -c "create table begun(id int primary key, t text); create table twophase(id int primary key); create publication begun for table begun; create publication twophase for table twophase"
at 5512 -c "create table twophase(id int primary key)"
# The slot waits for the first. The second begins meanwhile, with changes in the log from before the slot's start, and commits after it.
at 5511 -c "begin; insert into begun values (0); select pg_sleep(1.5); commit" > /dev/null & sleep 0.3
at 5511 -c "select slot_name from pg_create_logical_replication_slot('begun', 'test_decoding')" > "$d/begun" & making=$!; sleep 0.3
(echo "begin; set local logical_decoding_work_mem = '64kB'; insert into begun select g, repeat('x', 500) from generate_series(1, 2000) g; select pg_sleep(2); insert into begun values (2001); commit") | at 5511 -f - > /dev/null & writing=$!
wait $making $writing
is "one that began meanwhile" "$(cat "$d/begun"; at 5511 -c "select count(*) filter (where data ~ 'INSERT'), count(*) filter (where data ~ 'COMMIT') from pg_logical_slot_get_changes('begun', null, null)")" $'begun\n2001|1'
at 5511 -c "select pg_drop_replication_slot('begun')" > /dev/null
# The subscriber is further than the slot knows when it wants transactions as they are prepared. One was prepared in between.
at 5512 -c "create subscription tp connection 'host=127.0.0.1 port=5511 user=postgres dbname=postgres' publication twophase" > /dev/null
at 5511 -c "insert into twophase values (1)"; for _ in $(seq 100); do [[ $(at 5512 -c "select count(*) from twophase") == 1 ]] && break; sleep 0.1; done
at 5512 -c "alter subscription tp disable"; for _ in $(seq 100); do [[ $(at 5511 -c "select active from pg_replication_slots where slot_name = 'tp'") == f ]] && break; sleep 0.1; done
at 5511 -c "begin; insert into twophase values (2); prepare transaction 'between'"; there=$(at 5511 -c "select pg_current_wal_lsn()")
at 5512 -c "select pg_replication_origin_advance('pg_' || oid, '$there') from pg_subscription where subname = 'tp'" -c "alter subscription tp set (two_phase = true)" -c "alter subscription tp enable" > /dev/null
for _ in $(seq 100); do [[ $(at 5511 -c "select active from pg_replication_slots where slot_name = 'tp'") == t ]] && break; sleep 0.1; done
at 5511 -c "commit prepared 'between'" -c "insert into twophase values (3)"
is "one that was prepared in between" "$(for _ in $(seq 100); do got=$(at 5512 -c "select string_agg(id::text, ',' order by id) from twophase"); [[ $got == 1,2,3 ]] && break; sleep 0.1; done; echo "$got")" 1,2,3
# It must not get one twice if the server is killed after that.
at 5511 -c "begin; insert into twophase values (4); prepare transaction 'sent'"
for _ in $(seq 100); do [[ $(at 5512 -c "select count(*) from pg_prepared_xacts") == 1 ]] && break; sleep 0.1; done
stop pgrattle 5511; start pgrattle 5511; at 5511 -c "insert into twophase values (5)" -c "commit prepared 'sent'"
is "one that was sent before a crash" "$(for _ in $(seq 100); do got=$(at 5512 -c "select string_agg(id::text, ',' order by id) from twophase"); [[ $got == 1,2,3,4,5 ]] && break; sleep 0.1; done; echo "$got")" 1,2,3,4,5
at 5512 -c "drop subscription tp" > /dev/null
if [[ -x $bin/postgres ]]; then
  pair postgres pgrattle 5513 5514; pair pgrattle postgres 5515 5516
  echo "test_decoding and slots"
  cat > "$d/lines.sql" <<'SQL'
select slot_name, lsn is not null from pg_create_logical_replication_slot('s', 'test_decoding');
create table t(id int primary key, "Name" text, n numeric, f float4, b bool, bi bit(2), d date, a int[]); create table k(a int, b text);
insert into t values (1, 'it''s', 1.50, 2.5, true, b'10', '2024-02-03', '{1,2}'), (2, null, null, null, null, null, null, null);
update t set n = 3 where id = 1; update t set id = 3 where id = 2; delete from t where id = 1;
insert into k values (1, 'x'); update k set b = 'y'; delete from k; alter table k replica identity full; insert into k values (2, null), (3, 'z'); update k set b = 'q'; delete from k;
begin; insert into t(id) values (10); savepoint a; insert into t(id) values (11); rollback to a; insert into t(id) values (12); commit; begin; insert into t(id) values (13); rollback;
truncate t, k; truncate t restart identity cascade;
select 1 from pg_logical_emit_message(true, 'mine', 'with'); select 1 from pg_logical_emit_message(false, 'mine', 'without');
create table made as select 1 as x; alter table made add y int default 5; alter table made alter x type bigint;
select data from pg_logical_slot_peek_changes('s', null, 3, 'include-xids', '0', 'skip-empty-xacts', '1');
select data from pg_logical_slot_get_changes('s', null, null, 'include-xids', '0', 'skip-empty-xacts', '1');
select count(*) from pg_logical_slot_get_changes('s', null, null, 'include-xids', '0', 'skip-empty-xacts', '1');
select data from pg_logical_slot_get_changes('s', null, null, 'nonsense', '0');
select data from pg_logical_slot_get_changes('none', null, null); select pg_create_logical_replication_slot('s', 'pgoutput'); select pg_create_logical_replication_slot('Bad', 'pgoutput');
begin; insert into k values (1); select pg_create_logical_replication_slot('late', 'pgoutput'); rollback;
insert into k values (5, 'e'); select slot_name from pg_replication_slot_advance('s', pg_current_wal_lsn()); select count(*) from pg_logical_slot_get_changes('s', null, null, 'skip-empty-xacts', '1');
select pg_replication_origin_create('there') > 0, pg_replication_origin_oid('nowhere') is null, pg_replication_origin_session_is_setup(); select pg_replication_origin_create('there'); select pg_replication_origin_create('pg_x');
select pg_replication_origin_xact_setup('0/AA', '2013-01-01 00:00+00'); select pg_replication_origin_session_setup('there'); select pg_replication_origin_session_progress(false);
begin; select pg_replication_origin_xact_setup('0/AABBCCDD', '2013-01-01 00:00+00'); insert into k values (6, 'from there'); commit;
select data from pg_logical_slot_peek_changes('s', null, null, 'include-xids', '0', 'skip-empty-xacts', '1', 'include-timestamp', '1') order by lsn desc limit 1;
select count(*) from pg_logical_slot_get_changes('s', null, null, 'only-local', '1', 'skip-empty-xacts', '1'); select pg_replication_origin_session_progress(true); select pg_replication_origin_session_reset();
select external_id, remote_lsn, local_lsn > '0/0' from pg_replication_origin_status where external_id = 'there'; select roname from pg_replication_origin where roname = 'there'; select pg_replication_origin_advance('there', '0/11'); select pg_replication_origin_progress('there', true); select pg_replication_origin_drop('there');
select slot_name from pg_copy_logical_replication_slot('s', 's2'); select pg_drop_replication_slot('s2'); select total_txns > 0, stats_reset from pg_stat_replication_slots where slot_name = 's';
select slot_name, plugin, slot_type, database, temporary, active, two_phase, failover from pg_replication_slots where slot_name = 's'; select pg_drop_replication_slot('s'); select pg_drop_replication_slot('s');
SQL
  is "lines" "$(at 5511 -f "$d/lines.sql" | sed 's/^psql:[^ ]*//')" "$(at 5513 -f "$d/lines.sql" | sed 's/^psql:[^ ]*//')"
  recv() { at "$1" -c "create table r(id int primary key); create publication r for table r" > /dev/null; "$bin/pg_recvlogical" -h 127.0.0.1 -p "$1" -U postgres -d postgres -S recv -P test_decoding --create-slot --if-not-exists
    at "$1" -c "insert into r select generate_series(1, 3)"; local end; end=$(at "$1" -c "select pg_current_wal_lsn()")
    timeout 20 "$bin/pg_recvlogical" -h 127.0.0.1 -p "$1" -U postgres -d postgres -S recv --start -f - --endpos "$end" -o include-xids=0 2>&1; "$bin/pg_recvlogical" -h 127.0.0.1 -p "$1" -U postgres -d postgres -S recv --drop-slot; at "$1" -c "select count(*) from pg_replication_slots"; }
  is "pg_recvlogical" "$(recv 5511)" "$(recv 5513)"
fi
grep -al "panicked\|LOSSY" "$d"/*.log && failed=1
[[ $failed == 0 ]] && echo "replication: passed" || { echo FAILED; exit 1; }
