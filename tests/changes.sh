#!/bin/bash
# changes.sh BINARY [SEED]...: 400 changes made at random for each seed, by PostgreSQL 18.7 and by pgrattle, and what the tables have
# after each. Any numbers will do as seeds.
cd "$(dirname "$0")/.."; bin=$1; shift; o=run/out/changes; mkdir -p $o; n=changes-$$; failed=0
docker run -d --rm --network none --name $n -e POSTGRES_HOST_AUTH_METHOD=trust "${PG_IMAGE:-postgres:18.7}" > /dev/null; trap 'docker rm -f $n > /dev/null' EXIT
for _ in $(seq 120); do docker logs $n 2>&1 | grep -q "init process complete" && docker exec $n psql -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.5; done
for seed in ${*:-1 2 3}; do
    python3 tests/changes.py make $seed 400 > $o/$seed.sql
    docker exec $n createdb -U postgres c$seed
    docker exec -i $n bash -c "psql -X -qAt -U postgres c$seed 2>&1" < $o/$seed.sql > $o/$seed.want
    tests/box.sh "$bin" bash /pgrattle/tests/with.sh /server /pgrattle/tests/inside/changes.sh /out/changes/$seed.sql > $o/$seed.got
    echo "seed $seed: $(python3 tests/changes.py compare $o/$seed.sql $o/$seed.want $o/$seed.got > $o/$seed.txt || echo FAILED; tail -n 1 $o/$seed.txt)"
    grep -q ' 0 blocks' $o/$seed.txt || { failed=1; cut -c1-1500 $o/$seed.txt; }
done
exit $failed
