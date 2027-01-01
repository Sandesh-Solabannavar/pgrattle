-- Aggregates that are computed a page at a time: floats, conditions, computed keys, and what makes each row count.
create table m (id int, k int, f float8, r real, n numeric, d date, t timestamp, b bool, s text);
insert into m select i, i % 7, case when i % 11 = 0 then null else (i % 100) / 4.0 end, (i % 50) / 2.0, (i % 1000) / 8.0,
  case when i % 13 = 0 then null else date '2024-01-01' + i % 400 end, timestamp '2024-01-01' + (i % 5000) * interval '1 hour', case i % 3 when 0 then true when 1 then false end,
  case when i % 5 = 0 then null else 'row ' || i % 20 end from generate_series(1, 200000) i;
create table few as select * from m where id <= 50;
create table none as select * from m where false;
analyze m;
select count(f), sum(f), avg(f), min(f), max(f), round(stddev(f)::numeric, 8), round(var_pop(f)::numeric, 8) from m;
select count(r), sum(r), avg(r), min(r), max(r) from m;
select count(f), sum(f), avg(f), min(f), max(f), stddev(f) from few;
select count(f), sum(f), avg(f), min(f), max(f), stddev(f), count(*) filter (where b), sum(case when b then 1 end) from none;
select k, count(s), count(b), sum(f), max(f), min(s), max(n), sum(n) from m group by k order by k;
select b, count(*), sum(id), avg(f) from m group by b order by b;
select d, count(*), sum(n) from m where d > '2025-01-28' or d is null group by d order by d;
select date_trunc('month', t) as month, count(*), sum(k) from m group by 1 order by 1;
select date_trunc('MONTH', d), max(id) from m group by 1 order by 1 nulls first limit 3;
-- Conditions of a CASE are asked in their order, and values only where they hold.
select sum(case when k = 0 then 0 else 100 / k end), sum(case k when 1 then 10 when 2 then 20 when 1 then 1000 end), count(case when b then f end) from m;
select sum(case when f > 10 and b then 1 when f is null then case when k > 3 then 5 else null end else 0 end) from m;
select case when f > 20 then 2 when f > 10 then 1 end as size, count(*), min(d) from m group by 1 order by 1;
select case when b then d end as day, count(*) from m where k = 1 group by 1 order by 1 nulls first limit 3;
select sum(case when k = 7 then 1 / 0 else 1 end) from m;
select sum(case when k = 6 then 1 / (k - 6) else 1 end) from m;
-- Filters.
select count(*) filter (where b), count(f) filter (where b is null), sum(k) filter (where k > 2 and f < 5), sum(n) filter (where s like '%7'), max(f) filter (where false) from m;
select k, count(*) filter (where k > 3), sum(id) filter (where b and k > 3), avg(f) filter (where f > 20) from m group by k order by k;
select bool_and(f >= 0), bool_or(k > 6), bit_or(k), bit_and(k + 8), sum(t - timestamp '2024-01-01') from m where id < 5000;
select width_bucket(n, 0, 100, 5), count(*), min(n), max(n) from m group by 1 order by 1;
select width_bucket(5.35, 0.024, 10.06, 5), width_bucket(3.5, 10, 0, 4), width_bucket(1e30, 0, 2e30, 7), width_bucket(99999999999999999999.9999999999, 0, 100000000000000000000, 3);
-- What orders after all numbers, and zeros.
insert into m values (-1, -1, 'NaN', 'NaN', 'NaN'), (-2, -1, '-Infinity', 'Infinity', 1), (-3, -2, '-0', '0', 0), (-4, -2, '0', '-0', 0), (-5, -3, 'NaN', null, null);
select k, min(f), max(f), sum(f), avg(f), min(r), max(r), stddev(f), sum(n) from m where k < 0 group by k order by k;
select min(f), max(f), sum(f), stddev(f) from m;
select k, sum(f) from m group by k having sum(f) filter (where b) > 100 order by 2, 1 limit 2;
select count(*), sum(x.f) from m x join few y on x.k = y.k;
select y.k, count(x.f), sum(case when x.k > 2 then y.k else 0 end) from m x left join few y on x.id = y.id where x.id between 1 and 60 group by y.k order by y.k;
-- The last one of equal values counts.
select min(x), max(x) from (values (1.0), (1.00), (1.000)) v(x);
select min(x), max(x) from (values (interval '1 mon'), ('30 days')) v(x);
select min(x), max(x) from (values (array[1.0]), (array[1.00])) v(x);
select min(x) over (order by i), max(x) over (order by i) from (values (1, 1.0), (2, 1.00), (3, 1.000)) v(i, x);
select greatest(1.0, 1.00), least(1.0, 1.00), least(1.00, 1.0);
drop table m, few, none;
