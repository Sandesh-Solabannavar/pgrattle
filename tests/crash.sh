#!/bin/bash
# Kills the server with SIGKILL during pgbench's transfers, restarts it, and checks that no money went missing
# and that no commit which pgbench was told of is lost.
# Meanwhile another session makes and drops tables and asks for checkpoints, so that kills hit those too.
# usage: crash.sh SERVER_BINARY PORT [ROUNDS]
# MEMORY=16 gives tables just that many megabytes, which is less than they need.
# CUTS=100 cuts the power instead, as far as that can be done without: strace notes all that the server does with its
# files, and power/replay.py makes so many folders from that as the disk could have them after a cut at some time.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
binary=$(realpath "$1") port=$2 rounds=${3:-3}
data=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-crash.XXXXXX")
server=
trap 'kill -9 $server 2>/dev/null || true; rm -rf "$data"' EXIT
sql() { psql -X -qAt -h 127.0.0.1 -p "$port" -U postgres postgres -c "$1"; }
bench() {
  (cd "$data" && pgbench -h 127.0.0.1 -p "$port" -U postgres "$@" postgres)
}
start() {
  "$@" "$binary" -D "$data/db" -p "$port" ${MEMORY:+-m "$MEMORY"} 2>> "$data/server.log" & server=$!
  for _ in $(seq 100); do sql 'select 1' > /dev/null 2>&1 && return; sleep 0.1; done
  echo "FAILED: the server didn't start"; cat "$data/server.log"; [ -z "${KEEP:-}" ] || cp -a "$data" /out/; exit 1
}
start
churn() {
  local i=0
  while kill -0 $server 2> /dev/null; do
    i=$((i + 1))
    # The table and its rows come and go together, and `whole` is empty or full at each moment.
    sql "begin; drop table if exists churn; create table churn(id int primary key, t text); insert into churn select g, repeat('x', g % 500) from generate_series(1, 3000) g; commit;
      begin; truncate whole; insert into whole select g, repeat('y', 100) from generate_series(1, 5000) g; commit;
      alter table churn add column n int default $i; delete from churn where id % 3 = 0; vacuum churn; checkpoint;" || break
  done
}
# Indexes that are made while others write, and may be killed on the way.
indexer() {
  while kill -0 $server 2> /dev/null; do
    psql -X -qAt -h 127.0.0.1 -p "$port" -U postgres postgres -c 'create index concurrently by_balance on pgbench_accounts (abalance)' -c 'reindex table concurrently pgbench_accounts' \
      -c checkpoint -c 'reindex table concurrently pgbench_tellers' -c 'drop index concurrently by_balance' || break
  done
}
bench -i -s 2 -q > "$data/init.log" 2>&1 || { cat "$data/init.log"; echo FAILED; exit 1; }
sql 'create table whole(id int primary key, t text)'
before=0
# Whether all is there that has to be, of which clients were told of so many commits.
check() {
  told=$2
  sums=$(sql "select (select sum(abalance) from pgbench_accounts) = (select coalesce(sum(delta), 0) from pgbench_history),
    (select sum(tbalance) from pgbench_tellers) = (select coalesce(sum(delta), 0) from pgbench_history),
    (select sum(bbalance) from pgbench_branches) = (select coalesce(sum(delta), 0) from pgbench_history),
    (select count(*) from pgbench_accounts), (select count(*) from pgbench_history)")
  other=$(sql "select (select count(*) from whole) in (0, 5000), (select count(*) from churn) in (2000, 3000),
    (select count(*) from churn where id between 1 and 3000) = (select count(*) from churn where id + 0 between 1 and 3000)
    and (select count(*) = 2001 from pgbench_accounts where aid between 70000 and 72000)
    and (select count(*) = 40 and min(n) = 1 and max(n) = 1 from generate_series(1, 200000, 5000) g, lateral (select count(*) n from pgbench_accounts where aid = g))")
  # Whatever indexes there are have all rows.
  each="select count(*), sum(hashtext(a::text)::bigint) from pgbench_accounts a where"
  off='set enable_seqscan = off; set enable_bitmapscan = off;' plain='set enable_indexscan = off; set enable_bitmapscan = off;'
  for q in 'abalance > -1000000000' 'aid > 0'; do
    [ "$(sql "$off $each $q")" = "$(sql "$plain $each $q")" ] || { echo "FAILED: rows are missing by $q"; exit 1; }
  done
  left=$(sql "select string_agg(relname || case when indisvalid then '' else ' (not valid)' end, ', ' order by relname) from pg_index join pg_class c on c.oid = indexrelid where indrelid = 'pgbench_accounts'::regclass")
  sql "drop index if exists by_balance" 2> /dev/null
  for i in $(sql "select indexrelid::regclass from pg_index where not indisvalid"); do sql "drop index $i"; done
  kept=$(( ${sums##*|} - before ))
  echo "$1: $sums, clients saw $told commits, $kept were kept, $other, indexes: $left"
  [[ $sums == t\|t\|t\|${accounts}\|* ]] && [ "$other" = 't|t|t' ] && [ "$kept" -ge "$told" ] || { echo FAILED; cat "$data/server.log"; [ -z "${KEEP:-}" ] || cp -a "$data" /out/; exit 1; }
}
accounts=$(sql 'select count(*) from pgbench_accounts')
work() {
  rm -f "$data"/pgbench_log.*
  bench -n -c 8 -j 4 -T 20 -l > /dev/null 2>&1 & client=$!
  churn > /dev/null 2>&1 & churner=$!
  indexer > /dev/null 2>&1 & indexer=$!
}
if [ -n "${CUTS:-}" ]; then
  sql "create table churn(id int primary key, t text); insert into churn select g, 'x' from generate_series(1, 3000) g"
  kill $server; wait $server || true
  cp -a "$data/db" "$data/before"
  start strace -f -ttt -xx -s 100000000 -o "$data/trace" -e trace=openat,open,creat,close,write,pwrite64,writev,pwritev,fsync,fdatasync,ftruncate,truncate,fallocate,rename,renameat,renameat2,unlink,unlinkat,rmdir,mkdir,mkdirat,link,linkat,symlink,symlinkat,lseek,fcntl,dup,dup2,dup3,copy_file_range,sendfile,sync_file_range,sync,syncfs
  work; sleep 6
  pkill -9 -f "^$binary"; wait $server 2> /dev/null || true
  wait $client $churner $indexer || true
  for cut in $(seq "$CUTS"); do
    what=$(python3 "$here/power/replay.py" "$data/trace" "$data/before" "$data/db" "$data/after" "$cut") || exit 1
    rm -rf "$data/db"; mv "$data/after" "$data/db"; : > "$data/server.log"
    start
    check "cut $cut at $what" "$(cat "$data"/pgbench_log.* | awk -v t="${what%% *}" '$5 + $6 / 1000000 < t' | wc -l)"
    kill -9 $server; wait $server 2> /dev/null || true
  done
  echo "power: passed"
  exit
fi
for round in $(seq "$rounds"); do
  work
  sleep $((RANDOM % 4 + 2)).$((RANDOM % 10))
  kill -9 $server; wait $server 2> /dev/null || true
  wait $client $churner $indexer || true
  start
  check "round $round" "$(cat "$data"/pgbench_log.* | wc -l)"
  [ "$told" -gt 0 ] || { echo FAILED; exit 1; }
  before=${sums##*|}
done
# A crash while a checkpoint has made the next log file, but not yet written all of this one.
sql "insert into whole values (-1, 'kept')"
kill -9 $server; wait $server 2> /dev/null || true
last=$(ls "$data/db/pg_wal" | sed -n 's/^wal\.//p' | sort -n | tail -n 1)
printf 'a record that was cut short' >> "$data/db/pg_wal/wal.$last"
: > "$data/db/pg_wal/wal.$((last + 1))"
start
[ "$(sql 'select t from whole where id = -1')" = kept ] || { echo "FAILED: a torn log before an empty one"; exit 1; }
# An index whose function no longer works mustn't keep the server from starting.
sql "create function half(a int) returns int language sql immutable as 'select a / 2'" > /dev/null
sql "create table halves(a int); create index halves_by on halves(half(a)); insert into halves values (1), (4)" > /dev/null
sql "create or replace function half(a int) returns int language plpgsql immutable as 'begin raise ''no''; end'" > /dev/null
kill -9 $server; wait $server 2> /dev/null || true
start
[ "$(sql "select count(*), (select indisvalid from pg_index where indexrelid = 'halves_by'::regclass) from halves")" = '2|f' ] || { echo "FAILED: an index that can't be made"; exit 1; }
echo "crash: passed"
