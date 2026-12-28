#!/bin/bash
# apps.sh BINARY|postgres [APP]...: starts applications with an empty database, one after the other, and waits until each has made its tables
# and answers a request. With `postgres` it uses PostgreSQL 18.7 instead. The images take 37 GB, and nothing here has a network but Docker's download of them.
# T is after how many seconds an application is given up.
cd "$(dirname "$0")/.."; bin=$1; shift; net=apps-$$; o=run/out/apps; mkdir -p $o; failed=0
apps=${*:-miniflux gitea grafana n8n postgrest directus mattermost hasura metabase keycloak odoo nextcloud umami listmonk vikunja wiki kong synapse temporal sonarqube authentik nocodb zitadel langfuse prefect airflow mastodon paperless}
clean() { docker rm -fv $net-app $net-db; docker network rm $net; }
trap 'clean > /dev/null 2>&1' EXIT
app() { docker run -d --name $net-app --network $net --network-alias app --memory 3g "$@" > /dev/null; }
sql() { docker exec $net-db psql -X -q -h 127.0.0.1 -U postgres postgres "$@"; }
# The first line of what the application answers.
answer() { docker exec $net-db timeout 5 bash -c "exec 3<> /dev/tcp/app/$1; printf 'GET $2 HTTP/1.0\r\nHost: localhost\r\n\r\n' >&3; head -n1 <&3" 2> /dev/null; }
one() {
    # Without --init, a request that runs out of time ends as a child of PostgreSQL, which then restarts.
    docker network create --internal $net > /dev/null; db=(-d --init --name $net-db --network $net --network-alias db)
    if [[ $bin == postgres ]]; then docker run "${db[@]}" -e POSTGRES_HOST_AUTH_METHOD=trust "${PG_IMAGE:-postgres:18.7}" > /dev/null; sleep 5
    else docker run "${db[@]}" --user postgres --memory 2g -v "$(realpath "$bin"):/server:ro" --entrypoint bash "${PG_IMAGE:-postgres:18.7}" -c "/server init -A trust /tmp/d > /dev/null && echo 'host all all all trust' >> /tmp/d/pg_hba.conf && exec /server -D /tmp/d -h '*' -m 256" > /dev/null; fi
    for _ in $(seq 100); do sql -c "select 1" > /dev/null 2>&1 && break; sleep 0.2; done
    sql -c "create role app superuser login password 'app'" -c "create database app owner app"; u=postgres://app:app@db/app
    case $1 in
        miniflux) at="8080 /healthcheck"; app -e DATABASE_URL="$u?sslmode=disable" -e RUN_MIGRATIONS=1 -e LISTEN_ADDR=0.0.0.0:8080 miniflux/miniflux@sha256:7dee4a95e5b8a954f95568d5ac9dac4571e7ff41a4432cbe9d59d5f8e4b0a58a ;;
        gitea) at="3000 /api/healthz"; app --env=GITEA__database__{DB_TYPE=postgres,HOST=db:5432,NAME=app,USER=app,PASSWD=app} -e GITEA__security__INSTALL_LOCK=true gitea/gitea@sha256:619803f3608fee9d3689e7747343f09ca341230a0c32122740802609b097fa3d ;;
        grafana) at="3000 /api/health"; app --env=GF_DATABASE_{TYPE=postgres,HOST=db:5432,NAME=app,USER=app,PASSWORD=app} grafana/grafana@sha256:5733544633c2af3000acf7cb689848aaa9a87f8562d15e3f27b3f0f1341263a7 ;;
        n8n) at="5678 /healthz/readiness"; app -e DB_TYPE=postgresdb --env=DB_POSTGRESDB_{HOST=db,DATABASE=app,USER=app,PASSWORD=app} n8nio/n8n@sha256:159f0a34add1ebc16dfc788997f2c2d7efafc505527ce735564245520df7d7b4 ;;
        postgrest) at="3000 /"; app -e PGRST_DB_URI="$u" -e PGRST_DB_ANON_ROLE=app postgrest/postgrest@sha256:69ce4e101755c94fd8381ba9a1fc69793a1853fb53dc3482a0771da98205dcaa ;;
        directus) at="8055 /server/ping"; app --env=DB_{CLIENT=pg,HOST=db,PORT=5432,DATABASE=app,USER=app,PASSWORD=app} -e SECRET=x -e ADMIN_EMAIL=a@example.com -e ADMIN_PASSWORD=test1234 directus/directus@sha256:6bb943bdbcbce928bde9e58c7c66c93e939f2178b4731eba3e6ca2d1aeae5365 ;;
        mattermost) at="8065 /api/v4/system/ping?get_server_status=true"; app -e MM_SQLSETTINGS_DRIVERNAME=postgres -e MM_SQLSETTINGS_DATASOURCE="$u?sslmode=disable" -e MM_SERVICESETTINGS_SITEURL=http://localhost:8065 mattermost/mattermost-team-edition@sha256:a622768eb335d90f323f1be9358f62eaa642b0483daf25012bf9a9c1e0c7d956 ;;
        hasura) at="8080 /healthz"; app -e HASURA_GRAPHQL_DATABASE_URL="$u" hasura/graphql-engine@sha256:488f3c873b24080cd1c07fae4161bad2329462149f9309cdbdc9724a28b976ee ;;
        metabase) at="3000 /api/health"; app --env=MB_DB_{TYPE=postgres,HOST=db,PORT=5432,DBNAME=app,USER=app,PASS=app} metabase/metabase@sha256:da29289d0ef13444c6e78384812dfc0f3190297e900b4367552970172ad67f9c ;;
        keycloak) at="8080 /realms/master"; app -e KC_DB=postgres --env=KC_DB_{URL=jdbc:postgresql://db/app,USERNAME=app,PASSWORD=app} --env=KC_BOOTSTRAP_ADMIN_{USERNAME=admin,PASSWORD=admin} quay.io/keycloak/keycloak@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165 start-dev ;;
        odoo) at="8069 /web/login"; app -e HOST=db -e USER=app -e PASSWORD=app odoo@sha256:8779f8157ddcc37b84014c94646073f46fd4ad776b7a5d95fc3b0dc73a24a8fa odoo -d odoo -i base,sale --without-demo=False ;;
        nextcloud) at="80 /status.php"; app --entrypoint bash nextcloud@sha256:8c1f902eaa3790823facb734357a6697d606ef483a19a9db2b4999635085cfe1 -c "cd /usr/src/nextcloud && chown -R www-data . && su -s /bin/bash www-data -c 'php occ maintenance:install --database pgsql --database-host db --database-name app --database-user app --database-pass app --admin-user admin --admin-pass test1234Xy && php occ db:add-missing-indices' && php -S 0.0.0.0:80" ;;
        umami) at="3000 /api/heartbeat"; app -e DATABASE_URL="$u" -e DATABASE_TYPE=postgresql -e APP_SECRET=x ghcr.io/umami-software/umami@sha256:3a7d6bc4a873db874c0674fd38cddb2507d416dc7beccacd19e2d196d02222a0 ;;
        listmonk) at="9000 /health"; app -e LISTMONK_app__address=0.0.0.0:9000 --env=LISTMONK_db__{host=db,port=5432,user=app,password=app,database=app,ssl_mode=disable} listmonk/listmonk@sha256:f535d59e14991337a9f2d570273685378ae86b0d7698c3e00da444e3bc205286 sh -c './listmonk --install --idempotent --yes --config "" && ./listmonk --config ""' ;;
        vikunja) at="3456 /api/v1/info"; app --user 0 --env=VIKUNJA_DATABASE_{TYPE=postgres,HOST=db,USER=app,PASSWORD=app,DATABASE=app} -e VIKUNJA_SERVICE_PUBLICURL=http://localhost:3456/ vikunja/vikunja@sha256:16a1048ae97df4a591b5f58e7481445c96a1fbc66bf63c0d76533259612f200a ;;
        wiki) at="3000 /healthz"; app --env=DB_{TYPE=postgres,HOST=db,PORT=5432,USER=app,PASS=app,NAME=app} requarks/wiki@sha256:46ac4884805b0ebb2101659024890f9a280a9d65bc35767585f859698a5f01ad ;;
        kong) at="8001 /status"; app -e KONG_DATABASE=postgres --env=KONG_PG_{HOST=db,USER=app,PASSWORD=app,DATABASE=app} -e KONG_ADMIN_LISTEN=0.0.0.0:8001 kong@sha256:f39e2df1b00f104c8c430f423e6753b669a901da7bb420803524dafdf6594683 sh -c "kong migrations bootstrap && kong start && sleep infinity" ;;
        synapse) at="8008 /health"; app --entrypoint bash -e SYNAPSE_SERVER_NAME=localhost -e SYNAPSE_REPORT_STATS=no matrixdotorg/synapse@sha256:51cd87504ab4e6816d5587f2c75f5a3f7da3af348fa74feaf5003c01906e0d2e -c "mkdir -p /data && chown 991 /data && /start.py generate && cd /data && sed -i 's/name: sqlite3/name: psycopg2\n  allow_unsafe_locale: true/; s|database: /data/homeserver.db|{user: app, password: app, host: db, dbname: app}|' homeserver.yaml && /start.py" ;;
        temporal) at="7243 /api/v1/namespaces"; app -e DB=postgres12 -e DB_PORT=5432 -e POSTGRES_USER=app -e POSTGRES_PWD=app -e POSTGRES_SEEDS=db temporalio/auto-setup@sha256:9be7b8d98f60d00f4f2ff74731c071a17848d8182bbc8429e314a24c94ea105b ;;
        sonarqube) at="9000 /api/server/version"; app -e SONAR_JDBC_URL=jdbc:postgresql://db/app -e SONAR_JDBC_USERNAME=app -e SONAR_JDBC_PASSWORD=app -e SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true sonarqube@sha256:823d10b1fb7b1524c9abd339f13caefbe52a5d1e26f5b3d436099b0aa7e941dc ;;
        authentik) at="9000 /-/health/ready/"; app --env=AUTHENTIK_POSTGRESQL__{HOST=db,NAME=app,USER=app,PASSWORD=app} -e AUTHENTIK_SECRET_KEY=x ghcr.io/goauthentik/server@sha256:4b4f9ae106dbda902b836aa7a79d2f456b8302f090b862f7ad1bf268402730b2 server ;;
        nocodb) at="8080 /api/v1/health"; app -e "NC_DB=pg://db:5432?u=app&p=app&d=app" nocodb/nocodb@sha256:21ad9b7518dce838a8c858a642405b2341f1f795b0ac5f5f98e4c89fbdde9d11 ;;
        zitadel) at="8080 /debug/ready"; app --env=ZITADEL_DATABASE_POSTGRES_{HOST=db,PORT=5432,DATABASE=app,USER_USERNAME=app,USER_PASSWORD=app,USER_SSL_MODE=disable,ADMIN_USERNAME=app,ADMIN_PASSWORD=app,ADMIN_SSL_MODE=disable} -e ZITADEL_EXTERNALSECURE=false ghcr.io/zitadel/zitadel@sha256:4faf6b9c782592d2292f608baa730b9f93d24bba0104d0eb77475e7f6be95323 start-from-init --masterkey MasterkeyNeedsToHave32Characters --tlsMode disabled ;;
        langfuse) at="3000 /api/public/health"; app -e DATABASE_URL="$u" -e NEXTAUTH_SECRET=x -e SALT=x -e NEXTAUTH_URL=http://localhost:3000 langfuse/langfuse@sha256:85c278dcab96c15db94191a5c1664f85aba2d7fb6771a00e99681c902c4b7015 ;;
        prefect) at="4200 /api/health"; app -e PREFECT_API_DATABASE_CONNECTION_URL=postgresql+asyncpg://app:app@db/app prefecthq/prefect@sha256:cb6874b745d3c61b0bcfd6a1d65c6bf7bd1427aaceea203625ce5923ce8a61f8 prefect server start --host 0.0.0.0 ;;
        airflow) at="8080 /api/v2/monitor/health"; app -e AIRFLOW__DATABASE__SQL_ALCHEMY_CONN=postgresql+psycopg2://app:app@db/app -e AIRFLOW__CORE__LOAD_EXAMPLES=true apache/airflow@sha256:027275fd9c9e4a646b4a91e1b2a0cf4cf3bf04b3c6a7f22e7894f1d04ede55f7 standalone ;;
        mastodon) at="3000 /health"; app --env=DB_{HOST=db,NAME=mastodon,USER=app,PASS=app} --env=LOCAL_DOMAIN=localhost --env={SECRET_KEY_BASE,OTP_SECRET,ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY,ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT,ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY}=0123456789abcdef0123456789abcdef ghcr.io/mastodon/mastodon@sha256:43636fa58e4a441c44ad99aa2366de73f970b01517c69f1a32f8664d9067b526 bash -c "bundle exec rails db:create db:migrate && bundle exec puma -C config/puma.rb" ;;
        paperless) at="8000 /"; app --entrypoint bash -e PAPERLESS_DBENGINE=postgresql --env=PAPERLESS_DB{HOST=db,NAME=app,USER=app,PASS=app} -e PAPERLESS_SECRET_KEY=x ghcr.io/paperless-ngx/paperless-ngx@sha256:51992fd0d2b070a52c55b389025ee13d80991f05828f3c07b360e15d6a58b517 -c "cd /usr/src/paperless/src && python3 manage.py migrate && python3 -m http.server 8000" ;;
        *) echo "There is no application $1."; return 1 ;;
    esac || return 1
    s=$SECONDS; while [[ $(answer $at) != *" 200 "* ]]; do
        ((SECONDS - s < ${T:-300})) && [[ $(docker inspect -f '{{.State.Running}}' $net-app) == true ]] || { echo "$1: FAILED, see $o/$1.app and $o/$1.db"; return 1; }
        sleep 1
    done
    # Odoo and Temporal make databases of their own.
    n=$(for d in $(sql -At -c 'select datname from pg_database where datallowconn'); do docker exec $net-db psql -X -qAt -h 127.0.0.1 -U postgres $d -c "select count(*) from pg_tables where schemaname not in ('pg_catalog', 'information_schema')" 2> /dev/null; done | sort -n | tail -n1)
    echo "$1: works after $((SECONDS - s)) s, with $n tables"
}
for a in $apps; do
    one "$a" || failed=1
    docker logs $net-app > "$o/$a.app" 2>&1; docker logs $net-db > "$o/$a.db" 2>&1; clean > /dev/null 2>&1
done
exit $failed
