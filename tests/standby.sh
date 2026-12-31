#!/bin/bash
# standby.sh SERVER: standby servers that pg_basebackup -R sets up. They have to show each commit of the primary's whole,
# through indexes too, while both are killed now and then. Then one becomes the primary, and the others follow it.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-standby.XXXXXX") failed=0
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) $writer 2>/dev/null; rm -rf "$d"' EXIT
writer= a=5541 b=5542 c=5543
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
start() {
  "$binary" -D "$d/$1" -p "$1" -k "$d" -c wal_retrieve_retry_interval=200ms -c wal_receiver_status_interval=1s "${@:2}" > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown
  for _ in $(seq 150); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; echo "$1 didn't start"; tail -5 "$d/$1.log"; exit 1
}
stop() { kill -9 "$(cat "$d/$1.pid")"; while kill -0 "$(cat "$d/$1.pid")" 2> /dev/null; do sleep 0.05; done; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
# reached FROM TO: waits until one has done all that the other's log says.
reached() {
  local end; end=$(at "$1" -c "select case when pg_is_in_recovery() then pg_last_wal_replay_lsn() else pg_current_wal_flush_lsn() end")
  for _ in $(seq 300); do [[ $(at "$2" -c "select pg_last_wal_replay_lsn() >= '$end'") == t ]] && return; sleep 0.1; done
  echo "FAILED: $2 stays behind $1"; failed=1; tail -5 "$d/$2.log"
}
# same WHAT QUERY [PORT...]: all standbys say what the primary does.
same() { local p; for p in ${3:-$b}; do reached $a $p; is "$1, $p" "$(at $p -c "$2")" "$(at $a -c "$2")"; done; }
copy() { "$bin/pg_basebackup" -h "$d" -p "$1" -U postgres -D "$d/$2" -R -c fast "${@:3}" 2>&1; }
start $a
at $a -c "create type mood as enum ('sad', 'ok'); create table sums(id int primary key, v bigint not null, note text); insert into sums select g, 0, repeat('n', g % 500) from generate_series(1, 20000) g; create index on sums(note);
  create table log(n serial primary key, a int, b int); create table many(id int primary key, words text[]); create index on many using gin (words); insert into many select g, array['w' || g % 100, 'x' || g] from generate_series(1, 5000) g"
# Each transaction moves something between two rows, so the sum stays 0.
write() {
  while [[ ! -e $d/stop ]]; do
    for i in $(seq 40); do x=$((RANDOM % 20000 + 1)) y=$((RANDOM % 20000 + 1)); echo "begin; update sums set v = v + $i where id = $x; update sums set v = v - $i, note = note || 'x' where id = $y; insert into log(a, b) values ($x, $y); commit;"; done
    echo "begin; update sums set v = 1; rollback; delete from log where n % 7 = 0;"; sleep 0.05
  done | at $a > /dev/null
}
write & writer=$!
is "a copy" "$(copy $a $b -C -S one)" ""; start $b
is "it says so" "$(at $b -c "select pg_is_in_recovery(), current_setting('transaction_read_only'), current_setting('in_hot_standby')")" 't|on|on'
seen() { local all=""; for _ in $(seq 40); do all+=$(at $b -c "select sum(v), count(*) from sums" -c "set enable_seqscan = off; select count(*) - count(distinct id) from sums where id > 0")$'\n'; done; echo "$all" | sort -u | tr '\n' ' '; }
is "whole commits" "$(seen)" ' 0 0|20000 '
is "one view" "$(psql -X -qAt -h 127.0.0.1 -p $b -U postgres postgres <<< "begin isolation level repeatable read; select count(*) as x, sum(n) as y from log \\gset
select pg_sleep(0.5); select count(*) = :x and sum(n) = :y from log; commit;")" $'\nt'
stop $b; sleep 0.3; start $b; is "whole commits after a kill" "$(seen)" ' 0 0|20000 '
stop $a; sleep 0.3; start $a; sleep 0.5; is "whole commits after the primary's" "$(seen)" ' 0 0|20000 '
at $b -c checkpoint; sleep 0.3; stop $b; start $b; is "whole commits after a checkpoint and a kill" "$(seen)" ' 0 0|20000 '
touch "$d/stop"; wait $writer 2> /dev/null; writer=
# While a table is written anew, a new copy and a standby's checkpoint have what is there of it.
at $a -c "create table anew as select g, md5(g::text) m from generate_series(1, 50000) g"
at $a -c "alter table anew alter g type bigint using case g when 40000 then g + length(pg_sleep(4)::text) else g end" & c=$!; sleep 1.5
at $b -c checkpoint; is "a copy meanwhile" "$(copy $a 5544)" ""; wait $c; reached $a $b; stop $b; start $b; start 5544
same "a table that was written anew" "select count(*), sum(g), count(distinct m) from anew" "$b 5544"; stop 5544
all='select count(*), sum(v), md5(string_agg(note, id::text order by id)) from sums; select count(*), sum(n), sum(a) from log; set enable_seqscan = off; select count(*) from sums where note > '"'nnnnnnnn'"'; select count(*) from log where n > 5; select count(*) from many where words @> array['"'w5'"']'
same "all rows" "$all"
# A standby settles pages that nobody has pruned, whose old versions still lead to the new ones.
at $a -c "create table short(id int primary key, v int); insert into short select g, 0 from generate_series(1, 20) g" -c "update short set v = 1"; reached $a $b
is "rows after a full read" "$(at $b -c "select sum(v) from short" -c "select sum(v) from short" -c "set enable_seqscan = off; select count(*), sum(v) from short where id > 0")" $'20\n20\n20|20'
at $a -c "vacuum sums" -c "vacuum log" -c "insert into log(a) select g from generate_series(1, 3000) g; update sums set note = 'new' || id where id % 3 = 0; delete from many where id % 2 = 0" -c "vacuum many" -c "insert into many select g, array['w5'] from generate_series(10000, 10500) g"; same "after a vacuum" "$all"
# The catalog, with a transaction that stays open over a checkpoint of the standby's and its restart.
(echo "begin; create table late(id serial primary key, x text); insert into late(x) select 'r' || g from generate_series(1, 1000) g; alter table many add extra int default 5; create index on sums(v);"; sleep 3; echo "insert into late(x) values ('end'); commit;") | at $a & long=$!
sleep 0.7; reached $a $b; is "not yet" "$(at $b -c 'select count(*) from late')" 'ERROR:  relation "late" does not exist
LINE 1: select count(*) from late
                             ^'
at $b -c checkpoint; stop $b; start $b; wait $long
same "a long transaction" "select count(*), max(id), max(x) from late; select sum(extra) from many; set enable_seqscan = off; select count(*) from late where id > 10; select count(*) from sums where v = 0; select relname from pg_class where relnamespace = 'public'::regnamespace order by 1"
at $a -c "alter table log alter a type text using 'a' || a; truncate many; insert into many values (1, '{y}'); alter type mood add value 'glad'; create function twice(int) returns int language sql immutable as 'select \$1 * 2'; create table own(m mood, i int); create index on own(twice(i)); insert into own select 'ok', g from generate_series(1, 100) g; create view v as select * from own; create materialized view mv as select count(*) from own; create role reader; grant select on own to reader; comment on table own is 'mine'; drop table late; analyze own" -c "insert into own values ('glad', 7); refresh materialized view mv" -c "create database second"
psql -X -qAt -h 127.0.0.1 -p $a -U postgres second -c "create table there(x int primary key); insert into there values (1)"
same "definitions" "select max(a), pg_typeof(max(a)) from log; select * from many; select m, count(*) from own group by 1 order by 1; set enable_seqscan = off; select i from own where twice(i) = 14 order by m; reset all; select * from mv; select count(*) from v; select has_table_privilege('reader', 'own', 'select'), obj_description('own'::regclass); select n_distinct from pg_stats where tablename = 'own' and attname = 'i'; select to_regclass('late') is null"
is "another database" "$(psql -X -qAt -h 127.0.0.1 -p $b -U postgres second -c "select * from there")" 1
is "no changes" "$(for sql in "insert into own values ('ok', 1)" "create table x()" "begin read write" "select nextval('log_n_seq')" "vacuum" "listen x" "select pg_current_xact_id()" "select pg_current_wal_lsn()" "begin isolation level serializable" "select 1 from own for update" "create temp table x()" "copy own from stdin" "prepare transaction 'x'" "select pg_switch_wal()"; do at $b -c "$sql"; done)" 'ERROR:  cannot execute INSERT in a read-only transaction
ERROR:  cannot execute CREATE TABLE in a read-only transaction
ERROR:  cannot set transaction read-write mode during recovery
ERROR:  cannot execute nextval() in a read-only transaction
ERROR:  cannot execute VACUUM during recovery
ERROR:  cannot execute LISTEN during recovery
ERROR:  cannot assign TransactionIds during recovery
ERROR:  recovery is in progress
HINT:  WAL control functions cannot be executed during recovery.
ERROR:  cannot use serializable mode in a hot standby
HINT:  You can use REPEATABLE READ instead.
ERROR:  cannot execute SELECT FOR UPDATE in a read-only transaction
ERROR:  cannot execute CREATE TABLE in a read-only transaction
ERROR:  cannot execute COPY FROM in a read-only transaction
ERROR:  cannot execute PREPARE TRANSACTION during recovery
ERROR:  recovery is in progress
HINT:  WAL control functions cannot be executed during recovery.'
# A query that needs what the log takes away has to give way, unless its standby tells the primary.
at $a -c "create table worn as select g as id from generate_series(1, 5000) g"; reached $a $b
at $b -c "alter system set max_standby_streaming_delay = '300ms'" -c "select pg_reload_conf()" > /dev/null
old() { psql -X -qAt -h 127.0.0.1 -p $b -U postgres postgres <<< "begin isolation level repeatable read; select count(*) from worn; select pg_sleep(1.6); select count(*) from worn; commit" 2>&1; }
old > "$d/old" & one=$!; sleep 0.5; at $a -c "delete from worn where id > 100" -c "vacuum worn"; wait $one
is "a conflict" "$(cat "$d/old")" $'5000\nERROR:  canceling statement due to conflict with recovery\nDETAIL:  User query might have needed to see row versions that must be removed.\nERROR:  current transaction is aborted, commands ignored until end of transaction block'
at $b -c "alter system set hot_standby_feedback = on" -c "select pg_reload_conf()" > /dev/null; at $a -c "insert into worn select g from generate_series(101, 5000) g"; reached $a $b
old > "$d/old" & one=$!; sleep 1.2; at $a -c "delete from worn where id > 100" -c "vacuum worn"; wait $one
is "no conflict" "$(cat "$d/old")" $'5000\n\n5000'
# A snapshot from before some rows changed and before an index was built beside those who write, which lacks their old versions.
mkfifo "$d/go2"
at $a -c "create table beside(id int primary key, t text)" -c "insert into beside select g, md5(g::text) from generate_series(1, 5000) g"; reached $a $b
{ echo "begin isolation level repeatable read; set enable_seqscan = off; set enable_bitmapscan = off; select 1 from pg_class limit 1;"; read -r _ < "$d/go2"; echo "select count(*) from beside where id > 0; commit;"; } | at $b > "$d/beside" & reader=$!
for _ in $(seq 100); do [[ $(at $b -c "select count(*) from pg_stat_activity where state = 'idle in transaction'") == 1 ]] && break; sleep 0.05; done
at $a -c "update beside set t = t || 1 where id % 50 = 1" -c "reindex table concurrently beside"; reached $a $b; echo > "$d/go2"; wait $reader
is "an index lacks old rows" "$(cat "$d/beside")" $'1\n5000'
at $a -c "create table keyed(id int primary key); insert into keyed select generate_series(1, 5000)"; reached $a $b; mkfifo "$d/go"
{ echo "begin isolation level repeatable read; set enable_seqscan = off; select count(*) from keyed where id > 0;"; read -r _ < "$d/go"; echo "select count(*) from keyed where id > 0; commit; select count(*) from keyed where id > 0;"; } | psql -X -qAt -h 127.0.0.1 -p $b -U postgres postgres > "$d/old" 2>&1 & one=$!
sleep 0.5; at $a -c "delete from keyed where id > 100" -c "reindex table keyed"; reached $a $b; echo > "$d/go"; wait $one
is "an index that is newer than the snapshot" "$(cat "$d/old")" $'5000\n5000\n100'
# Counts by an index alone, while the primary's vacuums free what the standby's index still leads to.
at $a -c "alter system set autovacuum = off" -c "select pg_reload_conf()" -c "create table gone(id int primary key, x text); insert into gone select g, md5(g::text) from generate_series(1, 2000) g" > /dev/null; reached $a $b
for _ in $(seq 20); do at $a -c "insert into gone select g, md5(g::text) from generate_series(2001, 100000) g" -c "delete from gone where id > 2000" -c "vacuum gone"; done > "$d/gone" & one=$!
counts() { while kill -0 $one 2> /dev/null; do echo "begin isolation level repeatable read; select count(*) as n from gone \\gset
set local enable_seqscan = off; select count(*) - :n from gone where id > 0; select count(*) - :n from gone where id > 0; commit;"; sleep 0.02; done | psql -X -qAt -h 127.0.0.1 -p $b -U postgres postgres 2>&1 | sort -u; }
is "counts while rows go" "$(counts & counts; wait)" $'0\n0'; at $a -c "alter system reset autovacuum" -c "select pg_reload_conf()" > /dev/null
# One more that gets its log from the first, and one that comes late.
is "a copy of the copy" "$(copy $b $c -C -S two)" ""; start $c; at $a -c "insert into log(a) values ('further')"; reached $a $b; same "a cascade" "select count(*) from log where a = 'further'" $c
is "what they are" "$(at $a -c "select application_name, state, sync_state, replay_lsn is not null from pg_stat_replication"; at $b -c "select status, slot_name, sender_port, received_tli from pg_stat_wal_receiver; select count(*) from pg_stat_replication")" $'walreceiver|streaming|async|t\nstreaming|one|5541|1\n1'
at $b -c "select pg_wal_replay_pause()"; at $a -c "insert into log(a) values ('paused')"; sleep 0.5; is "a pause" "$(at $b -c "select count(*), pg_get_wal_replay_pause_state() from log where a = 'paused'" -c "select pg_wal_replay_resume()")" '0|paused'
same "after a pause" "select count(*) from log where a = 'paused'"
at $a -c "create unlogged table quick as select 1 a"; reached $a $b; is "an unlogged table" "$(at $b -c "select * from quick" -c "select 1 from pg_class where relname = 'quick'")" $'ERROR:  cannot access temporary or unlogged relations during recovery\n1'
# A transaction that begins during a backup's checkpoint, and commits once the copy is there. Its commit comes at once, and
# the pages that were read before that have what it did.
at $a -c "create table late as select g as id, 'old' as t from generate_series(1, 100) g; create table filler as select repeat('x', 900) from generate_series(1, 70000)"
begun=$(grep -c "checkpoint starting" "$d/$a.log"); copy $a 5545 -c spread > "$d/late" & one=$!
for _ in $(seq 500); do [[ $(grep -c "checkpoint starting" "$d/$a.log") -gt $begun ]] && break; sleep 0.01; done
{ echo "begin; delete from late where id = 1; update late set t = 'new' where id = 2;"; until [[ -e $d/late.go ]]; do sleep 0.05; done; echo "commit;"; } | psql -X -qAt -h 127.0.0.1 -p $a -U postgres postgres > /dev/null &
wait $one; start 5545
{ echo "begin isolation level repeatable read; select count(*), min(t) from late;"; sleep 0.5; touch "$d/late.go"; sleep 1; echo "select count(*), min(t) from late; commit; select count(*), min(t) from late;"; } | psql -X -qAt -h 127.0.0.1 -p 5545 -U postgres postgres > "$d/late" 2>&1
is "a transaction from the time of the backup" "$(cat "$d/late")" $'100|old\n100|old\n99|new'; stop 5545
# Prepared transactions go along, too.
at $a -c "begin; insert into log(a) values ('promised'); create table pt(x int); insert into pt values (1); prepare transaction 'p'; begin; insert into log(a) values ('taken back'); prepare transaction 'q'; rollback prepared 'q'" -c "begin; insert into log(a) values ('open'); select pg_sleep(20)" > /dev/null & open=$!
sleep 1; reached $a $b; reached $b $c; stop $a; kill $open 2> /dev/null
is "a new primary" "$(at $b -c "select pg_promote()" -c "select pg_is_in_recovery(), pg_promote()")" $'t\nERROR:  recovery is not in progress\nHINT:  Recovery control functions can only be executed during recovery.'
is "the unlogged table is empty" "$(at $b -c "select count(*) from quick")" 0
is "it writes" "$(at $b -c "commit prepared 'p'" -c "insert into log(a) values ('here') returning a" -c "select a, count(*) from log where a in ('promised', 'open', 'taken back', 'here') group by 1 order by 1; select * from pt" -c "vacuum" -c "select count(*) from log where a = 'here'")" $'here\nhere|1\npromised|1\n1\n1'
is "its history" "$("$bin/pg_receivewal" --version > /dev/null; psql -X -qAt "host=127.0.0.1 port=$b user=postgres replication=true" -c 'timeline_history 2' | cut -f 1,3; at $b -c "select timeline_id from pg_control_checkpoint()")" $'00000002.history|1\tno recovery target specified\n\n2'
a=$b; same "the other follows" "select count(*), sum(n) from log; select * from pt" $c
is "in the new history" "$(at $c -c "select received_tli from pg_stat_wal_receiver")" 2
stop $b; start $b; stop $c; start $c; at $b -c "insert into log(a) values ('last')"; same "after both restart" "select count(*), sum(n) from log" $c
is "the old primary may not" "$(start 5541; at 5541 -c "insert into log(a) values ('lost')"; stop 5541; touch "$d/5541/standby.signal"; start 5541 -c "primary_conninfo=host=127.0.0.1 port=$b user=postgres"; sleep 0.7; grep -c "forked off\|differs" "$d/5541.log")" 1
# Whoever comes too early is told so, which is no fault.
grep -a "panicked\|LOSSY\|FATAL" "$d"/*.log | grep -v "not yet accepting" && failed=1
[[ $failed == 0 ]] && echo "standby: passed" || { echo FAILED; exit 1; }
