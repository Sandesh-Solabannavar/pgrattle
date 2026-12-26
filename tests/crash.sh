#!/bin/bash
# Kills the server with SIGKILL during pgbench's transfers, restarts it, and checks that no money went missing
# and that no commit which pgbench was told of is lost.
# Meanwhile another session makes and drops tables and asks for checkpoints, so that kills hit those too.
# usage: crash.sh SERVER_BINARY PORT [ROUNDS]
# MEMORY=16 gives tables just that many megabytes, which is less than they need.
set -euo pipefail
binary=$(realpath "$1") port=$2 rounds=${3:-3}
data=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-crash.XXXXXX")
server=
trap 'kill -9 $server 2>/dev/null; rm -rf "$data"' EXIT
sql() { psql -X -qAt -h 127.0.0.1 -p "$port" -U postgres postgres -c "$1"; }
bench() {
  (cd "$data" && pgbench -h 127.0.0.1 -p "$port" -U postgres "$@" postgres)
}
start() {
  "$binary" -D "$data/db" -p "$port" ${MEMORY:+-m "$MEMORY"} 2>> "$data/server.log" & server=$!
  for _ in $(seq 100); do sql 'select 1' > /dev/null 2>&1 && return; sleep 0.1; done
  echo "the server didn't start"; cat "$data/server.log"; exit 1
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
for round in $(seq "$rounds"); do
  rm -f "$data"/pgbench_log.*
  bench -n -c 8 -j 4 -T 20 -l > /dev/null 2>&1 & client=$!
  churn > /dev/null 2>&1 & churner=$!
  indexer > /dev/null 2>&1 & indexer=$!
  sleep $((RANDOM % 4 + 2)).$((RANDOM % 10))
  kill -9 $server; wait $server 2> /dev/null || true
  wait $client $churner $indexer || true
  told=$(cat "$data"/pgbench_log.* | wc -l)
  start
  sums=$(sql "select (select sum(abalance) from pgbench_accounts) = (select sum(delta) from pgbench_history),
    (select sum(tbalance) from pgbench_tellers) = (select sum(delta) from pgbench_history),
    (select sum(bbalance) from pgbench_branches) = (select sum(delta) from pgbench_history),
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
  kept=$(( ${sums##*|} - before )); before=${sums##*|}
  echo "round $round: $sums, clients saw $told commits, $kept were kept, $other, indexes: $left"
  [[ $sums == t\|t\|t\|200000\|* ]] && [ "$other" = 't|t|t' ] && [ "$kept" -ge "$told" ] && [ "$told" -gt 0 ] || { echo FAILED; exit 1; }
done
echo "crash: passed"
