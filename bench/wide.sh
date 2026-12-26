#!/bin/bash
# wide.sh BINARY [FILE]: runs wide.sql, or tpch.sql if that is FILE, on PostgreSQL 18.7 and then on pgrattle, each in memory in a container without a network,
# and shows the time of each statement on both, from where pgrattle does worst to where it does best.
set -euo pipefail
binary=$(realpath "$1"); f=${2:-wide.sql}; cd "$(dirname "$0")/.."; o=run/out/${f%.sql}; mkdir -p $o
n=wide-$$; trap 'docker rm -f $n > /dev/null 2>&1' EXIT
docker run -d --name $n --network none --shm-size 4g --tmpfs /var/lib/postgresql -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_INITDB_ARGS="--no-locale -E UTF8" \
    "${PG_IMAGE:-postgres:18.7}" -c shared_buffers=2GB -c max_wal_size=4GB > /dev/null
until docker logs $n 2>&1 | grep -q "init process complete" && docker exec $n psql -U postgres -c 'select 1' > /dev/null 2>&1; do sleep 0.5; done
docker exec -i $n psql -X -qAt -U postgres postgres < bench/$f > $o/postgres.txt 2>&1; docker rm -f $n > /dev/null
tests/box.sh "$binary" bash /pgrattle/tests/with.sh /server /pgrattle/bench/wide-one.sh $f > $o/pgrattle.txt 2>&1
python3 bench/wide.py bench/$f $o/postgres.txt $o/pgrattle.txt
