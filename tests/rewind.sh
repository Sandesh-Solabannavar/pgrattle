#!/bin/bash
# rewind.sh SERVER [ROUNDS]: a standby takes over while its primary goes on alone for a moment, with writes that nobody else
# has. `pgrattle rewind` then makes that one a standby of the new primary, which has to have all of the new one's rows and
# none of its own. The two change places in each round.
set -uo pipefail
binary=$(realpath "$1") rounds=${2:-8} d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-rewind.XXXXXX") failed=0 RANDOM=${SEED:=$RANDOM}
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) $writer 2>/dev/null; rm -rf "$d"' EXIT
writer= a=5541 b=5542
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
start() {
  "$binary" -D "$d/$1" -p "$1" -c wal_retrieve_retry_interval=200ms -c max_prepared_transactions=5 -c summarize_wal=on > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown
  for _ in $(seq 150); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; echo "FAILED: $1 didn't start"; tail -5 "$d/$1.log"; failed=1
}
stop() { kill -9 "$(cat "$d/$1.pid")"; while kill -0 "$(cat "$d/$1.pid")" 2> /dev/null; do sleep 0.05; done; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
rewind() { "$binary" -D "$d/$1" rewind --source-server="host=127.0.0.1 port=$2 user=postgres" "${@:3}" 2>&1; }
reached() { local end; end=$(at "$1" -c "select pg_current_wal_flush_lsn()"); for _ in $(seq 300); do [[ $(at "$2" -c "select pg_last_wal_replay_lsn() >= '$end'") == t ]] && return; sleep 0.1; done; echo "FAILED: $2 stays behind $1"; failed=1; tail -5 "$d/$2.log"; }
start $a
at $a -c "create table sums(id int primary key, v bigint not null, note text); insert into sums select g, 0, repeat('n', g % 500) from generate_series(1, 20000) g; create index on sums(note); create table log(n serial primary key, a int, b text)"
copy() { "$bin/pg_basebackup" -h 127.0.0.1 -p "$1" -U postgres -D "$d/$2" -R -c fast 2>&1; }
copy $a $b; start $b
write() { while [[ ! -e $d/stop ]]; do for i in $(seq 20); do x=$((RANDOM % 20000 + 1)) y=$((RANDOM % 20000 + 1)); echo "begin; update sums set v = v + $i where id = $x; update sums set v = v - $i, note = note || 'x' where id = $y; insert into log(a, b) values ($x, '$2'); commit;"; done
  echo "begin; create table t$RANDOM as select generate_series(1, 300) g; $([[ $((RANDOM % 2)) == 0 ]] && echo commit || echo rollback);"; done | at "$1" > /dev/null; }
all="select count(*), sum(v), md5(string_agg(note, id::text order by id)) from sums; select count(*), sum(n), md5(string_agg(b, a::text order by n)) from log; select relname from pg_class where relname like 't%' and relkind = 'r' order by 1; set enable_seqscan = off; select count(*) from sums where note > 'nnnnnnnn'; select count(*) from log where n > 5"
is "on one timeline" "$(rewind $b $a -n)" "pgrattle: the data folder \"$d/$b\" is in use by another server"
for n in $(seq "$rounds"); do
  rm -f "$d/stop"; write $a "round $n" & writer=$!; sleep 0.$((RANDOM % 9 + 1))
  [[ $((RANDOM % 2)) == 0 ]] && at $a -c checkpoint
  [[ $((RANDOM % 2)) == 0 ]] && at $b -c checkpoint
  # A prepared transaction from before is there afterwards, and one from after is not.
  at $a -c "begin; insert into log(a) values (-$n); prepare transaction 'before $n'"; reached $a $b
  is "round $n: promoted, seed $SEED" "$(at $b -c "select pg_promote()")" t
  is "round $n: what was promised" "$(at $b -c "select gid from pg_prepared_xacts" -c "commit prepared 'before $n'" -c "insert into log(b) values ('new'); create table there$n(x int)")" "before $n"
  at $a -c "begin; insert into log(b) values ('lost'); prepare transaction 'after $n'" -c "insert into log(b) values ('lost')"
  sleep 0.$((RANDOM % 5)); stop $a; touch "$d/stop"; wait $writer 2> /dev/null; writer=
  told=$(rewind $a $b -n); is "round $n: looked" "$(tail -n 1 <<< "$told")" "Done!"
  is "round $n: rewound" "$(rewind $a $b -R | tail -n 1)" "Done!"; start $a
  rm -f "$d/stop"; write $b "round $n, new" & writer=$!; sleep 0.4; [[ $((RANDOM % 2)) == 0 ]] && { stop $a; start $a; }; touch "$d/stop"; wait $writer; writer=
  reached $b $a; is "round $n: the same" "$(at $a -c "$all")" "$(at $b -c "$all")"
  is "round $n: nothing of its own" "$(at $a -c "select count(*) from log where b = 'lost'" -c "select sum(v) from sums")" $'0\n0'
  x=$a a=$b b=$x
done
is "a new copy is as good" "$(copy $a 5543)" ""; start 5543; reached $a 5543; is "the same" "$(at 5543 -c "$all")" "$(at $b -c "$all")"; stop 5543
# Not all can be done.
at $b -c "select pg_promote()" > /dev/null; at $a -c "insert into log(b) values ('lost')" -c checkpoint; stop $a
is "a checkpoint came after" "$(rewind $a $b | sed 's/[0-9A-F]*\/[0-9A-F]*/X/g; s/timeline [0-9]*/timeline N/')" $'pgrattle: the target server made a checkpoint at X on timeline N, after the servers diverged at X, so what it had there is gone\nMake a new copy of the source server with pg_basebackup.'
start $a; is "and nothing changed" "$(at $a -c "select count(*) from log where b = 'lost'")" 1
# What the old primary wrote after they parted is no base for an incremental backup of the new one.
rm -rf "$d/5543"; is "a copy of the old one" "$(copy $a 5543)" ""
is "nothing goes on from it" "$("$bin/pg_basebackup" -h 127.0.0.1 -p $b -U postgres -D "$d/more" -i "$d/5543/backup_manifest" 2>&1 | sed -n 's/.*ERROR/ERROR/; s/[0-9A-F]*\/[0-9A-F]*/X/g; s/timeline [0-9]*/timeline N/; 1p')" "ERROR:  manifest requires WAL from final timeline N ending at X, but this server switched timelines at X"
rm -rf "$d/5543"; "$binary" init "$d/5543" > /dev/null 2>&1; is "another system" "$(rewind 5543 $b)" "pgrattle: source and target clusters are from different systems"
grep -a "panicked\|LOSSY\|PANIC" "$d"/*.log && failed=1
[[ $failed == 0 ]] && echo "rewind: passed" || { echo FAILED; exit 1; }
