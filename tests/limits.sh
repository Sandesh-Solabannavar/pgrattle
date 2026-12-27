#!/bin/bash
# Sends extreme and broken input, then asks whether the server is still there. Usage: limits.sh PORT
set -u
q() { psql -h 127.0.0.1 -p "$PORT" -U postgres -d postgres -XAtq -c "$1" 2>&1 | head -1; }
PORT=$1; failed=0
is() { got=$(q "$1"); if [[ $got == *"$2"* ]]; then echo "ok: ${1:0:60}"; else echo "FAILED: ${1:0:60} gave $got"; failed=1; fi; }
deep() { printf "%${1}s" | tr ' ' "$2"; }
is "select $(deep 150 '(')1$(deep 150 ')')" 1
is "select $(deep 100000 '(')1" "ERROR"
is "select substr('abc', -9223372036854775807, 9223372036854775807)" ""
is "select right('abc', -2147483648)" ""
is "select left('abc', 2147483647)" abc
is "select date '2000-01-01' + 2147483647" "out of range"
is "select timestamptz '2000-01-01 00:00:00+99999999999999'" "ERROR"
is "select -9223372036854775807 - 2" "out of range"
is "select (-9223372036854775807 - 1) / -1" "out of range"
is "select (-9223372036854775807 - 1) % -1" 0
is "select 1e308::float8 * 10" "out of range"
is "select 'NaN'::float8 = 'NaN'::float8" t
is "select 'Infinity'::float8 - 'Infinity'::float8" NaN
is "select 99999999999999999999999999999999999999 * 10" "999999999999999999999999999999999999990"
is "select 1.5 / 0" "division by zero"
is "select repeat('x', 2147483647)" "ERROR"
is "select 'é' like '_'" t
is "select '$(deep 20000 x)' = ''" f
# Messages that lie about their length, and noise.
for bytes in '\x00\x00\x00\x08\x04\xd2\x16\x2f' '\xff\xff\xff\xff\x00\x00\x00\x00' '\x00\x00\x00\x03' \
    '\x00\x00\x00\x08\x00\x03\x00\x00Q\x7f\xff\xff\xff' '\x00\x00\x00\x08\x00\x03\x00\x00B\x00\x00\x00\x05\x00' \
    '\x00\x00\x00\x08\x00\x03\x00\x00P\x00\x00\x00\x04' '\x00\x00\x00\x08\x00\x03\x00\x00D\x00\x00\x00\x04'; do
    timeout 1 bash -c "exec 3<>/dev/tcp/127.0.0.1/$PORT; printf '$bytes' >&3; cat <&3 >/dev/null" 2>/dev/null
done
head -c 300000 /dev/urandom | timeout 1 bash -c "cat > /dev/tcp/127.0.0.1/$PORT" 2>/dev/null
# A table that is filled and emptied again and again gets no page with too many places for an index.
psql -h 127.0.0.1 -p "$PORT" -U postgres -d postgres -XAtq > /dev/null 2>&1 <<'E'
create table often(id int primary key, v text);
select format(q, g) from generate_series(1, 700) g, (values (1, 'insert into often values (%s, ''x'')'), (2, 'delete from often where id = %s'), (3, 'do $$ begin perform count(*) from often; end $$')) v(i, q) order by g, i \gexec
insert into often values (1, 'y');
vacuum often;
E
is "select 'emptied ' || v from often" "emptied y"
is "select 'still here'" "still here"
[ $failed = 0 ] && echo "limits: passed"
exit $failed
