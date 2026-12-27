-- Rights on settings, and small checks with their own words.
create role u8 superuser; grant set, alter system on parameter my.thing, work_mem to u8 with grant option; grant all on parameter log_statement to u8;
select parname, paracl from pg_parameter_acl order by parname collate "C"; select pg_describe_object(6243, oid, 0) from pg_parameter_acl order by parname collate "C"; drop role u8;
grant select on parameter work_mem to u8; grant set on parameter nosuch to u8; grant set on parameter "a b.c" to u8; revoke set on parameter my.thing from u8;
select parname, paracl from pg_parameter_acl order by parname collate "C"; drop owned by u8; drop role u8; select parname, paracl from pg_parameter_acl;
create type tt as (a int, b text); alter type nosuchtype add attribute b text; alter type tt rename attribute x to aa; alter type tt drop attribute x;
create table foo (with baz); create table foo (order int); select * from rank() over (order by 1); select * from rank() over (x);
create table fo (f1 int, f2 int); insert into fo as bar default values returning foo.*; insert into fo as bar default values returning fo.*;
create view v15 as select f1, upper(f2::text) as up from fo; create unique index on fo(f1); insert into v15(f1) values (3) on conflict (f1) do update set up = 'x';
create index i1 on fo(f1); alter index i1 alter column f1 set (n_distinct = 100); alter table i1 attach partition foo for values from (1) to (2);
create table ptt (a int) partition by range (a); create index pi on ptt(a); create table pt1 (a int); alter table pi attach partition pt1 for values from (10) to (20); alter table pi detach partition pt1;
create table pc (a int, b text) partition by range (a); create table pc1 partition of pc for values from (0) to (9) partition by range (a); create table pc11 partition of pc1 for values from (0) to (5);
create unique index on only pc1 (a); insert into pc1 values (4, 'x') on conflict (a) do update set b = excluded.b;
create procedure p9(out a int) language sql as $$ select 1 $$; call p9(null); call p9(1/0); call p9(1./0.); call p9('x'::text); call p9(1::int2);
create procedure p4b(inout a int) language sql as $$ call p9(a) $$;
create sequence s1 owned by pg_class_oid_index.oid; create sequence s1 owned by pg_class.relname; create sequence s1 owned by i1.f1;
create function df(a varchar default 'x', out _a varchar, inout b date default '2000-01-01', inout c int default 1) returns record language sql as $$ select $1, $2, $3 $$;
select * from df('Hello', c := '2009-07-25'::date, b := 20); create or replace function df(varchar, date, int) returns record language sql window as '';
select row('ABC', 'DEF') ~~ row('DEF', 'ABC'); select row(1, 2) + row(3, 4); select row(1, 2) @> row(3, 4); select row('a') ~~ row('%'), row(1, 2) = row(1, 2);
with recursive x(n) as (select 0 union select n + 1 from x where n < 3 order by 1) select * from x; with recursive x(n) as (select 0 union select n + 1 from x where n < 3 limit 1) select * from x;
create table g(f int, t int); with recursive sg(f, t) as (select * from g union all select g.* from g, sg where g.f = sg.t) cycle f, t set is_cycle to true default 55 using path select * from sg;
select * from array_in('{1,2,3}', 'int4'::regtype, -1); create temp table ocd (c1 varchar(5) default 'more than 5 chars', c2 varchar(5));
copy ocd (c2) from stdin;
\.
create table lp (a int, b text) partition by list (a); create table p5 (a int, b text) partition by list (b); alter table lp attach partition p5 for values in (5); alter table lp drop column b;
create domain pg_temp.nonempty as text check (value <> ''); select nonempty(''); select ''::nonempty;

-- Grouped subqueries joined to a few rows leave out groups without a partner; the answers must stay the same.
create table part_of (id int primary key, kind int);
create table sold (id int, part int, n numeric);
insert into part_of select g, g % 50 from generate_series(1, 2000) g;
insert into sold select g, nullif(g * 7 % 2100, 5), g % 13 from generate_series(1, 12000) g;
analyze part_of, sold;
select p.id, s.n, s.c from part_of p join (select part, sum(n) n, count(*) c from sold group by part) s on s.part = p.id where p.kind = 3 and p.id < 400 order by 1;
select p.id, s.n, s.c from part_of p left join (select part, sum(n) n, count(*) c from sold group by part having count(*) > 5) s on s.part = p.id where p.kind = 5 and p.id < 400 order by 1;
select p.id, s.part, s.place from (select part, row_number() over (order by part) place from sold group by part) s join part_of p on p.id = s.part where p.kind = 7 and p.id < 300 order by 1;
select count(*), sum(s.id) from (select id, part from sold a where n > (select avg(n) from sold b where b.part = a.part)) s join part_of p on p.id = s.part where p.kind = 9;
select p.id, s.c from (select * from part_of where kind = 11 and id < 300) p full join (select part, count(*) c from sold where part < 20 group by part) s on s.part = p.id order by p.id, s.part;
drop table part_of, sold;
