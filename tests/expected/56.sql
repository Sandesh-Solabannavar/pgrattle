-- Plans that depend on how many rows are read: joins as loops, anti joins, walks along an index, picked bounds, tried conditions.
create schema t600; set search_path=t600;
create table cu(id int primary key, name text, land text, made timestamptz, score numeric);
insert into cu select i, 'name '||(i*7919%20000), (array['de','us','fr',null])[1+i%4], '2024-01-01 00:00+00'::timestamptz+i*interval '7 minutes', case when i%11=0 then null else (i*37%1000)/10.0 end from generate_series(1,20000) i;
create index on cu(name); create index on cu(made); create index on cu(land,made);
create table od(id int primary key, cu int, state text, total numeric(10,2), made timestamptz, note text);
insert into od select i, case when i%97=0 then null else 1+i*31%19000 end, (array['new','paid','back','done'])[1+i%4], (i*173%100000)/100.0, '2024-01-01 00:00+00'::timestamptz+i*interval '3 minutes', case when i%10=0 then 'n'||i end from generate_series(1,40000) i;
create index on od(cu); create index on od(state,made); create index on od(made);
create table it(od int, line int, pr int, qty int, primary key(od,line));
insert into it select o, l, 1+(o*l*13)%3000, l+o%5 from generate_series(1,30000) o, generate_series(1,2) l;
create index on it(pr);
create table pr(id int primary key, attrs jsonb, price numeric);
insert into pr select i, jsonb_build_object('color',(array['red','green','blue'])[1+i%3],'w',i%50,'t',jsonb_build_array(i%5,i%7)), i%400 from generate_series(1,3000) i;
create index on pr using gin(attrs);
analyze;
-- The other side of a left join is a join or a group.
select o.id,x.line,x.price from od o left join (select i.od,i.line,p.price from it i join pr p on p.id=i.pr) x on x.od=o.id where o.id between 29998 and 30002 order by 1,2;
select o.id,x.line,x.price from od o left join (select i.od,i.line,p.price from it i join pr p on p.id=i.pr) x on x.od=o.id order by o.id desc,x.line limit 3 offset 9999;
select c.id,x.n,x.t from cu c left join (select cu,count(*) n,sum(total) t from od group by cu) x on x.cu=c.id where c.name like 'name 199%' order by c.id limit 6;
select c.id,x.n from cu c join (select cu,count(*) n from od where state='paid' group by cu) x on x.cu=c.id where c.id in (4,8,17,19001) order by 1;
select o.id,i.line,p.id from od o join it i on i.od=o.id left join pr p on p.id=i.pr and p.price<20 where o.state='back' order by o.id,i.line limit 5;
-- Rows without a partner.
select count(*),min(c.id),max(c.id) from cu c left join od o on o.cu=c.id where o.id is null;
select c.id from cu c left join od o on o.cu=c.id and o.state='paid' where o.cu is null and c.land='de' order by c.id limit 5;
select count(*) from cu c left join od o on o.cu=c.id where o.note is null;
select count(*) from od o left join cu c on c.id=o.cu and c.score>50 where c.id is null and o.total<100;
select count(*) from cu c where not exists (select 1 from od o where o.cu=c.id and o.note is not null);
select count(*) from cu c where c.id not in (select o.cu from od o where o.cu is not null and o.state='new');
select count(*) from cu c where c.id not in (select o.cu from od o where o.state='new');
-- A limit, with conditions on both sides of an outer join and with none that match.
select o.id from od o left join cu c on c.id=o.cu where (c.id=77 or o.cu=79) and o.made>'2024-01-20 00:00+00' order by o.made,o.id limit 50;
select o.id from od o left join cu c on c.id=o.cu where (c.id=77 or c.id is null) order by o.made,o.id limit 3;
select o.id from od o join cu c on c.id=o.cu where c.land='xx' order by o.made limit 5;
select a.id,b.id from od a join od b on b.cu=a.cu and b.id>a.id where a.total>990 order by a.id,b.id limit 4;
select distinct on (cu) cu,id,total from od where state='paid' order by cu,made desc limit 4;
select count(*) from (select id from od where note is not null limit 7) x;
-- The start of a pattern, in the order of an index and in another.
select id,name from cu where name like 'name 12%' order by name limit 4;
select id,name from cu where name like 'name 12%' order by name desc limit 4;
select id,name from cu where name like 'name 12%' and score is null order by name limit 3 offset 5;
select id,name from cu where name like '%99%' order by id limit 4;
select id from cu where name ilike 'NAME 1999%' order by id;
-- Several bounds of one key, some of which each row gives, may be null and strict.
create table sp(k int, a timestamptz, b timestamptz);
insert into sp values(1,'2024-02-01 00:00+00','2024-02-01 01:00+00'),(2,null,'2024-02-01 01:00+00'),(3,'2024-02-01 00:00+00',null),(4,'2024-02-02 00:00+00','2024-02-01 00:00+00'),(5,'2023-01-01 00:00+00','2024-01-01 00:06+00'),(6,'2024-03-24 00:00+00','2025-01-01 00:00+00');
analyze sp;
select k,count(o.id),min(o.id),max(o.id) from sp left join od o on o.made>=a and o.made<b and o.made between '2024-01-01 00:00+00' and '2024-03-24 00:30+00' group by k order by k;
select k,count(o.id),min(o.id),max(o.id) from sp left join od o on o.made>a and o.made<=b and o.made>='2024-01-01 00:03+00' and o.made<'2024-03-24 00:30+00' group by k order by k;
select k,count(o.id),min(o.id),max(o.id) from sp left join od o on o.made>=greatest(a,'2024-01-15 00:00+00') and o.made<=least(b,'2024-02-01 00:30+00') group by k order by k;
select d::date,count(o.id),sum(o.total) from generate_series('2024-02-01 00:00+00'::timestamptz,'2024-02-03 00:00+00',interval '1 day') d left join od o on o.made>=d and o.made<d+interval '1 day' and o.made between '2024-01-07 00:00+00' and '2024-02-02 12:00+00' group by d order by d;
-- Conditions that no statistics are about, alone and together.
select count(*) from od o join it i on i.od=o.id join pr p on p.id=i.pr where p.attrs->>'color'='blue' and o.note is not null and (o.made at time zone 'UTC')::date='2024-02-01';
select count(*) from it i join pr p on p.id=i.pr where p.attrs->>'color'='blue' and p.attrs @> '{"color":"red"}';
select o.id from od o where exists (select 1 from it i join pr p on p.id=i.pr where i.od=o.id and p.attrs->>'color'='green' and i.qty<3) order by o.made desc,o.id limit 4;
select o.id from od o where exists (select 1 from it i where i.od=o.id and i.od<100) order by o.made desc,o.id limit 3;
select c.id from cu c where c.id<100 and (select count(*) from od o where o.cu=c.id and o.state='done')>=2 order by 1 limit 5;
select o.id from od o where (o.state in ('new','back') or o.cu in (select c.id from cu c where c.score>72)) and o.cu=1055 order by o.id desc limit 20;
select o.id from od o where o.made between '2024-03-01 00:00+00' and '2024-02-01 00:00+00' and (o.total>5 or o.cu in (select c.id from cu c where c.land='de')) order by o.id limit 2;
-- What a jsonb holds.
select p.id from pr p where p.attrs @> '{"t":[4,6]}' and p.price<100 order by p.id limit 4;
select count(*) from pr p where p.attrs @> '{"w":7.0,"color":"red"}';
select '{"a":{"b":1,"c":2},"d":[1,2,3]}'::jsonb @> '{"a":{"b":1.0},"d":[3,1]}', '[1,2]'::jsonb @> '1', '[[1],"é\"x",{"k\n":"\u0001"}]'::jsonb @> '["é\"x",{"k\n":"\u0001"}]', '{"a":[]}'::jsonb @> '{"a":{}}', '{}'::jsonb @> '{}', '{"":1,"a":null}'::jsonb @> '{"a":null}', '[[1,2],[3]]'::jsonb @> '[[2]]', '[1,[2]]'::jsonb @> '2', '"a"'::jsonb @> '["a"]', '["a"]'::jsonb @> '"a"', '{"a, b":"x: y","c":"}"}'::jsonb @> '{"c":"}"}';
-- An update that reads whole rows, with conditions on system columns too.
update od o set total=o.total+1 from cu c where c.id=o.cu and c.land='de' and o.state='done' and o.id%1000=3 returning o.id,o.total;
update od o set note=o.ctid::text from cu c where c.id=o.cu and o.ctid='(0,1)' returning o.id,o.note;
select count(*) from od where tableoid='od'::regclass and xmin::text<>'0' and id<50;
select a.id from (select id,made from od where cu=1055 order by made desc limit 50) a intersect select od from it order by 1 limit 2;
drop schema t600 cascade;
