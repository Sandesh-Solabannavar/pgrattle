#!/bin/bash
# inside.sh postgres|pgrattle: starts a server and runs all scripts against it. ../clients.sh runs this in the container.
export PYTHONHASHSEED=0 PGHOST=127.0.0.1 PGUSER=postgres PGDATABASE=postgres; o=/out/clients/$1; rm -rf $o; mkdir -p $o
if [[ $1 == postgres ]]; then initdb -D /tmp/data --no-locale -E UTF8 -A trust -U postgres > /dev/null; postgres -D /tmp/data -k /tmp -h 127.0.0.1 2> $o/log & else /server -D /tmp/data -p 5432 2> $o/log & fi
for _ in $(seq 100); do psql -X -c 'select 1' > /dev/null 2>&1 && break; sleep 0.1; done; cd /tmp
for s in django1.py django2.py sa.py seq.js type.js dump.sh; do
    case $s in *.py) timeout 120 python3 /clients/$s ;; *.js) timeout 120 node /clients/$s ;; *) timeout 120 bash /clients/$s ;; esac > $o/$s.txt 2>&1 || echo "ended with $?" >> $o/$s.txt
done
