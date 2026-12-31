#!/bin/bash
# vectors.sh SERVER: what the indexes of the extension vector find, for each type and distance, and while rows come and
# go, on a standby too, and after both servers were killed.
set -uo pipefail
binary=$(realpath "$1") here=$(realpath "$(dirname "$0")") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-vectors.XXXXXX") failed=0 a=5541 b=5542
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) $(jobs -p) 2>/dev/null; rm -rf "$d"' EXIT
at() { PGOPTIONS='-c client_min_messages=error' psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
start() {
  "$binary" -D "$d/$1" -p "$1" -k "$d" -c wal_retrieve_retry_interval=200ms > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown
  for _ in $(seq 150); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; echo "$1 didn't start"; tail -5 "$d/$1.log"; exit 1
}
stop() { kill -9 "$(cat "$d/$1.pid")"; while kill -0 "$(cat "$d/$1.pid")" 2> /dev/null; do sleep 0.05; done; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
start $a; at $a -f "$here/vectors.sql"
# As applications send them.
is "a parameter" "$(at $a <<< "create table p(id int, v vector(3), h halfvec(3), s sparsevec(3), b bit(3));
insert into p values (1, \$1, \$2, \$3, \$4) \bind [1,2,3] [1,2,3] {1:1}/3 101 \\g
update p set v = \$1 where v <-> \$2 < 1 \bind [3,2,1] [1,2,3] \\g
insert into p(v) values (\$1) \bind [1,2] \\g
select * from p")" $'ERROR:  expected 3 dimensions, not 2\n1|[3,2,1]|[1,2,3]|{1:1}/3|101'
v='made(id, 100)::vector' h='made(id, 100)::halfvec' s='few(id)' t='binary_quantize(made(id, 200)::vector)::bit(200)'
for c in "vector(100) <-> vector_l2_ops hnsw $v" "vector(100) <#> vector_ip_ops hnsw $v" "vector(100) <=> vector_cosine_ops hnsw $v" "vector(100) <+> vector_l1_ops hnsw $v" \
    "vector(100) <-> vector_l2_ops ivfflat $v" "vector(100) <#> vector_ip_ops ivfflat $v" "halfvec(100) <-> halfvec_l2_ops hnsw $h" "halfvec(100) <=> halfvec_cosine_ops ivfflat $h" \
    "bit(200) <~> bit_hamming_ops hnsw $t" "bit(200) <%> bit_jaccard_ops hnsw $t" "bit(200) <~> bit_hamming_ops ivfflat $t" \
    "sparsevec(20000) <-> sparsevec_l2_ops hnsw $s" "sparsevec(20000) <#> sparsevec_ip_ops hnsw $s" "sparsevec(20000) <=> sparsevec_cosine_ops hnsw $s" "sparsevec(20000) <+> sparsevec_l1_ops hnsw $s"; do
  read -r ty op class method value <<< "$c"; is "$method $ty $op" "$(at $a -c "select trying('$ty', '$op', '$class', '$method', '$value')")" "$method $ty $op: good"
done
"$bin/pg_basebackup" -h "$d" -p $a -U postgres -D "$d/$b" -R -c fast 2>&1; start $b
cat > "$d/work" <<< '\set id random(1, 9000)
\set new random(1, 100000)
insert into y values (:id, made(:new, 100)::vector, made(:new, 100)::halfvec) on conflict (id) do update set e = excluded.e, f = excluded.f;
delete from y where id = :new % 9000;
select id from y order by e <-> made(:new, 100)::vector limit 5;'
work() { while [[ ! -e $d/stop ]]; do "$bin/pgbench" -n -h 127.0.0.1 -p $a -U postgres -c 4 -T 60 -f "$d/work" postgres > /dev/null 2>&1; sleep 0.1; done; }
tend() { while [[ ! -e $d/stop ]]; do at $a -c 'vacuum y' -c checkpoint -c 'reindex index concurrently y_e_idx' > /dev/null; sleep 0.2; done; }
# The rows that are there are all found, and each search finds nearly what the exact one does.
good() {
  local p end; end=$(at $a -c 'select pg_current_wal_flush_lsn()')
  for _ in $(seq 300); do [[ $(at $b -c "select pg_last_wal_replay_lsn() >= '$end'") == t ]] && break; sleep 0.1; done
  for p in $a $b; do for c in "y <-> vector" "z <=> halfvec"; do
    read -r table op ty <<< "$c"; qs="select made(id, 100)::$ty::text from generate_series(200001, 200020) id"
    is "$1, $p, $op" "$(at $p -c "select lost('$table', '$op'), recall('$table', '$op', '$qs') >= 0.95")" "0|t"
  done; done
  is "$1, the same rows" "$(at $b -c 'select count(*), sum(hashtext(e::text)::bigint) from y')" "$(at $a -c 'select count(*), sum(hashtext(e::text)::bigint) from y')"
}
for i in 1 2; do rm -f "$d/stop"; work & tend & sleep 5; stop $a; start $a; sleep 3; stop $b; start $b; sleep 3; touch "$d/stop"; pkill pgbench; wait; good "after kills, $i"; done
is "clients wrote" "$(at $a -c 'select count(*) > 3000 from y')" t
at $a -c 'delete from y where id % 3 > 0' -c 'vacuum y'; good "after a delete"
at $a -c 'insert into y select id, made(id, 100)::vector, made(id, 100)::halfvec from generate_series(10001, 14000) id'; good "after an insert"
near="select id from y where id % 50 = 0 order by e <-> made(7, 100)::vector, id limit 5"
is "with a condition" "$(at $a -c "$near")" "$(at $a -c 'set enable_indexscan = off' -c "$near")"
at $a -c 'alter table y alter e type vector(100) using e * array_fill(2, array[100])::vector' -c 'create table n (like y including all)' -c 'insert into n select * from y' -c 'vacuum full y'; good "after a rewrite"
is "a copy" "$(at $a -c "select lost('n', '<->')")" 0
is "the log" "$(grep -aEh 'PANIC|damaged|LOSSY' "$d"/*.log | head)" ""
[[ $failed == 0 ]] && echo "vectors: passed" || { echo FAILED; exit 1; }
