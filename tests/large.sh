#!/bin/bash
# large.sh SERVER [MILLIONS]: a server, its standby and a subscriber with tables of several GB, many times what they may keep
# in memory, while pgbench runs, a few statements change millions of rows, and each of the three is killed. At the end all
# have the same, and so has a chain of incremental backups. It isn't one of run.sh's suites: it takes 15 minutes and 40 GB.
# Run it with BOX_MEMORY=4g tests/box.sh SERVER bash /pgrattle/tests/large.sh /server
set -uo pipefail
binary=$(realpath "$1") millions=${2:-10} d=${LARGE:-/out/large} failed=0
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
rm -rf "$d"; mkdir -p "$d"; declare -A pid; bench=
trap 'kill -9 "${pid[@]}" $bench 2>/dev/null; rm -rf "$d"' EXIT
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
say() { echo "$(printf '%4d' $SECONDS) s: $*"; }
is() { [[ $2 == "$3" ]] && say "ok: $1" || { say "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
start() { # start PORT FOLDER
  "$binary" -D "$d/$2" -p "$1" -c shared_buffers=128MB -c max_wal_size=2GB -c wal_level=logical -c summarize_wal=on -c max_slot_wal_keep_size=-1 2>> "$d/log.$1" & pid[$1]=$!
  for _ in $(seq 3000); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; say "no start of $1"; tail -5 "$d/log.$1"; failed=1; }
peak() { echo "$(awk '/VmHWM/ { print int($2 / 1024) }' "/proc/${pid[$1]}/status") MB of memory at most"; }
again() { local most; most=$(peak "$1"); kill -9 "${pid[$1]}"; wait "${pid[$1]}" 2> /dev/null; start "$1" "$2"; say "killed and started $2, which had $most"; }
start 5541 first
at 5541 -c "create table wide(id int primary key, t text, j jsonb); create table parts(id int, day date, v numeric, primary key (id, day)) partition by range (day)" \
  -c "create table parts_1 partition of parts for values from ('2026-01-01') to ('2026-04-01'); create table parts_2 partition of parts for values from ('2026-04-01') to ('2026-07-01'); create table parts_3 partition of parts default" \
  -c "insert into parts select g, date '2026-01-01' + g % 300, g / 7.0 from generate_series(1, $millions * 200000) g" \
  -c "insert into wide select g, (select string_agg(md5((g * 1000 + i)::text), '') from generate_series(1, 1 + g % 1500) i), jsonb_build_object('n', g, 'l', array(select generate_series(1, g % 90))) from generate_series(1, $millions * 2000) g"
"$bin/pgbench" -h 127.0.0.1 -p 5541 -U postgres -i -q -s $((millions * 10)) postgres > "$d/init" 2>&1 || cat "$d/init"
at 5541 -c "alter table pgbench_history add column id bigserial primary key" -c "create index on pgbench_accounts(abalance)" -c "create publication p for all tables with (publish_via_partition_root = true)"
say "made $(at 5541 -c "select pg_size_pretty(pg_database_size('postgres'))")"
"$bin/pg_basebackup" -h 127.0.0.1 -p 5541 -U postgres -c fast -D "$d/standby" -R -C -S keeper 2>&1; say "a copy"; start 5542 standby
"$bin/pg_basebackup" -h 127.0.0.1 -p 5541 -U postgres -c fast -D "$d/b0" 2>&1; say "a backup"
start 5543 second; "$bin/pg_dump" -h 127.0.0.1 -p 5541 -U postgres -s --no-publications postgres | at 5543 > "$d/schema" ; grep ERROR "$d/schema"
at 5543 -c "create subscription s connection 'host=127.0.0.1 port=5541 user=postgres dbname=postgres' publication p with (streaming = parallel)" | grep -v NOTICE
"$bin/pgbench" -h 127.0.0.1 -p 5541 -U postgres -n -c 6 -T 100000 --max-tries=0 postgres > "$d/bench" 2>&1 & bench=$!
sleep 5; again 5542 standby
sleep 10; again 5543 second
at 5541 -c "update pgbench_accounts set filler = 'changed', abalance = abalance where aid % 20 = 3"; say "changed $((millions * 50000)) rows"
at 5541 -c "update wide set t = t || 'x' where id % 5 = 0; delete from wide where id % 7 = 0"; say "changed wide rows"
"$bin/pg_basebackup" -h 127.0.0.1 -p 5541 -U postgres -c fast -D "$d/b1" -i "$d/b0/backup_manifest" 2>&1; say "an incremental backup of $(du -sh "$d/b1" | cut -f1)"
at 5541 -c "begin; insert into parts select g, date '2026-01-01' + g % 300, 1 from generate_series($millions * 200000 + 1, $millions * 400000) g; savepoint a; delete from parts where id % 3 = 0; rollback to a; update parts set v = v + 1 where id % 11 = 0; commit"; say "one long transaction"
again 5542 standby
at 5541 -c "delete from parts where day >= '2026-08-01'" -c "vacuum parts" -c "vacuum full wide" -c "reindex table pgbench_accounts"; say "deleted, vacuumed, indexed"
kill $bench; wait $bench 2> /dev/null; "$bin/pgbench" -h 127.0.0.1 -p 5541 -U postgres -n -c 6 -T 100000 postgres > "$d/bench" 2>&1 & bench=$!; sleep 3
again 5541 first; wait $bench 2> /dev/null
"$bin/pgbench" -h 127.0.0.1 -p 5541 -U postgres -n -c 6 -T 20 postgres > "$d/bench" 2>&1; say "$(grep tps "$d/bench")"
"$bin/pg_basebackup" -h 127.0.0.1 -p 5541 -U postgres -c fast -D "$d/b2" -i "$d/b1/backup_manifest" 2>&1; say "an incremental backup of $(du -sh "$d/b2" | cut -f1)"
place=$(at 5541 -c "select pg_current_wal_lsn()")
for _ in $(seq 1200); do [[ $(at 5542 -c "select pg_last_wal_replay_lsn() >= '$place'") == t ]] && break; sleep 0.5; done; say "the standby has all"
for _ in $(seq 1800); do [[ $(at 5541 -c "select confirmed_flush_lsn >= '$place' from pg_replication_slots where slot_name = 's'") == t && $(at 5543 -c "select bool_and(srsubstate = 'r') from pg_subscription_rel") == t ]] && break; sleep 0.5; done; say "the subscriber has all"
sums="select 'accounts', count(*), sum(abalance), sum(hashtext(filler)::bigint + aid) from pgbench_accounts union all select 'history', count(*), sum(delta), sum(id) from pgbench_history union all select 'tellers', count(*), sum(tbalance), 0 from pgbench_tellers
  union all select 'wide', count(*), sum(length(t)), sum(hashtext(t)::bigint + hashtext(j::text)) from wide union all select 'parts', count(*), sum(v), sum(id::bigint * (day - '2026-01-01')) from parts"
keys="set enable_seqscan = off; select count(*), sum(abalance) from pgbench_accounts where abalance between -100000 and 100000; select count(*) from pgbench_accounts a join pgbench_history h using (aid)"
want=$(at 5541 -c "$sums") keyed=$(at 5541 -c "$keys"); say "summed up"; echo "$want"
is "money" "$(at 5541 -c "select (select sum(abalance) from pgbench_accounts) = (select sum(delta) from pgbench_history), (select sum(tbalance) from pgbench_tellers) = (select sum(delta) from pgbench_history)")" 't|t'
is "the standby" "$(at 5542 -c "$sums")" "$want"; is "the standby, by index" "$(at 5542 -c "$keys")" "$keyed"
is "the subscriber" "$(at 5543 -c "$sums")" "$want"; is "the subscriber, by index" "$(at 5543 -c "$keys")" "$keyed"
say "the first had $(peak 5541), the standby $(peak 5542), the subscriber $(peak 5543)"
kill -9 "${pid[5542]}" "${pid[5543]}"; wait "${pid[5542]}" "${pid[5543]}" 2> /dev/null; rm -rf "$d/standby" "$d/second"
is "combined" "$("$bin/pg_combinebackup" "$d/b0" "$d/b1" "$d/b2" -o "$d/whole" 2>&1; "$bin/pg_verifybackup" -n "$d/whole" 2>&1)" "backup successfully verified"
rm -rf "$d"/b?; start 5542 whole; is "the backups" "$(at 5542 -c "$sums")" "$want"; is "the backups, by index" "$(at 5542 -c "$keys")" "$keyed"
is "the log" "$(grep -aEh "panicked|LOSSY|PANIC|damaged" "$d"/log.* | sort | uniq -c | head)" ""
[[ $failed == 0 ]] && echo "large: passed" || { echo FAILED; exit 1; }
