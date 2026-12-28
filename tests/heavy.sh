#!/bin/bash
# Statements that are very deep, whose values are very large, or that want more memory than there is (the container has
# 3 GB). Each of them ends with a result or an error, and never the server. Usage: heavy.sh PORT
set -u
export PGHOST=127.0.0.1 PGPORT=$1 PGUSER=postgres PGOPTIONS='-c statement_timeout=100s'; failed=0
run() { psql -d postgres -XAtq 2>&1; }
rep() { perl -e 'print $ARGV[1] x $ARGV[0]' "$1" "$2"; }
# NAME, a pattern for what it says, and the statements from the input.
is() {
    got=$(run | grep -v '^ *$' | cut -c1-200); alive=$(run <<< 'select 1')
    if [[ $alive != 1 ]]; then echo "FAILED: $1 stopped the server"; exit 1; fi
    if grep -qE "$2" <<< "$got"; then echo "ok: $1"; else echo "FAILED: $1 gave $(tail -2 <<< "$got")"; failed=1; fi
}
deep='stack depth limit exceeded|^[0-9]+$'
is 'enum to text' '^a$' <<< "create type one as enum ('a'); create cast (one as text) with inout as implicit; select 'a'::one::text"
is 'casts' "$deep" <<< "select 1$(rep 20000 ::int)"
is 'casts of a column' "$deep" <<< "select a$(rep 5000 ::int::text) from generate_series(1, 1) a"
is 'parentheses' "$deep" <<< "select $(rep 20000 '(')1$(rep 20000 ')')"
is 'not' "$deep|^t$" <<< "select $(rep 20000 'not ')true"
is 'sums' "$deep" <<< "select a$(rep 20000 '+1') from generate_series(1, 1) a"
is 'cases' "$deep" <<< "select $(rep 5000 'case when a = 1 then 1 else ')2$(rep 5000 ' end') from generate_series(1, 1) a"
is 'unions' "$deep" <<< "select count(*) from (select 1$(rep 20000 ' union all select 1')) x"
is 'subqueries' "$deep" <<< "select * from $(rep 3000 '(select * from ')(select 1 a) x$(rep 3000 ') x')"
is 'joins in parentheses' "$deep" <<< "select 1 from $(rep 20000 '(')pg_class$(rep 20000 ')')"
is 'many conditions' '^3$' <<< "select count(*) from generate_series(1, 3) a where a <> 9$(rep 20000 ' and a <> 8')"
is 'views over views' "$deep" < <(echo 'create view v0 as select 1::bigint a;'; for i in $(seq 20); do echo "create view v$i as select a$(rep 4000 +1) a from v$((i-1));"; done; echo 'select a from v20')
is 'functions in functions' "$deep" < <(echo 'create function f0(a bigint) returns bigint language sql immutable as $$ select a $$;'
    for i in $(seq 20); do echo "create function f$i(a bigint) returns bigint language sql immutable as \$\$ select f$((i-1))(a$(rep 3000 +1)) \$\$;"; done; echo 'select f20(a) from generate_series(1, 1) a')
is 'a function that calls itself' "$deep" <<< 'create function me(int) returns int language plpgsql as $$ begin return me($1 + 1); end $$; select me(1)'
is 'nested json' "$deep" <<< "select length((repeat('[', 100000) || repeat(']', 100000))::jsonb::text)"
is 'nested blocks' "$deep|DO" <<< "do \$\$ $(rep 3000 'begin ')null; $(rep 3000 'end; ')\$\$; select 1"
large='invalid memory alloc request size|requested length too large|out of memory|too long|exceeds the maximum|size exceeds|enlarging|Cannot enlarge|limit'
is 'text doubled' "$large" <<< "do \$\$ declare a text := repeat('a', 16); begin loop a := a || a; end loop; end \$\$"
is 'two large texts' "$large" <<< "select length(repeat('a', 600000000) || repeat('a', 600000000))"
is 'lpad' "$large" <<< "select length(lpad('a', 2000000000))"
is 'format' "$large" <<< "select length(format('%2000000000s', 'a'))"
is 'replace' "$large" <<< "select length(replace(repeat('a', 10000000), 'a', repeat('b', 1000)))"
is 'array_fill' "$large" <<< "select array_fill(1, array[100000, 100000])"
is 'string_agg' "$large" <<< "select length(string_agg(repeat('a', 1000000), '')) from generate_series(1, 1500)"
is 'json_agg' "$large" <<< "select length(json_agg(repeat('a', 1000000))::text) from generate_series(1, 1500)"
# Who takes the most is ended, and nobody else.
run <<< "select 'innocent ' || count(*) from generate_series(1, 5000) a, generate_series(1, 8000) b where a <> b" > /tmp/innocent &
is 'more than the memory' 'out of memory' <<< "select count(pg_notify('x', repeat(g::text, 1000))) from generate_series(1, 2000000) g"
is 'many texts' 'out of memory' <<< "select array_length(array_agg(repeat('a', 10000) || i), 1) from generate_series(1, 2000000) i"
wait; grep -q '^innocent 39995000$' /tmp/innocent && echo 'ok: another statement' || { echo "FAILED: another statement gave $(cat /tmp/innocent)"; failed=1; }
[ $failed = 0 ] && echo "heavy: passed"
exit $failed
