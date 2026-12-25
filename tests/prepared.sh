#!/bin/bash
# prepared.sh BIN: whether transactions of PREPARE TRANSACTION do what PostgreSQL's do, also after the server was
# killed: once it finds them in its log, once in a base file, and once in both. In the other half of the runs, those
# that were committed are rolled back and the other way round.
# prepared.sh --want HOST PORT: writes what PostgreSQL does, for dev/expected.sh.
cd "$(dirname "$0")/prepared"; ulimit -c 0; set -o pipefail; d=/tmp/prepared; rm -rf $d; mkdir $d
# Rows needn't be in the same places as PostgreSQL's, and neither need the marks below a statement.
q() { psql -X -a -h "$host" -p "$port" -U postgres postgres "$@" 2>&1 | sed -E '/^CONTEXT:  while/d; /^LINE [0-9]+: /d; /^ +\^$/d'; }
# Someone waits for one of them meanwhile, and then changes the row wherever that has gone.
finish() { q -c 'update t set n = n + 1000 where id = 60' > $d/waited & sleep .3; q -v odd="$odd" -v even="$even" -f finish.sql; wait $!; cat $d/waited; }
clear() { q -c 'select 1' -c 'drop database if exists shop' > /dev/null; q -c 'drop schema public cascade' -c 'create schema public' -c 'grant all on schema public to public' -c 'drop owned by joe, ann' -c 'drop role joe, ann' -c 'drop role if exists made_too' > /dev/null; }
ways=("commit rollback" "rollback commit")
if [[ $1 == --want ]]; then
  host=$2 port=$3
  for i in 0 1; do
    read -r odd even <<< "${ways[i]}"
    q -f make.sql > make.want; q -f during.sql > during.want
    { finish; q -f look.sql; } > "$odd.want"; clear
  done
  exit
fi
host=127.0.0.1 port=5522 bad=0
up() { "$bin" -D $d/data -p $port 2>> $d/log & s=$!; for i in $(seq 100); do q -c 'select 1' > /dev/null && return; sleep .1; done; echo "does not start"; tail -3 $d/log; exit 1; }
down() { kill -9 $s; wait $s 2> /dev/null; }
same() { diff "$1" "$2" > $d/diff || { echo "$3, $way: FAILED"; head -20 $d/diff; bad=1; }; }
bin=$1
for way in "${ways[@]}"; do
  read -r odd even <<< "$way"
  for how in running log base both; do
    rm -rf $d/data; up
    if [[ $how == both ]]; then q -c 'create table before as select 1' > /dev/null; (while sleep .02; do q -c checkpoint > /dev/null; done) & c=$!; fi
    q -f make.sql > $d/make
    if [[ $how == both ]]; then kill $c; wait $c 2> /dev/null; q -c 'drop table before' > /dev/null; fi
    [[ $how != base ]] || q -c checkpoint > /dev/null
    [[ $how == running ]] || { down; up; }
    q -f during.sql > $d/during
    [[ $how != base ]] || { down; up; }
    finish > $d/end
    [[ $how == running ]] || { down; up; }
    q -f look.sql >> $d/end
    same make.want $d/make "$how, make"; same during.want $d/during "$how, during"; same $odd.want $d/end "$how, look"
    down
  done
done
[[ $bad == 0 ]] && echo "prepared: passed, $(cat ./*.want | wc -l) lines" || exit 1
