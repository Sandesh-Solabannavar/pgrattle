#!/bin/bash
# incremental.sh SERVER [ROUNDS]: PostgreSQL's own pg_basebackup takes a backup and then only what changed since, while rows
# change and the server is killed now and then. pg_combinebackup makes a whole one of them again, which has to have all that
# was committed when the last one ended.
set -uo pipefail
binary=$(realpath "$1") rounds=${2:-5} d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-incremental.XXXXXX") failed=0 port=5531
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $server $copy $writer $standby 2>/dev/null; rm -rf "$d"' EXIT
server= copy= writer= standby=
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
wait_for() { for _ in $(seq 100); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; tail -5 "$d/log.$1"; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
start() { "$binary" -D "$d/data" -p $port "$@" 2>> "$d/log.$port" & server=$!; wait_for $port; }
base() { "$bin/pg_basebackup" -h 127.0.0.1 -p $port -U postgres -c fast "$@" 2>&1; }
size() { stat -c %s "$d/$1"/base/*/*pages.* | awk '{ n += $1 } END { print n }'; }
start
at $port -c "create table sums(id int primary key, v bigint not null, note text); insert into sums select g, 0, repeat(md5(g::text), g % 12) from generate_series(1, 200000) g; create index on sums(note);
  create table log(n serial primary key, a int, b int)" | grep ERROR
is "off at first" "$(base -D "$d/none"; "$bin/pg_basebackup" -h 127.0.0.1 -p $port -U postgres -D "$d/none2" -i "$d/none/backup_manifest" 2>&1 | sed 's/.*ERROR/ERROR/' | head -1)" 'ERROR:  incremental backups cannot be taken unless WAL summarization is enabled'
at $port -c "alter system set summarize_wal = on" -c "checkpoint"; kill -9 $server; wait $server 2> /dev/null; start
# Each transaction moves something between two rows, so the sum stays 0. They are few, so that most pages stay as they are.
write() { while [[ ! -e $d/stop ]]; do for i in $(seq 40); do a=$((RANDOM % 900 + 1)) b=$((RANDOM % 900 + 1)); echo "begin; update sums set v = v + $i where id = $a; update sums set v = v - $i, note = md5(note) where id = $b; insert into log(a, b) values ($a, $b); commit;"; done; echo "select pg_sleep(0.05);"; [[ $((RANDOM % 9)) == 0 ]] && echo "checkpoint;"; done | at $port > /dev/null; }
# check NAME FOLDER LEAST: starts a copy, which has to have at least the first so many commits.
check() {
  "$binary" -D "$2" -p 5532 2> "$d/log.5532" & copy=$!; wait_for 5532
  is "$1" "$(at 5532 -c "select sum(v), count(*) from sums" -c "select count(*) between max(n) - 99 * $rounds * 9 and max(n), max(n) >= $3 from log")" $'0|200000\nt|t'
  is "$1, by index" "$(at 5532 -c "set enable_seqscan = off; select count(*), sum(hashtext(note)) from sums where note >= ''; select count(*) from (select id from sums order by id) x")" "$(at 5532 -c "set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off; select count(*), sum(hashtext(note)) from sums where note >= ''")"$'\n200000'
  is "$1, and goes on" "$(at 5532 -c "insert into log(a) values (1); update sums set note = 'x' where id < 999; checkpoint; select count(*) from sums where note = 'x'")" 998
  kill -9 $copy; wait $copy 2> /dev/null
}
is "a whole one" "$(base -D "$d/0")" ""
chain=("$d/0")
for n in $(seq "$rounds"); do
  rm -f "$d/stop"; write & writer=$!; sleep 1
  # Every other time the server dies in between.
  if [[ $((n % 2)) == 0 ]]; then kill -9 $server; wait $server $writer 2> /dev/null; start; rm -f "$d/stop"; write & writer=$!; sleep 0.5; fi
  [[ $n == 3 ]] && at $port -c "insert into sums select g, 0, 'more' from generate_series(200001, 260000) g" -c "delete from sums where id > 200000" -c "vacuum sums" \
    -c "create table gone as select generate_series(1, 9999) g; create table small as select generate_series(1, 99999) g" -c "create database there" | grep ERROR
  [[ $n == 4 ]] && at $port -c "drop table gone; truncate small; insert into small values (7); create table fresh as select g, md5(g::text) from generate_series(1, 5000) g; create index on fresh(md5)" -c "vacuum full sums" -c "drop database there" -c "create database here" | grep ERROR
  least=$(at $port -c "select max(n) from log")
  is "what changed, $n" "$(base -D "$d/$n" -i "$d/$((n - 1))/backup_manifest")" ""
  chain+=("$d/$n")
  touch "$d/stop"; wait $writer
  is "verified, $n" "$("$bin/pg_verifybackup" -n "$d/$n" 2>&1)" "backup successfully verified"
  is "combined, $n" "$("$bin/pg_combinebackup" "${chain[@]}" -o "$d/whole" 2>&1; "$bin/pg_verifybackup" -n "$d/whole" 2>&1)" "backup successfully verified"
  check "round $n" "$d/whole" "$least"
  rm -rf "$d/whole"
done
is "small" "$(( $(size 1) * 4 < $(size 0) ))" 1
echo "note: pages of $(size 0) bytes, then of $(for n in $(seq "$rounds"); do size "$n"; done | tr '\n' ' ')"
# From one copy that two backups of the same start go on from.
is "skipping some" "$(base -D "$d/last" -i "$d/1/backup_manifest"; "$bin/pg_combinebackup" "$d/0" "$d/1" "$d/last" -o "$d/whole" 2>&1)" ""; check "skipping some" "$d/whole" "$(at $port -c "select max(n) from log")"; rm -rf "$d/whole"
# All kinds of changes in between. A checkpoint may also begin where the one before did, and still move pages.
RANDOM=${SEED:=$RANDOM}; chain=("$d/last")
for n in $(seq $((rounds * 3))); do
  rm -f "$d/stop"; write & writer=$!; sleep 0.$((RANDOM % 9))
  for k in 1 2; do case $((RANDOM % 7)) in
    0) at $port -c "vacuum full sums" ;;
    1) at $port -c "drop table if exists f$k; create table f$k as select g, md5(g::text) from generate_series(1, 50000) g; create index on f$k(md5)" ;;
    2) at $port -c "insert into sums select g, 0, 'more' from generate_series(200001, 260000) g" -c "delete from sums where id > 200000" -c "vacuum sums" ;;
    3) at $port -c "drop database if exists x$k" -c "create database x$k" ;;
    4) at $port -c "reindex table sums" ;;
    5) at $port -c "update sums set note = note || 'z' where id > 1000 and id % 9 = 1" ;;
    6) at $port -c "checkpoint" ;;
  esac; done | grep ERROR
  least=$(at $port -c "select max(n) from log")
  is "in between, $n" "$(base -D "$d/m$n" -i "${chain[-1]}/backup_manifest")" ""; chain+=("$d/m$n")
  touch "$d/stop"; wait $writer
  is "combined in between, $n" "$("$bin/pg_combinebackup" "$d/0" "$d/1" "${chain[@]}" -o "$d/whole" 2>&1)" ""
  check "in between, $n, seed $SEED" "$d/whole" "$least"; rm -rf "$d/whole"
done
# A standby can do it too. It has a page file of its own, so its first backup has all of that.
dump() { "$bin/pg_dumpall" -h 127.0.0.1 -p "$1" -U postgres --restrict-key=x --no-sync; }
base -D "$d/copy" -R; "$binary" -D "$d/copy" -p 5533 2> "$d/log.5533" & standby=$!; wait_for 5533
is "from a standby" "$("$bin/pg_basebackup" -h 127.0.0.1 -p 5533 -U postgres -c fast -D "$d/s1" -i "${chain[-1]}/backup_manifest" 2>&1)" ""
at $port -c "update sums set v = v + 1 where id < 2000; checkpoint"
for _ in $(seq 100); do [[ $(at $port -c "select replay_lsn = pg_current_wal_lsn() from pg_stat_replication") == t ]] && break; sleep 0.1; done
is "again" "$("$bin/pg_basebackup" -h 127.0.0.1 -p 5533 -U postgres -c fast -D "$d/s2" -i "$d/s1/backup_manifest" 2>&1; ls "$d"/s2/base/*)" INCREMENTAL.pages.0
is "combined, of the standby" "$("$bin/pg_combinebackup" "$d/0" "$d/1" "${chain[@]}" "$d/s1" "$d/s2" -o "$d/whole" 2>&1; rm -f "$d/whole/standby.signal")" ""
"$binary" -D "$d/whole" -p 5532 2> "$d/log.5532" & copy=$!; wait_for 5532; is "the same as the server" "$(dump 5532 | md5sum)" "$(dump $port | md5sum)"; kill -9 $copy; wait $copy 2> /dev/null; rm -rf "$d/whole"
is "alone it is no copy" "$(timeout 9 "$binary" -D "$d/last" -p 5532 2>&1 | grep -c 'this is an incremental backup, not a data directory')" 1
is "no manifest" "$(psql -X -qAt "host=127.0.0.1 port=$port user=postgres replication=true" -c 'base_backup (incremental)' 2>&1)" 'ERROR:  must UPLOAD_MANIFEST before performing an incremental BASE_BACKUP'
is "summaries" "$(at $port -c "select count(*) > 0, bool_and(start_lsn < end_lsn) from pg_available_wal_summaries()" -c "select count(*) > 0 from pg_available_wal_summaries() s, pg_wal_summary_contents(s.tli, s.start_lsn, s.end_lsn)")" $'t|t\nt'
# Without the summaries of that time there is no way to know.
rm -f "$d"/data/pg_wal/summaries/*.summary
is "none left" "$(base -D "$d/lost" -i "$d/1/backup_manifest" | grep -c 'ERROR:  WAL summaries are required')" 1
grep -al "panicked\|LOSSY" "$d"/log.* && failed=1
[[ $failed == 0 ]] && echo "incremental: passed" || { echo FAILED; exit 1; }
