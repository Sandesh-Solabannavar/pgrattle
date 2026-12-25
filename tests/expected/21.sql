-- Shapes of rows that functions give.
create function fr() returns setof record language sql as 'select 1, 2';
select b::text, b+1.5 from fr() as t(a int, b float);
select * from fr() as t(a int, b int, c int);
select * from fr() as t(a int);
select b[1] from fr() as t(a int, b int[]);
with a(b) as (values (row(1,2,3))) select * from a, coalesce(b) as c(d int, e int, f int);
with a(b) as (values (row(1,2,3))) select * from a, coalesce(b) as c(d int, e int);
with a(b) as (values (row(1,2,3))) select e[1] from a, coalesce(b) as c(d int, e int[], f int);
-- Names of joins.
create table t1(a int, b int); create table t2(a int, c int); insert into t1 values (1,1),(2,2); insert into t2 values (1,5);
select x.a, t1.b, x from t1 join t2 using (a) as x;
select x.*, t1.* from t1 join t2 using (a) as x;
select * from t1 a1 join t2 a2 using (a) as a1;
select * from (t1 cross join t2) ss(a,b,c,d,e);
-- Rows against queries.
select row(1,1) = (select a, b from t1);
select row(1,1) = (select a, b from t1 where a = 1), row(1,3) < (select a, b from t1 where a = 2), row(1,1) = (select a, b from t1 where a = 9);
-- Aggregates and grouping.
select sum() within group (order by x::float8) from generate_series(1,5) x;
select percentile_cont(0.5,0.5) from generate_series(1,5) x;
select array_agg(distinct a order by b) from (values (1,2)) v(a,b);
select sum(generate_series(1,3));
select case when a > 0 then generate_series(1,3) else 0 end from t1;
select a, b, count(*) from (values (1,2),(1,3)) v(a,b) group by distinct rollup(a,b), rollup(a) order by 1,2,3;
select a from t1 union select 1 for update;
select distinct a from t1 for update;
-- Unique keys of partitions.
create table uq(a int, b int, unique(a)) partition by list(a);
create table uq1 partition of uq for values in (1) partition by list(b);
create table uq2(a int, b int) partition by list(b);
alter table uq attach partition uq2 for values in (2);
create table up(a int unique deferrable initially deferred) partition by list(a); create table up1 partition of up for values in (1);
begin; insert into up values (1),(1); set constraints up_a_key immediate; commit;
begin; set constraints up_a_key immediate; insert into up values (1),(1); commit;
begin; insert into up values (1),(1); commit;
select * from up;
create index on uq(abs(b)) include (a); create table uq3 partition of uq for values in (3);
select indexname, indexdef from pg_indexes where tablename like 'uq%' order by 1;
-- Tables in use.
create table trt(a int); create function trf() returns trigger language plpgsql as 'begin alter table trt add column b int; return new; end';
create trigger tr before insert on trt for each row execute function trf();
insert into trt values (1);
select * from trt;
create table pk(a int primary key); create table fk(a int references pk deferrable initially deferred);
begin; insert into fk values (1); alter table fk add column b int; rollback;
-- Parents and children of different owners.
create role regress_o1; create role regress_o2; grant all on schema public to regress_o1, regress_o2;
set role regress_o1; create table pa(a int not null, c int check (c > 0)); reset role;
create table ch() inherits (pa); alter table ch owner to regress_o2; set role regress_o1;
alter table pa alter a drop not null; alter table pa add column z int; alter table pa drop column a; alter table pa rename a to b;
alter table pa add constraint x check (a > 0); alter table pa alter a type bigint; reset role;
-- Views that insert.
set role regress_o1; create table b2(a int unique, b float); insert into b2 values (1,2); grant insert, select(a) on b2 to regress_o2; reset role;
set role regress_o2; create view rv2 as select b as bb, a as aa from b2;
insert into rv2(aa,bb) values (1,6.0) on conflict (aa) do update set bb = excluded.bb;
insert into rv2(aa,bb) values (1,6.0) on conflict (aa) do nothing;
insert into rv2(aa,bb) values (1,6.0) on conflict do nothing;
reset role;
set custom."bad-guc" = 42;
drop owned by regress_o1, regress_o2 cascade; drop role regress_o1, regress_o2;
