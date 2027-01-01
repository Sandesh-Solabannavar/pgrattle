#!/bin/bash
# failover.sh SERVER: logical slots that a standby keeps copies of, so that a subscriber can go on with it after a failover;
# and what else a backup, a standby and a restart have to keep: tablespaces, statistics, databases that weren't dropped whole.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-failover.XXXXXX") failed=0
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) 2>/dev/null; rm -rf "$d"' EXIT
a=5571 b=5572 c=5573
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
start() {
  "$binary" -D "$d/$1" -p "$1" -k "$d" -c wal_level=logical -c wal_retrieve_retry_interval=200ms -c wal_receiver_status_interval=1s "${@:2}" > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown
  until_is "$1 starts" "$1" 'select 1' 1
}
stop() { kill -9 "$(cat "$d/$1.pid")"; while kill -0 "$(cat "$d/$1.pid")" 2> /dev/null; do sleep 0.05; done; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
# until_is WHAT PORT QUERY RESULT: waits for a result.
until_is() { local got; for _ in $(seq 200); do got=$(at "$2" -c "$3"); [[ $got == "$4" ]] && { echo "ok: $1"; return; }; sleep 0.1; done; is "$1" "$got" "$4"; tail -5 "$d/$2.log"; }
backup() { "$bin/pg_basebackup" -h "$d" -p $a -U postgres -c fast "$@" 2>&1; }

mkdir "$d/space" "$d/space2"; start $a -c max_wal_senders=3
at $a -c "create table t(id int primary key, x text); insert into t select g, 'x' || g from generate_series(1, 1000) g; create publication pub for table t; select pg_create_physical_replication_slot('phys', true)" > /dev/null
# Who takes a backup may be slow. Only who reads the log has to answer in time.
at $a -c "create table slow as select md5(g::text) || md5((-g)::text) as x from generate_series(1, 400000) g"
size=$(PGOPTIONS="-c wal_sender_timeout=1500ms" backup -D - -Ft -X none | (sleep 4; wc -c)); is "a backup into something slow" "$(( size > 25000000 )) $size" "1 $size"; at $a -c "drop table slow"
at $a -c "create tablespace own location '$d/space'"; at $a -c "create database elsewhere tablespace own oid 70000"

# Backups that are packed on the way or stay on the server. PostgreSQL's own programs check them.
for how in gzip lz4; do
  backup -D "$d/$how" -Ft -X fetch --compress server-$how; is "a backup with $how" "$("$bin/pg_verifybackup" -n -e "$d/$how" 2>&1; ls "$d/$how" | sed "s/^[0-9]*/N/" | tr '\n' ' ')" "backup successfully verified"$'\n'"N.tar.${how/gzip/gz} Nbackup_manifest Nbase.tar.${how/gzip/gz} "
done
backup --target "server:$d/shelf" -X fetch; is "a backup on the server" "$("$bin/pg_verifybackup" -n "$d/shelf" 2>&1)" "backup successfully verified"
is "a bad level" "$(backup -D "$d/no" -Ft -X fetch --compress server-gzip:77 | head -1)" 'pg_basebackup: error: could not initiate base backup: ERROR:  invalid compression specification: compression algorithm "gzip" expects a compression level between 1 and 9 (default at -1)'
is "a backup" "$(backup -D "$d/$b" -R -S phys -T "$d/space=$d/space2")" ""
echo "primary_conninfo = 'host=$d port=$a user=postgres dbname=postgres'" >> "$d/$b/postgresql.auto.conf"
is "its tablespace" "$(readlink "$d/$b"/pg_tblspc/*)" "$d/space2"
start $b -c hot_standby_feedback=on -c sync_replication_slots=on; is "where they are" "$(at $b -c "select pg_tablespace_location(oid) from pg_tablespace where spcname = 'own'; select d.oid, spcname from pg_database d join pg_tablespace s on s.oid = dattablespace where datname = 'elsewhere'")" "$d/space2"$'\n70000|own'

# A slot with copies.
start $c; at $c -c "create table t(id int primary key, x text)"
is "a subscription" "$(at $c -c "create subscription sub connection 'host=127.0.0.1 port=$a user=postgres dbname=postgres' publication pub with (failover = true)")" 'NOTICE:  created replication slot "sub" on publisher'
until_is "the first copy" $c "select count(*) from t" 1000
until_is "a copy of the slot" $b "select slot_name, failover, synced, temporary from pg_replication_slots" "sub|t|t|f"
is "nobody uses it there" "$(at $b -c "select pg_drop_replication_slot('sub')")" $'ERROR:  cannot drop replication slot "sub"\nDETAIL:  This replication slot is being synchronized from the primary server.'
# With this setting nothing goes to a subscriber that the standby doesn't have.
at $a -c "alter system set synchronized_standby_slots = 'phys'" -c "select pg_reload_conf()" > /dev/null
at $a -c "insert into t values (2000)"; until_is "with both there" $c "select max(id) from t" 2000
stop $b; at $a -c "insert into t values (3000)"; sleep 1.5
is "not without the standby" "$(at $c -c "select max(id) from t"; at $a -c "select pg_get_replication_slots() is null" | wc -l)" $'2000\n'"$(at $a -c "select pg_get_replication_slots() is null" | wc -l)"
start $b -c hot_standby_feedback=on -c sync_replication_slots=on; until_is "with it again" $c "select max(id) from t" 3000

# A server that falls silent, as one does whose network is gone, holds nobody up for longer than the settings say.
for p in $a $b $c; do at $p -c "alter system set wal_sender_timeout = '1500ms'" -c "alter system set wal_receiver_timeout = '1500ms'" -c "select pg_reload_conf()" > /dev/null; done
gone() { for _ in $(seq 100); do grep -q "$2" "$d/$1.log" && { echo "ok: $2"; return; }; sleep 0.1; done; is "$2" "" "in the log of $1"; }
sleep 0.5; kill -STOP "$(cat "$d/$a.pid")"; gone $b "terminating walreceiver due to timeout"; gone $c "terminating logical replication worker due to timeout"
kill -CONT "$(cat "$d/$a.pid")"; until_is "both are back" $a "select count(*) from pg_stat_replication where state = 'streaming'" 2
kill -STOP "$(cat "$d/$b.pid")"; at $a -c "create table much as select repeat(md5(g::text), 30) as x from generate_series(1, 40000) g"
until_is "a standby that takes no more" $a "select count(*) from pg_stat_replication where application_name <> 'sub'" 0
kill -CONT "$(cat "$d/$b.pid")"; until_is "and has it all later" $b "select count(*) from much" 40000
is "nothing after half a message" "$(grep "broken message" "$d/$b.log")" ""
# One that answers but takes nothing for a while isn't silent.
sender="select pid from pg_stat_replication where application_name <> 'sub'"; before=$(at $a -c "$sender"); at $b -c "select pg_wal_replay_pause()"
at $a -c "insert into much select x from much" -c "insert into much select x from much" -c "delete from much where ctid >= '(0,0)'"; sleep 5
is "a standby that is busy" "$(at $a -c "$sender")" "$before"; at $b -c "select pg_wal_replay_resume()"; until_is "and has that too" $b "select count(*) from much" 0
for p in $a $b $c; do at $p -c "alter system reset wal_sender_timeout" -c "alter system reset wal_receiver_timeout" -c "select pg_reload_conf()" > /dev/null; done

# A standby's own slots: its readers get what the primary logs, also after it has become the primary itself.
recv() { timeout "${T:-20}" "$bin/pg_recvlogical" -h 127.0.0.1 -p $b -U postgres -d postgres -S "$1" --start -f - --no-loop -o include-xids=0 -o skip-empty-xacts=1 "${@:2}" 2>&1; }
(echo "begin; insert into t values (5001); select pg_sleep(1.5); commit;") | at $a > /dev/null & open=$!; sleep 0.5
is "a standby's slot" "$(at $b -c "select slot_name from pg_create_logical_replication_slot('own', 'test_decoding')" -c "select slot_name from pg_create_logical_replication_slot('two', 'test_decoding')")" $'own\ntwo'
wait $open; at $a -c "create table late(id int, x text); insert into late values (1, 'one'); update t set x = 'new' where id = 1" -c "begin; delete from t where id = 5001; rollback"
until_is "what came" $b "select data from pg_logical_slot_peek_changes('own', null, null, 'include-xids', '0', 'skip-empty-xacts', '1')" "BEGIN
table public.late: INSERT: id[integer]:1 x[text]:'one'
table public.t: UPDATE: id[integer]:1 x[text]:'new'
COMMIT"
end=$(at $b -c "select pg_last_wal_replay_lsn()"); is "for a client" "$(recv own --endpos "$end" | wc -l; at $b -c "select pg_replication_slot_advance('two', '$end') is not null")" $'4\nt'
stop $b; start $b -c hot_standby_feedback=on -c sync_replication_slots=on; is "it has kept them" "$(at $b -c "select slot_name, active, invalidation_reason, conflicting from pg_replication_slots where not synced order by 1")" $'own|f||f\ntwo|f||f'
is "no failover for those" "$(at $b -c "select pg_create_logical_replication_slot('three', 'pgoutput', false, false, true)")" "ERROR:  cannot enable failover for a replication slot created on the standby"
T=40 recv own > "$d/recv" & reader=$!; at $a -c "insert into late values (2, 'two')"
for _ in $(seq 100); do grep -q "'two'" "$d/recv" && break; sleep 0.1; done; is "as it comes" "$(cat "$d/recv")" "BEGIN
table public.late: INSERT: id[integer]:2 x[text]:'two'
COMMIT"
# How far the copy has to be before the primary may go away.
until_is "the copy follows" $b "select confirmed_flush_lsn >= '$(at $a -c "select confirmed_flush_lsn from pg_replication_slots where slot_name = 'sub'")' from pg_replication_slots where slot_name = 'sub'" t
stop $a; at $b -c "select pg_promote()" > /dev/null
at $c -c "alter subscription sub connection 'host=127.0.0.1 port=$b user=postgres dbname=postgres'"
at $b -c "insert into t values (4000)"; until_is "the subscriber goes on" $c "select count(*), max(id) from t" "1004|5001"
until_is "its own slots go on" $b "select data from pg_logical_slot_get_changes('two', null, null, 'include-xids', '0', 'skip-empty-xacts', '1')" "BEGIN
table public.late: INSERT: id[integer]:2 x[text]:'two'
COMMIT
BEGIN
table public.t: INSERT: id[integer]:4000 x[text]:null
COMMIT"
for _ in $(seq 100); do grep -q 4000 "$d/recv" && break; sleep 0.1; done; is "the client goes on" "$(grep -c 4000 "$d/recv")" 1; kill $reader
stop $b; stop $c

# Without enough in the log, a standby's slots end.
rm -rf "${d:?}/$b" "$d/space2"/*; start $a; backup -D "$d/$b" -R -S phys -T "$d/space=$d/space2"; start $b; at $b -c "select pg_create_logical_replication_slot('own', 'pgoutput')" > /dev/null
at $a -c "select pg_drop_replication_slot('sub')"; "$binary" -D "$d/$a" stop > /dev/null; start $a -c wal_level=replica
until_is "too little of a log" $b "select invalidation_reason, conflicting from pg_replication_slots" "wal_level_insufficient|t"
is "no use" "$(at $b -c "select pg_logical_slot_get_binary_changes('own', null, null)" -c "select pg_drop_replication_slot('own')")" 'ERROR:  logical decoding on standby requires "wal_level" >= "logical" on the primary'
stop $b; stop $a

# What a server knows after a restart.
start $a -c max_wal_senders=1
at $a -c "select count(*) from t; delete from t where id < 11" > /dev/null; count="select seq_scan, n_tup_del from pg_stat_user_tables where relname = 't'"
until_is "statistics" $a "$count" "$(at $a -c "$count" | cut -d '|' -f 1)|10"; was=$(at $a -c "$count")
is "one sender only" "$(backup -D "$d/no" -T "$d/space=$d/no2" -X stream | grep -o 'number of requested standby connections.*' | head -1)" "number of requested standby connections exceeds \"max_wal_senders\" (currently 1)"
"$binary" -D "$d/$a" stop > /dev/null; start $a -c max_wal_senders=1; is "statistics after a restart" "$(at $a -c "$count")" "$was"
at $a -c "create database half; update pg_database set datconnlimit = -2 where datname = 'half'" > /dev/null; at $a -c "create database half"; at $a -c "update pg_database set datconnlimit = -2 where datname = 'half'"
stop $a; start $a
is "a database that wasn't dropped whole" "$(psql -X -qAt -h 127.0.0.1 -p $a -U postgres half -c 'select 1' 2>&1 | sed 's/.*FATAL/FATAL/'; at $a -c "alter database half connection limit 5" | head -2; at $a -c "create database copy template half" -c "drop database half" -c "select count(*) from pg_database where datname = 'half'")" 'FATAL:  cannot connect to invalid database "half"
HINT:  Use DROP DATABASE to drop invalid databases.
FATAL:  cannot alter invalid database "half"
HINT:  Use DROP DATABASE to drop invalid databases.
ERROR:  cannot use invalid database "half" as template
HINT:  Use DROP DATABASE to drop invalid databases.
0'
grep -al "panicked\|LOSSY" "$d"/*.log && failed=1
[[ $failed == 0 ]] && echo "failover: passed" || { echo FAILED; exit 1; }
