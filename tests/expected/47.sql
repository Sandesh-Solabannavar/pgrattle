-- Views and subqueries that are merged into the query around them.
create table cust(id int primary key, name text, meta jsonb);
create table orders(id int primary key, cust_id int references cust, total numeric, status text);
insert into cust select g, case when g % 7 = 0 then null else 'c' || g end, jsonb_build_object('tier', g % 5) from generate_series(1, 200) g;
insert into orders select g, case when g % 11 = 0 then null else 1 + g % 200 end, g * 1.5, case g % 3 when 0 then 'open' else 'done' end from generate_series(1, 1000) g;
create index on cust using gin(meta);
analyze cust, orders;
create view recent as select o.id, c.name, o.total * 2 as twice, 1 as one, (select count(*) from orders x where x.cust_id = c.id) as n
  from orders o join cust c on c.id = o.cust_id where o.status = 'open';
create view above as select id, coalesce(name, '-') as name, twice from recent where twice > 100;
create view guarded with (security_barrier) as select id, name from cust where id > 5;
select * from recent where id between 30 and 45 order by id;
select * from above where id < 60 order by id;
select a.id, a.name, r.n from above a join recent r using (id) where a.id in (36, 48, 51) order by 1;
select count(*), sum(twice), min(name) from recent where one = 1;
select count(*) from recent where one = 2;
select one, count(*) from recent group by one;
select id % 5 as k, sum(twice) from recent where id < 200 group by k having sum(twice) > 0 order by k;
select distinct one, n from recent where id < 100 order by 2;
select name, row_number() over (partition by one order by id) from recent where id < 60 order by 2;
select * from guarded where id < 9 order by id;
-- On the side of a join that may have no row, what isn't null without one can't be merged.
select c.id, s.x, s.one from cust c left join (select id, id + 1 as x, 1 as one from cust where id < 4) s on s.id = c.id where c.id < 7 order by 1;
select c.id, s.x from cust c left join (select id, id + 1 as x, 1 as one from cust where id < 4) s on s.id = c.id and s.one = 1 where c.id < 7 order by 1;
select c.id, s.x from cust c left join (select id, id + 1 as x, 2 as one from cust where id < 4) s on s.id = c.id and s.one = 1 where c.id < 5 order by 1;
select c.id, s.n from cust c left join (select id, coalesce(name, 'none') as n from cust where id < 9) s on s.id = c.id where c.id between 6 and 10 order by 1;
select c.id, s from cust c left join (select id, name from cust where id < 3) s on s.id = c.id where c.id < 5 order by 1;
select c.id, s is null, s.id is null from cust c left join (select id, name from cust where id < 3) s on s.id = c.id where c.id < 5 order by 1;
select s.id, c.id from (select id from cust where id < 4) s right join cust c on s.id = c.id where c.id between 2 and 5 order by 2;
select s.a, t.b from (select id as a from cust where id < 4) s full join (select id as b from cust where id between 3 and 5) t on a = b order by 1, 2;
select s.a, t.b from (select id as a from cust) s full join (select id as b from cust) t on a = b where t.b = 3;
select c.id, x.oid, x.name from cust c left join (select o.id as oid, d.id, d.name from orders o join cust d on d.id = o.cust_id where o.total < 30) x on x.id = c.id where c.id < 12 order by 1, 2;
select a.id, b.x, d.y from cust a left join (select id, id * 2 as x from cust where id < 4) b on b.id = a.id left join (select id, id * 3 as y from cust where id > 2) d on d.id = b.x where a.id < 5 order by 1;
-- One row, or none at all.
select v.q, c.id from (values (5, 7)) v(q, r) join cust c on c.id between v.q and v.r order by 2;
select * from (values (5, 7)) v(q, r) left join cust c on c.id = q;
select v.q, c.id from cust c left join (values (5)) v(q) on c.id = v.q where c.id between 4 and 6 order by 2;
select c.id from (values ('{"tier": 3}'::jsonb)) v(q), cust c where c.meta @> v.q and c.id < 20 order by 1;
select c.id from cust c, (select jsonb_build_object('tier', x) as q from generate_series(1, 2) x) v where c.meta @> v.q and c.id < 12 order by 1;
select * from (select 1 as x) s, (select 2 as y) t where x = y;
select * from (select 1 as x) s, (select 1 as y where false) t;
select x + y from (select 1 as x) s, (select 2 as y) t;
select * from (values (1)) v(a), lateral generate_series(a, 3) g;
select * from (values (2)) v(a), lateral (select id, a from cust where id = a) l;
select u, c.id from upper('x') u, cust c where c.id = length(u);
-- WITH that is read once, and what changes rows.
with a as (select id, name from cust where id < 100) select * from a join cust c using (id) where c.id = 3;
with a as materialized (select id, name from cust where id < 100) select a.id from a join cust c using (id) where c.id = 3;
update cust set name = r.name || '!' from recent r where cust.id = r.id and r.id < 40 returning cust.id, cust.name, r.one;
delete from orders using (select id, 'open' as s from cust where id < 13) x where orders.id = x.id and orders.status = x.s returning orders.id;
with m as (merge into cust using (select id, twice, 7 as seven from recent where id < 50) r on cust.id = r.id when matched then update set name = r.seven || '/' || r.twice returning cust.id, cust.name) select * from m order by 1;
select id, r.one from cust left join recent r using (id) where id < 16 order by 1 for update of cust;
prepare p(int) as select id, name, one from recent where id = $1 + 0;
execute p(36);
execute p(37);
