#!/bin/bash
# expected.sh [NAME]...: makes what the tests compare with again, with PostgreSQL 18.7 in containers without a network:
# tests/expected/NAME.out and .err, tests/prepared/*.want, tests/compat.want, tests/protocol.want
# and tests/fuzz.want. Then `git diff` shows whether they were right.
cd "$(dirname "$0")/../tests"
one() {
    n=expected-$$-$1
    docker run -d --rm --network none --name $n -e POSTGRES_HOST_AUTH_METHOD=trust -v "$PWD:/tests" "${PG_IMAGE:-postgres:18.7}" -c max_prepared_transactions=100 > /dev/null
    for _ in $(seq 120); do docker logs $n 2>&1 | grep -q "init process complete" && docker exec $n psql -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.5; done
    sql() { docker exec -i $n psql -X -U postgres postgres "$@"; }
    # In one stream already in the container, as Docker would mix up two.
    both() { docker exec -i $n bash -c 'psql -X -U postgres postgres -a 2>&1'; }
    case $1 in
        compat) both < compat.sql | sed -E 's/ at character [0-9]+$//; /NOTICE:/d' > compat.want ;;
        protocol) docker exec -u postgres $n perl /tests/protocol.pl /var/run/postgresql 5432 > protocol.want ;;
        prepared) docker exec --user "$(id -u)" $n /tests/prepared.sh --want /var/run/postgresql 5432 ;;
        fuzz) both < fuzz.sql | grep -v '^CONTEXT:  parallel worker$' > fuzz.want ;;  # That line depends on which process failed first.
        *) sql < expected/$1.sql > expected/$1.out 2> >(grep -v 'revoked for column' > expected/$1.err) ;;
    esac
    docker rm -f $n > /dev/null
}
all=(${*:-compat protocol fuzz prepared $(cd expected; ls *.sql | sed 's/\.sql$//')})
# Eight at a time.
for f in "${all[@]}"; do while (( $(jobs -rp | wc -l) >= 8 )); do wait -n; done; one "$f" & done; wait
