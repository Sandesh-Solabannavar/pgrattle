-- Tables that are large enough for several threads: joins, sets of rows, `WITH` queries and lists.
create table big (id int primary key, cu int, day date, total numeric(10,2), state text, pad text);
insert into big select g, nullif(g * 7 % 9000 + 1, 5), date '2025-01-01' + g % 700, g % 1007 / 13.0, (array['new', 'paid', 'sent', 'done'])[g * 31 % 4 + 1], repeat('x', 200) from generate_series(1, 48000) g;
create index on big (state, day);
create table cust (id int primary key, city text, boss int);
insert into cust select g, 'city ' || g % 30, nullif(g % 11, 0) from generate_series(1, 10000) g;
insert into cust values (20000, null, null);
analyze;
-- Rows without a partner.
select count(*) from cust c left join big b on b.cu = c.id where b.id is null;
select count(*), min(c.id), max(c.id) from cust c left join big b on b.cu = c.id and b.state = 'new' where b.cu is null;
select count(*), count(b.id), sum(c.id) from cust c left join big b on b.cu = c.id and b.total > c.id / 100;
select count(*), count(c.id) from big b left join cust c on b.cu = c.id and c.city = 'city 7';
select count(*), sum(b.id) from big b left join cust c on b.cu = c.id and c.city = 'city 7' where c.id is null;
select count(*), count(b.id), count(c.id) from big b full join cust c on b.cu = c.id;
select count(*), count(b.id), count(c.id) from big b full join cust c on b.cu = c.id + 5000;
select b.id, c.id from big b full join cust c on b.cu = c.id where b.id is null and c.id > 9990 or c.id is null and b.id < 9000 order by 1, 2;
select c.id, c.city from cust c left join big b on b.cu = c.id where b.id is null and c.id % 100 = 0 order by 1;
-- The same as a condition.
select count(*) from cust c where not exists (select 1 from big b where b.cu = c.id and b.state = 'paid');
select count(*) from cust c where not exists (select 1 from big b where b.cu = c.id and b.state = 'paid') and not exists (select from big where id = c.id + 47000) and c.city = 'city 3';
select count(*) from big b where not exists (select from cust c where c.id = b.cu);
select count(*) from big b where not exists (select from cust c where c.id = b.cu and c.city = 'city 1') and id < 100;
select c.id from cust c where not exists (select 1 from big b where b.cu = c.id) and c.boss = 3 order by 1 limit 3;
select count(*) from cust c join big b on b.cu = c.id where not exists (select from cust d where d.id = c.boss and d.city = 'city 4') and b.state = 'done';
begin;
delete from cust c where not exists (select from big b where b.cu = c.id);
select count(*) from cust;
update cust c set city = 'none' where not exists (select from big b where b.cu = c.id and b.state = 'new');
select count(*) from cust where city = 'none';
rollback;
-- More than one key, and keys of other types.
select count(*) from big a join big b on a.cu = b.cu and a.day = b.day;
select count(*) from big a join big b on a.cu = b.cu and a.state = b.state and a.day <= b.day;
select count(*), sum(a.id) from big a join big b on a.total = b.total and a.id = b.id + 1007;
select date_trunc('month', day) m, count(*), sum(total) from big group by 1 order by 1 limit 3;
select day > '2026-01-01' late, count(*) from big group by 1 order by 1;
select day, state, count(*) from big group by 1, 2 order by 1, 2 limit 3;
-- A table joined to itself by its key.
select count(*) from big a join big b on a.id = b.id where a.state = 'new' and b.day > '2025-06-01';
select a.id, b.id, a.state, b.cu from big a join big b using (id) where a.cu = b.id order by 1 limit 3;
select a.id, c.city from cust a join cust b on a.id = b.id join cust c on c.id = b.boss where a.city = 'city 7' order by 1 limit 3;
select count(*) from big a join big b on a.cu = b.cu and a.cu = 5;
explain (costs off) select a.city, b.boss from cust a join cust b on a.id = b.id where a.city = 'city 7';
-- Sets of rows.
select count(*), sum(x) from (select unnest(array[id, cu]) x from big) y;
select w, count(*) from big, regexp_split_to_table(state, 'e') w group by 1 order by 1;
select sum(x) from big, lateral (select id + cu x) y;
select max(n), sum(n) from cust c, lateral (select count(*) n from big b where b.cu = c.id) y;
select id, unnest(array[id, id + 1]) from big order by 1, 2 limit 3;
-- Rows in the order of the table, and errors only where they matter.
with t as materialized (select id, total from big where state = 'new') select count(*), (select count(*) from t where total > (select avg(total) from t)) from t;
with t as materialized (select b.id, c.city from big b left join cust c on c.id = b.cu) select * from t limit 3;
select b.id, c.city from big b join cust c on c.id = b.cu offset 40000 limit 3;
select 10 / (b.id - 30000) from big b join cust c on c.id = b.cu limit 2;
select count(10 / (b.id - 30000)) from big b join cust c on c.id = b.cu;
-- What comes most often, and the middle.
select mode() within group (order by state), mode() within group (order by state desc), mode() within group (order by total) from big;
select percentile_disc(array[0.1, 0.5, 0.9]) within group (order by total), percentile_disc(0.5) within group (order by total desc) from big;
select state, percentile_disc(0.5) within group (order by total), mode() within group (order by day desc) from big group by 1 order by 1;
-- Lists and samples.
select count(*) from big where day <> all (array[date '2025-01-05', date '2025-01-06']);
select count(*) from big where cu + 0 = any ('{1,2,3,null}');
select count(*) from big where cu + 0 <> all ('{1,2,3,null}');
select count(*) from big where cu + 1 not in (3, 4, 5);
select count(*), count(distinct day) from big tablesample bernoulli (100);
select count(*) from big tablesample system (0);
select count(*) from big tablesample bernoulli (101);
