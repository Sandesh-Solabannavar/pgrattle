#!/bin/bash
# foreign.sh PGRATTLE: postgres_fdw between two servers, and file_fdw.
bin=$(realpath "$1"); d=$(mktemp -d); a=5551; b=5552; failed=0
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
start() { # start NAME PORT
    "$bin" -D "$d/$1" -p $2 -h 127.0.0.1 > /dev/null 2> "$d/$1.log" & eval "pid_$1=$!"
    for _ in $(seq 100); do grep -q ready "$d/$1.log" && return; sleep 0.05; done
    echo "$1 did not start: $(cat "$d/$1.log")"
}
stop() { local p=pid_$1; kill -INT ${!p}; wait ${!p} 2>/dev/null; }
q() { local port=$1; shift; PGCONNECT_TIMEOUT=5 psql -X -w "host=127.0.0.1 port=$port user=${user:-postgres} dbname=postgres" -At "$@" 2>&1; }
is() { # is NAME WANTED GOT
    [[ $3 == "$2" || $3 == $2 ]] || { echo "$1: wanted $2"; echo "  got ${3:0:600}"; failed=1; }
}
start a $a; start b $b
q $a -c "create schema s" -c "create table s.t (id int primary key, name text not null, at timestamptz, n numeric(10,2), tags text[])" \
    -c "insert into s.t select g, 'n' || g, timestamptz '2024-01-01 00:00+00' + g * interval '1 hour', g / 4.0, array['a', g::text] from generate_series(1, 1000) g" \
    -c "create view s.v as select id, name from s.t where id <= 10" -c "create table s.other (k int primary key check (k > 0), v text default 'x')" \
    -c "create table s.parts (a int) partition by list (a)" -c "create table s.parts1 partition of s.parts for values in (1)" \
    -c "create role reader login password 'secret'" -c "grant usage on schema s to reader" -c "grant select on all tables in schema s to reader" > /dev/null
is "set up" "CREATE EXTENSION CREATE SERVER CREATE USER MAPPING" "$(q $b -c "create extension postgres_fdw" -c "create server far foreign data wrapper postgres_fdw options (host '127.0.0.1', port '$a', dbname 'postgres')" \
    -c "create user mapping for postgres server far options (user 'postgres')" | tr '\n' ' ' | sed 's/ $//')"
is "options" '*invalid option "hosts"*Perhaps you meant the option "host"*' "$(q $b -c "create server x foreign data wrapper postgres_fdw options (hosts 'a')")"
is "options" '*"fetch_size" must be an integer value greater than zero*' "$(q $b -c "create server x foreign data wrapper postgres_fdw options (fetch_size '0')")"
is "import" "IMPORT FOREIGN SCHEMA" "$(q $b -c "import foreign schema s from server far into public")"
is "what came" "other parts t v" "$(q $b -c "select string_agg(relname, ' ' order by relname) from pg_class where relkind = 'f'")"
is "its columns" "id|integer|t name|text|t at|timestamp with time zone|f n|numeric(10,2)|f tags|text[]|f" "$(q $b -c "select attname, format_type(atttypid, atttypmod), attnotnull from pg_attribute where attrelid = 't'::regclass and attnum > 0 order by attnum" | tr '\n' ' ' | sed 's/ $//')"
is "some are left out" "v" "$(q $b -c "create schema only_v" -c "import foreign schema s limit to (v) from server far into only_v" -c "select string_agg(relname, ' ') from pg_class where relnamespace = 'only_v'::regnamespace" | tail -n 1)"
is "no such schema" '*schema "none" is not present on foreign server "far"*' "$(q $b -c "import foreign schema none from server far into public")"
# The same questions give the same answers here and there.
same() { is "$1" "$(q $a -c "set search_path = s" -c "$1")" "$(q $b -c "set search_path = public" -c "$1")"; }
same "select * from t order by id"
same "select count(*), sum(n), min(at), max(name) from t"
same "select * from t where id = 7"
same "select * from t where id between 10 and 20 and name <> 'n15' order by id"
same "select id from t where name = 'n77' or id in (3, 5, -1) order by id"
same "select id from t where at > '2024-02-10 12:00+00' and n < 250 order by id"
same "select id from t where at is null or tags[2] = '9'"
same "select id from t where name like 'n99%' order by id"
same "select a.id, b.name from t a join t b on a.id = b.id + 990 order by 1"
same "select id, (select name from v where v.id = t.id) from t where id < 13 order by id"
same "select * from v order by id limit 3 offset 2"
same "select id from t where id = (select max(id) from v)"
same "select name from t where id < 0"
same "table parts"
# Whole joins, groups and orders are done there, with the same answers.
sent() { # sent COUNT QUERY: how many questions it takes, and that they give the same
    is "$2" "$1" "$(q $b -c "explain (verbose, costs off) $2" | grep -c 'Remote SQL')"; same "$2"
}
sent 1 "select a.id, b.name from t a join t b on a.id = b.id + 990 order by 1"
sent 1 "select a.id, o.v from t a left join other o on o.k = a.id where a.id < 5 order by a.id"
sent 1 "select o.k, a.id from other o full join t a on o.k = a.id and a.id < 3 where a.id < 5 or a.id is null order by 2, 1"
sent 1 "select id % 3, count(*), sum(n), max(name) filter (where id > 500) from t where n > 7 group by 1 having count(*) > 5 order by 1"
sent 1 "select id from t where exists (select 1 from v where v.id = t.id - 1) order by id desc limit 3"
sent 1 "select id from t where id in (select id * 2 from v) order by id offset 2"
sent 1 "select count(distinct tags[1]), string_agg(name, '-' order by id desc) from t where id < 9"
sent 1 "select a.id, a.n + b.n from t a join t b using (id) where a.at < '2024-01-01 05:00+00' order by 2 desc nulls last"
sent 1 "select id from t where (name collate \"C\") > 'n998' order by id"
is "a parameter in a join" "8 9" "$(q $b -c "prepare p (int) as select b.id from t a join t b on b.id = a.id + 1 where a.id = \$1; execute p(7); execute p(8)" | grep -v PREPARE | tr '\n' ' ' | sed 's/ $//')"
is "what is asked" '*Foreign Scan on public.t *Filter: (*Remote SQL: SELECT id FROM s.t WHERE ((id > 5))*' "$(q $b -c "explain (verbose, costs off) select id from t where id > 5 and id > random() * 0" | tr '\n' ' ' | tr -s ' ')"
is "a prepared one" "n8 n9" "$(q $b -c "prepare p (int) as select name from t where id = \$1; execute p(8); execute p(9)" | grep -v PREPARE | tr '\n' ' ' | sed 's/ $//')"
is "two cursors at once" "1 1 2 1 2" "$(q $b <<< "begin; declare c cursor for select id from t order by id; declare e cursor for select id from t where id < 4 order by id; fetch c; fetch e; fetch 1 from c; close c; begin; select 1; fetch e;commit" 2>&1 | grep '^[0-9]' | tr '\n' ' ' | sed 's/ $//')"
# Changes, which are one statement there if nothing of them has to be done here.
both() { # both COUNT TABLE CHANGE: how many questions it takes, and that it does and gives the same
    local rest="select md5(string_agg(x::text, '|' order by x::text)) from $2 x"
    is "$3" "$1" "$(q $b -c "explain (verbose, costs off) $3" | grep -c 'Remote SQL: [UD]')"
    is "$3" "$(q $a -c 'set search_path = s' -c begin -c "$3" -c "$rest" | sort)" "$(q $b -c begin -c "$3" -c "$rest" | sed '1i SET' | sort)"
}
q $a -c "create table s.fixed (id int primary key, c char(5), b bit(3), v varchar(4), w char(3)[])" -c "insert into s.fixed select g, 'x' || g, g::bit(3), g, array['a', 'bc'] from generate_series(1, 7) g" > /dev/null
q $b -c "import foreign schema s limit to (fixed) from server far into public" > /dev/null
both 1 t "update t set n = n * 2, name = name || '''\\' where id % 10 = 3 returning id, n, name"
both 1 t "delete from t where at > '2024-01-20 00:00+00'"
both 1 t "delete from t where id < 4 returning t, n + 1"
both 1 t "update t set name = v.name || 'v' from v where v.id = t.id returning t.id, v.name, t.name"
both 1 t "delete from t using v a left join v b on b.id = a.id + 5 where a.id = t.id returning t.id, a.id, b.name"
both 1 t "update t set n = null where exists (select 1 from v where v.id = t.id) returning id"
both 1 fixed "update fixed set c = 'abc', b = '101', v = 'wxyz' where c <> 'x2' returning *"
both 0 fixed "update fixed set w = '{abc,d}' where b <> '011' and w = '{a,bc}' returning *"
both 0 t "update t set n = 5 where random() < 2"
is "a parameter in a change" "7|n7? 8|n8? " "$(q $b -c "begin; prepare p (int, text) as update t set name = name || \$2 where id = \$1 returning id, name; execute p(7, '?'); execute p(8, '?')" -c "rollback" | grep n | tr '\n' ' ')"
is "a change in WITH" "BEGIN 10 990" "$(q $b -c "begin; with gone as (delete from t where id <= 10 returning id) select count(*) from gone" -c "select count(*) from t" -c rollback | grep -v ROLLBACK | tr '\n' ' ' | sed 's/ $//')"
is "insert" "1|x 2|two INSERT 0 2" "$(q $b -c "insert into other values (1, 'x'), (2, 'two') returning *" | tr '\n' ' ' | sed 's/ $//')"
is "update" "2|two! UPDATE 1" "$(q $b -c "update other set v = v || '!' where k = 2 returning *" | tr '\n' ' ' | sed 's/ $//')"
is "the old row too" "2|two!|2|two!! UPDATE 1" "$(q $b -c "update other set v = v || '!' where k = 2 returning old.*, new.*" | tr '\n' ' ' | sed 's/ $//')"
is "seen there" "1|x 2|two!! " "$(q $a -c "select * from s.other order by k" | tr '\n' ' ')"
is "update from a join" "UPDATE 10" "$(q $b -c "update t set name = v.name || 'v' from v where v.id = t.id")"
is "seen there" "10" "$(q $a -c "select count(*) from s.t where name like '%v'")"
is "delete" "DELETE 3" "$(q $b -c "delete from t where id > 997")"
is "their constraint" '*violates check constraint "other_k_check"*Failing row*remote SQL command: INSERT INTO s.other*' "$(q $b -c '\set VERBOSITY verbose' -c "insert into other values (-1)")"
is "their key" '*duplicate key value violates unique constraint "other_pkey"*' "$(q $b -c "insert into other values (1)")"
is "do nothing" "INSERT 0 1" "$(q $b -c "insert into other values (1), (3) on conflict do nothing")"
is "its code" "23505" "$(q $b -c "do \$\$ begin insert into other values (1); exception when unique_violation then raise notice '%', sqlstate; end \$\$" | grep -o '23505')"
is "copy" "COPY 2" "$(printf '10\tten\n11\televen\n' | q $b -c "copy other from stdin")"
is "seen there" "5" "$(q $a -c "select count(*) from s.other")"
# Transactions follow.
is "rolled back" "5" "$(q $b -c "begin; insert into other values (20); rollback" > /dev/null; q $a -c "select count(*) from s.other")"
is "only at the end" "5 6" "$( (echo "begin; insert into other values (21);"; sleep 1; echo "commit;") | q $b > /dev/null & sleep 0.6; q $a -c "select count(*) from s.other" | tr '\n' ' '; wait $!; q $a -c "select count(*) from s.other")"
is "savepoints" "30 32" "$(q $b > /dev/null <<< "begin; insert into other values (30); savepoint x; insert into other values (31); savepoint y; insert into other values (33); rollback to x; insert into other values (32); release x; commit"; q $a -c "select string_agg(k::text, ' ' order by k) from s.other where k >= 30")"
is "blocks in functions" "40 42" "$(q $b -c "do \$\$ begin insert into other values (40); begin insert into other values (41); insert into other values (1); exception when others then null; end; insert into other values (42); end \$\$" > /dev/null; q $a -c "select string_agg(k::text, ' ' order by k) from s.other where k >= 40")"
is "a failed statement" "*current transaction is aborted*ROLLBACK" "$(q $b <<< "begin; insert into other values (50); insert into other values (1); select 1; commit" | tr '\n' ' ' | sed 's/ $//')"
is "nothing of it" "0" "$(q $a -c "select count(*) from s.other where k = 50")"
is "a steady view" "0 0" "$(q $b -c "begin; select count(*) from other where k = 60" -c "select 1" > /dev/null; { echo "begin; select count(*) from other where k = 60;"; sleep 0.8; echo "select count(*) from other where k = 60; commit;"; } | q $b | grep '^[0-9]' | tr '\n' ' ' | sed 's/ $//' & sleep 0.4; q $a -c "insert into s.other values (60)" > /dev/null; wait $!)"
is "not to be prepared" "*cannot PREPARE a transaction that has operated on postgres_fdw foreign tables*" "$(q $b -c "begin; select count(*) from other; prepare transaction 'x'")"
is "for update" "1|x" "$(q $b -c "select * from other where k = 1 for update")"
is "locked there" "*could not obtain lock*" "$( (echo "begin; select * from other where k = 1 for update;"; sleep 1) | q $b > /dev/null & sleep 0.5; q $a -c "select * from s.other where k = 1 for update nowait"; wait $!)"
is "truncate" "TRUNCATE TABLE 0" "$(q $b -c "truncate other" -c "select count(*) from other" | tr '\n' ' ' | sed 's/ $//')"
is "not to be changed" '*foreign table "other" does not allow inserts*' "$(q $b -c "alter foreign table other options (add updatable 'false')" -c "insert into other values (1)")"
q $b -c "alter foreign table other options (drop updatable)" > /dev/null
is "partitions there and here" "1|other|a 2|near|b" "$(q $b -c "create table whole (k int, v text) partition by list (k)" -c "create table near partition of whole for values in (2)" -c "alter table whole attach partition other for values in (1)" \
    -c "insert into whole values (1, 'a'), (2, 'b')" -c "select k, tableoid::regclass, v from whole order by k" | tail -n 2 | tr '\n' ' ' | sed 's/ $//')"
is "a row that stays there" "2|other|a 2|near|b" "$(q $b -c "update whole set k = 2 where k = 1" -c "select k, tableoid::regclass, v from whole order by v" | tail -n 2 | tr '\n' ' ' | sed 's/ $//')"
is "triggers here" "*about to: 1*" "$(q $b -c "create function f() returns trigger language plpgsql as \$\$ begin raise notice 'about to: %', new.k; new.v := 'by f'; return new; end \$\$; create trigger f before insert on other for each row execute function f()" -c "insert into other values (1, 'z')")"
is "what it made" "by f" "$(q $a -c "select v from s.other where k = 1")"
# Users.
q $b -c "create role ann login" -c "grant select on t to ann" -c "grant usage on foreign server far to ann" > /dev/null
is "no mapping" '*user mapping not found for user "ann", server "far"*' "$(user=ann q $b -c "select count(*) from t")"
is "no password" "*password or GSSAPI delegated credentials required*Non-superusers must*" "$(user=ann q $b -c "create user mapping for ann server far options (user 'reader')" -c "select count(*) from t")"
is "a password that nobody asks for" "*Non-superuser cannot connect if the server does not request a password*" "$(user=ann q $b -c "alter user mapping for ann server far options (add password 'secret')" -c "select count(*) from t")"
printf 'host all reader all scram-sha-256\nhost all all all trust\n' > "$d/a/pg_hba.conf"; q $a -c "select pg_reload_conf()" > /dev/null
is "a password" "997" "$(user=ann q $b -c "select count(*) from t")"
is "rights there" "*permission denied for table other*" "$(q $b -c "grant select on other to ann" > /dev/null; q $a -c "revoke select on s.other from reader" > /dev/null; user=ann q $b -c "select * from other")"
is "a wrong password" '*could not connect to server "far"*password authentication failed*' "$(user=ann q $b -c "alter user mapping for ann server far options (set password 'no')" -c "select count(*) from t")"
# Connections.
is "connections" "far|postgres|t|t|1 t 0" "$(q $b <<< "begin; select count(*) from v; select server_name, user_name, valid, used_in_xact, count(*) from postgres_fdw_get_connections() group by 1, 2, 3, 4; commit; select postgres_fdw_disconnect('far'); select count(*) from postgres_fdw_get_connections();" | grep -v '^[A-Z]\|^10$' | tr '\n' ' ' | sed 's/ $//')"
q $a -c "create view s.slow as select pg_sleep(3)::text as x" > /dev/null
is "a cancelled one" "*canceling statement due to statement timeout*" "$(q $b -c "create foreign table slow (x text) server far options (schema_name 's', table_name 'slow')" -c "set statement_timeout = 500" -c "select * from slow")"
(echo "select count(*) from t;"; sleep 1.5; echo "select count(*) from t;"; echo "begin; select count(*) from t;"; sleep 1.5; echo "select count(*) from t; rollback; select count(*) from t;") | q $b > "$d/lost" & asker=$!
sleep 0.6; stop a; start a $a; sleep 1.5; stop a; start a $a; wait $asker
is "a lost server" "997 997 BEGIN 997 *server closed the connection unexpectedly*ROLLBACK 997" "$(tr '\n' ' ' < "$d/lost" | sed 's/ $//')"
kill -STOP $pid_a # It takes connections, and never answers.
is "a silent server can be given up" "SET*canceling statement due to statement timeout" "$(q $b -c "set statement_timeout = 700" -c "select count(*) from t" | tr '\n' ' ' | sed 's/ $//')"
kill -CONT $pid_a; stop a
is "no server" '*could not connect to server "far"*' "$(q $b -c "select count(*) from t")"
# Files.
printf 'id;name\n1;one\n2;"t;wo"\n3;\n' > "$d/f.csv"
is "a file" "1|one| 2|t;wo| 3|| " "$(q $b -c "create extension file_fdw; create server files foreign data wrapper file_fdw; create foreign table f (id int, name text) server files options (filename '$d/f.csv', format 'csv', delimiter ';', header 'true')" -c "select *, null from f where id < 9" | tail -n +4 | tr '\n' ' ')"
is "its size" "*Foreign File: $d/f.csv*Foreign File Size: 26 b*" "$(q $b -c "explain select * from f" | tr '\n' ' ')"
is "a file's rows stay" '*cannot delete from foreign table "f"*' "$(q $b -c "delete from f")"
is "a file for few" "*permission denied to set the \"filename\" option*" "$(q $b -c "grant usage on foreign server files to ann; grant create on schema public to ann" > /dev/null; user=ann q $b -c "create foreign table g (a int) server files options (filename '/etc/passwd')")"
[[ $failed == 0 ]] && echo "foreign: passed" || { echo "foreign: FAILED"; exit 1; }
