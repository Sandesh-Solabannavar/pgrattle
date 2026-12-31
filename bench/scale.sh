#!/bin/bash
# scale.sh BINARY [SCALE]: pgbench's tables with 100 million rows (SCALE 1000), on PostgreSQL 18.7 and then on pgrattle, each on
# disk in a container of the same image that may use 4 GB of memory, 1 GB of it as `shared_buffers`.
set -euo pipefail
binary=$(realpath "$1"); scale=${2:-1000}; long=${SECONDS_EACH:-60}; n=scale-$$
image=${PG_IMAGE:-postgres:18.7}
trap 'docker rm -f $n > /dev/null 2>&1; docker volume rm $n > /dev/null 2>&1 || true' EXIT
sql() { docker exec $n psql -X -qAt -h 127.0.0.1 -U postgres postgres -c "$1"; }
bench() { docker exec $n pgbench -h 127.0.0.1 -U postgres "$@" postgres 2>&1; }
await() { for _ in $(seq 3000); do sql 'select 1' > /dev/null 2>&1 && return; sleep 0.1; done; docker logs --tail 5 $n; exit 1; }
step() { local name=$1 from=$(date +%s%N) out; shift; out=$("$@" | tail -n1); from=$((($(date +%s%N) - from) / 100000000)); case $out in *' in '*) out= ;; esac
    printf '%-10s %-28s %8s s  %s\n' $server "$name" $((from / 10)).$((from % 10)) "$out"; }
rate() { local name=$1; shift; printf '%-10s %-28s %s\n' $server "$name" "$(bench -n -M prepared "$@" | awk '/^tps/ { print int($3) "/s" }')"; }
size() { printf '%-10s %-28s %8s GB\n' $server "$1" "$(docker exec $n du -sm /db | awk '{ printf "%.1f", $1 / 1024 }')"; }
again() { docker kill -s "$1" $n > /dev/null; docker wait $n > /dev/null; docker start $n > /dev/null; await; }
agree() { sql 'select sum(abalance) = (select sum(delta) from pgbench_history) from pgbench_accounts'; }
for server in postgres pgrattle; do
    case $server in postgres) run='[ -s /db/data/PG_VERSION ] || initdb -D /db/data --no-locale -E UTF8 -U postgres > /dev/null; exec postgres' ;; *) run='exec /server' ;; esac
    docker volume create $n > /dev/null
    docker run --rm --user root -v $n:/db --entrypoint chown $image postgres /db
    docker run -d --name $n --network none --user postgres --memory 4g --memory-swap 4g --shm-size 2g -v "$binary:/server:ro" -v $n:/db --entrypoint bash $image \
        -c "$run -D /db/data -c shared_buffers=1GB" > /dev/null
    await
    bench -i -I dt -q > /dev/null
    step 'load' bench -i -I g -s "$scale" -q
    step 'vacuum analyze' sql 'vacuum analyze pgbench_accounts'
    step 'primary keys' bench -i -I p -q
    size 'size'
    step 'count and sum' sql 'select count(*), sum(abalance) from pgbench_accounts'
    step 'group into a row per branch' sql 'select count(*) from (select bid, sum(abalance) from pgbench_accounts group by bid) x'
    rate 'read one row, 1 client' -S -c 1 -T "$long"
    rate 'read one row, 8 clients' -S -c 8 -j 4 -T "$long"
    rate 'bank transfer, 8 clients' -c 8 -j 4 -T $((long * 5))
    step 'vacuum' sql 'vacuum pgbench_accounts'
    step 'index on two columns' sql 'create index on pgbench_accounts (bid, abalance)'
    step 'stop and start' again INT
    bench -n -M prepared -c 8 -j 4 -T $((long * 2)) > /dev/null & sleep "$long"
    step 'start after a kill' again KILL
    wait
    step 'do the sums agree?' agree
    size 'size at the end'
    docker rm -f $n > /dev/null; docker volume rm $n > /dev/null
done
