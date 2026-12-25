-- What is kept as text follows what it reads: views, rules, policies, triggers, checks and domains.

create database d7;
\c d7
create schema s1; create schema s2;
create type s1.mood as enum ('sad','ok');
create type s1.pair as (x int, y text);
create function s1.twice(int) returns int language sql immutable as 'select $1*2';
create function s1.isbig(int) returns bool language sql immutable as 'select $1 > 100';
create table s1.a(id int primary key, b text, c numeric, m s1.mood default 'ok', p s1.pair, check (s1.twice(id) < 1000), check ((p).x > 0));
create table s1.b(id int, d text, e int[]);
create domain s1.dom as int check (not s1.isbig(value));
set search_path = s1, public;
create view v1 as select * from a;
create view v2 as select a.id, x.d from a join b x using (id);
create view v3 as select * from a natural join b;
create view v4 as select b, count(*) from a where m = 'sad' group by b;
create view v5(q, r) as select twice(id), (p).x from a;
create view v6 as select * from v5 where q > 1;
create view v7 as select * from (a join b using (id)) j;
create view v8 as select a from a;
create view v9 as with a as (select 1 as id) select a.id, b.d from a, b where a.id = b.id;
create materialized view mv as select b, twice(id) t from a;
create index a_i on a (twice(id)) where c > 1;
create rule r1 as on insert to v2 do instead insert into b values (new.id, new.d);
create rule r2 as on update to a where old.c <> new.c do also (insert into b(id,d) values (old.id, new.b); delete from b where b.id = old.id and d = new.b);
create rule r3 as on delete to v4 do instead nothing;
create rule r4 as on delete to b do also notify gone;
create rule r5 as on update to v2 do instead update a set b = new.d where a.id = old.id returning a.id, a.b;
create function trg() returns trigger language plpgsql as 'begin return new; end';
create trigger t1 before update on a for each row when (old.* is distinct from new.* and new.c > 3) execute function trg();
create trigger t2 before update on a for each row when (old.b = new.b or twice(new.id) = 4) execute function trg();
create policy p1 on a using (id in (select id from b where d = a.b)) with check (twice(id) > 0 and c is not null);
create view defs as select 'x' as z;
create or replace function public.show() returns table(n text, d text) language sql as $$
 select c.relname::text, pg_get_viewdef(c.oid) from pg_class c join pg_namespace n on n.oid = relnamespace where relkind in ('v','m') and nspname in ('s1','s2','s3') 
 union all select r.rulename, pg_get_ruledef(r.oid) from pg_rewrite r where r.oid > 16384 and rulename <> '_RETURN'
 union all select 'pretty '||r.rulename, pg_get_ruledef(r.oid, true) from pg_rewrite r where r.oid > 16384 and rulename <> '_RETURN'
 union all select tgname, pg_get_triggerdef(oid) from pg_trigger where not tgisinternal
 union all select 'pretty '||tgname, pg_get_triggerdef(oid, true) from pg_trigger where not tgisinternal
 union all select polname, pg_get_expr(polqual, polrelid) || ' / ' || pg_get_expr(polwithcheck, polrelid) from pg_policy
 union all select conname, pg_get_constraintdef(oid) from pg_constraint where oid > 16384 and contype = 'c'
 union all select c.relname, pg_get_indexdef(c.oid) from pg_class c where relkind = 'i' and c.oid > 16384 and relname not like 'pg_toast%'
 order by 1, 2 $$;
select * from show();
alter table a rename column b to bb;
select * from show();
alter table b rename column id to idx;
select * from show();
alter table a rename to aa;
alter view v5 rename column q to qq;
alter function twice(int) rename to zwice;
alter type pair rename attribute x to xx;
alter type mood rename to "Mood 2";
select * from public.show();
alter table b add column bb int;
alter table b add column c int;
alter table aa add column d int;
alter table aa add column idx int;
select * from public.show();
alter table aa drop column c;
alter table aa drop column m;
alter table aa drop column c cascade;
alter table b drop column e;
alter table b drop column e cascade;
select * from public.show();
alter schema s1 rename to s3;
alter table s3.aa set schema s2;
alter function s3.zwice(int) set schema s2;
select * from public.show();
set search_path = public;
select * from public.show();
insert into s2.aa(id, bb) values (1,'x'),(2,'y');
insert into s3.v2 values (1,'q');
select * from s3.v2; select * from s3.v5; select * from s3.v6; select * from s3.v8;
refresh materialized view s3.mv; select * from s3.mv;
select pg_get_ruledef(r.oid) from pg_rewrite r where ev_class = 's3.v6'::regclass;
select pg_get_ruledef(r.oid, true) from pg_rewrite r where ev_class = 's3.mv'::regclass;

create database d8;
\c d8
CREATE TABLE tt1 (f1 int, f2 int, f3 text);
CREATE TABLE tx1 (x1 int, x2 int, x3 text);

CREATE VIEW aliased_view_1 AS
  select * from tt1
    where exists (select 1 from tx1 where tt1.f1 = tx1.x1);
CREATE VIEW aliased_view_2 AS
  select * from tt1 a1
    where exists (select 1 from tx1 where a1.f1 = tx1.x1);
CREATE VIEW aliased_view_3 AS
  select * from tt1
    where exists (select 1 from tx1 a2 where tt1.f1 = a2.x1);
CREATE VIEW aliased_view_4 AS

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

ALTER TABLE tx1 RENAME TO a1;

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

ALTER TABLE tt1 RENAME TO a2;

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

ALTER TABLE a1 RENAME TO tt1;

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

ALTER TABLE a2 RENAME TO tx1;

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

ALTER TABLE tmp1 RENAME TO tx1;

select pg_get_viewdef('aliased_view_1', true);
select pg_get_viewdef('aliased_view_2', true);
select pg_get_viewdef('aliased_view_3', true);
select pg_get_viewdef('aliased_view_4', true);

-- Test correct deparsing of ORDER BY when there is an output name conflict

create view aliased_order_by as
select x1 as x2, x2 as x1, x3 from tt1
  order by x2;  -- this is interpreted per SQL92, so really ordering by x1

select pg_get_viewdef('aliased_order_by', true);

alter view aliased_order_by rename column x1 to x0;

select pg_get_viewdef('aliased_order_by', true);

alter view aliased_order_by rename column x3 to x1;

select pg_get_viewdef('aliased_order_by', true);

-- Test aliasing of joins

create view view_of_joins as
select * from
  (select * from (tbl1 cross join tbl2) same) ss,
  (tbl3 cross join tbl4) same;

select pg_get_viewdef('view_of_joins', true);

create table tbl1a (a int, c int);
create view view_of_joins_2a as select * from tbl1 join tbl1a using (a);
create view view_of_joins_2b as select * from tbl1 join tbl1a using (a) as x;
create view view_of_joins_2c as select * from (tbl1 join tbl1a using (a)) as y;
create view view_of_joins_2d as select * from (tbl1 join tbl1a using (a) as x) as y;

select pg_get_viewdef('view_of_joins_2a', true);
select pg_get_viewdef('view_of_joins_2b', true);
select pg_get_viewdef('view_of_joins_2c', true);
select pg_get_viewdef('view_of_joins_2d', true);

-- Test view decompilation in the face of column addition/deletion/renaming

create table tt2 (a int, b int, c int);
create table tt3 (ax int8, b int2, c numeric);
create table tt4 (ay int, b int, q int);

create view v1 as select * from tt2 natural join tt3;
create view v1a as select * from (tt2 natural join tt3) j;
create view v2 as select * from tt2 join tt3 using (b,c) join tt4 using (b);
create view v2a as select * from (tt2 join tt3 using (b,c) join tt4 using (b)) j;
create view v3 as select * from tt2 join tt3 using (b,c) full join tt4 using (b);

select pg_get_viewdef('v1', true);
select pg_get_viewdef('v1a', true);
select pg_get_viewdef('v2', true);
select pg_get_viewdef('v2a', true);
select pg_get_viewdef('v3', true);

alter table tt2 add column d int;
alter table tt2 add column e int;

select pg_get_viewdef('v1', true);
select pg_get_viewdef('v1a', true);
select pg_get_viewdef('v2', true);
select pg_get_viewdef('v2a', true);
select pg_get_viewdef('v3', true);

alter table tt3 rename c to d;

select pg_get_viewdef('v1', true);
select pg_get_viewdef('v1a', true);
select pg_get_viewdef('v2', true);
select pg_get_viewdef('v2a', true);
select pg_get_viewdef('v3', true);

alter table tt3 add column c int;
alter table tt3 add column e int;

select pg_get_viewdef('v1', true);
select pg_get_viewdef('v1a', true);
select pg_get_viewdef('v2', true);
select pg_get_viewdef('v2a', true);
select pg_get_viewdef('v3', true);

alter table tt2 drop column d;

select pg_get_viewdef('v1', true);
select pg_get_viewdef('v1a', true);
select pg_get_viewdef('v2', true);
select pg_get_viewdef('v2a', true);
select pg_get_viewdef('v3', true);

create table tt5 (a int, b int);
create table tt6 (c int, d int);
create view vv1 as select * from (tt5 cross join tt6) j(aa,bb,cc,dd);
select pg_get_viewdef('vv1', true);
alter table tt5 add column c int;
select pg_get_viewdef('vv1', true);
alter table tt5 add column cc int;
select pg_get_viewdef('vv1', true);
alter table tt5 drop column c;
select pg_get_viewdef('vv1', true);

create view v4 as select * from v1;
alter view v1 rename column a to x;
select pg_get_viewdef('v1', true);
select pg_get_viewdef('v4', true);


-- Unnamed FULL JOIN USING is lots of fun too

create table tt7 (x int, xx int, y int);
alter table tt7 drop column xx;
create table tt8 (x int, z int);

create view vv2 as
select * from (values(1,2,3,4,5)) v(a,b,c,d,e)
union all
select * from tt7 full join tt8 using (x), tt8 tt8x;

select pg_get_viewdef('vv2', true);

create view vv3 as
select * from (values(1,2,3,4,5,6)) v(a,b,c,x,e,f)
union all
select * from
  tt7 full join tt8 using (x),
  tt7 tt7x full join tt8 tt8x using (x);

select pg_get_viewdef('vv3', true);

create view vv4 as
select * from (values(1,2,3,4,5,6,7)) v(a,b,c,x,e,f,g)
union all
select * from
  tt7 full join tt8 using (x),
  tt7 tt7x full join tt8 tt8x using (x) full join tt8 tt8y using (x);

select pg_get_viewdef('vv4', true);

alter table tt7 add column zz int;
alter table tt7 add column z int;
alter table tt7 drop column zz;
alter table tt8 add column z2 int;

select pg_get_viewdef('vv2', true);
select pg_get_viewdef('vv3', true);
select pg_get_viewdef('vv4', true);

-- Implicit coercions in a JOIN USING create issues similar to FULL JOIN

create table tt7a (x date, xx int, y int);
alter table tt7a drop column xx;
create table tt8a (x timestamptz, z int);

create view vv2a as
select * from (values(now(),2,3,now(),5)) v(a,b,c,d,e)
union all
select * from tt7a left join tt8a using (x), tt8a tt8ax;

select pg_get_viewdef('vv2a', true);

--
-- Also check dropping a column that existed when the view was made
--

create table tt9 (x int, xx int, y int);
create table tt10 (x int, z int);

create view vv5 as select x,y,z from tt9 join tt10 using(x);

select pg_get_viewdef('vv5', true);

alter table tt9 drop column xx;

select pg_get_viewdef('vv5', true);

--
-- Another corner case is that we might add a column to a table below a
-- JOIN USING, and thereby make the USING column name ambiguous
--

create table tt11 (x int, y int);
create table tt12 (x int, z int);
create table tt13 (z int, q int);

create view vv6 as select x,y,z,q from
  (tt11 join tt12 using(x)) join tt13 using(z);

select pg_get_viewdef('vv6', true);

alter table tt11 add column z int;

select pg_get_viewdef('vv6', true);

--
-- Check cases involving dropped/altered columns in a function's rowtype result
--


create database d9;
\c d9
create view rule_v1(x) as select * from (values(1,2)) v;
select pg_get_viewdef('rule_v1');
drop view rule_v1;
create view rule_v1(x) as select * from (values(1,2)) v(q,w);
select pg_get_viewdef('rule_v1');
drop view rule_v1;
create view rule_v1(x) as values (1,2);
select pg_get_viewdef('rule_v1');
create view l as select 1 limit all;
create view l2 as select 1 limit null;
select pg_get_viewdef('l'), pg_get_viewdef('l2');
explain (costs off) select 1 limit all;
explain (costs off) select 1 limit null;
explain (costs off) select 1 limit null offset 0;
explain (costs off) select 1 limit all offset null;
select 1 limit all offset 0;
create table t(a int);
select * from t limit all for update;
(select 1 limit all) union all select 2;
(select 1 limit all) limit 1;
select 1 fetch first null rows only;
select 1 order by 1 fetch first null rows with ties;

create database d10;
\c d10
create table xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxy(a int);
select 1 as xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxy;
select a from xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxz;
select system_user;
(select 1 limit 2) limit 1;
(select 1 order by 1) order by 1;
create table u(a int);
alter table u rename a to b;
alter table u rename column b to a;
create view tt20v as
select * from
  coalesce(1,2) as c,
  collation for ('x'::text) col,
  current_date as d,
  localtimestamp(3) as t,
  cast(1+2 as int4) as i4,
  cast(1+2 as int8) as i8;
select pg_get_viewdef('tt20v', true);
create view tt201v as
select
  ('2022-12-01'::date + '1 day'::interval) at time zone 'UTC' as atz,
  extract(day from now()) as extr,
  (now(), '1 day'::interval) overlaps
    (current_timestamp(2), '1 day'::interval) as o,
  'foo' is normalized isn,
  'foo' is nfkc normalized isnn,
  normalize('foo') as n,
  normalize('foo', nfkd) as nfkd,
  overlay('foo' placing 'bar' from 2) as ovl,
  overlay('foo' placing 'bar' from 2 for 3) as ovl2,
  position('foo' in 'foobar') as p,
  substring('foo' from 2 for 3) as s,
  substring('foo' similar 'f' escape '#') as ss,
  substring('foo' from 'oo') as ssf,  -- historically-permitted abuse
  trim(' ' from ' foo ') as bt,
  trim(leading ' ' from ' foo ') as lt,
  trim(trailing ' foo ') as rt,
  trim(E'\\000'::bytea from E'\\000Tom\\000'::bytea) as btb,
  trim(leading E'\\000'::bytea from E'\\000Tom\\000'::bytea) as ltb,
  trim(trailing E'\\000'::bytea from E'\\000Tom\\000'::bytea) as rtb,
  CURRENT_DATE as cd,
  (select * from CURRENT_DATE) as cd2,
  CURRENT_TIME as ct,
  (select * from CURRENT_TIME) as ct2,
  CURRENT_TIME (1) as ct3,
  (select * from CURRENT_TIME (1)) as ct4,
  CURRENT_TIMESTAMP as ct5,
  (select * from CURRENT_TIMESTAMP) as ct6,
  CURRENT_TIMESTAMP (1) as ct7,
  (select * from CURRENT_TIMESTAMP (1)) as ct8,
  LOCALTIME as lt1,
  (select * from LOCALTIME) as lt2,
  LOCALTIME (1) as lt3,
  (select * from LOCALTIME (1)) as lt4,
  LOCALTIMESTAMP as lt5,
  (select * from LOCALTIMESTAMP) as lt6,
  LOCALTIMESTAMP (1) as lt7,
  (select * from LOCALTIMESTAMP (1)) as lt8,
  CURRENT_CATALOG as ca,
  (select * from CURRENT_CATALOG) as ca2,
  CURRENT_ROLE as cr,
  (select * from CURRENT_ROLE) as cr2,
  CURRENT_SCHEMA as cs,
  (select * from CURRENT_SCHEMA) as cs2,
  CURRENT_USER as cu,
  (select * from CURRENT_USER) as cu2,
  USER as us,
  (select * from USER) as us2,
  SESSION_USER seu,
  (select * from SESSION_USER) as seu2,
  SYSTEM_USER as su,
  (select * from SYSTEM_USER) as su2;
select pg_get_viewdef('tt201v', true);
create table tt5 (a int, b int);
create table tt6 (c int, d int);
alter table tt5 add column c int;
alter table tt5 add column cc int;
create view tt22v as select * from tt5 natural left join tt6;
select pg_get_viewdef('tt22v', true);
create view tt21v as select * from tt5 natural inner join tt6;
select pg_get_viewdef('tt21v', true);

create database d11;
\c d11
CREATE VIEW tt1 AS
  SELECT * FROM (
    VALUES
       ('abc'::varchar(3), '0123456789', 42, 'abcd'::varchar(4)),
       ('0123456789', 'abc'::varchar(3), 42.12, 'abc'::varchar(4))
  ) vv(a,b,c,d);
select attname, format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'tt1'::regclass;
select * from tt1;
select pg_get_viewdef('tt1');
create view u1 as select 'abc'::varchar(3) a union all select 'abcdef';
create view u2 as select 'abc'::varchar(3) a union all select 'abcdef'::varchar(5);
create view u3 as select 'abc'::varchar(3) a union all select 'abc'::varchar(3);
create view u4 as select case when true then 'abc'::varchar(3) else 'ab' end a, coalesce('abc'::varchar(3), 'b'::varchar(4)) b, coalesce('abc'::varchar(3), 'b'::varchar(3)) c, array['a'::varchar(3),'b'] d;
select attrelid::regclass, attname, format_type(atttypid, atttypmod) from pg_attribute where attrelid::regclass::text like 'u%' and attnum > 0 order by 1, attnum;
select * from u1; select * from u4;
create temp table tem(a int);
create view public.v3 as select * from tem;
create schema sc create temp view tv as select 1;
create view tt(a) as select 1 as a;
create view cv as select a, b from cc;
