#!/bin/bash
# changes.sh BINARY [SEED]...: 400 changes of rows, 250 tables with changes of their definitions, 150 partitioned tables, 150 tables
# with questions for their indexes and 150 of ranges, shapes and the like, made at random for each seed, by PostgreSQL 18.7 and by pgrattle, and what the tables have and are
# after them, also once the server has been started again. Any numbers will do as seeds.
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
    for kind in tables families indexes areas; do
        t=$o/$kind-$seed
        case $kind in tables) python3 tests/tables.py make $seed 250 ;; *) python3 tests/$kind.py $seed 150 ;; esac > $t.sql
        docker exec $n createdb -U postgres $kind$seed
        docker exec -i $n bash -c "psql -X -qA -U postgres $kind$seed 2>&1" < $t.sql > $t.want
        tests/box.sh "$bin" bash /pgrattle/tests/with.sh /server /pgrattle/tests/inside/tables.sh /out/changes/$kind-$seed.sql > $t.got
        python3 tests/tables.py compare $t.sql $t.want $t.got > $t.txt || { failed=1; cut -c1-300 $t.txt; }
        again=$(tests/box.sh "$bin" bash /pgrattle/tests/inside/restart.sh /server /out/changes/$kind-$seed.sql) || failed=1
        echo "seed $seed, $kind: $(tail -n 1 $t.txt); $again"
    done
done
exit $failed
