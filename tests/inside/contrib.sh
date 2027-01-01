#!/bin/bash
# contrib.sh EXTENSION TEST...: runs the regression tests of one of PostgreSQL's extensions on a new server. ../contrib.sh runs this in the container.
ext=$1; shift; O=/out/contrib/$ext; mkdir -p $O; export PGTZ=America/Los_Angeles PGDATESTYLE="Postgres, MDY" LC_MESSAGES=C PGOPTIONS="-c intervalstyle=postgres_verbose"
if [[ $ext == vector ]]; then cp -r /pgvector/test /tmp/vector; mkdir -p /tmp/vector/results; cd /tmp/vector; elif [[ $ext == test_extensions ]]; then cd /postgres/src/test/modules/$ext; else cd /postgres/contrib/$ext; fi; export PG_ABS_SRCDIR=$PWD; more=(); [[ $ext == test_decoding ]] && more=(-c wal_level=logical)
[[ $ext == pg_stat_statements ]] && more=(-c shared_preload_libraries=$ext -c max_prepared_transactions=5)
[[ $ext == test_extensions ]] && { mkdir -p /tmp/files/extension; cp *.control *.sql /tmp/files/extension; more=(-c 'extension_control_path=$system:/tmp/files'); }
/server -D /tmp/d -p 5504 "${more[@]}" 2> $O/log &
for i in $(seq 100); do psql -h 127.0.0.1 -p 5504 -U postgres -c 'select 1' > /dev/null 2>&1 && break; sleep .05; done
createdb -h 127.0.0.1 -p 5504 -U postgres contrib_regression
[[ $ext == vector ]] && psql -q -h 127.0.0.1 -p 5504 -U postgres -d contrib_regression -c "create extension vector"
for t in "$@"; do
  timeout ${T:-20} psql -X -a -q -v HIDE_TABLEAM=on -v HIDE_TOAST_COMPRESSION=on -h 127.0.0.1 -p 5504 -U postgres -d contrib_regression < sql/$t.sql > $O/$t.out 2>&1
  kill -0 %1 2>/dev/null || { echo "$ext/$t: $(tail -n 1 $O/log)"; break; }
done
exit 0
