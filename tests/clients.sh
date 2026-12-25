#!/bin/bash
# clients.sh BINARY: Django, SQLAlchemy, asyncpg, Sequelize, Knex, TypeORM, pg_dump and psql's \d, each used the same way
# with PostgreSQL 18.7 and with pgrattle. It compares which steps work.
cd "$(dirname "$0")/.."; bin=$1; image=pgrattle-clients; failed=0
docker build -q -t $image tests/clients > /dev/null || exit 1
for s in postgres pgrattle; do PG_IMAGE=$image tests/box.sh "$bin" bash /clients/inside.sh $s & done; wait
for f in run/out/clients/postgres/*.txt; do
    n=$(basename "$f" .txt); g=run/out/clients/pgrattle/$n.txt
    # `ok NAME` or `FAIL NAME` for scripts that have steps, and all of the output for the others.
    show() { if grep -qE '^(ok  |FAIL) ' "$1"; then grep -E '^(ok  |FAIL) ' "$1" | cut -c1-5; else cat "$1"; fi; }
    if d=$(diff <(show "$f") <(show "$g")); then if grep -q '^ok  ' "$g"; then echo "$n: the same as with PostgreSQL, $(grep -c '^ok  ' "$g") steps ok, $(grep -c '^FAIL ' "$g") fail with both"; else echo "$n: the same output as with PostgreSQL, $(wc -l < "$g") lines"; fi; else failed=1; echo "$n: OTHER"; echo "$d" | head -${LINES_MAX:-20}; fi
done
exit $failed
