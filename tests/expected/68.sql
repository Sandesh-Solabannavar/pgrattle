-- EXPLAIN of prepared statements that have no plan
create procedure answer(inout a int) language plpgsql as 'begin a := 42; end';
prepare plain as select 1;
explain (costs off) execute plain;
call answer(null) \parse called
\bind_named called \g
explain execute called;
explain (verbose, format json) execute called;
explain (format yaml) execute called;
explain (format xml) execute called;
explain call answer(1);
explain set work_mem = '1MB';
create materialized view seen as select 1 as a;
explain refresh materialized view seen;
-- the first groups of an index
create table many (a int, b int, c int);
insert into many select i % 1000, i % 7, i from generate_series(1, 60000) i;
create index on many (a, b);
vacuum analyze many;
explain (costs off) select a, sum(c) from many group by a limit 3;
select a, sum(c) from many group by a limit 3;
select b, a, count(*) from many group by b, a limit 3;
select a, sum(c) from many group by a having sum(c) > 1800000 limit 3 offset 2;
select distinct a from many where c > 5000 limit 3;
select count(*) from (select distinct a from many limit 30) x;
select count(*) from (select a from many group by a having count(*) > 60 limit 5000) x;
create table parted (a int, b int) partition by range (b);
create table parted1 partition of parted for values from (0) to (30000);
create table parted2 partition of parted for values from (30000) to (60001);
insert into parted select a, c from many;
create index on parted (a);
vacuum analyze parted;
select a, count(*) from parted group by a limit 3;
-- the order of prepared statements and cursors
prepare q1 as select 1;
prepare q2 as select 2;
prepare zeta as select 3;
prepare alpha as select 4;
prepare "Mixed" as select 5;
select name from pg_prepared_statements;
begin;
declare c1 cursor for select 1;
declare c2 cursor for select 2;
declare zeta cursor for select 3;
declare alpha cursor for select 4;
select name from pg_cursors;
commit;
-- joins with nothing on one side, of queries in WITH and of more rows than fit into memory
create table few (a int, name text);
insert into few values (1, 'one'), (2, 'two');
select count(*), sum(x.c) from many x join few f on f.a = x.b join many y on y.c = x.c where f.name = 'three';
select count(*), count(x.c), count(y.c) from (select * from many where c < 0) x full join many y on y.c = x.c;
select count(*), count(y.c) from many x left join (select y.* from many y join few f on f.a = y.b where f.name = 'three') y on y.c = x.c;
explain (costs off) with w as (select a, b from parted1 union all select a, b from parted2),
  v as materialized (select max(b) as m from w where a = 5) select m from v;
create table long1 as select i as a, i % 100 as b, 'text ' || i as t from generate_series(1, 1200000) i;
analyze long1;
select count(*), sum(x.b), sum(length(y.t)) from long1 x join long1 y using (a);
select count(*), count(x.a), count(y.a) from long1 x full join long1 y on x.a = y.a + 5;
select count(*), count(y.a) from long1 x left join long1 y on x.a = y.a * 2;
select count(*) from long1 x where not exists (select 1 from long1 y where y.a = x.a * 2);
select x.b, count(*) from (select a, b from long1 union all select a, 7 from long1 where a < 1000000) x join long1 y using (a) group by x.b order by count(*) desc, x.b limit 3;
drop table long1;
-- EXISTS with more conditions than equal values
create table pairs1 as select i as a, i % 50 as b, i % 7 as c, case when i % 11 = 0 then null else i % 13 end as d from generate_series(1, 5000) i;
create table pairs2 as select i as a, i % 60 as b, i % 5 as c, case when i % 7 = 0 then null else i % 17 end as d from generate_series(1, 700) i;
analyze pairs1, pairs2;
select count(*), sum(a) from pairs1 x where exists (select 1 from pairs2 y where y.b = x.b and y.d < x.d);
select count(*), sum(a) from pairs1 x where not exists (select 1 from pairs2 y where y.b = x.b and y.d < x.d);
select count(*), sum(a) from pairs2 x where exists (select 1 from pairs1 y where y.b = x.b and y.d < x.d and y.a <> x.a);
select count(*), sum(a) from pairs2 x where not exists (select 1 from pairs1 y where y.b = x.b and y.d < x.d and y.a <> x.a);
select count(*), sum(a) from pairs1 x where exists (select 1 from pairs2 y join pairs2 z using (a) where y.b = x.b and z.d + y.c < x.d + x.c);
select count(*), sum(a) from pairs1 x where exists (select 1 from pairs2 y where y.b = x.b and x.c = 3 and y.c > 3) and x.d > 2;
select count(*), sum(a) from pairs1 x where exists (select 1 from pairs2 y where y.b = x.b and y.b + x.c = y.c + x.d);
select x.b, count(*) from pairs1 x join pairs2 w on w.a = x.a where exists (select 1 from pairs2 y where y.b = x.b and y.d < w.d and y.c > x.c) group by x.b order by 1 limit 5;
select count(*) from pairs1 x left join pairs2 w on w.a = x.a and exists (select 1 from pairs2 y where y.b = x.b and y.d < w.d);
create index on pairs1 (b);
create index on pairs1 (a);
select a from pairs2 x where exists (select 1 from pairs1 y where y.a = x.a and y.d > x.d) order by a limit 5;
select a from pairs2 x where not exists (select 1 from pairs1 y where y.a = x.a and y.d >= x.d) order by a limit 5;
delete from pairs1 x where exists (select 1 from pairs2 y where y.a = x.a and y.b < x.b + 1);
select count(*) from pairs1;
update pairs1 x set c = 0 where not exists (select 1 from pairs2 y where y.b = x.b and y.d is distinct from x.d);
select sum(c) from pairs1;
drop table pairs1, pairs2;
