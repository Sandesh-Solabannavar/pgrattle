#!/bin/bash
# regress.sh TEST...: runs PostgreSQL's regression tests one after another, as pg_regress does,
# after those that make what the others need. ../regress.sh runs this in the container.
R=/postgres/src/test/regress; O=/out/regress; export PG_ABS_SRCDIR=$R PG_LIBDIR=/none PG_DLSUFFIX=.so PG_ABS_BUILDDIR=/tmp
export PGOPTIONS="-c intervalstyle=postgres_verbose" PGTZ=America/Los_Angeles PGDATESTYLE="Postgres, MDY" LC_MESSAGES=C
mkdir /tmp/d /tmp/results; ulimit -c 0; needs="test_setup create_misc create_table create_index create_view"; log=$(mktemp $O/log.XXXX)
# After a crash it is there already.
make() { createdb -h 127.0.0.1 -p 5504 -U postgres -T template0 regression 2> /dev/null; }
up() { /server -D /tmp/d -p 5504 2>> $log & for i in $(seq 100); do psql -h 127.0.0.1 -p 5504 -U postgres -c 'select 1' > /dev/null 2>&1 && { make; return; }; sleep .05; done; echo "it does not start"; tail -n 3 $log; rm -rf /tmp/d; mkdir /tmp/d; }
one() {
  s=$(date +%s%N)
  timeout ${T:-9} psql -X -a -q -h 127.0.0.1 -p 5504 -U postgres -d regression -v HIDE_TABLEAM=on -v HIDE_TOAST_COMPRESSION=on < $R/sql/$1.sql > $2 2>&1; r=$?
  e=$(( ($(date +%s%N) - s) / 1000000 ))
  [[ $r == 124 ]] && echo "$1: stopped after $e ms"
  kill -0 %% 2>/dev/null || { echo "$1: $(tail -n 1 $log)"; up; }
}
# One test needs the system to have this locale, which the image can make.
[[ " $* " == *" collate.linux.utf8 "* ]] && mkdir /tmp/locales && localedef -i tr_TR -f UTF-8 /tmp/locales/tr_TR && export LOCPATH=/tmp/locales
up 2>/dev/null
for t in $needs; do one $t /tmp/results/$t.out; [[ -n $FIRST ]] && cp /tmp/results/$t.out $O/; done 2>/dev/null
declare -A before=([geometry]="point lseg line box path polygon circle" [horology]="date time timetz timestamp timestamptz interval"
  [amutils]="geometry create_index_spgist hash_index brin" [aggregates]=create_aggregate [psql]=create_am [event_trigger]=create_am [multirangetypes]=rangetypes)
ran=" $needs "
# Runs a test after those it depends on. One that isn't among the wanted ones leaves no result.
with() {
  [[ $ran == *" $1 "* ]] && return; ran+="$1 "
  for d in ${before[$1]}; do with $d; done
  if [[ " $all " == *" $1 "* ]]; then one $1 $O/$1.out; else one $1 /tmp/results/$1.out; fi
}
all="$*"; for t in $all; do with $t; done 2>/dev/null
exit 0
