#!/bin/bash
# network.sh SERVER [SECONDS]: a standby and a subscriber over a bad network, which badnet.pl makes, while others write. In the
# end both have to have all that the primary has, and nothing twice.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-network.XXXXXX") failed=0 time=${2:-60}
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) 2>/dev/null; rm -rf "$d"' EXIT
a=5581 b=5582 c=5583 net=5584
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
until_is() { local got; for _ in $(seq 900); do got=$(at "$2" -c "$3"); [[ $got == "$4" ]] && { echo "ok: $1"; return; }; sleep 0.1; done; is "$1" "$got" "$4"; tail -5 "$d/$2.log"; }
start() {
  "$binary" -D "$d/$1" -p "$1" -k "$d" -c wal_level=logical -c wal_retrieve_retry_interval=100ms -c wal_receiver_status_interval=1s -c wal_sender_timeout=2s -c wal_receiver_timeout=2s "${@:2}" > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown
  until_is "$1 starts" "$1" 'select 1' 1
}
start $a; start $c
"$bin/pgbench" -i -q -s 1 -h 127.0.0.1 -p $a -U postgres postgres > /dev/null 2>&1
at $a -c "create table much (id serial primary key, x text); alter table pgbench_history add id serial primary key; create publication pub for all tables" > /dev/null
"$bin/pg_dump" -h 127.0.0.1 -p $a -U postgres -s --no-publications postgres | at $c > /dev/null
perl "$here/badnet.pl" $net $a "${SEED:-1}" "$d/calm" > "$d/net" & echo $! > "$d/net.pid"; disown
"$bin/pg_basebackup" -h 127.0.0.1 -p $a -U postgres -c fast -D "$d/$b" -R; echo "primary_conninfo = 'host=127.0.0.1 port=$net user=postgres'" >> "$d/$b/postgresql.auto.conf"
until_is "a subscription" $c "create subscription sub connection 'host=127.0.0.1 port=$net user=postgres dbname=postgres' publication pub with (streaming = parallel)" 'NOTICE:  created replication slot "sub" on publisher'
start $b
printf '%s\n' '\set n random(1, 3000)' 'insert into much (x) select repeat(md5(g::text), 1 + g % 20) from generate_series(1, :n) g;' '\sleep 20 ms' 'delete from much where id % 7 = :n % 7 and id > (select max(id) from much) - 5000;' > "$d/much.sql"
"$bin/pgbench" -n -h 127.0.0.1 -p $a -U postgres -c 4 -j 2 -T "$time" -R 300 postgres > /dev/null 2>&1 & "$bin/pgbench" -n -h 127.0.0.1 -p $a -U postgres -c 1 -T "$time" -R 5 -f "$d/much.sql" postgres > /dev/null 2>&1; wait %2 2> /dev/null
sleep 1; touch "$d/calm"
sums="select 'accounts', count(*), sum(abalance), sum(hashtext(a::text)::bigint) from pgbench_accounts a union all select 'tellers', count(*), sum(tbalance), sum(hashtext(t::text)::bigint) from pgbench_tellers t
  union all select 'branches', count(*), sum(bbalance), sum(hashtext(b::text)::bigint) from pgbench_branches b union all select 'history', count(*), sum(delta), sum(hashtext(h::text)::bigint) from pgbench_history h
  union all select 'much', count(*), sum(id), sum(hashtext(m::text)::bigint) from much m"
want=$(at $a -c "$sums"); until_is "the standby has it all" $b "$sums" "$want"; until_is "and the subscriber" $c "$sums" "$want"
is "all of it was written" "$(awk -F'|' '$2 > 0' <<< "$want" | wc -l)" 5
echo "the network: $(sort "$d/net" | uniq -c | paste -sd, | tr -s ' ')"; is "it was bad enough" "$(( $(wc -l < "$d/net") > 9 ))" 1
grep -al "panicked\|LOSSY" "$d"/*.log && failed=1
[[ $failed == 0 ]] && echo "network: passed" || { echo "network: FAILED"; exit 1; }
