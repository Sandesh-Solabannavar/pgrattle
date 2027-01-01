\set VERBOSITY terse
create table dept (id int primary key, name varchar(20) not null, budget numeric(12,2));
create table emp (id int primary key, dept_id int, name text, salary numeric(10,2), hired date, boss int, active bool default true, note char(5));
insert into dept values (1,'eng',1000000.50),(2,'ops',50000),(3,'empty',null);
insert into emp (id,dept_id,name,salary,hired,boss,note) values (1,1,'ann',5000,'2020-01-15',null,'a'),(2,1,'bob',4000.255,'2021-02-28',1,'bb'),(3,2,'cat',3000,'2022-12-31',1,null),(4,null,'dan',null,'2020-02-29',3,'abcde');
select * from emp order by id;
select name, salary*12 as yearly, salary/7 from emp order by salary desc nulls last, id;
select d.name, count(*), count(e.salary), sum(e.salary), avg(e.salary), min(e.hired), max(e.name) from emp e join dept d on e.dept_id=d.id group by d.name order by 1;
select d.name, count(e.id) from dept d left join emp e on e.dept_id=d.id group by d.name order by d.name;
select d.name, e.name from dept d left join emp e on e.dept_id=d.id and e.salary > 4500 order by 1,2;
select d.name from dept d left join emp e on e.dept_id=d.id where e.id is null;
select a.name, b.name as boss from emp a left join emp b on a.boss=b.id order by a.id;
select count(*), sum(id), avg(id), min(salary), max(salary) from emp where false;
select dept_id, count(*) from emp group by dept_id having count(*) >= 1 order by dept_id;
select dept_id is null as none, count(*) from emp group by 1 order by 1;
select distinct active from emp;
select count(distinct dept_id), sum(distinct id) from emp;
select id from emp where dept_id in (select id from dept where budget > 60000) order by id;
select id from emp where dept_id not in (select id from dept where name='ops') order by id;
select id from emp where salary > (select avg(salary) from emp);
select exists(select 1 from dept where id=9), exists(select 1 from dept);
select 1/2, 7%3, -7/2, -7%3, 1.0/3, 10/4.0, 2::numeric/3, 5.0*2.50, 1e3, 1.5e-3;
select 1.5::int, 2.5::int, -1.5::int, 2.5::float8::int, 3.5::float8::int, '12'::int, 12::text, 'abc'::varchar(2), 1::bool;
select round(2.345,2), round(-2.5), round(2.5::float8), floor(-1.5), ceil(-1.5), ceil(1.2), abs(-5), sign(-2.5), round(1234.5,-2), mod(7,3);
select null and false, null or true, not null::bool, null = null, null is null, 1 in (2,null), 1 in (1,null), 1 not in (2,3);
select 'abc' like 'a%', 'abc' like '_b_', 'abc' not like 'b%', 'ABC' ilike 'a%';
select upper('aé'), lower('ABC'), length('héllo'), substr('hello',2,3), substring('hello' from 2 for 3), 'a'||'b'||1, replace('aXbX','X','--'), trim('  x '), left('hello',2), right('hello',-2), strpos('hello','ll'), repeat('ab',3);
select coalesce(null,2,3), nullif(1,1), nullif(2,1), greatest(1,5,3), least(4,null,2), case when 1=2 then 'x' else 'y' end, case 3 when 1 then 'one' when 3 then 'three' end;
select date '2024-02-29' + 1, date '2024-03-01' - date '2024-02-01', '2024-01-01 10:00:00'::timestamp, extract(year from date '2024-05-06'), extract(dow from date '2024-05-06'), date_trunc('month', timestamp '2024-05-06 11:12:13');
select extract(epoch from timestamp '2024-01-01 00:00:01.5'), extract(second from timestamp '2024-01-01 00:00:01.5'), '2024-01-01 12:00+02'::timestamptz;
select 0.1::float8+0.2::float8, 1e20::float8, 1e-5::float8, 100000::float8, 1e15::float8, 123456789012345::float8, 'NaN'::float8, 1.0::float8, '-Infinity'::float8;
select 1::float8/3, 2::float8*3, sqrt(2::float8), power(2,10);
select sum(x), avg(x), count(*) from generate_series(1,1000) as g(x);
select x, x*x as sq from generate_series(1,10) x where x%2=0 order by sq desc limit 3 offset 1;
select t.a, t.n from (select x%3 as a, count(*) as n from generate_series(1,10) x group by x%3) t where t.n > 3 order by 1;
select * from (values (1,'a'),(2,'b')) v(n,s) order by n desc;
values (1,2),(3,4);
update emp set salary = salary + 100, name = name || '!' where dept_id = 1;
select id,name,salary from emp order by id;
update emp set id = id + 10 where id > 2;
select id from emp order by id;
delete from emp where id = 14 returning id, name;
insert into emp(id,name) values (20,'zed') returning id, active, hired;
select count(*) from emp;
insert into dept values (1,'dup',1);
insert into dept(id) values (7);
insert into dept values (8,'a name that is far too long',1);
insert into dept values (9,'x',99999999999);
insert into emp(id) values ('abc');
insert into emp(id,active) values (30, 5);
select nope from emp;
select * from nope;
select e.nope from emp e;
select name, count(*) from emp;
select 1/0;
select 2147483647 + 1;
select 9223372036854775807 + 1;
select 'a' + 1;
select name = 1 from emp;
select foo(1);
select id from emp e join dept d on e.dept_id=d.id;
select 'abc'::int;
select '2023-02-30'::date;
selec 1;
select 1 +;
select (select id from dept);
begin; insert into dept values (50,'tx',1); select count(*) from dept; rollback; select count(*) from dept;
begin; insert into dept values (51,'tx',1); commit; select count(*) from dept;
begin; insert into dept values (51,'tx',1); select 1; commit; select count(*) from dept;
begin; create table tmp_t (a int); insert into tmp_t values (1); rollback; select * from tmp_t;
begin; truncate emp; select count(*) from emp; rollback; select count(*) from emp;
begin; drop table emp; rollback; select count(*) from emp;
create table if not exists dept (id int);
create table dept (id int);
drop table if exists nope;
drop table nope;
create table big (a int, b int, c text);
insert into big select x, x%10, 'row '||x from generate_series(1,20000) x;
create index big_b on big(b, a);
create unique index big_a on big(a);
create unique index big_bad on big(b);
select count(*), sum(a) from big where b = 3;
select a from big where b = 3 and a > 19950 order by a;
select a, c from big where a = 777;
select a from big where a between 100 and 103 order by a;
select a from big where a >= 19999 order by a;
select a from big where a < 3 order by a;
select count(*) from big x join big y on x.a = y.a where x.b = 1;
select x.a, y.b from big x join big y on y.a = x.a + 1 where x.a < 4 order by 1;
update big set c = 'new' where a <= 5000;
select count(*) from big where c = 'new';
delete from big where a % 2 = 0;
vacuum big;
select count(*), min(a), max(a) from big;
insert into big select x, 0, 'again' from generate_series(2,20000,2) x;
select b, count(*), min(c), max(c) from big group by b order by b;
select c, count(*) from big group by c order by count(*) desc, c limit 3;
alter table big add primary key (a);
insert into big values (null, 1, 'x');
insert into big values (5, 1, 'x');
create table many (k text, v bigint, primary key (k, v));
insert into many values ('a',1),('a',2),('b',1),('b',9223372036854775807);
insert into many values ('a',2);
select * from many where k = 'a' order by v desc;
select k, sum(v), avg(v) from many group by k order by k;
select * from many where k > 'a' order by k, v;
copy many (v, k) from stdin;
10	c
11	tab\there
12	\\N
\.
select k, v from many where v between 10 and 12 order by v;
create table n (x numeric, f float8, t timestamp);
insert into n values (1.10, 1.5, '2024-01-01'), (1.1, -0.0, '2024-01-01 00:00:00.123456'), (null, null, null), (123456789012345678.123456789, 1e300, '1999-12-31 23:59:59');
select x, count(*) from n group by x order by x;
select x, f, t from n order by f;
select sum(x), avg(x), sum(f), max(t) from n;
select * from n where x = 1.1 order by f;
insert into n(x) values (default), (5) returning *;
select count(*) as "Count Up", 1 as one, 'x' as "select";
drop table n, many, big, emp, dept;
-- Batches: nulls among integer keys, repeated join keys, and a table that is large enough for all threads.
create table wide (id int primary key, a int, b bigint, t text);
insert into wide select i, case when i % 11 = 0 then null else i * 7919 % 201 - 100 end, case when i % 17 = 0 then null else (i % 1003 - 500) * 1000003::bigint end, repeat('xy', 50) || i % 50 from generate_series(1, 90000) i;
create table side (k int, v int);
insert into side select case when i = 9 then null else i % 40 - 20 end, case when i % 5 = 0 then null else i end from generate_series(1, 60) i;
update wide set a = a + 1 where id % 3 = 0;
delete from wide where id % 10 = 4;
begin;
update wide set a = 0 where id < 5000;
rollback;
select count(*), count(a), sum(a), avg(b), min(b), max(a) from wide;
select a % 7 as k, count(*), count(b), sum(b), min(a), max(b) from wide group by a % 7 order by k;
select count(*), sum(x.a), sum(s.v), min(s.v), count(s.v) from wide x join side s on x.a = s.k;
select s.v, count(*), sum(x.id) from wide x join side s on x.a = s.k where x.t like '%y4%' and x.id > 50 group by s.v order by s.v limit 8;
select count(*), sum(n), max(k) from (select b / -1000 as k, count(*) as n from wide group by b / -1000) q where n > 20;
select id, a from wide where b is not null order by a % 10 desc, id limit 5;
select id, a from wide order by a % 10 desc nulls last, id limit 5 offset 2;
select sum(id * 100000) from wide;
select count(*) from wide where 5 / (a + 1) = 1;
select count(*), sum(b) from wide where id between 20000 and 40000 and b % 2 = 0;
drop table wide, side;
create table twice (id int primary key, a int, t text);
insert into twice select i, i % 10, 'x' || i from generate_series(1, 1000) i;
vacuum analyze twice;
select b.t, a.t, b.a from twice a join twice b on b.id = a.id where a.id = 5;
select a.t, b.a from twice a join twice b on b.id = a.id where b.id = 5;
select a.id, b.t from twice a join twice b on b.id = a.id where a.id between 7 and 9 and b.a <> 8 order by 1;
select b.t, a.t, b.a from twice a left join twice b on b.id = a.id left join twice c on c.id = b.id where 5 = c.id;
drop table twice;

-- The types of parameters.
create table typed(a int, b timestamptz, c numeric, v varchar(5), l char(3), w text[]);
prepare t1 as insert into typed select $1, $2, $3 from pg_class limit 1;
prepare t2 as select v from typed where v = any($1) and v in ($2, $3) and $4 in (select l from typed);
prepare t3 as select nullif($1, a), greatest($2, $3), $4::int from typed where a = $4;
prepare t4 as select $1, $2::bigint from typed where a = $2 order by 1;
prepare t5 as insert into typed(a) select distinct $1;
prepare t6 as insert into typed(a, b) select $1, $1;
prepare t7 as select $1 union select 2;
prepare t8 as select * from typed where w = any($1);
select name, parameter_types, result_types from pg_prepared_statements where name ~ '^t[0-9]$' order by name;
deallocate all;
drop table typed;
select pg_typeof(case when true then 'a'::char(3) else 'b'::text end), pg_typeof(case when true then 'b'::text else 'a'::char(3) end);
select coalesce(1, 2.5, 'a'::text);
select * from (values (1), ('a'::text)) s;

-- System columns without a table's name.
create table sysa(a int);
create table sysb(b int);
insert into sysa values (1);
insert into sysb values (1);
select ctid from sysa, sysb;
select ctid from sysa join sysb on a = b;
select sysa.ctid from sysa join sysb on a = b;
drop table sysa, sysb;

-- A row that is locked once can come several times.
create table heads(id int primary key, n int);
create table parts(id int primary key, head int, v int);
insert into heads select i, i from generate_series(1, 5) i;
insert into parts select i, i % 5 + 1, i from generate_series(1, 20) i;
select h.id, p.id from heads h join parts p on p.head = h.id order by h.id, p.id limit 6 for update of h;
select h.id from heads h join parts p on p.head = h.id order by h.id limit 6 for update of h skip locked;
select h.id, c.n from heads h left join parts p on p.id = h.id left join (select head, count(*) n from parts group by 1) c on c.head = h.id order by h.id limit 3 for update of h;
with w as (select 1 as a) select * from w for update of w;
select * from generate_series(1, 2) g for update of g;
drop table heads, parts;

-- Parameters of statements that have no plan of their own.
create table kept(id int primary key, s int);
create procedure adds(a int, inout b text) language sql as $$insert into kept values (a, a) returning s || b$$;
create procedure gives(a int, out b text) language sql as $$select 'z' || a$$;
call adds($1, $2) \bind 5 x \g
call adds(b => $2, a => $1 + 1) \bind 5 x \g
call gives($1, $2) \bind 5 '' \g
call adds($1, $2) \bind 5 \g
begin;
declare c cursor for select id + $1 from kept where id > $2 order by id \bind 10 5 \g
fetch all from c;
commit;
create table copied as select $1 as a, $2 + 1 as b \bind u 3 \g
table copied;
explain (costs off) select * from kept where id = $1 \bind 5 \g
prepare p1(int) as select * from kept where id = $1;
explain (costs off) execute p1(5);
explain (costs off) execute p1($1);
create view shows as select $1::int \bind 1 \g
deallocate all;
drop table kept, copied;
drop procedure adds, gives;

-- An index beside the one that a foreign key uses can go.
create table one(id int primary key);
create table two(a int references one);
create unique index one_more on one(id);
create index one_part on one(id) where id > 1;
drop index one_more, one_part;
drop index one_pkey;
alter table one drop constraint one_pkey;
drop table two, one;
\echo :SQLSTATE
set role nobody_here;
\echo :SQLSTATE

-- Views of temporary tables are temporary too, and a foreign key finds its table by the path.
create temp table passing(a int);
create view passes as select * from passing;
select relpersistence from pg_class where relname = 'passes';
create schema apart;
create table named(id int primary key);
create table apart.named(id1 int references named(id));
create table apart.lone(id int primary key, up int references lone);
set search_path = apart, public;
create table lone(id int primary key, up int references lone);
\d apart.named
\d lone
reset search_path;
drop schema apart cascade;
drop table named;

-- Untyped parameters where any type will do, and in rows and VALUES.
create type loose_t as (a int, b text);
create table loose(x loose_t, d date);
prepare l1 as select concat($1, $2);
prepare l2 as select $1 is null, $1::int;
prepare l3 as select concat($1::int, $1);
execute l3(4);
prepare l4 as insert into loose values (row($1, $2), $3);
execute l4(1, 'b', '2024-01-01');
prepare l5 as select x from loose where x = row($1, $2)::loose_t;
execute l5(1, 'b');
prepare l6 as select count(*) from loose where $1 is null or d = $1;
prepare l7(date) as select count(*) from loose where $1 is null or d = $1;
execute l7(null);
prepare l8 as values ($1), ('x');
execute l8('y');
prepare l9 as select exists(select $1);
execute l9(4);
select name, parameter_types, result_types from pg_prepared_statements where name like 'l_' order by 1;
values ('1') union select 1;
insert into loose(d) values ('2024-01-02') order by 1;
insert into loose(d) values ('2024-01-02'), (null);
select pg_typeof('{1}'::int[]::anyarray), pg_typeof(1::anyelement), pg_typeof(1::"any");
select 1::anyarray;
select position(1 in 2);
select pg_catalog.lower(1, 2);
deallocate all;
drop table loose;
drop type loose_t;
-- What each DISCARD leaves.
create sequence kept_seq;
create temp table kept(a int);
prepare kept as select 1;
set work_mem = '5MB';
select nextval('kept_seq');
discard plans;
execute kept;
discard sequences;
select currval('kept_seq');
table kept;
discard temp;
table kept;
execute kept;
show work_mem;
discard all;
execute kept;
show work_mem;
drop sequence kept_seq;
discard everything;

-- A type and what uses it in one message.
create type together as (a int) \; create function gives_it() returns setof together language sql as 'select 1' \; select * from gives_it();
drop function gives_it;
drop type together;

-- An ordinary role's temporary objects.
create role plain;
set role plain;
create function pg_temp.f() returns int language sql as 'select 1';
select pg_temp.f();
create type pg_temp.ty as enum ('a');
select 'a'::pg_temp.ty;
create view pg_temp.vv as select 2 as two;
table vv;
reset role;
drop owned by plain;
drop role plain;

-- What became of a transaction.
begin;
select pg_current_xact_id()::text as x \gset
select pg_xact_status(:'x'::xid8);
rollback;
select pg_xact_status(:'x'::xid8);
begin;
select pg_current_xact_id()::text as x \gset
commit;
select pg_xact_status(:'x'::xid8);
select pg_xact_status('3');

-- A condition of ON CONFLICT with parameters, and nulls for domains.
create domain filled int not null;
create table chosen(id int, kind text, n filled);
create unique index on chosen(id) where kind = 'x';
insert into chosen values (1, 'x', 1);
prepare choose(text) as insert into chosen values (1, 'x', 2) on conflict (id) where kind = $1 do update set n = excluded.n returning *;
execute choose('x');
execute choose('y');
insert into chosen values (2, 'x', $1) \bind null \g
\unset nothing
insert into chosen values (3, 'x', $1::int) \bind 5 \g
table chosen;
drop table chosen;
drop domain filled;
deallocate all;

-- Strings over several lines, and trailing commas.
select 'a'
  'b' as joined, E'c\t' -- a comment
  'd\t' as escaped, b'1'
  '01' as bits;
select 'a' 'b';
select 1, from pg_class;
create table wrong(a int,);
set transaction_timeout = '5s';
show transaction_timeout;
reset transaction_timeout;
select inet_client_addr() is null = (inet_server_port() is null) as together;

-- What Rails does: a default from the table's own sequence, parents whose defaults differ, a cut name, a note that a
-- foreign key doesn't hold, and aggregates called as if they were columns.
create table counted(id bigserial primary key, x text, y bigint default nextval('counted_id_seq'));
insert into counted(x) values ('a'), ('b');
table counted;
create table first(id bigserial primary key, a text);
create table second(id bigserial primary key, b text);
create table both_of(id bigserial primary key) inherits (first, second);
create table neither(id bigint) inherits (first, second);
insert into both_of(a, b) values ('a', 'b') returning *;
\d both_of
drop table both_of, first, second;
select counted.count from counted;
select id, counted.count from counted group by id order by counted.count, id;
select (counted).count from counted;
select counted.absent from counted;
alter table counted add r bigint constraint leads references counted;
update pg_constraint set convalidated = false where conname = 'leads';
select convalidated from pg_constraint where conname = 'leads';
alter table counted validate constraint leads;
select convalidated from pg_constraint where conname = 'leads';
alter table counted rename to a2345678901234567890123456789012345678901234567890123456789012345;
select length('"a2345678901234567890123456789012345678901234567890123456789012345"'::regclass::text);
alter table a2345678901234567890123456789012345678901234567890123456789012345 rename to counted;
explain (costs "off") select id + 1 from counted where id = 1 and r = '2';
explain (costs "off") select from counted where id = 1::bigint;
explain (costs off) select from counted where id = null;
explain (generic_plan "TRUE", costs off) select from counted where id = $1;
drop table counted;
-- What Java's driver does: names of zones and styles of dates as people write them, functions that are called as if they
-- were procedures, the names of arrays beside other types, comments moved by hand, and patterns that end in a backslash.
set timezone = 'gmt-3';
show timezone;
set timezone = 'europe/paris';
show timezone;
set timezone = '<abc>-3';
show timezone;
set timezone = 'foo-3';
show timezone;
reset timezone;
set datestyle = 'PostgreSQL';
show datestyle;
set datestyle = 'usa';
show datestyle;
set datestyle = 'iso, german';
set datestyle = 'dmy, mdy';
reset datestyle;
create function sum_of(a int, b int) returns int language sql as 'select a + b';
create function twice(a inout int, b out int) language plpgsql as 'begin b := a; end';
create function many(a int, variadic b int[]) returns int language sql as 'select 1';
create procedure swaps(a inout int, b inout int) language plpgsql as 'begin b := a; a := 1; end';
call sum_of(1, 2);
call sum_of(1, 2, 3);
call twice(1, null);
call twice(1);
call many(1, 2, 3);
call many(1);
call abs(1);
call swaps(1);
select swaps(1, 2);
select * from swaps(1, 2);
drop function sum_of, twice, many;
drop procedure swaps;
create type kind as enum ('a');
create type _kind as enum ('b');
select typname, typelem::regtype, typarray::regtype from pg_type where typname like '%\_kind%' or typname = 'kind' order by 1;
select '{a}'::kind[], '{b}'::_kind[], 'b'::_kind;
drop type kind, _kind;
create function noted() returns int language sql as 'select 1';
create table notes(a int);
comment on function noted() is 'moved';
update pg_description set objoid = 'notes'::regclass where objoid = 'noted'::regproc;
select objoid::regclass, classoid::regclass, objsubid, description from pg_description where objoid = 'notes'::regclass;
drop table notes;
drop function noted;
create table ends(t text);
insert into ends values ('a'), ('a\'), ('ab');
select * from ends where t like 'a\\';
select * from ends where t like 'a\';
select * from ends where t like 'b\';
create index on ends(t text_pattern_ops);
set enable_seqscan = off;
set enable_indexonlyscan = off;
set enable_bitmapscan = off;
select * from ends where t like 'a\';
explain (costs off) select * from ends where t like 'ab';
reset enable_seqscan;
reset enable_indexonlyscan;
reset enable_bitmapscan;
drop table ends;
create table pairs(a int, b int);
create index on pairs(a, b);
insert into pairs select i, i from generate_series(1, 2000) i;
analyze pairs;
explain (costs off) select * from pairs where (a, b) > (null, 5);
explain (costs off) select * from pairs where (a, b) = (5, null);
explain (costs off) select * from pairs where a = null or b = 2;
explain (costs off) select * from pairs where (a = null) is null;
select count(*) from pairs where (a, b) > (5, null);
drop table pairs;

-- What the drivers for .NET and Elixir do.
create table nums(a int, b text); create type pair as (x int, y text);
select row(1,'a')::pair::text, (select 1)::text, (select 1 as z)::text, case when true then 1 else 2 end::text, case when true then 1 else a end::text from nums;
insert into nums values (1,'x');
select row(1,'a')::pair::text, (select 1)::text, (select 1 as z)::text, (case when true then 1 else 2 end)::text, (case when true then 1 else a end)::text, (case when true then 1 else a end)::int::text, array[1]::text, array[1]::int[]::text, exists(select 1)::text, coalesce(1,2)::text, coalesce(1,2)::int::text, a::int::text, (array[1,2])[1], (array[1,2])[1]::text, 'a' collate "C", b collate "C", (b collate "C")::varchar, 1::int::text, (values (1)), (values (1))::text, ('{1}'::int[])[1], ((1)::text)::varchar(3), nullif(1,2)::text, greatest(1,2)::text, current_user::text, current_date::text, (row(1,'a')::pair).y, (row(1,'5')::pair).y::int4 from nums where false;
select case when true then 1 else 1::int end, case when true then 1 else (select 1) end, case when true then 1 else (select 1 q) end, case when true then 1 else case when true then 1 end end, not true, a is null, -a, (a), (a)::text, cast(a as int8), int8 '1', date '2024-01-01', interval '1 day', extract(year from now()) > 2023, substring('a' from 1), position('a' in 'b'), overlay('a' placing 'b' from 1), trim('a'), xmlelement(name a), a = any(array[1]), a in (1), b like 'x', b || 'x', a between 1 and 2, a is distinct from 1, grouping(a) from nums group by a, b;
show ssl_renegotiation_limit; set ssl_renegotiation_limit=1; set ssl_renegotiation_limit=0; select count(*) from pg_settings where name like 'ssl_ren%';
select format('select %s', string_agg('1', ',')) from generate_series(1,1665) having false;
do $$ begin execute format('select %s', (select string_agg('1', ',') from generate_series(1,1665))); end $$;
do $$ begin execute format('select %s', (select string_agg('1', ',') from generate_series(1,1664))); end $$;
create type tt;
create function tt_in(cstring) returns tt as 'textin' language internal immutable strict;
create function tt_out(tt) returns cstring as 'textout' language internal immutable strict;
create function tt_recv(internal) returns tt as 'textrecv' language internal immutable strict;
create function tt_send(tt) returns bytea as 'textsend' language internal immutable strict;
create type tt (internallength=variable, input=tt_in, output=tt_out, receive=tt_recv, send=tt_send, alignment=int4);
select 'a'::tt;
create cast (tt as text) with inout as implicit;
select 1;
select 'a'::tt;
select 'a'::tt::text;
select length('abc'::tt);
select 'a'::tt || 'b';
select 'a'::tt = 'a';
create cast (varchar as tt) with inout as assignment;
create table ttt(a tt); insert into ttt values ('x'), ('yy'); select a, length(a), upper(a), a::varchar from ttt order by a::text;
select typname from pg_type where typname = 'tt';
create type mood as enum ('sad','ok'); create cast (mood as text) with inout as implicit; select 'ok'::mood::text, upper('ok'::mood), 'ok'::mood || 'x';
create cast (int as mood) with inout; create type duo as (a int, b text); create cast (duo as text) with inout as assignment; select row(1,'a')::duo::text, (row(1,'a')::duo)::varchar;
create domain dm as text; create cast (mood as varchar) with inout; select 'sad'::mood::varchar;
create type ra as range(subtype=int); create cast (ra as text) with inout as implicit; select '[1,3)'::ra::text, length('[1,3)'::ra);
select numeric(5,2) '1.239', decimal(5,1) '1.25', dec(4) '1.5', numeric '1.5';
select varchar(2) 'abc', char(2) 'abc', character varying(2) 'abc', bit(3) '101', bit varying(2) '10', float(3) '1.25', bpchar(3) 'a' || 'x', nchar(2) 'abc', timestamp(1) '2024-01-01 10:00:00.26', timestamp(1) with time zone '2024-01-01 10:00:00.26+00' at time zone 'UTC', time(1) '10:00:00.26';
create table lens as select array[time(0) '00:00'] a, array[time(0) '00:00', time(3) '00:00'] b, array[1::numeric(5,2), 2] c, array[varchar(5) 'a'] d, array[1::numeric(4,1), 2::numeric(4,1)] e, array[array[1::numeric(4,1)]] f, coalesce(1::numeric(4,1), 2::numeric(4,1)) g, case when true then 1::numeric(4,1) else 2::numeric(4,1) end h, greatest(1::numeric(4,1), 2::numeric(4,1)) i, (array[1::numeric(4,1)])[1] j, (select 1::numeric(4,1)) k, array(select 1::numeric(4,1)) l, nullif(1::numeric(4,1), 2) m, min(1::numeric(4,1)) n, case when true then 1::numeric(4,1) end p, interval(0) '1.24 s' r, array[interval(0) '1.24 s'] s;
\d lens
create view tview as select 1::numeric(4,1) a union all select 2::numeric(4,1); 
\d tview
select array[time(0) '00:00:01.6', time '00:00:01.6'], array[1.26::numeric(4,1), 1.26], array['abc'::varchar(2), 'abcd'], array['a'::char(3), 'b'::char(5)]::text;
select array[array[1.26::numeric(4,1)], array[1.26]];
create table gen(a int primary key, b text, c int); insert into gen select i, 'x'||i, i%10 from generate_series(1,1000) i; create index on gen(c); analyze gen;
prepare p(int,text) as select * from gen where a=$1 and b=$2; prepare q(unknown) as select * from gen where c=$1; prepare z as select 1; prepare i(int) as insert into gen values($1, 'q', $1+1); prepare u as update gen set b=$1 where a=$2;
set plan_cache_mode=force_generic_plan;
explain (costs off, verbose) execute p(1,'a'); explain (costs off) execute q(null); explain (costs off) execute z; explain (costs off, verbose) execute i(3); explain (costs off) execute u('x',2);
explain (costs off) execute p(1);
reset plan_cache_mode; deallocate all; drop table nums, ttt, lens, gen; drop view tview; drop type pair, duo, ra cascade; drop type mood cascade; drop domain dm; drop type tt cascade;
-- Conditions that can't follow one another without parentheses, the limits of values, and the texts of very long ones.
select 1 = 1 = true;
select 1 < 2 < 3;
select true between false and true between false and true;
select 'a' like 'a' like 'b';
select 1 in (1) in (true);
select 1 is distinct from 2 is null;
select 1 in (1) = true, null is null is null, 1 = 1 is true, 1 is not null = true, 1 between 0 and 2 = true, 1 = any(array[1]) = true, 'a' like any(array['a']) = true;
select length(repeat('a', 2000000000));
select length(lpad('a', 2000000000)); select length(rpad('a', 2000000000, 'xy'));
select length(format('%2000000000s', 'a')); select length(format('%99999999999s', 'a')); select length(format('%1000000s', 'a'));
select length(replace(repeat('a', 10000000), 'a', repeat('b', 1000)));
select array_fill(1, array[100000, 100000]);
select length(encode(repeat('a', 600000000)::bytea, 'hex'));
select length(regexp_replace(repeat('ab', 100000), 'a', 'xyz', 'g')), length(regexp_replace(repeat('ab', 100000), 'a', 'xyz', 5)), (select count(*) from regexp_matches(repeat('ab', 100000), 'a(b)', 'g')), (select count(*) from regexp_split_to_table(repeat('ab', 100000), 'b')), array_length(regexp_split_to_array(repeat('ab', 1000), ''), 1);
select regexp_split_to_array('a1b22c', '\d+'), regexp_split_to_array('abc', ''), regexp_split_to_array('', 'x'), regexp_split_to_array('1a1', '1'), regexp_split_to_table('a,b,,c', ',');
create table saved(a int);
do $$ begin for i in 1..3000 loop begin insert into saved values (i); if i % 3 = 0 then raise exception 'no'; end if; exception when others then null; end; end loop; end $$; select count(*), sum(a) from saved;
begin; savepoint s; insert into saved values (-1); savepoint t; insert into saved values (-2); rollback to t; insert into saved values (-3); release s; select count(*) filter (where a < 0), min(a) from saved; rollback; select count(*) from saved;
drop table saved;
