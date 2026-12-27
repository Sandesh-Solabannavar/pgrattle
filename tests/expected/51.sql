-- What a LIMIT needs is found without the rest, whatever is joined to it or asked about each row.
create table u(id int primary key, name text, score int, made date, city text not null);
insert into u select i, 'name ' || i * 7919 % 4000, i % 97, date '2024-01-01' + i / 20, 'c' || i % 6 from generate_series(1, 4000) i;
create index on u(made); create index on u(name); create index on u(lower(name)); create index on u(city, made desc);
create table o(id int primary key, uid int, made date, status text, total numeric);
insert into o select i, nullif(1 + i * 37 % 4100, 5), date '2024-01-01' + i * 13 % 250, (array['new', 'paid', 'back', null])[1 + i % 4], (i * 31 % 1000) / 4.0 from generate_series(1, 20000) i;
create index on o(uid); create index on o(made desc); create index on o(status, made);
create table p(id int, uid int, v int) partition by range (id);
create table p1 partition of p for values from (0) to (3000);
create table p2 partition of p for values from (3000) to (9000);
create table p3 partition of p default;
insert into p select i, i % 4000, i % 777 from generate_series(0, 8000) i;
create index on p(id); create index on p(uid); create index on p(v);
analyze;

-- Lateral ones, of which only those of the first rows run.
select u.id, l.id, l.total from u join lateral (select * from o where o.uid = u.id order by made desc, id limit 2) l on true order by u.id, l.id limit 5;
select u.id, l.id from u left join lateral (select * from o where o.uid = u.id and o.total > 240 order by made desc, id limit 1) l on true order by u.id, l.id limit 5 offset 90;
select u.id, l.id from u left join lateral (select * from o where o.uid = u.id order by made desc, id limit 1) l on true where u.made > '2024-07-01' order by u.id desc, l.id limit 3;
select u.id, l.n from u join lateral (select count(*) n from o where o.uid = u.id) l on l.n > 5 order by u.id limit 3;
select u.id, l.id from u, lateral (select o.id from o where o.uid = u.id order by o.id limit u.id % 3) l order by u.id, l.id limit 6;

-- Queries about each row, in conditions and in columns.
select id from o where total > (select avg(total) from o x where x.uid = o.uid) order by id limit 5;
select id from o where total > (select avg(total) from o x where x.uid = o.uid) and made between '2024-08-01' and '2024-09-20' order by id desc limit 5;
select id, (select count(*) from o where uid = u.id) n, (select max(made) from o where uid = u.id and status = 'new') m, (select min(id) from o where uid = u.id) f from u where score > 90 order by id limit 4;
select id, (select max(made) from o where uid = u.id and status = 'new') from u where id < 20 order by id limit 5 offset 14;
select id, (select array_agg(id order by total desc, id) from o where uid = u.id), array(select id from o where uid = u.id order by id desc limit 2) from u order by id desc limit 2;

-- Those that have a partner or none.
select id from u where not exists (select 1 from o where o.uid = u.id and status in ('new', 'back')) order by id limit 4;
select id from u where exists (select 1 from o where o.uid = u.id and status in ('new', 'back')) order by id limit 4;
select id from u where exists (select 1 from o where o.uid = u.id and o.made = u.made) order by id desc limit 4;
select id from u where id not in (select uid from o where status = 'new' and uid is not null) order by id limit 4;
select id from o where uid in (select id from u where score > 50) and status = 'new' and total > 100 order by id limit 4;
select id from o where uid in (select id from u where name like '%99%') and made > '2024-03-01' order by id limit 4;

-- Outer joins can wait, and few rows of one side are enough.
select u.id, o.id from u left join o on o.uid = u.id and o.status = 'new' order by u.id, o.id limit 6;
select p.id, u.id, o.id from u left join o on o.uid = u.id join p on p.uid = u.id order by p.id, o.id limit 4;
select p.id, u.id, o.id from u left join o on o.uid = u.id join p on p.uid = u.id where o.id is null order by p.id limit 4;
select p.id, u.name from o right join u on o.uid = u.id and o.total < 1 join p on p.uid = u.id and p.v < 50 order by p.id desc, o.id limit 4;
select count(*) from (select * from o left join u on u.id = o.uid and u.score < 50 limit 10 offset 300) z;
select count(*) from (select * from o join u on u.id = o.uid left join p on p.uid = u.id limit 7) z;
select u.id, u.name, count(o.id), sum(o.total) from u left join o on o.uid = u.id and o.made > '2024-04-27' where u.made > '2024-03-01' group by u.id order by u.id limit 3 offset 10;

-- Tables in parts.
select p.id, u.name from p join u on u.id = p.uid order by p.id desc limit 3;
select p.v, p.id, u.id from p left join u on u.id = p.uid and u.score = 3 order by p.v, p.id limit 4;
select u.id, p.id from u join p on p.uid = u.id where u.name = 'name 77' order by p.id;
select u.id, p.id from u left join p on p.uid = u.id where u.id in (3, 4000) order by u.id, p.id;

-- What can't be, and which index leads to few rows.
select * from u where made = '2024-05-01' and made = '2024-05-02';
select count(*) from u where city = 'c1' and city in ('c2', 'c3');
select count(*) from u where city = 'c1' and city in ('c1', 'c3', null);
select count(*) from u join o on o.uid = u.id where o.uid = 3 and u.id = 4;
select count(*) from u join o on o.uid = u.id where o.uid = 3 and u.id = 3;
select id from u where name like 'name 24%' and name like 'name 55%';
select id from u where name like 'name 24%' and name like 'name 249%' and name like '%7' order by id;
select id from u where name >= 'name 24' and name >= 'name 399' and name < 'name 5' and name < 'name 3991';
explain (costs off) select id from u where lower(name) = 'name 24' and city = 'c1';
explain (costs off) select * from u where made = '2024-05-01' and made = '2024-05-02';
drop table u, o, p;
