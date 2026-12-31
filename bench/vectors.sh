#!/bin/bash
# vectors.sh BINARY [KIND...]: finds the 10 nearest of 100,000 vectors with an hnsw index, on PostgreSQL 18.7 with pgvector 1.0.0
# and then on pgrattle, each in memory in a container of the same image without a network. For each `hnsw.ef_search` it shows
# how many of the 10 were the right ones, and how many searches a second 1 and 8 clients got.
set -euo pipefail
binary=$(realpath "$1"); shift; cd "$(dirname "$0")/.."; o=$PWD/run/out/vectors; mkdir -p "$o"; n=vectors-$$; rows=${ROWS:-100000}
image=pgvector/pgvector@sha256:63e9cea029fb69c2afb405eadc3e39e40d0619028d7745d203c04fd3352d3f2d
trap 'docker rm -f $n > /dev/null 2>&1; rm -f "$o/rows" "$o/asked"' EXIT
sql() { docker exec -i $n psql -X -qAt -h 127.0.0.1 -U postgres postgres "$@"; }
took() { local from=$(date +%s%N); sql "$@" > /dev/null; echo $((($(date +%s%N) - from) / 1000000)); }
printf '%-7s %-10s %8s %8s %5s %7s %9s %9s\n' vectors server 'made in' size ef right '1 client' '8 clients'
for kind in ${*:-groups spread random}; do
    python3 bench/vectors.py "$kind" "$rows" "$o"
    case $kind in random) size=96 op='<->' class=vector_l2_ops ;; *) size=768 op='<=>' class=vector_cosine_ops ;; esac
    for server in pgvector pgrattle; do
        case $server in pgvector) run='initdb -D /dev/shm/db --no-locale -E UTF8 -U postgres > /dev/null && exec postgres' ;; *) run='exec /server' ;; esac
        docker run -d --name $n --network none --user postgres --shm-size 6g -v "$binary:/server:ro" -v "$o:/data:ro" --entrypoint bash $image \
            -c "$run -D /dev/shm/db -c shared_buffers=1GB -c max_wal_size=4GB -c maintenance_work_mem=1GB" > /dev/null
        for _ in $(seq 300); do sql -c 'select 1' > /dev/null 2>&1 && break; sleep 0.2; done
        sql -c "create extension vector" -c "create table v (id int, e vector($size)); create table asked (id int primary key, e vector($size))" \
            -c "copy v from '/data/rows' (format binary)" -c "copy asked from '/data/asked' (format binary)" -c 'vacuum analyze' \
            -c "create table exact as select a.id as asked, x.id from asked a cross join lateral (select id from v order by v.e $op a.e limit 10) x"
        made=$(took -c "set maintenance_work_mem = '1GB'; create index near on v using hnsw (e $class)")
        docker exec -i $n bash -c 'cat > /tmp/search' <<< "\\set i random(0, 199)
select id from v order by e $op (select e from asked where id = :i) limit 10;"
        for ef in 10 40 100 200 400; do
            sql -c "alter system set hnsw.ef_search = $ef" -c 'select pg_reload_conf()' > /dev/null; sleep 0.5
            right=$(sql -c "select round(100.0 * count(*) / 2000, 1) from exact join (select a.id as asked, x.id from asked a cross join lateral (select id from v order by v.e $op a.e limit 10) x) f using (asked, id)")
            speed() { docker exec $n pgbench -n -h 127.0.0.1 -U postgres -M prepared -c "$1" -j "$1" -T "${SECONDS_EACH:-5}" -f /tmp/search postgres 2> /dev/null | awk '/^tps/ { print int($3) }'; }
            printf '%-7s %-10s %6s s %8s %5s %5s %% %7s/s %7s/s\n' "$kind" $server "$((made / 1000)).$((made / 100 % 10))" "$(sql -c "select pg_size_pretty(pg_relation_size('near'))")" $ef "$right" "$(speed 1)" "$(speed 8)"
        done
        docker rm -f $n > /dev/null
    done
done
