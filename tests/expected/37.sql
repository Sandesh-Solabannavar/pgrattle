
\c postgres
create database k14; \c k14
create function f1(int) returns int language sql immutable as 'select $1';
create function fdef(a int default f1(3)) returns int language sql as 'select $1';
drop function f1(int);
create domain d1 as int check (f1(value) > 0);
drop function f1(int);
create domain d2 as int default f1(3);
drop function f1(int);
create table t1 (a int default f1(1), b int check (f1(b) > 0), c int generated always as (f1(1)) stored);
create index on t1 (f1(a));
create index on t1 (a) where f1(b) > 1;
create table t2 (a int) partition by range (f1(a));
create view v1 as select f1(3);
create materialized view mv1 as select f1(3) as x;
create function trf() returns trigger language plpgsql as 'begin return new; end';
create trigger tr1 before insert on t1 for each row when (f1(new.a) > 0) execute function trf();
create policy p1 on t1 using (f1(a) > 0);
create rule r1 as on insert to t2 where f1(new.a) > 1 do instead nothing;
create aggregate ag1(int) (sfunc = int4pl, stype = int, finalfunc = f1);
create cast (int as d1) with function f1(int);
create operator +% (function = f1, rightarg = int);
create function fatom() returns int begin atomic select f1(3); end;
create statistics st1 on f1(a), b from t1;
drop function f1(int);
drop function trf();
create sequence s1;
create table t3 (a int default nextval('s1'));
create view v2 as select nextval('s1');
create function fseq(a int default nextval('s1')) returns int language sql as 'select $1';
drop sequence s1;
create function fatom2() returns bigint begin atomic select nextval('s1'); end;
drop sequence s1;
create type en as enum ('a','b');
create function fen(a text default 'a'::en::text) returns text language sql as 'select $1';
create domain den as text check (value <> 'a'::en::text);
create table t4 (a text default 'a'::en::text, b text check (b <> 'b'::en::text));
create view v3 as select 'a'::en::text as x;
create table t5 (a int, b en) partition by list (b);
create function fen2() returns text begin atomic select 'a'::en::text; end;
drop type en;
create table t6 (a int primary key, b int unique);
create table t7 (a int references t6, b int references t6(b));
create view v6 as select a, count(*) , b from t6 group by a;
create view v7 as select t6 from t6;
create function fr() returns setof t6 language sql as 'select * from t6';
create function fat6() returns bigint begin atomic select count(b) from t6; end;
alter table t6 drop column b;
alter table t6 drop constraint t6_pkey;
drop table t6;
create publication pb for table t6 (a) where (a > 3);
alter table t6 drop column a;
drop function f1(int) cascade;
drop type en cascade;
drop table t6 cascade;


create collation cc (locale = 'C');
create table t8 (a text collate cc, b text check (b collate cc > 'a'), c text default ('a' collate cc));
create domain dc as text collate cc;
create view v8 as select 'a' collate cc as x;
create index on t8 (b collate cc);
drop collation cc;
create schema sc;
create table sc.a (a int);
create function sc.f() returns int language sql as 'select 1';
create type sc.t as (a int);
create domain sc.d as int;
create operator sc.+ (function = int4pl, leftarg = int, rightarg = int);
create aggregate sc.ag(int) (sfunc = int4pl, stype = int);
create collation sc.c (locale='C');
create text search configuration sc.c (parser = default);
create view v9 as select sc.f(), 1 operator(sc.+) 2 as s, sc.ag(3);
drop schema sc;
drop operator sc.+ (int, int);
drop aggregate sc.ag(int);
drop schema sc cascade;

\c postgres
create database k15; \c k15
create table at1 (a int, b int);
insert into at1 values (1,2);
create function af() returns int begin atomic select b from at1; end;
create function af2(x int default 3) returns int return (select count(*) from at1) + x;
create function af3() returns int begin atomic insert into at1 values (3,4); select count(*) from at1; end;
create schema os;
create table os.at1 (a int, b int);
set search_path = os;
select public.af(), public.af2();
reset search_path;
alter table at1 rename to at9;
select af(), af2();
alter table at9 rename column b to bb;
select af();
select af3();
select prosrc, prosqlbody is null from pg_proc where proname like 'af%';
select pg_get_functiondef('af'::regproc), pg_get_functiondef('af2'::regproc), pg_get_functiondef('af3'::regproc);
alter table at9 drop column bb;
drop table at9;
drop table at9 cascade;

\c postgres
create database k16; \c k16
create table u1 (a int, b int, c int);
create view uv as select a from u1;
create rule ru as on update to uv do instead update u1 set b = 3 where a = old.a;
create rule ri as on insert to uv do instead insert into u1 (a, c) values (new.a, 1);
create function fu() returns void begin atomic update u1 set b = 4 where a = 1; end;
create function fu2() returns void begin atomic update u1 set (b, c) = (4, 5) where a = 1; end;
create function fi() returns void begin atomic insert into u1 (a) values (3); end;
create function fd() returns void begin atomic delete from u1 where c = 3; end;
create function fm() returns void begin atomic merge into u1 using (values (1)) v(x) on a = x when matched then update set b = 2 when not matched then insert (c) values (1); end;
create type ct as (f1 int, f2 text);
create function fc(x ct, int, y int default 3) returns text return x.f2 || (x).f1 || $2 || y;
select fc((1,'a'), 2);
create function fc2(x ct) returns table (a int, b text) begin atomic select x.*; select (fc2.x).f1, x.f2 from u1; end;
select pg_get_functiondef('fc2'::regproc);
create function fp(anyelement) returns int return 1;
create function fz() returns int begin atomic create table zz (a int); select 1; end;
create function fo(out x int, a int) language sql as 'select $1';
select fo(5);
alter function fc rename to fcc;
alter function fc2 rename to fcc2;
select pg_get_functiondef('fcc2'::regproc);
alter type ct rename attribute f1 to f9;
create function inner1(int) returns int return $1 + 1;
create function outer1(a int default inner1(3)) returns int return inner1(a) * 2;
alter function inner1 rename to inner2;
create schema nn;
alter function inner2 set schema nn;
select outer1(), outer1(1), pg_get_functiondef('outer1'::regproc), pg_get_function_arg_default('outer1'::regproc, 1), pg_get_function_sqlbody('outer1'::regproc);
create function dflt(a int default b) returns int return 1;
create function dflt(a int default true) returns int return 1;
create function dflt(a int default sum(1)) returns int return 1;
create function dflt(a anyelement default 3) returns int language sql as 'select 1';
select dflt();
create procedure prc(a int) begin atomic insert into u1 values (a, a, a); insert into u1 values (1,2,3) returning *; end;
select pg_get_functiondef('prc'::regproc);
call prc(4);
select * from u1;
create function frec(n int) returns int language sql as 'select 1';
create or replace function frec(n int) returns int return case when n < 1 then 0 else n + frec(n - 1) end;
select frec(4), pg_get_functiondef('frec'::regproc);
drop function frec;
create function fwin() returns setof int begin atomic with x as (select a from u1 order by 1) select sum(a) over (order by a) from x union all select 1 limit 3; end;
select pg_get_functiondef('fwin'::regproc);

\c postgres
create database k17; \c k17
create sequence s1;
create table t3 (a int default nextval('s1'));
create view v2 as select nextval('s1');
create function fseq(a int default nextval('s1')) returns int language sql as 'select $1';
create function fatom2() returns bigint begin atomic select nextval('s1'); end;
alter sequence s1 rename to s2;
insert into t3 default values returning *;
select * from v2;
select fseq(), fatom2();
drop sequence s2;

\c postgres
create database k18; \c k18
drop role if exists k18a; drop role if exists k18b;
create role k18a; create role k18b;
grant usage on language sql to k18a;
revoke all on language plpgsql from public;
select lanname, lanacl from pg_language order by 1;
select has_language_privilege('k18a','plpgsql','usage'), has_language_privilege('k18a','sql','usage'), has_language_privilege('k18a','c','usage');
set role k18a;
create function k18f() returns int language plpgsql as 'begin return 1; end';
do $$ begin null; end $$;
reset role;
grant usage on language plpgsql to public;
select lanacl from pg_language where lanname='plpgsql';
grant usage on language c to public;
grant select on language sql to public;
grant usage on language nosuch to public;
revoke execute on function pg_catalog.upper(text) from public;
select proacl from pg_proc where oid='upper(text)'::regprocedure;
select has_function_privilege('k18a','upper(text)','execute');
set role k18a; select upper('a'); reset role;
create view k18v as select upper('q'::text) u; grant select on k18v to k18a;
set role k18a; select * from k18v; reset role;
grant execute on function pg_catalog.upper(text) to public;
set role k18a; select upper('a'); reset role;
select has_table_privilege('k18a','pg_authid','select'), has_table_privilege('k18a','pg_class','select'), has_table_privilege('k18a','pg_class','insert');
grant select on pg_authid to k18a;
select has_table_privilege('k18a','pg_authid','select'), has_table_privilege('k18b','pg_authid','select');
set role k18a; select count(*)>1 from pg_authid; reset role;
set role k18b; select count(*)>1 from pg_authid; reset role;
revoke select on pg_authid from k18a;
select relacl from pg_class where relname='pg_authid';
revoke select on pg_roles from public;
set role k18b; select count(*)>1 from pg_roles; reset role;
grant select on pg_roles to public;
set role k18b;
select pg_read_file('postgresql.conf');
select pg_reload_conf();
select lo_import('/etc/passwd');
select pg_ls_dir('.');
select pg_stat_reset();
select lo_create(181818);
reset role;
alter default privileges for role k18b grant select, update on large objects to k18a;
alter default privileges grant select on large objects to k18a;
select lo_create(181819);
select oid, lomacl from pg_largeobject_metadata where oid in (181818,181819) order by 1;
alter default privileges in schema public grant select on large objects to k18a;
set role k18a; select loread(lo_open(181819, x'40000'::int), 10); select loread(lo_open(181818, x'40000'::int), 10); reset role;
select has_largeobject_privilege('k18a',181819,'select'), has_largeobject_privilege('k18a',181819,'update');
select makeaclitem('k18a'::regrole,'k18b'::regrole,'SELECT, INSERT', false), makeaclitem(0,10,'usage',true);
select makeaclitem('k18a'::regrole,'k18b'::regrole,'SELECT, fake', false);
grant execute on function pg_reload_conf() to k18b;
set role k18b; select pg_reload_conf(); reset role;
select proacl from pg_proc where proname='pg_reload_conf';
drop role k18b;
drop owned by k18b;
alter default privileges revoke select on large objects from k18a;
drop role k18b;
drop view k18v; select lo_unlink(181819);
drop owned by k18a; drop role k18a;
select lanname, lanacl from pg_language order by 1;

\c postgres
create database k19; \c k19
drop schema if exists k19 cascade; drop role if exists k19a; drop role if exists k19b; create role k19a; create role k19b;
create schema k19; grant all on schema k19 to k19a;
alter default privileges in schema k19,k19 grant select on tables to public,public;
create table k19.t1(x int);
select has_table_privilege('k19a','k19.t1','select'), relacl from pg_class where relname='t1' and relnamespace='k19'::regnamespace;
select defaclacl from pg_default_acl where defaclnamespace='k19'::regnamespace;
alter default privileges in schema k19 grant insert on tables to k19a;
drop table k19.t1; create table k19.t1(x int);
select has_table_privilege('k19a','k19.t1','select'), has_table_privilege('k19a','k19.t1','insert'), relacl from pg_class where relname='t1' and relnamespace='k19'::regnamespace;
set search_path=k19;
create table f1 (c1 int not null, c2 int, c3 int check (c3<5), primary key(c1));
revoke select on f1 from public;
grant insert, update on f1 to k19a; grant select(c1) on f1 to k19a;
insert into f1 values (1,1,1);
set role k19a;
insert into f1(c1,c2) values(null,null);
insert into f1(c3) values(null);
insert into f1(c2) values(5);
insert into f1 values(5,6,7);
update f1 set c3=10;
update f1 set c1=null;
insert into f1 values(1) on conflict(c1) do update set c3=9;
insert into f1(c1) values(1);
reset role;
create domain dd as int; create type en as enum('a');
grant usage on type _en to k19a;
create function ef(a dd) returns int language sql as 'select 1';
create operator !! (function=ef, rightarg=dd);
select !! 5::dd;
drop operator !! (none, dd);
drop operator !! (none, int);
alter table f1 drop column c2;
select pg_get_acl('pg_class'::regclass, 'f1'::regclass, 0), pg_get_acl('pg_class'::regclass, 'f1'::regclass, 1), pg_get_acl('pg_class'::regclass, 'f1'::regclass, 3);
select pg_get_acl('pg_type'::regclass,'en'::regtype,0), pg_get_acl('pg_proc'::regclass,'ef'::regproc,0), pg_get_acl('pg_namespace'::regclass,'k19'::regnamespace,0),pg_get_acl('pg_class'::regclass,0,0),pg_get_acl(0,0,0);
select pg_get_acl('pg_constraint'::regclass,1,0);
create role "k19""q";
select 'k19"q'::regrole, '"k19""q"'::regrole;
select makeaclitem('"k19""q"'::regrole,'"k19""q"'::regrole,'select',true);
select '""=r*/""'::aclitem;
select 'k19a=r/'::aclitem;
select 'k19a=rq/k19a'::aclitem;
select 'k19a'::aclitem;
select 'group k19a=r/k19b'::aclitem, 'user k19a=r/k19b'::aclitem, '=r/k19b'::aclitem;
select 'foo k19a=r/k19b'::aclitem;
select 'nosuch=r/k19b'::aclitem;
select 'k19a=rr*/k19b'::aclitem, 'k19a=/k19b'::aclitem;
select 'a=,b'::aclitem;
select '"k19""q"=r/"k19""q"'::aclitem;
select lo_create(191919);
set role k19a;
select has_largeobject_privilege(191919,'select');
set lo_compat_privileges=true;
reset role; set lo_compat_privileges=true; set role k19a;
select has_largeobject_privilege(191919,'select');
select loread(lo_open(191919, x'40000'::int), 32);
select lo_unlink(191919);
reset role; reset lo_compat_privileges;
drop schema k19 cascade; drop owned by k19a; drop role k19a, k19b, "k19""q";
insert into wk values(1,2); insert into wk values(1,2,3); insert into wk select 1,2; insert into wk select 1,2,3; insert into wk select 1 union select 2;
insert into wk values(1,2),(3,4); insert into wk select g.* from generate_series(1,2) g;
reset role; drop table wk; drop type wkt; drop role wka;

\c postgres
create database k21; \c k21
drop schema if exists k21 cascade; create schema k21; set search_path=k21;
create table base21(a int, b text); insert into base21 values (3,'c'),(1,'a'),(2,'b');
create function f21(int) returns int immutable language sql as 'select $1+1';
create function g21(int) returns int immutable language plpgsql as 'begin return (select count(*) from base21)+$1; end';
create materialized view m21 as select f21(a) x, b from base21;
create index on m21(f21(x));
create index gi on base21(f21(a));
set search_path=public;
refresh materialized view k21.m21; select * from k21.m21 order by 1;
cluster k21.base21 using gi; select * from k21.base21;
reindex table k21.base21; analyze k21.base21; vacuum full k21.base21;
create unique index on k21.m21(x);
refresh materialized view concurrently k21.m21;
create table pt21(a int) partition by range(a); create table pt21a partition of pt21 for values from (1) to (10);
insert into pt21 values(1),(2);
create index on pt21(k21.f21(a));
\d pt21a
drop table pt21;
create function k21.h21() returns bool language sql as 'declare c cursor with hold for select 1; select true';
create materialized view k21.m22 as select k21.h21() with no data;
refresh materialized view k21.m22;
create or replace function k21.h21() returns bool language sql as 'create temp table zz(a int); select true';
refresh materialized view k21.m22;
create or replace function k21.h21() returns bool language sql as 'listen q; select true';
refresh materialized view k21.m22;
create or replace function k21.h21() returns bool language sql as 'set role postgres; select true';
refresh materialized view k21.m22;
create or replace function k21.h21() returns bool language sql as 'set work_mem=''77MB''; select true';
refresh materialized view k21.m22;
show work_mem; show search_path;
drop schema k21 cascade;

\c postgres
create database k22; \c k22
create schema if not exists public;
drop table if exists wk; drop role if exists wka; create role wka; create table wk(a int, b int, c int); create type wkt as (x int, y int, z int);
grant insert(a,b) on wk to wka; set role wka;
insert into wk values(1,2); insert into wk values(1,2,3); insert into wk select 1,2; insert into wk select 1,2,3; insert into wk select 1 union select 2;
insert into wk select 1,2,3 union select 4,5,6; insert into wk select (row(1,2,3)::wkt).*; insert into wk values ((row(1,2,3)::wkt).*); insert into wk (a) values(1); insert into wk default values; insert into wk table pg_am;
insert into wk values(1,2),(3,4); insert into wk select g.* from generate_series(1,2) g;
reset role; drop table wk; drop type wkt; drop role wka;

\c postgres
create database k23; \c k23
drop role if exists wka; create role wka; create table wk(a int, b int, c int); create type wkt as (x int, y int, z int);
grant insert(a,b) on wk to wka; set role wka;
\echo 1
insert into wk values(1,2);
\echo 2
insert into wk values(1,2,3);
\echo 3
insert into wk select 1,2;
\echo 5
insert into wk select 1 union select 2;
\echo 6
insert into wk select (row(1,2,3)::wkt).*;
\echo 7
insert into wk values ((row(1,2,3)::wkt).*);
\echo 8
insert into wk default values;
\echo 9
insert into wk table pg_am;
\echo 10
insert into wk select g.* from generate_series(1,2) g;
reset role; select * from wk; drop table wk; drop type wkt; drop role wka;
create table nt(nmr nummultirange); insert into nt values('{}'),('{(,)}'),('{[3,)}'),('{(,5)}'),('{[1.1,2.2)}'),(null),('empty'),('{(,5)}');
insert into nt values ('{}'),('{(,)}');
select * from nt where nmr < '{[-1000.0, -1000.0]}';
select * from nt where nmr <= '{[3,)}';
select * from nt where nmr > '{}';
create index on nt(nmr); set enable_seqscan=off;
select * from nt where nmr > '{}';
select * from nt where nmr < '{[-1000.0, -1000.0]}';
drop table nt;

\c postgres
create database k24; \c k24
--
-- create some test data and test the operators
--

CREATE TABLE nummultirange_test (nmr NUMMULTIRANGE);
CREATE INDEX nummultirange_test_btree ON nummultirange_test(nmr);

INSERT INTO nummultirange_test VALUES('{}');
INSERT INTO nummultirange_test VALUES('{[,)}');
INSERT INTO nummultirange_test VALUES('{[3,]}');
INSERT INTO nummultirange_test VALUES('{[,), [3,]}');
INSERT INTO nummultirange_test VALUES('{[, 5)}');
INSERT INTO nummultirange_test VALUES(nummultirange());
INSERT INTO nummultirange_test VALUES(nummultirange(variadic '{}'::numrange[]));
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.1, 2.2)));
INSERT INTO nummultirange_test VALUES('{empty}');
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.7, 1.7, '[]'), numrange(1.7, 1.9)));
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.7, 1.7, '[]'), numrange(1.9, 2.1)));
SELECT * FROM nummultirange_test WHERE nmr <= '{}';
SELECT * FROM nummultirange_test WHERE nmr >= '{[3,)}';
SELECT * FROM nummultirange_test WHERE nmr > '{[1000.0, 1001.0]}';

\c postgres
create database k26; \c k26
drop role if exists k26a; create role k26a; create role k26b; grant pg_read_all_data to k26b;
grant select (rolname, rolsuper) on pg_authid to k26a;
grant select (nosuch) on pg_authid to k26a;
select attname, attacl from pg_attribute where attrelid='pg_authid'::regclass and attacl is not null;
select relacl from pg_class where relname='pg_authid';
select has_column_privilege('k26a','pg_authid','rolname','select'), has_column_privilege('k26a','pg_authid','rolpassword','select'), has_table_privilege('k26a','pg_authid','select'), has_any_column_privilege('k26a','pg_authid','select'), has_column_privilege('k26a','pg_class','relname','select'), has_column_privilege('k26a','pg_class','relname','insert');
set role k26a;
select count(rolname)>0 from pg_authid; select rolsuper from pg_authid where rolname='postgres'; select rolpassword from pg_authid; select * from pg_authid; select count(*)>0 from pg_authid; select a.rolname from pg_authid a join pg_roles r using(rolname) where false;
select rolname from pg_authid where rolcanlogin and false;
reset role;
revoke select (rolname, rolsuper) on pg_authid from k26a;
select attname, attacl from pg_attribute where attrelid='pg_authid'::regclass and attacl is not null;
set role k26a; select count(rolname)>0 from pg_authid; reset role;
revoke select on pg_class from public; set role k26a; select relname from pg_class where false; reset role;
grant select (relname) on pg_class to k26a; set role k26a; select relname from pg_class where false; select oid from pg_class where false; reset role;
revoke select(relname) on pg_class from k26a; grant select on pg_class to public;
create schema k26s; create table k26s.t(a int); select lo_create(262626);
select has_schema_privilege('k26b','k26s','usage'), has_schema_privilege('k26b','k26s','create'), has_schema_privilege('k26a','k26s','usage'), has_largeobject_privilege('k26b',262626,'select');
set role k26b; select * from k26s.t; select loread(lo_open(262626,x'40000'::int),3); insert into k26s.t values(1); reset role;
select lo_unlink(262626); drop schema k26s cascade; drop owned by k26a, k26b; drop role k26a, k26b;

\c postgres
create database kb1; \c kb1
drop schema if exists kb cascade; create schema kb; set search_path=kb,public;
create domain md as int; create type mdr as range(subtype=md); select '[4,50)'::mdr @> 7::md; select '{[4,50)}'::mdmultirange @> 7::md; select mdr(4,50) @> 7;
SELECT regoperator('+(int4,int4)'), regoperator('pg_catalog.+(int4,int4)'), 'pg_catalog.-(NONE,int4)'::regoperator, '+( int4 , bigint )'::regoperator;
select generate_series('2022-01-01 00:00'::timestamp, 'infinity'::timestamp, '1 month'::interval) limit 3;
select generate_series('2022-01-01 00:00'::timestamptz, 'infinity'::timestamptz, '1 month'::interval) limit 3;
SELECT '2202020-10-05'::date > '2020-10-05'::timestamp as t, '2020-10-05'::timestamp > '2202020-10-05'::date as f, '2202020-10-05'::date > '2020-10-05'::timestamptz as t, '2020-10-05'::timestamptz > '2202020-10-05'::date as f, '4714-11-24 BC'::date < '2020-10-05'::timestamptz as t, '2020-10-05'::timestamptz >= '4714-11-24 BC'::date as t;
select 'x' ~ 'x|(?:\M)+', 'x' ~ '(?:\m)*x', 'x' ~ '\m*x', 'x' ~ '(?:^)*x';
select proargtypes::regtype[] from pg_proc where proname='upper' and pronargs=1 order by 1 limit 1; select '1 2'::oidvector::oid[], '1 2'::int2vector::int2[], '23 25'::oidvector::regtype[], '1 2'::int2vector::int4[];
create table pt(f1 point); insert into pt(f1[0]) values(0); insert into pt values('(1,2)'),(null); update pt set f1[0]=10 where f1 is null returning *; update pt set f1[0]=-10, f1[1]=-20 where f1::text='(1,2)' returning *; update pt set f1[0]=null where f1::text='(-10,-20)' returning *; select f1[0], f1[1], f1[2] from pt; insert into pt(f1[0],f1[1]) values(3,4) returning *; update pt set f1[2]=4; update pt set f1[0:1]='{1}';
SELECT op, width_bucket(op, ARRAY[1, 3, 9, 'NaN', 'NaN']::float8[]) AS wb FROM (VALUES (-5.2::float8), (4::float8), (77::float8), ('NaN'::float8)) v(op);
select array['1','2']::int[], array[1,'2.5']::numeric[], array[]::text[], array[array['1'],array['2']]::int[], array['2020-01-01']::date[];
create type ic as (if1 int, if2 text[]); create domain icd as ic check ((value).if2[1] is not null and (value).if2[2] is null); create table ib(f3 icd, f4 icd[]);
insert into ib (f3.if1, f3.if2) values (1,array['foo']); insert into ib (f3.if1, f3.if2) values (1,'{foo}'), (2,'{bar}'); insert into ib (f3.if1, f3.if2) values (3,'{baz,quux}'); insert into ib (f3.if1, f3.if2) select 3, '{baz,quux}'; insert into ib (f3.if1, f3.if2) select 4, '{baz}'; insert into ib (f4[1].if1, f4[1].if2[1], f4[2].if2[1]) values (1,'foo','bar'); update ib set f3.if1=9, f3.if2='{z}' where (f3).if1=1; select * from ib;
create domain nnarray as int[] check(value[1] is not null and value[2] is not null); create table ia(f1 nnarray); insert into ia(f1[1],f1[2]) values(1,2); insert into ia(f1[1]) values(1); insert into ia(f1[1],f1[2],f1[3]) select 1,2,3; select * from ia;

\c postgres
create database kb2; \c kb2
create table i8(q1 int8, q2 int8); insert into i8 values (123,456),(123,4567),(4567,123),(4567,4567),(4567,-4567); create table i4(f1 int); insert into i4 values (0),(123),(-1);
select * from i8 a, i8 x left join lateral (select a.q1 from i4 y) ss(z) on x.q2 = ss.z order by a.q1, a.q2, x.q1, x.q2, ss.z;
select * from i8 x join (i4 x cross join i4 y(ff)) j on q1 = f1;
select * from rows from(unnest(array[10,20],array['foo','bar'],array[1.0])) with ordinality as z(a,b,c,ord); select * from rows from(unnest(array[10,20],array['foo','bar']), generate_series(101,102)) with ordinality as z(a,b,c,ord);
create temporary view vw_ord as select * from rows from(unnest(array[10,20],array['foo','bar']), generate_series(1,2)) as z(a,b,c); select * from vw_ord; select pg_get_viewdef('vw_ord');
create table tc (f1 int unique, f2 box, exclude using gist(f2 with &&)); insert into tc values(1, '((0,0),(1,1))'); insert into tc values(2, '((0,0),(1,2))') on conflict on constraint tc_f2_excl do nothing; insert into tc values(3, '((0,0),(1,2))'); select * from tc; select pg_get_constraintdef(oid) from pg_constraint where conrelid='tc'::regclass order by 1;
create table circ ( c1 circle, c2 text, exclude using gist (c1 with &&, (c2::circle) with &&) where (circle_center(c1) <> '(0,0)')); insert into circ values('<(0,0), 5>', '<(0,0), 5>'),('<(0,0), 5>', '<(0,0), 4>'),('<(10,10), 10>', '<(0,0), 5>'); insert into circ values('<(20,20), 10>', '<(0,0), 4>'); insert into circ values('<(20,20), 1>', '<(0,0), 5>'); select * from circ;
create table ic (a bigint, b bigint); create unique index ici1 on ic(coalesce(a, 0)); create unique index ici2 on ic(b) where coalesce(a, 1) > 0; insert into ic values (1, 2) on conflict (coalesce(a, 0)) do nothing; insert into ic values (1, 2) on conflict (b) where coalesce(a, 1) > 0 do nothing; insert into ic values (1, 2) on conflict (b) where coalesce(a, 1) > 1 do nothing;
create table pct (a int unique, b char) partition by list (a); create table pct_1 partition of pct (b unique) for values in (1, 2); create table pct_3 partition of pct for values in (4); insert into pct values (1,'a') on conflict (a) do update set b=excluded.b; insert into pct (a, b) values (1, 'b'), (2, 'c'), (4, 'b') on conflict (a) do update set b = excluded.b where excluded.b = 'b'; select * from pct order by a;
create table scc (city text, is_capital bool, check (not (is_capital and tableoid::regclass::text = 'scc'))); insert into scc values('a',false); insert into scc values('b',true); select *, tableoid::regclass from scc; alter table scc add check (ctid is not null);
create table gt (a int primary key, b bool generated always as (tableoid = 'gt'::regclass) stored, v regclass generated always as (tableoid) virtual); insert into gt values (1),(2); select * from gt; alter table gt add column c regclass generated always as (tableoid) stored; select * from gt; alter table gt add column d int generated always as (tableoid::int+a) virtual; select d=tableoid::int+a from gt;
create table dt(id int, tz timetz, iv interval, ts timestamptz, t timestamp, d date); insert into dt values(1,'11:00 BST','1 year','2000-10-19 10:23:54+01','2000-10-19 10:23:54','2000-10-19'),(2,'12:00 BST','2 years','2001-10-19 10:23:54+01','2001-10-19 10:23:54','2001-10-19'),(3,'13:00 BST','3 years','infinity','infinity','infinity'),(4,'14:00 BST','4 years','-infinity','-infinity','-infinity');
select id, tz, first_value(id) over w, last_value(id) over w from dt window w as (order by tz range between '70 min'::interval preceding and '2 hours'::interval following); select id, tz, first_value(id) over w, last_value(id) over w from dt window w as (order by tz desc range between '70 min' preceding and '2 hours' following); select id, tz, first_value(id) over w, last_value(id) over w from dt window w as (order by tz range between 'infinity'::interval preceding and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by tz range between 'infinity'::interval preceding and 'infinity'::interval preceding);
select id, first_value(id) over w, last_value(id) over w from dt window w as (order by iv range between 'infinity'::interval preceding and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by iv range between 'infinity'::interval following and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by ts range between 'infinity'::interval preceding and 'infinity'::interval preceding);select id, first_value(id) over w, last_value(id) over w from dt window w as (order by ts range between 'infinity'::interval preceding and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by t range between 'infinity'::interval following and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by d desc range between 'infinity'::interval following and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by d range between '-1 day'::interval following and 'infinity'::interval following); select id, first_value(id) over w, last_value(id) over w from dt window w as (order by tz range between '-1 day'::interval following and 'infinity'::interval following);
select row('ABC','DEF') ~<=~ row('DEF','ABC') as t, row('ABC','DEF') ~>=~ row('DEF','ABC') as f; select (row(1, 2.0)).*; select (r).f1 from (select row(1, 2.0) as r) ss; select (r).f3 from (select row(1, 2.0) as r) ss; select (r).* from (select row(1, 2.0) as r) ss;
create type fn as (first text, last text); create table fnt of fn; insert into fnt values('a','b'); select last(f) from fnt f; select f.last from fnt f;
with cte(c) as materialized (select row(1, 2)), cte2(c) as (select * from cte) select * from cte2 as t where (select * from (select c as c1) s where (select (c1).f1 > 0)) is not null;
select '[]'::jsonb #- '{a}', '[1]'::jsonb #- '{a}'; SELECT JSON_VALUE(jsonb 'null', '$a' PASSING point ' (1, 2 )' AS a RETURNING point ERROR ON ERROR);
with recursive a as ( select 1 as b union all select * from a ) cycle b set c using p select * from a;
create function dfunc(a anyelement, b anyelement = null, flag bool = true) returns anyelement as $$ select case when $3 then $1 else $2 end; $$ language sql; select dfunc(1,2), dfunc(a=>-1), dfunc('a'::text,'b'), dfunc(a=>1.5); create function dv(variadic anyarray = array[]::int[]) returns text as $$ select array_length($1,1)::text||pg_typeof($1)::text $$ language sql; select dv(), dv(10), dv(10,20);

\c postgres
create database kb3; \c kb3
create table ht (a int, b text); create or replace function hf() returns trigger language plpgsql as $$ begin raise notice '% %', tg_name, new; return new; end $$;
create trigger h2 after insert on ht for each row when (new.tableoid <> 0) execute function hf();
create trigger h3 before update on ht for each row when (old.tableoid <> 0) execute function hf();
insert into ht values (1,'a'); update ht set a=2;
create statistics tst on (tableoid) from ht; create statistics tst on (tableoid::int+1) from ht;
create table pt (a int) partition by list ((pt)); create table ps1 (a int primary key) partition by list (a) tablespace pg_default;
create type pr as (a int); create table pp (a pr, b int) partition by list ((a)); create table pp1 partition of pp for values in (row(1));
insert into pp values (row(1),2); select tableoid::regclass,* from pp;
create domain intdom1 as int; create table pd (a int, b intdom1) partition by hash (b); create table pd1 partition of pd for values with (modulus 1, remainder 0); insert into pd values (1,2); select * from pd where b=2;
create or replace function plusone(a int) returns int as $$ begin return a+1; end; $$ language plpgsql; create table pf (a int) partition by range (plusone(a)); create or replace function plusone(a int) returns int as $$ begin return a+1; end; $$ language plpgsql; create or replace function plusone(a int) returns int immutable as $$ begin return a+1; end; $$ language plpgsql;  create table pf (a int) partition by range (plusone(a)); drop function plusone(int);
create procedure ptest10(out a int, in b int, in c int) language plpgsql as $$ begin a := b - c; end; $$; create procedure ptest10(inout a int, in b int, in c int) language plpgsql as $$ begin a := b*c; end $$; drop procedure ptest10(int,int); drop procedure ptest10(out int, int, int); drop procedure ptest10(inout a int, int, int);
create procedure ptest11(a int, b int) language sql as $$ select 1 $$; create procedure ptest11(a out int, b int, c int) language plpgsql as $$ begin a:=1; end $$; drop procedure ptest11; drop procedure ptest11(int,int); drop procedure ptest11(out int, int, int);  drop procedure ptest11(int,int);
create table parted (a text, b int not null default 0, constraint check_a check (length(a)>0)) partition by list (a); create table part_b partition of parted (b not null default 1, constraint check_a check (length(a)>0), constraint check_b check (b>=0)) for values in ('b'); select conname, conislocal, coninhcount from pg_constraint where conrelid='part_b'::regclass order by 1; alter table parted add constraint check_b check (b>=0); select conname, conislocal, coninhcount from pg_constraint where conrelid='part_b'::regclass order by 1; alter table part_b drop constraint check_a; alter table part_b drop constraint check_b; alter table parted drop constraint check_a, drop constraint check_b; select conname, conislocal, coninhcount from pg_constraint where conrelid='part_b'::regclass order by 1;
create table pc (a int primary key, b char) partition by list (a); create table pc1 partition of pc (b unique) for values in (1); insert into pc values (1,'a') on conflict (a) do nothing; alter table pc drop column b; select * from pc1; \d pc1
create table pi2 (c1 int not null, c2 int); create unique index pi2_i on pi2 (c1); alter table pi2 add primary key using index pi2_i; \d pi2
create table itp (f1 date not null, f2 text, f3 bigint generated always as identity) partition by range (f1); create table itp1 partition of itp for values from ('2016-07-01') to ('2016-08-01'); insert into itp1 (f1,f2) values ('2016-07-02','x'); insert into itp (f1,f2) values ('2016-07-02','x'); select tableoid::regclass, * from itp;

\c postgres
create database kb4; \c kb4
\echo 1 cursors
create table ten (a int, b text); insert into ten select g, 'AB'||g from generate_series(1,5) g;
create function declares_cursor(text) returns void as 'declare c cursor for select b from ten where b like $1;' language sql; begin; select declares_cursor('AB%'); fetch all from c; rollback;
begin; savepoint one; declare c cursor for select 1/(3-a) from ten; savepoint two; fetch 2 from c; fetch 2 from c; rollback to two; fetch 1 from c; rollback;
begin; declare c scroll cursor for select * from ten; fetch 2 from c; update ten set b='z' where current of c; commit; select * from ten;
\echo 2 casts
create function sql_to_date(integer) returns date as $$ select $1::text::date $$ language sql immutable strict; create cast (integer as date) with function sql_to_date(integer) as assignment; create function cast_invoker(integer) returns date as $$ begin return $1; end$$ language plpgsql; select cast_invoker(20150717); create table dd (d date); insert into dd values (20200101); select * from dd; do $$ declare d date; begin d := 20200303; raise notice '%', d; end $$;
\echo 3 context
create function outf(int) returns int as $$ declare m int; begin raise notice 'c'; m := innf($1); raise notice 'd'; return m; end $$ language plpgsql; create function innf(int) returns int as $$ declare _c text; begin get diagnostics _c = pg_context; raise notice '***%***', _c; perform 1; get diagnostics _c = pg_context; raise notice '***%***', _c; return 2*$1; end; $$ language plpgsql; create function sqf(int) returns int as 'select outf($1)+1' language sql volatile; select outf(10); do $$ begin perform outf(2); end $$; select sqf(3);
\echo 4 domains
create function chk(int[]) returns bool as 'select $1[1]>0' language sql; create domain adom as int[] check (chk(value)); do $$ declare x adom := array[1,2]; begin raise notice '%', x; x[1] := 5; raise notice '%', x; x[1] := -5; end $$;  create function pchk(v int) returns bool as $$ begin return v > 0; end $$ language plpgsql; create domain pdom as int check (pchk(value)); do $$ declare v pdom := 1; begin v := 2; raise notice '%', v; v := -1; end $$; do $$ declare v pdom := 0; begin v := 2; end $$; do $$ declare v pdom; begin v := 2; end $$;
\echo 5 transition
\echo 6 varchar default
begin; create temp table tpo (a int) partition by list (a) on commit delete rows; create temp table tpo1 partition of tpo for values in (1) on commit preserve rows; create temp table tpo2 partition of tpo for values in (2) on commit drop; insert into tpo values (1),(2); commit; select * from tpo; select relname from pg_class where relname ~ '^tpo' order by 1; drop table tpo; begin; create temp table tio (a int) on commit drop; create temp table tio1 () inherits(tio) on commit delete rows; insert into tio1 values (1); commit; select relname from pg_class where relname ~ '^tio'; begin; create temp table tio (a int) on commit delete rows; create temp table tio1 () inherits(tio) on commit drop; insert into tio1 values (1); insert into tio values (1); commit; select * from tio; drop table tio;
\echo 8 case domain
create domain arrdomain as int[]; create function make_ad(int,int) returns arrdomain as 'declare x arrdomain; begin x := array[$1,$2]; return x; end' language plpgsql volatile; create function ad_eq(arrdomain, arrdomain) returns boolean as 'begin return array_eq($1, $2); end' language plpgsql; create operator = (procedure = ad_eq, leftarg = arrdomain, rightarg = arrdomain); select case make_ad(1,2) when array[2,4]::arrdomain then 'wrong' when array[1,2]::arrdomain then 'right' end; select nullif(make_ad(1,2), array[2,3]::arrdomain);
\echo 9 whole row
create table cct (f1 int); create function ccf(cct) returns bool as $$ begin raise notice 'input = %', row_to_json($1); return $1.f1 > 0; end $$ language plpgsql immutable; alter table cct add check (ccf(cct.*)); \d cct
insert into cct values (1); insert into cct values (0);
\echo 10 generic plan
do $$ declare l text; begin for l in execute 'explain (generic_plan, costs off) select a from ten where a = $1' loop raise notice '%', l; end loop; end $$;
\echo 11 polymorph
create function dff(a anyelement, b anyelement = null) returns anyelement as 'select $1' language sql; create function dfv(a variadic int[]) returns int as $$ select array_upper($1,1) $$ language sql; select dfv(), dfv(10), dfv(10,20); create or replace function dfv(a variadic int[] default array[]::int[]) returns int as $$ select array_upper($1,1) $$ language sql; select dfv(); create or replace function dfc(a variadic int[]) returns int as $$ select array_upper($1,1) $$ language sql; create function dfc(a int = 1, b int = 2) returns int as 'select 100' language sql; select dfc(10);
\echo 12 w6
with recursive w1(c1) as (with w2(c2) as (with recursive w6(c6) as (with w6(c6) as (select 1) select * from w6) select * from w6) select * from w2) select * from w1;
\echo 13 lock view
\echo 14 checks only
create table lp (a int, b int) partition by list (a); create table lp1 partition of lp for values in (1); alter table lp add constraint check_b check (b>0) not enforced; alter table only lp drop constraint check_b; alter table lp1 add constraint check_c check (b<100); \d lp1

\c postgres
create database kb5; \c kb5
\echo 1 view updates
create table bt (a int primary key, b text default 'Unspecified'); insert into bt select i,'Row '||i from generate_series(-2,2) i; create view v15 as select a, upper(b) from bt; insert into v15 (a) values (3); insert into v15 (a) values (3) on conflict (a) do update set a = excluded.a; alter view v15 alter column upper set default 'NOT SET'; insert into v15 (a) values (4); update v15 set a=4 where a=3; select * from bt order by a; delete from v15 where a=4; create view v16 as select a, b, a as aa from bt; insert into v16 (a,b) values (3,'Row 3'); update v16 set a=3, aa=-3 where a=3; update v16 set aa=-5 where a=3; select * from bt order by a;
\echo 2 with in rules
create table rm1 (a int, b text); create rule rr1 as on insert to rm1 where new.a<0 do instead nothing; merge into rm1 t using (select 1 as a) s on t.a=s.a when not matched then insert values (s.a,''); 
create table rm2 (a int, b text); create rule rr2 as on update to rm2 do instead nothing; merge into rm2 t using (select 1 as a) s on t.a=s.a when not matched then insert values (s.a,''); merge into rm2 t using (select 1 as a) s on t.a=s.a when matched then delete;
\echo 4 fk
create schema fk11; create table fk11.pk (a int primary key, b text) partition by list (a); create table fk11.fk (a int, constraint fkey foreign key (a) references fk11.pk(a) on update cascade on delete cascade); create table fk11.pk1 partition of fk11.pk for values in (1,2) partition by list (a); create table fk11.pk2 partition of fk11.pk for values in (3); create table fk11.pk3 partition of fk11.pk for values in (4); create table fk11.pk11 (b text, a int not null); alter table fk11.pk1 attach partition fk11.pk11 for values in (1); create table fk11.pk12 (b text, c int, a int not null); alter table fk11.pk12 drop c; alter table fk11.pk1 attach partition fk11.pk12 for values in (2); insert into fk11.pk values (1,'xxx'),(3,'yyy'); insert into fk11.fk values (1),(3); update fk11.pk set a=a+1 returning tableoid::regclass,*; select tableoid::regclass, * from fk11.fk; alter table fk11.fk drop constraint fkey; delete from fk11.fk where a=4; alter table fk11.fk add constraint fkey foreign key (a) references fk11.pk1(a) on update cascade on delete cascade; update fk11.pk set a=a-1; update fk11.pk1 set a=a-1; select tableoid::regclass,* from fk11.pk; select * from fk11.fk; delete from fk11.fk; alter table fk11.fk drop constraint fkey; insert into fk11.fk values(1); alter table fk11.fk add constraint fkey foreign key (a) references fk11.pk11(a) on update cascade on delete cascade; update fk11.pk set a=a+1 where a=1; select * from fk11.fk;
\echo 5 roles
create role rcr createrole; grant create on database postgres to rcr with grant option; set session authorization rcr; create role rt2; grant create on database postgres to rt2; set session authorization rt2; create table t2t(i int); set session authorization rcr; create schema rs2 authorization rt2; 
\c -
grant create on schema public to rt2; set session authorization rt2; create table t2t (i int); revoke all privileges on t2t from public; set session authorization rcr; drop index if exists foo; create schema rs2 authorization rt2; alter schema rs2 owner to rcr; alter table t2t owner to rcr; alter table t2t owner to rt2; revoke inherit option for rt2 from rcr; alter schema rs2 owner to rt2; alter table t2t owner to rcr; grant rt2 to rcr with inherit true, set false; alter table t2t owner to rcr; alter table t2t owner to rt2; drop table t2t;
reset session authorization; drop schema rs2; drop owned by rt2, rcr cascade; drop role rt2, rcr;
\echo 6 triggers on partitions
\echo 7 identity in partition
create table pi2 (f1 date not null, f2 text, f3 bigint generated always as identity) partition by range (f1); create table pi2a partition of pi2 for values from ('2016-07-01') to ('2016-08-01'); insert into pi2a (f1,f2) values ('2016-07-02','x'); insert into pi2a (f1,f2,f3) values ('2016-07-02','x',300); create table pi2b (f1 date not null, f2 text, f3 bigint not null); insert into pi2b values ('2016-08-02','before',100); alter table pi2 attach partition pi2b for values from ('2016-08-01') to ('2016-09-01'); insert into pi2b (f1,f2,f3) values ('2016-08-03','b',300); insert into pi2b(f1,f2) values ('2016-08-04','c'); insert into pi2 (f1,f2) values ('2016-08-04','c'); select tableoid::regclass, * from pi2 order by 2,3,4;  \d pi2b
\echo 8 alter type
create type tt3 as (a int); create table ttb3 (c tt3); insert into ttb3 values (row(1)); alter type tt3 drop attribute a, add attribute b int; create type ttx as (a int, b text); create table tblx (x int, y ttx); insert into tblx values (10, row(null,'x')); alter type ttx drop attribute a; alter type ttx drop attribute a cascade; select * from tblx; alter type ttx add attribute z int; alter type ttx alter attribute b type varchar; alter type ttx rename attribute b to bb; select * from tblx; select (y).bb from tblx;
\echo 9 encodings
set client_encoding to latin1; show client_encoding; reset client_encoding; select convert('ABC'::bytea,'UTF8','LATIN1'), convert_from('\xe9'::bytea,'LATIN1'), convert_to('é','LATIN1'), length('\xe9e9'::bytea,'LATIN1');

\c postgres
create database kb8; \c kb8
create table t(a int primary key, b text); insert into t values (1,'x'),(2,'y');
create function f2() returns int language sql as 'select 1' return 2;
create function d(a int default 1) returns int language sql as 'select 1'; create function d(a text default 'a') returns int language sql as 'select 2'; select d(); select d(1); select d('a');
create function e(a int, b int default 1) returns int language sql as 'select 1'; create function e(a int, b text default '1') returns int language sql as 'select 1'; select e(1); select e(1,2); select e(a=>1, 2); 
begin; create temp table tt(a int); prepare transaction 'x'; begin; create function pg_temp.ff() returns int language sql as 'select 1'; prepare transaction 'x';
begin; create temp table t1(a int primary key) on commit delete rows; create temp table t2(a int references t1); commit;
copy t from stdin with (freeze);
begin; truncate t; savepoint a; copy t from stdin with (freeze);
rollback; begin; truncate t; copy t from stdin with (freeze);
3	z
\.
select * from t; rollback;
merge into t using (values(1)) v(x) on a=x when matched and t.tableoid>0 then do nothing;
update t set (a,b) = (v.*) from (values (1,'q')) v; update t set (a,b)=(1,2) where false; update t set (a,b)=v from (values (1,'q')) v;
with recursive r(i) as (select 1::numeric(3,0) union all select (i+1)::numeric(10,0) from r where i<10) select * from r;
with recursive r(i) as (select '1'::varchar(3) union all select (i||'1')::varchar(5) from r where length(i)<3) select * from r;
with recursive r(i) as (select '1'::varchar union all select (i||'1')::varchar(5) from r where length(i)<3) select * from r;
with recursive r(i) as (select 1 union all select i+1 from r where i<3) cycle i set c to point '(1,1)' default point '(0,0)' using p select * from r;
create type mood as enum('sad','happy'); select json_object('happy'::mood:'1'::jsonb); select json_object(row(1):1); select json_object(array[1]:1); select json_object('{"a":1}'::json:1); select json_build_object(row(1),1); select json_object_agg(array[1],1);
create domain mystr as text check(value<>'x'); select '{"a":1}'::mystr is json; select json('{"a":1}'::mystr with unique keys); select json('{"a":1}'::mystr);
create table idp (a int, b int generated always as identity) partition by range(a); create table idp1 partition of idp (b with options generated always as identity) for values from (1) to (2); alter table only idp alter b set generated by default; create type itp as (a int); create table itt of itp (a with options generated always as identity);
create table vg (a int, b int generated always as (a*2) virtual, check (b<100)); alter table vg alter b set expression as (a*3); alter table vg alter b drop expression;
select id, f, first_value(id) over w from (values (1,1.0::float8)) v(id,f) window w as (order by f range between 1 preceding and 1.1::numeric following);
select text(row(1,2)); select t.text from t; select text(t) from t; select name(t) from t; select t::text from t;
set vacuum_cost_delay to '10s'; set work_mem to '1'; set vacuum_cost_delay to 101; set seed to 2; set work_mem to '3TB'; set statement_timeout to -1; set geqo_effort=11; set random_page_cost=-1;
drop operator === (int4,int4); create operator #*# (leftarg=int8,rightarg=int8,procedure=int8eq,commutator= = );
reindex (concurrently) system; create table ex (c int4range, exclude using gist (c with &&)); reindex index concurrently ex_c_excl; reindex table concurrently ex;
create publication pub1 for table t(a) with (publish_generated_columns); create publication pub1 for table t(a,b); alter table t drop column b; insert into t values (1,'a') on conflict (a) do update set b='q'; create table nori(a int unique); alter publication pub1 add table nori; insert into nori values (1) on conflict (a) do update set a=2; create table vgp(a int primary key, e int generated always as (a) virtual); alter publication pub1 add table vgp(a,e); alter table t replica identity full; update t set b='x'; drop publication pub1;
create table orphan1(a int); create view ov as select * from orphan1; drop table if exists nonesuch; drop operator class if exists foo using nosuch; drop operator family if exists foo using nosuch;
-- Every character of the plane that has most of them, in each encoding and back.
create database enc; \c enc
create function there(n int, e text) returns bytea language plpgsql as $$ begin return convert_to(chr(n), e); exception when others then return null; end $$;
create function back(b bytea, e text) returns text language plpgsql as $$ begin return convert_from(b, e); exception when others then return sqlstate; end $$;
select e, md5(string_agg(there(c, e)::text, ',' order by c)), bool_and(coalesce(back(there(c, e), e) = chr(c), true)) from unnest(array['LATIN1','LATIN2','WIN1251','WIN1252','KOI8R','EUC_JP','EUC_KR','BIG5','GB18030','SJIS','JOHAB']) e, generate_series(1, 9000) c group by 1 order by 1;
select convert_to('é ü', 'LATIN1'), convert_from('\xe920fc', 'LATIN1'), length('\xe9e9'::bytea, 'LATIN1');
select convert_to('☃', 'LATIN1');
set client_encoding to 'nope';
-- Settings outside of their ranges.
set work_mem to '1'; set work_mem to '3TB'; set statement_timeout to -1; set geqo_effort = 11; set random_page_cost = -1; set work_mem to '64kB'; show work_mem;
