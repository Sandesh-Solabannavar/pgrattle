# run.sh NAME: runs the tests of a driver in its image, against the server on port 5432 of this container. Prints what they print.
make() { for d in "$@"; do createdb "$d"; done; }
roles() { psql -qX -c "set password_encryption = 'md5'" -c "create role $1 login password '$2'" -c "set password_encryption = 'scram-sha-256'" -c "create role $3 login password '$2'" -c "create role $4 login password '$2'"; }
# Of what failed, the XML of the Java tests has the names in one form.
failures() { cat "$1"/*.xml | sed -nE 's/.*<testcase name="([^"]*)" classname="([^"]*)".*/\2 \1/; /^org/h; /<(failure|error)/{x; s/^/FAILED test\//p; x}'; }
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
    sequel) make sequel_test; cd /sequel && SEQUEL_POSTGRES_URL='postgres://127.0.0.1/sequel_test?user=postgres' rake spec_postgres ;;
    typeorm) make typeorm; cd /typeorm/packages/typeorm && PATH=$PATH:/typeorm/node_modules/.bin:node_modules/.bin mocha --reporter tap ;;
    mikro-orm) cd /mikro-orm && npx vitest run --project legacy --reporter=tap-flat $(grep -rlE '@mikro-orm/postgresql|PostgreSqlDriver' tests --include='*.test.ts') ;;
    diesel) make diesel_test; cd /diesel/diesel_tests && DATABASE_URL=postgres://postgres:x@localhost/diesel_test PG_DATABASE_URL=postgres://postgres:x@localhost/diesel_test RUST_TEST_THREADS=1 cargo test --offline --no-fail-fast --no-default-features --features postgres ;;
    sqlx)
        make sqlx; cd /sqlx && psql -qX sqlx -f tests/postgres/setup.sql; export DATABASE_URL=postgres://postgres:x@localhost/sqlx
        for t in '' -types -describe -macros -derives -error -test-attr -migrate -query-builder; do cargo test --offline --no-fail-fast --no-default-features --features any,postgres,macros,migrate,_unstable-all-types,runtime-tokio --test postgres$t; done ;;
    peewee) make peewee_test; psql -qX peewee_test -c 'create extension hstore'; cd /peewee && for e in postgres psycopg3; do python runtests.py -e $e -v 2; done ;;
    hibernate)
        psql -qX -c "create role hibernate_orm_test superuser login password 'hibernate_orm_test'"; for k in '' _{1..8}; do createdb -O hibernate_orm_test hibernate_orm_test$k; done
        unset PGHOST PGUSER; cd /hibernate && ./gradlew --offline --no-daemon --continue -Pdb=pgsql :hibernate-core:test
        failures hibernate-core/target/test-results/test ;;
    kysely)
        psql -qX -c "create role kysely superuser login password 'kysely'" -c 'create database kysely_test owner kysely'; socat TCP-LISTEN:5434,fork,reuseaddr,nodelay TCP:127.0.0.1:5432,nodelay &
        cd /kysely && DIALECTS=postgres npx mocha --exit --timeout 15000 --reporter tap 'test/node/dist/**/*.test.js' ;;
    sequelize)
        for e in citext hstore btree_gist uuid-ossp pgcrypto; do psql -qX template1 -c "create extension \"$e\""; done; make sequelize_test
        cd /sequelize/packages/core && DIALECT=postgres SEQ_PG_HOST=127.0.0.1 SEQ_PG_PORT=5432 SEQ_PG_USER=postgres SEQ_PG_PW=x SEQ_PG_DB=sequelize_test yarn mocha --reporter tap 'test/integration/**/*.test.[tj]s' ;;
    drizzle)
        make drizzle; cd /drizzle/integration-tests && for k in PG_CONNECTION_STRING PG_POSTGIS_CONNECTION_STRING PG_VECTOR_CONNECTION_STRING; do export $k=postgres://postgres:x@127.0.0.1:5432/drizzle; done
        npx vitest run --no-file-parallelism --reporter=tap-flat tests/pg/{node-postgres,postgres-js,pg-custom,pg-proxy}.test.ts tests/relational/pg.test.ts tests/relational/pg.postgresjs.test.ts tests/replicas/postgres.test.ts ;;
    postgraphile)
        cd /postgraphile && ./scripts/pretest > /dev/null 2>&1; export CI=1 NODE_ENV=test GRAPHILE_ENV=test TEST_DATABASE_URL=postgres://graphilecrystaltest:test@127.0.0.1:5432/graphilecrystaltest
        for d in grafast/dataplan-pg graphile-build/graphile-build-pg graphile-build/graphile-utils postgraphile/postgraphile; do (cd $d && npx jest --ci --verbose -w 2); done ;;
    bun) make test; unset PGHOST PGUSER; cd /bun/internal/dbtest && PG='postgres://postgres:x@127.0.0.1:5432/test?sslmode=disable' ./dbtest.test -test.v ;;
    doctrine-orm) make doctrine_tests; cd /orm && for d in pdo_pgsql pgsql; do php -d memory_limit=-1 vendor/bin/phpunit -c ci/github/phpunit/$d.xml --colors=never --no-progress; done ;;
    tortoise) cd /tortoise && for d in asyncpg psycopg; do TORTOISE_TEST_DB="$d://postgres:x@127.0.0.1:5432/test_{}" python -m pytest tests -q -n 2 --tb=short -m 'not benchmark' -p no:cacheprovider; done ;;
    piccolo) make piccolo; cd /piccolo && PICCOLO_CONF=tests.postgres_conf PG_HOST=127.0.0.1 PG_USER=postgres venv/bin/python -m pytest tests -q --tb=short -p no:cacheprovider ;;
    sea-orm)
        export DATABASE_URL=postgres://postgres:x@127.0.0.1; cd /sea-orm && cargo test --offline --no-fail-fast --test '*' --features tests-features,sqlx-postgres,runtime-tokio-native-tls -- --test-threads=1
        cargo test --offline --no-fail-fast --manifest-path sea-orm-migration/Cargo.toml --test '*' --features sqlx-postgres,runtime-tokio-native-tls -- --test-threads=1 ;;
    pgjdbc)
        psql -qX -c "create user test password 'test'"; createdb -O test test; createdb -O test test_2; psql -qX test -c 'create extension hstore'
        unset PGHOST PGUSER; cd /pgjdbc && ./gradlew --no-daemon --offline --continue :postgresql:test
        failures pgjdbc/build/test-results/test ;;
esac 2>&1
