#!/bin/bash
# backup.sh SERVER: PostgreSQL's own pg_basebackup, pg_verifybackup and pg_receivewal make copies of the server while rows
# change. Each has to have all that was committed when it ended, and no part of a transaction.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-backup.XXXXXX") failed=0 port=5531
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $server $copy $writer $receiver 2>/dev/null; rm -rf "$d"' EXIT
server= copy= writer= receiver=
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
wait_for() { for _ in $(seq 100); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; tail -5 "$d/log.$1"; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
"$binary" -D "$d/data" -p $port 2> "$d/log.$port" & server=$!; wait_for $port
at $port -c "create table sums(id int primary key, v bigint not null, note text); insert into sums select g, 0, repeat('n', g % 500) from generate_series(1, 20000) g; create index on sums(note);
  create table log(n serial primary key, a int, b int); create function twice(int) returns int language sql as 'select \$1 * 2'; create sequence s; select nextval('s') from generate_series(1, 5); create role reader; grant select on sums to reader" | grep ERROR
at $port -c "create database second"
psql -X -qAt -h 127.0.0.1 -p $port -U postgres second -c "create table there(x text); insert into there values ('yes')"
# Each transaction moves something between two rows, so the sum stays 0.
write() { while [[ ! -e $d/stop ]]; do for i in $(seq 40); do a=$((RANDOM % 20000 + 1)) b=$((RANDOM % 20000 + 1)); echo "begin; update sums set v = v + $i where id = $a; update sums set v = v - $i, note = note || 'x' where id = $b; insert into log(a, b) values ($a, $b); commit;"; done; echo "checkpoint;"; done | at $port > /dev/null; }
write & writer=$!
base() { "$bin/pg_basebackup" -h 127.0.0.1 -p $port -U postgres "$@" 2>&1; }
state='select sum(v), count(*) from sums; select count(*) = max(n) from log; select twice(4), nextval('"'s'"'), has_table_privilege('"'reader', 'sums', 'select'"')'
# A sequence may leave out some numbers after a crash.
some='count(*) between max(n) - 99 and max(n)'
# check NAME FOLDER LEAST: starts a copy, which has to have at least the first so many commits.
check() {
  "$binary" -D "$2" -p 5532 2> "$d/log.5532" & copy=$!; wait_for 5532
  is "$1" "$(at 5532 -c "$state"; at 5532 -c "select max(n) >= $3 from log"; psql -X -qAt -h 127.0.0.1 -p 5532 -U postgres second -c 'select x from there')" $'0|20000\nt\n8|6|t\nt\nyes'
  is "$1, by index" "$(at 5532 -c "set enable_seqscan = off; select count(*) from sums where note > ''; select count(*) from (select id from sums order by id) x")" "$(at 5532 -c "set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off; select count(*) from sums where note > ''")"$'\n20000'
  is "$1, and goes on" "$(at 5532 -c "insert into log(a) values (1); select $some from log" -c "checkpoint" -c "select system_identifier from pg_control_system()")" $'t\n'"$(at $port -c "select system_identifier from pg_control_system()")"
  kill -9 $copy; wait $copy 2> /dev/null
  "$binary" -D "$2" -p 5532 2> "$d/log.5532" & copy=$!; wait_for 5532; is "$1, after a kill" "$(at 5532 -c "select sum(v) from sums; select $some from log")" $'0\nt'
  kill -9 $copy; wait $copy 2> /dev/null
}
sleep 1
is "a backup" "$(base -D "$d/one" -c fast -l first)" ""; least=$(at $port -c "select max(n) from log")
is "verified" "$("$bin/pg_verifybackup" -n "$d/one" 2>&1)" "backup successfully verified"
check "a backup" "$d/one" 1
is "an archive" "$(base -D "$d/two" -Ft -X fetch -c fast)" ""
is "an archive of a server that does nothing" "$(base -D "$d/quiet" -Ft -c fast; base -D "$d/quiet2" -Ft -c fast)" ""; rm -rf "$d/quiet" "$d/quiet2"
mkdir "$d/two/data"; tar xf "$d/two/base.tar" -C "$d/two/data"; chmod 700 "$d/two/data"; check "an archive" "$d/two/data" "$least"
is "without a log" "$(base -D "$d/three" -X none --no-manifest -c fast 2>&1)" "NOTICE:  WAL archiving is not enabled; you must ensure that all required WAL segments are copied through other means to complete the backup"
# It needs none if nothing was written meanwhile.
needs=$(awk '/^START WAL/ { from = $4 } /^NEEDS WAL/ { to = $4 } END { print (from != to) }' "$d/three/backup_label")
timeout 9 "$binary" -D "$d/three" -p 5532 2> "$d/log.5532"; is "needs its log" "$(grep -c 'lacks a part of the write-ahead log' "$d/log.5532")" "$needs"
# The log itself, from a slot on, brings a backup up to any later time.
at $port -c "select pg_create_physical_replication_slot('keeper', true)" > /dev/null; mkdir "$d/wal"
is "with a slot" "$(base -D "$d/four" -X stream -S keeper -c fast)" ""
"$bin/pg_receivewal" -h 127.0.0.1 -p $port -U postgres -D "$d/wal" -S keeper --synchronous 2> "$d/receive" & receiver=$!
sleep 2; touch "$d/stop"; wait $writer; least=$(at $port -c "insert into log(a) values (0); select max(n) from log"); sleep 1
for _ in $(seq 50); do [[ $(at $port -c "select state, flush_lsn = sent_lsn from pg_stat_replication") == 'streaming|t' ]] && break; sleep 0.1; done
is "a receiver" "$(at $port -c "select application_name, state, replay_lsn is null, flush_lsn = sent_lsn from pg_stat_replication; select slot_type, active, plugin, database from pg_replication_slots")" $'pg_receivewal|streaming|t|t\nphysical|t||'
kill -INT $receiver; wait $receiver; is "a receiver's end" "$(grep -vc 'not renaming.*segment is not complete' "$d/receive")" 0
for f in "$d"/wal/*; do cp "$f" "$d/four/pg_wal/$(basename "$f" .partial)"; done  # The backup has the start of that segment itself.
 check "a backup with a later log" "$d/four" "$least"
is "others may not" "$(at $port -c 'create role joe login' -c "create role rep login replication"; "$bin/pg_basebackup" -h 127.0.0.1 -p $port -U joe -D "$d/five" 2>&1 | sed 's/.*FATAL/FATAL/' | head -1; "$bin/pg_basebackup" -h 127.0.0.1 -p $port -U rep -D "$d/five" -c fast)" 'FATAL:  permission denied to start WAL sender'
is "only for the log" "$(psql -X -qAt "host=127.0.0.1 port=$port user=postgres replication=true" -c 'select 1' -c 'show wal_segment_size' -c 'start_replication 7/0' -c 'timeline_history 2' 2>&1 | sed 's/this server .*/this server/')" \
  $'ERROR:  cannot execute SQL commands in WAL sender for physical replication\n16MB\nERROR:  requested starting point 7/0 is ahead of the WAL flush position of this server\nERROR:  could not open file "pg_wal/00000002.history": No such file or directory'
grep -al "panicked\|LOSSY" "$d"/log.* && failed=1
[[ $failed == 0 ]] && echo "backup: passed" || { echo FAILED; exit 1; }
