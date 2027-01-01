-- What is computed only once, or not at all.
create sequence s; create table t(a int, b bool, x int); insert into t values (1, true, null), (2, false, 5), (0, null, 6);
select case nextval('s') when 2 then 'a' when 3 then 'b' else 'c' end, currval('s');
select count(*) from (select case floor(random() * 3)::int when 0 then 'a' when 1 then 'b' when 2 then 'c' else 'd' end c from generate_series(1, 1000)) q where c = 'd';
select count(*) from generate_series(1, 1000) where nullif(floor(random() * 3), 0) = 0;
select count(*) from (select nullif((random() * 3)::int::text, '1') c, count(*) from generate_series(1, 1000) group by nullif((random() * 3)::int::text, '1')) q where c = '1';
select case nextval('s') when 3 then case nextval('s') when 2 then 1 when 4 then 2 end when 2 then case nextval('s') when 3 then 3 when 4 then 4 end end, currval('s');
select exists(select 1 / a from t), exists(select nextval('s') from t), exists(select distinct 1 / a from t order by 1 / a), currval('s');
select a from t q where exists(select 1 / 0 from t where t.a > q.a) order by a;
select exists(select 1 / sum(a - a) from t);
select atan2(x, sqrt(a - 1)) from t;
-- How tightly things bind.
select x is null::int, x is null::text || '!', 'v' || not b, 'v' || not b is not false from t order by a;
select -interval '1 hour' at time zone 'UTC';
select -'1 day'::interval, - a::text::int, -(-2147483648), - -9223372036854775808, pg_typeof(- -2147483648), pg_typeof(-2147483648) from t where a = 1;
select -a collate "C" from t;
select 1 = 2 || 'x';
select ('2024-01-01'::date, '2024-02-01'::date) overlaps ('2024-01-15'::date, interval '1 day')::text, 'is ' || ('2024-01-01'::date, interval '1 day') overlaps ('2024-01-15'::date, interval '1 day');
select (1, 2) overlaps (3);
-- What a mistake is called, and where it is.
select (a, 'x') is distinct from (b, 1) from t;
select (a, 2) is distinct from (1, x) from t order by a;
select (a, 2) >= (true, 3) from t;
select a not in ('a'::bytea) from t;
select a is not true from t;
select case a when 1 then 2 when true then 3 end from t;
select case 'abc' when true then 1 end;
select 'a' ~ '{1}', 'b' ~ 'a|{2}';
select * from (select a is x from t) q;
select * from (select 1) + 2;
select a from t where a in (select 1 union select 2 +);
select regtype 'a b c d', regtype '';
select '{"a": 1}'::jsonb #> 'a';
select '{"a": 1}'::jsonb || 'a';
