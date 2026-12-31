#!/bin/bash
# Benchmarks PostgreSQL, pgrust and pgrattle one at a time, each in the same container image with the same limits,
# on the same filesystem, with the same pgbench. Results go to OUT as tab-separated lines.
# usage: bench.sh OUT PGRUST_FOLDER PGRATTLE_BINARY [NAME...]
# SCALE, SECONDS_EACH, ROUNDS, CLIENTS and DATA can be set in the environment. DATA is where the servers' folders go,
# such as /dev/shm to leave the disk out. EXTRA has more settings for all of them. With ONLY=load or ONLY=tpcb it just measures that.
# LIMIT=2g gives each server's container only so much memory, and BUFFERS=512MB each server that for its pages, for data that is larger.
set -euo pipefail
out=$(realpath -m "$1") pgrust=$(realpath "$2") pgrattle=$(realpath "$3"); shift 3
servers=("$@"); [ $# -gt 0 ] || servers=(postgres pgrust pgrattle)
here=$(dirname "$(realpath "$0")")
scale=${SCALE:-10} seconds=${SECONDS_EACH:-20} rounds=${ROUNDS:-3} port=5510
read -ra clients <<< "${CLIENTS:-1 8}"
image=${PG_IMAGE:-postgres:18.7}
data=${DATA:-$here/../run/bench}/pgrattle-bench only=${ONLY:-}
mkdir -p "$data" "$(dirname "$out")"
# No server has a network. The clients join its loopback instead.
box=(--user "$(id -u):$(id -g)" -v /etc/passwd:/etc/passwd:ro --shm-size 1g --ulimit nofile=65536)
limit=(${LIMIT:+--memory "$LIMIT" --memory-swap "$LIMIT"})
# The defaults suit a tiny machine, so all get the memory that lets the data stay cached.
tuning=(-c shared_buffers=${BUFFERS:-2GB} -c max_wal_size=4GB -c listen_addresses=127.0.0.1 -c max_connections=100 ${EXTRA:-})

cleanup() { docker rm -f bench-server > /dev/null 2>&1 || true; }
trap 'cleanup; rm -rf "${data:?}"' EXIT
sql() { docker exec -i bench-server psql -X -qAt -h 127.0.0.1 -p $port -U postgres postgres "$@"; }
pgbench() { docker run --rm --network container:bench-server "${box[@]}" $image pgbench -h 127.0.0.1 -p $port -U postgres "$@" postgres; }

start() {
  cleanup
  rm -rf "${data:?}/$1"; mkdir -p "$data/$1"
  local run=(docker run -d --name bench-server "${limit[@]}" --network none --cap-drop ALL --security-opt no-new-privileges "${box[@]}" -v "$data/$1:/data" --entrypoint bash)
  case $1 in
    postgres) "${run[@]}" $image -c "initdb -D /data/db --no-locale -E UTF8 -U postgres > /dev/null &&
      exec postgres -D /data/db -p $port -k /tmp ${tuning[*]}" ;;
    pgrust) "${run[@]}" --ulimit stack=-1 -v "$pgrust:/pgrust:ro" -e RUST_MIN_STACK=33554432 $image -c "
      /pgrust/bin/initdb -D /data/db --no-locale --encoding UTF8 -U postgres > /dev/null &&
      exec /pgrust/bin/postgres -D /data/db -p $port -k /tmp ${tuning[*]} -c io_method=sync -c max_stack_depth=60000" ;;
    pgrattle*) "${run[@]}" -v "$pgrattle:/pgrattle:ro" $image -c "exec /pgrattle -D /data/db -p $port ${tuning[*]}" ;;
  esac > /dev/null
  for _ in $(seq 300); do sql -c 'select 1' > /dev/null 2>&1 && return; sleep 0.2; done
  docker logs bench-server; echo "$1 didn't start" >&2; exit 1
}

emit() { printf '%s\t%s\t%s\t%s\n' "$@" | tee -a "$out"; }

: > "$out"
for server in "${servers[@]}"; do
  start "$server"
  emit "$server" version text "$(sql -c 'select version()')"
  # The time is pgbench's own, which leaves out how long its container takes to start.
  for round in $(seq "$rounds"); do
    pgbench -i -s "$scale" -q > "$data/init.log" 2>&1 || { cat "$data/init.log"; exit 1; }
    emit "$server" load seconds "$(awk '/^done in/ { print $3 }' "$data/init.log")"
  done
  [ "$only" != load ] || { cleanup; continue; }
  sql -c checkpoint < /dev/null
  for round in $(seq "$rounds"); do
    for c in "${clients[@]}"; do
      j=$(( c < 4 ? c : 4 ))
      for mode in simple prepared; do
        for kind in select tpcb; do
          [ -z "$only" ] || [ "$only-prepared" = "$kind-$mode" ] || continue
          script=$([ $kind = select ] && echo select-only || echo tpcb-like)
          tps=$(pgbench -n -b $script -M $mode -c "$c" -j $j -T "$seconds" 2> "$data/err.log" | awk '/^tps/ { print $3 }')
          emit "$server" "$kind-$mode-c$c" tps "${tps:-failed}"
        done
      done
    done
  done
  [ -z "$only" ] || { cleanup; continue; }
  name=
  while IFS= read -r line; do
    if [[ $line == '-- name: '* ]]; then name=${line#-- name: }; continue; fi
    # The first run warms the caches and isn't counted. Each answer's hash shows that the servers agree.
    answer=$(sql -c "$line" < /dev/null | sha256sum | cut -c1-12)
    for round in $(seq 5); do
      ms=$(printf '\\timing on\n%s\n' "$line" | sql -o /dev/null | awk '/^Time:/ { print $2 }')
      emit "$server" "sql-$name" ms "$ms"
    done
    emit "$server" "answer-$name" hash "$answer"
  done < "$here/analytic.sql"
  emit "$server" memory text "$(docker stats --no-stream --format '{{.MemUsage}}' bench-server)"
  cleanup
done
