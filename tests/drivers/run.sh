# run.sh NAME: runs the tests of a driver in its image, against the server on port 5432 of this container. Prints what they print.
make() { for d in "$@"; do createdb "$d"; done; }
roles() { psql -qX -c "set password_encryption = 'md5'" -c "create role $1 login password '$2'" -c "set password_encryption = 'scram-sha-256'" -c "create role $3 login password '$2'" -c "create role $4 login password '$2'"; }
case $1 in
    django)
        cat > /django/tests/test_pg.py <<'P'
DATABASES = {k: {"ENGINE": "django.db.backends.postgresql", "NAME": n, "USER": "postgres", "HOST": "db"} for k, n in (("default", "django"), ("other", "django2"))}
SECRET_KEY = "x"
PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
DEFAULT_AUTO_FIELD = "django.db.models.AutoField"
USE_TZ = False
P
        cd /django/tests && python runtests.py --settings=test_pg --parallel 3 --noinput ;;
    sqlalchemy)
        make test; psql -qX test -c 'create schema test_schema' -c 'create schema test_schema_2' -c 'create extension hstore' -c 'create extension citext' -c 'create extension btree_gist'
        cd /sqlalchemy && for d in psycopg2 psycopg asyncpg; do python -m pytest test --dburi postgresql+$d://postgres@db/test --backend-only -n 3 -q -p no:cacheprovider --tb=short --timeout 120; done ;;
    psycopg) make psycopg_test; cd /psycopg && PSYCOPG_TEST_DSN="host=db user=postgres dbname=psycopg_test" python -m pytest tests -q -p no:asyncio --tb=short --timeout 120 --ignore tests/crdb -m "not slow and not mypy" ;;
    asyncpg) mkdir /tmp/t; cp -r /asyncpg/tests /tmp/t; cd /tmp/t && python -m pytest tests -q -p no:asyncio --tb=short --timeout 120 --ignore tests/test__sourcecode.py ;;
    pgx)
        make pgx_test; psql -qX pgx_test -f /pgx/testsetup/postgresql_setup.sql; to="host=127.0.0.1 password=secret dbname=pgx_test"
        export PGX_TEST_DATABASE="$to user=pgx_md5" PGX_TEST_TCP_CONN_STRING="$to user=pgx_md5" PGX_TEST_MD5_PASSWORD_CONN_STRING="$to user=pgx_md5" PGX_TEST_PLAIN_PASSWORD_CONN_STRING="$to user=pgx_pw" PGX_TEST_SCRAM_PASSWORD_CONN_STRING="$to user=pgx_scram channel_binding=disable"
        unset PGHOST PGUSER; cd /pgx && go test -v -p 1 ./... ;;
    pq) createuser -s pqgo; make pqgo; unset PGHOST PGUSER; cd /pq && go test -v -p 1 ./... ;;
    node-postgres)
        make ci_db_test; roles none test4scram scram_test unused; psql -qX -c "create role scram_unicode_test login password U&'IX-\2168'"
        export PGDATABASE=ci_db_test PGTESTNOSSL=true PGPASSWORD=postgres SCRAM_TEST_PGUSER=scram_test SCRAM_TEST_PGPASSWORD=test4scram SCRAM_TEST_PGUSER_UNICODE=scram_unicode_test SCRAM_TEST_PGPASSWORD_UNICODE=$'IX-\xe2\x85\xa8'
        cd /node-postgres/packages/pg
        for how in "" native; do for f in $(find test/integration -name "*-tests.js" | sort); do timeout 60 node $f postgres:// $how > /tmp/o 2>&1 && echo "ok 1 $how $f" || { echo "not ok 1 $how $f"; tail -n 25 /tmp/o; }; done; done
        for p in pg-pool pg-cursor pg-native pg-query-stream; do cd ../$p; [[ $p == pg-query-stream ]] && set -- -r ts-node/register 'test/**/*.ts' || set --; timeout 200 npx mocha --reporter tap "$@"; done ;;
    postgres.js) cd /postgres.js && PGHOST=localhost timeout 500 node --harmony-temporal tests/index.js ;;
    knex)
        psql -qX -c "create role testuser superuser login password 'knextest'"; createdb -O testuser knex_test; unset PGHOST PGUSER; cd /knex
        for d in postgres pgnative; do DB=$d timeout 400 npx mocha --exit --reporter tap --ignore "test/integration2/dialects/*sqlite*" -t 10000 --config test/mocha-integration-config-test.js; done ;;
    rust-postgres)
        roles md5_user password pass_user scram_user; psql -qX -c 'create role ssl_user login' -c 'create extension hstore' -c 'create extension citext' -c 'create extension ltree'
        unset PGHOST PGUSER; cd /rust-postgres && cargo test --offline --all --no-fail-fast ;;
    rails) createuser -s root; createdb -T template0 activerecord_unittest; createdb -T template0 activerecord_unittest2; cd /rails/activerecord && bundle exec rake test:postgresql ;;
    npgsql)
        make npgsql_tests; psql -qX -c "set password_encryption = 'md5'" -c "create role npgsql_tests superuser login password 'npgsql_tests'" -c "create role npgsql_tests_ssl superuser login password 'npgsql_tests_ssl'" -c "create role npgsql_tests_nossl superuser login password 'npgsql_tests_nossl'" -c "set password_encryption = 'scram-sha-256'" -c "create role npgsql_tests_scram superuser login password 'npgsql_tests_scram'"
        psql -qX -c "alter system set logical_decoding_work_mem = '64kB'" -c "alter system set wal_sender_timeout = '3s'" -c "alter system set synchronous_standby_names = 'npgsql_test_sync_standby'" -c "alter system set synchronous_commit = local" -c 'select pg_reload_conf()'
        unset PGHOST PGUSER; cd /npgsql && dotnet test -c Release --no-build test/Npgsql.Tests --logger "console;verbosity=normal" --blame-hang-timeout 60s ;;
    efcore) unset PGHOST PGUSER; cd /efcore/test/EFCore.PG.FunctionalTests/bin/Release/net11.0 && Test__Npgsql__DefaultConnection='Server=127.0.0.1;Username=postgres;Password=password' dotnet exec Npgsql.EntityFrameworkCore.PostgreSQL.FunctionalTests.dll ;;
    gorm) make gorm; cd /gorm/tests && GORM_DIALECT=postgres GORM_DSN='host=127.0.0.1 user=postgres dbname=gorm sslmode=disable TimeZone=Asia/Shanghai' ./gorm.test -test.v ;;
    dbal) make doctrine_tests; cd /dbal && for d in pdo_pgsql pgsql; do vendor/bin/phpunit -c ci/github/phpunit/$d.xml --colors=never --no-progress; done ;;
    postgrex) make postgrex_test; cd /postgrex && mix test --no-deps-check ;;
    ecto) cd /ecto_sql && ECTO_ADAPTER=pg POOL_COUNT=1 PG_URL=postgres:postgres@127.0.0.1 mix test --no-deps-check ;;
    laravel) make laravel; cd /laravel && DB_CONNECTION=pgsql DB_HOST=127.0.0.1 DB_USERNAME=postgres DB_PASSWORD=password DB_DATABASE=laravel vendor/bin/phpunit --colors=never --no-progress tests/Integration/Database ;;
    pgjdbc)
        psql -qX -c "create user test password 'test'"; createdb -O test test; createdb -O test test_2; psql -qX test -c 'create extension hstore'
        unset PGHOST PGUSER; cd /pgjdbc && ./gradlew --no-daemon --offline --continue :postgresql:test
        # Of what failed, the XML has the names in one form.
        cat pgjdbc/build/test-results/test/*.xml | sed -nE 's/.*<testcase name="([^"]*)" classname="([^"]*)".*/\2 \1/; /^org/h; /<(failure|error)/{x; s/^/FAILED test\//p; x}' ;;
esac 2>&1
