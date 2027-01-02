#!/bin/bash
# extras.sh EXTENSION...: what ../extras.sh runs in the container.
F=/tmp/files/extension O=/out/extras; mkdir -p $F $O/{want,got}; export PGUSER=postgres PGHOST=127.0.0.1
# Their files as their makefiles put them together.
cp /pgtap/sql/pgtap--*.sql /pgtap/pgtap.control /pg_partman/updates/*.sql /pg_partman/*.control /pgmq/pgmq-extension/sql/pgmq--*.sql /pgmq/pgmq-extension/pgmq.control $F || exit 1
version() { sed -n "s/^default_version *= *'\(.*\)'/\1/p" $F/$1.control; }
v=$(version pgtap); sed -e 's,MODULE_PATHNAME,$libdir/pgtap,g; s,__OS__,linux,g' -e "s,__VERSION__,${v%.*},g" /pgtap/sql/pgtap.sql.in > $F/pgtap--$v.sql
(cd /pg_partman/sql; cat types/*.sql tables/*.sql functions/*.sql procedures/*.sql) > $F/pg_partman--$(version pg_partman).sql
cp /pgmq/pgmq-extension/sql/pgmq.sql $F/pgmq--$(version pgmq).sql
P=$(ls -d /usr/lib/postgresql/*/bin); more=(-c 'extension_control_path=$system:/tmp/files' -c max_locks_per_transaction=512)
$P/initdb -D /tmp/pg -U postgres -A trust > /dev/null 2>&1; $P/postgres -D /tmp/pg -p 5601 -k /tmp "${more[@]}" 2> $O/want.log &
/server -D /tmp/d -p 5602 "${more[@]}" 2> $O/got.log &
for p in 5601 5602; do for _ in $(seq 200); do psql -p $p -c 'select 1' > /dev/null 2>&1 && break; sleep .05; done; done
fresh() { psql -Xq -p $1 -c 'drop database if exists x' -c 'create database x' > /dev/null 2>&1; }
run() { # PORT FOLDER EXTENSION
    case $3 in
        pgtap) fresh $1; psql -Xq -p $1 -d x -c 'create extension pgtap'; cd /pgtap; files=(test/sql/*.sql) ;;
        pg_partman) fresh $1; psql -Xq -p $1 -d x -c 'create extension pgtap' -c 'create schema partman' -c 'create extension pg_partman schema partman'; cd /pg_partman/test
            files=(*.sql test_{pg17plus,no_search_path}/*.sql test_procedure/*.sql) ;;
        pgmq) cd /pgmq/pgmq-extension/test/sql; files=(*.sql) ;;
    esac
    # Times are as long as their fraction of a second, and so is the space psql puts after them.
    for f in "${files[@]}"; do
        [[ $3 == pgmq ]] && fresh $1
        timeout 200 psql -X -a -p $1 -d x -f $f 2>&1 | sed -E 's/[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9:]{8}(\.[0-9]+)?/TIME/g; s/ +\+$/ +/' > "$2/$3.$(basename $f .sql)"
    done
}
for e in $*; do
    # One after the other, as what they make has the day in its name and roles belong to all databases.
    run 5601 $O/want $e & run 5602 $O/got $e & wait %3 %4 2> /dev/null || wait $(jobs -p | tail -2)
    same=0 all=0; list=()
    for f in $O/want/$e.*; do n=$(basename $f); all=$((all + 1)); cmp -s $f $O/got/$n && same=$((same + 1)) || list+=("${n#*.}: $(diff $f $O/got/$n | grep -c '^[<>]') lines"); done
    echo "$e: $same of $all files print the same, $(cat $O/got/$e.* | grep -cE '^ *ok ') checks are ok, with PostgreSQL $(cat $O/want/$e.* | grep -cE '^ *ok ')"
    printf '   differs: %s\n' "${list[@]}" | grep -v ': $'
done
