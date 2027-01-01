#!/bin/bash
# contrib.sh BINARY [-v] [EXTENSION...]: runs the tests that PostgreSQL has for the extensions that pgrattle knows and
# for installing others from their files, and with `vector` those of pgvector. Run dev/fetch.sh postgres pgvector first.
cd "$(dirname "$0")/.."; b=$1; shift; o=(); while [[ $1 == -* ]]; do o+=("$1"); shift; done; C=run/deps/postgres/contrib; all=()
rm -rf run/out/contrib; mkdir -p run/out/contrib
for e in ${*:-amcheck auto_explain bloom btree_gin btree_gist citext cube dblink dict_int dict_xsyn earthdistance file_fdw fuzzystrmatch hstore intarray isn lo ltree passwordcheck pg_buffercache pg_freespacemap pg_prewarm pg_stat_statements pg_trgm pg_visibility pgcrypto pgstattuple postgres_fdw seg spi tablefunc test_extensions tsm_system_rows tsm_system_time unaccent uuid-ossp xml2}; do
  if [[ $e == vector ]]; then tests=$(cd run/deps/pgvector/test/sql && ls *.sql | sed 's/.sql$//'); else D=$C/$e; [[ $e == test_extensions ]] && D=run/deps/postgres/src/test/modules/$e; tests=$(sed -e ':a' -e '/\\$/N; s/\\\n//; ta' $D/Makefile | sed -n 's/^REGRESS = //p' | sed 's/\$([^)]*)//g'); fi
  for t in $tests; do all+=("$e/$t"); done
  tests/box.sh "$b" bash /pgrattle/tests/inside/contrib.sh $e $tests
done
python3 tests/regress.py "${o[@]}" "${all[@]}"
