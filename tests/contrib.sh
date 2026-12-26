#!/bin/bash
# contrib.sh BINARY [-v] [EXTENSION...]: runs the tests that PostgreSQL has for the extensions that pgrattle knows.
# Run dev/fetch.sh postgres first.
cd "$(dirname "$0")/.."; b=$1; shift; o=(); while [[ $1 == -* ]]; do o+=("$1"); shift; done; C=run/deps/postgres/contrib; all=()
rm -rf run/out/contrib; mkdir -p run/out/contrib
for e in ${*:-btree_gin btree_gist citext dblink file_fdw fuzzystrmatch hstore pg_trgm pgcrypto postgres_fdw spi tablefunc unaccent uuid-ossp}; do
  tests=$(sed -e ':a' -e '/\\$/N; s/\\\n//; ta' $C/$e/Makefile | sed -n 's/^REGRESS = //p' | sed 's/\$([^)]*)//g')
  for t in $tests; do all+=("$e/$t"); done
  tests/box.sh "$b" bash /pgrattle/tests/inside/contrib.sh $e $tests
done
python3 tests/regress.py "${o[@]}" "${all[@]}"
