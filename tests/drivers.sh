#!/bin/bash
# drivers.sh BINARY [NAME]...: runs the tests that drivers and frameworks have of their own, with PostgreSQL 18.7 and then with the
# server, and prints which fail only with the server. Many need more than is here, such as TLS with certain keys, and fail
# with both. run/out/drivers has what they print. The images take 45 GB. Only building them needs a network.
cd "$(dirname "$0")/.."; bin=$1; shift; o=run/out/drivers; mkdir -p $o; n=drivers-$$; bad=0
clean() { docker rm -fv $n-db $n; docker volume rm $n; }
trap 'clean > /dev/null 2>&1' EXIT
all=(${*:-django sqlalchemy psycopg asyncpg pgx pq node-postgres postgres.js knex rust-postgres rails pgjdbc npgsql postgrex ecto laravel efcore gorm dbal sequel typeorm mikro-orm diesel sqlx peewee hibernate kysely sequelize drizzle postgraphile bun doctrine-orm tortoise piccolo sea-orm})
declare -A image=([django]=python [sqlalchemy]=python [psycopg]=python [asyncpg]=python [pgx]=go [pq]=go [node-postgres]=js [postgres.js]=js [knex]=js [rust-postgres]=rust [rails]=ruby [pgjdbc]=java [npgsql]=net [postgrex]=elixir [ecto]=elixir [laravel]=php [efcore]=net [gorm]=go [dbal]=php [sequel]=ruby2 [typeorm]=js2 [mikro-orm]=js2 [diesel]=rust2 [sqlx]=rust2 [peewee]=python2 [hibernate]=java2 [kysely]=js3 [sequelize]=js3 [drizzle]=js3 [postgraphile]=js4 [bun]=go2 [doctrine-orm]=php2 [tortoise]=python3 [piccolo]=python3 [sea-orm]=rust3)
settings="listen_addresses=* max_connections=200 fsync=off wal_level=logical max_prepared_transactions=20 unix_socket_directories=/tmp ssl=on"
# Users that are asked for a password, by their names in the tests.
logins='local all all trust\nhost replication all all trust\nhost all pgx_md5,md5_user,postgres_js_test_md5,npgsql_tests,postgrex_md5_pw all md5\nhostssl all npgsql_tests_ssl all md5\nhostnossl all npgsql_tests_nossl all md5\nhost all npgsql_tests_ssl,npgsql_tests_nossl all reject\nhost all pgx_pw,pass_user,postgrex_cleartext_pw all password\nhost all pgx_scram,scram_user,scram_test,scram_unicode_test,postgres_js_test_scram,npgsql_tests_scram,postgrex_scram_pw all scram-sha-256\nhost all all all trust'
run() {
    clean > /dev/null 2>&1; init="initdb -A trust /tmp/d"; server=postgres
    [[ $2 == pgrattle ]] && init="/server init -A trust /tmp/d" server=/server
    docker run -d --init --name $n-db --network none --add-host db:127.0.0.1 --user postgres --memory 4g -v $n:/tmp -v "$(realpath "$bin"):/server:ro" --entrypoint bash "${PG_IMAGE:-postgres:18.7}" -c "$init > /dev/null && openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=localhost -keyout /tmp/d/server.key -out /tmp/d/server.crt 2> /dev/null && printf '$logins\n' > /tmp/d/pg_hba.conf && exec $server -D /tmp/d $(printf -- '-c %s ' $settings | sed 's/\*/"*"/')" > /dev/null
    for _ in $(seq 100); do docker exec $n-db psql -X -h 127.0.0.1 -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep 0.3; done
    # Some tests want several servers. They get one with several ports.
    docker run --rm --init --name $n --network container:$n-db -v $n:/tmp -v "$PWD/tests/drivers/run.sh:/run.sh:ro" -e PGHOST=127.0.0.1 -e PGUSER=postgres "pgrattle-drivers-${image[$1]}" \
        bash -c 'command -v socat > /dev/null && for p in 5433 25432 25433; do socat TCP-LISTEN:$p,fork,reuseaddr,nodelay TCP:127.0.0.1:5432,nodelay & done; exec timeout '"${T:-3600}"' bash /run.sh '"$1" > "$o/$1.part" 2>&1; mv "$o/$1.part" "$o/$1.$2"
    docker logs $n-db > "$o/$1.$2.log" 2>&1
}
# The names of the tests that failed, in the forms of all these tools. Those of SQLAlchemy have the server's version in them.
failed() {
    { sed -nE 's/^(FAILED|ERROR) (tests?\/.*)/\2/p; s/^(ERROR|FAIL): (.*\))$/\2/p; s/^ *--- FAIL: ([^ ]*).*/\1/p; s/^not ok [0-9]+ (.*)/\1/p; s/^⛔️ (.*) at .*/\1/p; s/^test (.*) \.\.\. FAILED$/\1/p; s/^ *[0-9]+\) (test .*\)|[A-Za-z0-9_\\]+::.*)$/\1/p; s/^ *Failed (.*) \[.*\]$/\1/p; s/^failed (.*) \([0-9][0-9a-z .]*\)$/\1/p; s/^FAIL (.*\.[a-z]+)( \(.*)?$/\1/p' "$1" | sed -E 's/ # time=.*//; s/ - .*//; s/ \[<object.*//; s/18_[0-9]/18/; s/\$\$Lambda.*//'
      grep -aE -A1 '^( *[0-9]+\) )?(Error|Failure):$' "$1" | grep -aE '#' | sed -E 's/( \[.*)?:?$//'; } | sort -u
}
# How many tests ran, by the sums that the tools print or by counting.
count() {
    perl -ne '$n += $1 if /^Ran (\d+) tests/ or /^(\d+) runs, / or /^(\d+) tests completed/ or / \d+ of (\d+) failed$/ or /^(?:\d+ doctests?, )?(\d+) tests, \d+ failures?/ or /^Tests: (\d+), / or /^Tests: .* (\d+) total$/ or /^OK \((\d+) tests/ or /^Total tests: (\d+)/ or /^  total: (\d+)$/; if (/^[= ]*(?=\d+ (failed|passed)).* in [\d.]+/ or /^test result/) { $n += $1 while /(\d+) (?:passed|failed)/g } $n++ if /^(?:not )?ok \d+ / or /^ *--- (?:PASS|FAIL)/; END { print $n // 0 }' "$1"
}
for i in $(printf '%s\n' "${all[@]}" | while read -r a; do echo "${image[$a]:-none}"; done | sort -u); do
    docker build -q -t pgrattle-drivers-$i -f tests/drivers/$i.Dockerfile tests/drivers > /dev/null || exit 1
done
for a in "${all[@]}"; do
    # What PostgreSQL gave is kept, as it takes as long, until these scripts change.
    [[ -s $o/$a.postgres && $o/$a.postgres -nt tests/drivers.sh && $o/$a.postgres -nt tests/drivers/run.sh ]] || run $a postgres
    run $a pgrattle
    only=$(comm -13 <(failed $o/$a.postgres) <(failed $o/$a.pgrattle)); both=$(failed $o/$a.postgres | wc -l)
    echo "$a: $(count $o/$a.pgrattle) tests ran, $(count $o/$a.postgres) with PostgreSQL, where $both fail. $(grep -c . <<< "$only") fail only with pgrattle."
    (($(count $o/$a.pgrattle) && $(count $o/$a.pgrattle) >= $(count $o/$a.postgres))) || bad=1
    [[ -z $only ]] || { bad=1; sed 's/^/    /' <<< "$only"; }
done
exit $bad
