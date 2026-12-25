-- Subqueries that are looked up, lists that are hashed, and aggregates that threads share.
create table a(id int, k int, t text);
create table b(id int, k int, v int, t text);
insert into a select g, case when g % 10 = 0 then null else g % 50 end, 't' || g % 7 from generate_series(1, 2000) g;
insert into b select g, case when g % 11 = 0 then null else g % 70 end, g % 13, 't' || g % 5 from generate_series(1, 700) g;
select count(*) from a where exists (select 1 from b where b.k = a.k);
select count(*) from a where not exists (select 1 from b where b.k = a.k);
select count(*) from a where exists (select 1 from b where b.k = a.k and b.v = a.id % 7);
select count(*) from a where exists (select 1 from b where b.k = a.k and b.t = a.t and b.v > 5);
select count(*) from a where exists (select 1 from b where b.k = a.k and b.v > a.id % 13);
select count(*) from a where exists (select 1 from b where b.k is not distinct from a.k);
select count(*) from a where id in (select b.id from b where b.k = a.k);
select count(*) from a where id not in (select b.id from b where b.k = a.k);
select count(*) from a where k not in (select k from b);
select count(*) from a where k not in (select k from b where k is not null and k < 20);
select count(*), sum(z.v) from a, lateral (select v from b where b.k = a.k order by id desc limit 1) z;
select count(*), sum(z.v) from a left join lateral (select v from b where b.k = a.k and b.v > 6 order by id limit 2) z on true;
select count(*), count(z.v) from a left join lateral (select v from b where b.k = a.k) z on z.v = a.id % 13;
select count(*), sum(r) from a, lateral (select 1 r, random() where a.k = 3) z;
select count(*) from a where id in (1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30);
select count(*) from a where k in (1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,null);
select count(*) from a where k not in (1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30);
select count(*) from a where k not in (1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,null);
select count(*) from a where t = any(array(select 't' || g from generate_series(3, 60) g));
select count(*) from a where id = any(array(select g from generate_series(100, 200) g));
select count(*) from a where id <> all(array(select g from generate_series(100, 200) g));
select count(*) from a where id > any(array(select g from generate_series(100, 200) g));
select count(*) from a where id::numeric = any(array(select g::numeric(10,2) from generate_series(100, 200) g));
prepare q(int[]) as select count(*) from a where id = any($1);
execute q('{5,6,null}');
execute q(null);
execute q('{}');
select (select string_agg(g::text, ',') from generate_series(1, a.id % 4) g) from a where id < 6 order by id;
select x.n from (select k, count(*) n, max(t) m, sum(id) from a group by k) x where k = 3;
select x.n from (select k, nextval('nothing') from a) x(n);

create table big as select g id, g % 1000 k, ((g::bigint * 7919) % 100003)::int v, ((g::bigint * 7919) % 100003) / 7.0 n, (g % 997)::float8 f, 'val' || g % 5000 t,
  g % 3 = 0 b, repeat('x', 40) pad from generate_series(1, 200000) g;
select variance(v), stddev_pop(v), stddev(n), var_pop(n), var_samp(v::numeric) from big;
select variance(id::bigint * 1000000007), variance(v::numeric * 1e25), stddev(v::bigint * 90000000000000) from big;
select round(variance(f)::numeric, 6), round(corr(f, v)::numeric, 6), regr_count(f, nullif(v, 5)), round(covar_pop(f, id)::numeric, 1) from big;
select k, stddev(v), variance(n) from big where k < 3 group by k order by k;
select stddev(x), stddev_pop(x), variance(x) from (values (1.5)) v(x);
select stddev(x), stddev_pop(x) from (values (1.5), (null), ('NaN')) v(x);
select variance(x), var_pop(x) from (values (1), (2.5), (1e-20), (123456789012345678901234567890)) v(x);
select stddev(v), bool_and(b), string_agg(t, ','), bit_or(v), any_value(t), sum(interval '1 day') from big where id < 0;
select bool_and(b), bool_or(b), every(v >= 0), bit_and(v | 64), bit_or(v), bit_xor(v), any_value(b) is null from big;
select length(string_agg(t, ', ')), length(string_agg(t, null)), length(string_agg(t, ',' order by v)), octet_length(string_agg(t::bytea, '\x00')) from big;
select sum(l), min(l), max(l) from (select k, length(string_agg(t, ',')) l from big group by k) x;
select string_agg(t, '|' order by id) from big where id < 5;
select string_agg(distinct t, '|' order by t desc) from big where id < 5;
select string_agg(t, id::text) from big where id < 5;
select cardinality(array_agg(v)), cardinality(array_agg(distinct k)) from big;
select sum(l) from (select k, (select sum(x) from unnest(array_agg(v)) x) l from big group by k) x;
select array_agg(nullif(id, 2)), array_agg(array[id, k]) from big where id < 4;
select percentile_cont(0.5) within group (order by v), percentile_disc(0.25) within group (order by t desc), percentile_cont(array[0.1, 0.9]) within group (order by f), mode() within group (order by k desc) from big;
select percentile_disc(array[0, 0.5, 1]) within group (order by x) from (values (1.5::float8), ('-inf'), ('nan'), (-0.0), (0), (-7)) v(x);
select sum(iv), avg(iv) from (select interval '1 day 2 hours' * k iv from big) x;
select sum(x), avg(x) from (values (interval 'infinity'), ('1 day')) v(x);
select sum(x) from (values (interval 'infinity'), ('-infinity')) v(x);
select count(*), sum(k) from (select distinct k, b from big) x;
select count(*) from (select distinct t from big limit 10) x;
select k, stddev(v) over (order by id), bool_or(b) over (order by id), string_agg(t, ',') over (order by id rows 1 preceding) from big where id < 6;

-- Moments in their usual form, and near it.
select x, x::timestamp, x::timestamptz at time zone 'UTC', x::date from (values ('2026-02-28'), ('2024-02-29 01:02:03'), ('2024-02-29T01:02:03.5'),
  ('2024-02-29 01:02:03.123456'), ('2024-02-29 01:02:03.1234567'), ('2024-02-29 23:59:59.9999999'), ('2024-02-29 01:02:03+02'), ('2024-02-29 01:02:03.25-11'),
  ('2024-02-29 01:02:03+05:30'), ('2024-02-29 01:02:60'), ('2024-02-29 24:00:00'), ('0001-01-01 00:00:00'), ('2024-12-31 1:2:3')) v(x);
select '2023-02-29'::date;
select '2023-13-01 00:00:00'::timestamp;
select '2023-01-01 25:00:00'::timestamp;
select '2023-01-01 00:00:00+16'::timestamptz;
select '2023-01-01 00:00:00 x'::timestamp;
select timestamp '12345-06-07 08:09:10.010', date '0044-03-15 BC', timestamptz '1900-01-01 00:00:00+00' at time zone 'Asia/Kolkata', interval '123:04:05.000600';
select to_char(ts, f) from (values (timestamp '2024-03-01 13:04:05.678')) v(ts), (values ('YYYY-MM-DD HH24:MI:SS.MS'), ('FMDay, DDth FMMonth Y,YYY'), ('HH12:MI am'), ('IYYY-IW "Week"')) w(f);
select to_char(n, f) from (values (1234.5), (-0.07), (null)) v(n), (values ('FM999,999.00'), ('S0000.0'), ('9.99EEEE')) w(f);
select 0.1::numeric + 1e-30, 12345678901234567890.123 * 98765432109876543210.98765, 1 / 7.0 * (22 / 7.0) * (355 / 113.0);
