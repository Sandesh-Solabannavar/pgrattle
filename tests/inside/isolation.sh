#!/bin/bash
# isolation.sh TEST...: runs some of PostgreSQL's tests of concurrent sessions on a new server. ../isolation.sh runs this in the container.
O=/out/isolation; export PGTZ=America/Los_Angeles PGDATESTYLE="Postgres, MDY" LC_MESSAGES=C PGOPTIONS="-c intervalstyle=postgres_verbose" PG_TEST_TIMEOUT_DEFAULT=${T:-10}
start() {
    rm -rf /tmp/d; /server -D /tmp/d -p 5504 -m 256 -c max_prepared_transactions=10 2>> $O/$1.log & server=$!
    for _ in $(seq 100); do psql -h 127.0.0.1 -p 5504 -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep .05; done
    createdb -h 127.0.0.1 -p 5504 -U postgres isolation_regression
}
start "$1"
for t in "$@"; do
    PGAPPNAME=isolation/$t timeout $((${T:-10} * 6)) /usr/lib/postgresql/18/lib/pgxs/src/test/isolation/isolationtester \
        "host=127.0.0.1 port=5504 user=postgres dbname=isolation_regression" < /postgres/src/test/isolation/specs/$t.spec > $O/$t.out 2>&1
    kill -0 $server 2> /dev/null || { echo "$t: the server ended: $(tail -n 1 $O/$1.log)"; start "$1"; }
done
exit 0
