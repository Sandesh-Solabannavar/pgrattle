-- Queries over a UNION or DISTINCT whose conditions decide how its parts are joined, EXISTS over joins, names, and catalog rows after changes.
create table ua (id int primary key, k int, t text, f float8);
create table ub (id int primary key, a int, n text collate "C", d numeric);
insert into ua select i, i % 7, 't' || i % 13, i / 3.0 from generate_series(1, 300) i;
insert into ub select i, i * 3 % 301, case when i % 9 = 0 then null else 't' || i % 13 end, i % 5 from generate_series(1, 200) i;
create view u1 as select ua.id, ua.t, ub.d::int as d from ua join ub on ub.a = ua.id where ua.k < 5
  union select ua.id, ub.n, ub.id from ua left join ub on ub.a = ua.id
  union all select 7, 'seven', 7
  union select k, t, null from ua;
create view u2 as select distinct ua.k, ub.n from ua, ub where ua.id = ub.a;
create view u3 as (select distinct ua.k, ub.n from ua, ub where ua.id = ub.a) union all (select k, t from ua order by id limit 20) union all select 1.5, 'x' union all values (3, 't3'), (4, 'y');
create view u4 as select id, count(*) over () as c, t from ua where id < 9 union all select ub.id, 5, ua.t from ub join ua on ua.id = ub.a;
analyze ua, ub;
select * from u1 where id = 7 order by 1, 2, 3;
select * from u1 where t = 't3' and d = 3 order by 1, 2, 3;
select * from u1 where d is null and id < 5 order by 1, 2, 3;
select * from u1 where t is null order by 1, 2, 3 limit 10;
select count(*), sum(id), sum(d) from u1 where id + d < 100;
select * from u2 where k = 3 and n is null;
select * from u2 where n = 't4' order by k;
select * from u2 where upper(n) = 'T4' and k > 2 order by k;
select * from u3 where k = 3 order by 1, 2;
select * from u3 where k > 1 and n like '%3' order by 1, 2;
select * from u3 where k = 1.5;
select * from u4 where id = 3 order by 1, 2, 3;
select * from u4 where t = 't5' and c > 5 order by 1;
select a.id, u.k, u.n from ua a, u2 u where u.k = a.id and a.id in (2, 5) order by 1, 2, 3;
select a.id, u.* from ua a left join u1 u on u.id = a.id and u.d = 4 where a.id < 30 order by 1, 2, 3, 4;
select a.id, (select count(*) from u1 where u1.id = a.id) from ua a where a.id < 12 order by 1;
select a.id from ua a where exists (select from u3 where u3.k = a.id and u3.n = a.t) order by 1;
select a.id from ua a where a.id in (select id from u1 where t = 't2') order by 1 limit 8;
with w as (select * from u1 where d = 2 union select id, t, 2 from ua where k = 1) select * from w where id < 20 order by 1, 2, 3;
select * from (select id, t from ua union select ub.id, ua.t from ub, ua where ua.id = ub.a) s where s.id = 9 and s.t <> 't9' order by 1, 2;
select * from (select distinct ua.t collate "C" as t, ub.d from ua join ub on ua.id = ub.a) s where t < 't11' and d = 1 order by 1;
select * from (select distinct on (k) k, id from ua order by k, id desc) s where id > 296 order by 1;
select * from (select distinct k, random() < 2 as r from ua) s where r and k < 3 order by 1;
prepare p (int) as select * from u1 where id = $1 order by 1, 2, 3;
execute p(4);
execute p(11);
select relname, n from (select c.relname, a.attname as n from pg_class c join pg_attribute a on a.attrelid = c.oid where a.attnum > 0 union select c.relname, i.relname from pg_index x join pg_class c on c.oid = x.indrelid join pg_class i on i.oid = x.indexrelid) s where relname in ('ua', 'ub') order by 1, 2;
select table_name, column_name, constraint_name from information_schema.constraint_column_usage where table_name = 'ua';
drop view u1, u2, u3, u4;
drop table ua, ub;
create table xa(id int primary key, r int, n text); create table xb(id int primary key, c int, t text); create table xc(id int primary key, t text);
insert into xa select g, g%1000, 'n'||g%7 from generate_series(1,20000) g; insert into xb select g, g%10, 't'||g from generate_series(1,1000) g; insert into xc select g, 's'||g from generate_series(1,10) g; analyze;
create table xp(id int, r int, k int) partition by range (id); create table xp1 partition of xp for values from (0) to (500); create table xp2 partition of xp default; insert into xp select g, g%500, g%3 from generate_series(1,1000) g;
create view xv as select b.id, b.c, c.t from xb b join xc c on c.id = b.c;
select count(*), sum(id) from xa a where exists (select 1 from xb b join xc c on c.id = b.c where lower(c.t) = 's3' and b.id = a.r) and lower(n) = 'n1';
select count(*), sum(id) from xa a where not exists (select 1 from xb b join xc c on c.id = b.c where lower(c.t) = 's3' and b.id = a.r) and lower(n) = 'n1';
select count(*), sum(id) from xa a where exists (select 1 from xb b join xc c on c.id = b.c and b.id = a.r where c.t < 's5');
select count(*), sum(id) from xa a where exists (select 1 from xb b left join xc c on c.id = b.c and c.id = 3 where b.id = a.r and c.id is null);
select count(*), sum(id) from xa a where exists (select 1 from xb b left join xc c on c.id = b.c and c.id = a.r where b.id = a.r and c.id is null);
select count(*), sum(id) from xa a where exists (select * from xp p where p.r = a.r and k = 1);
select count(*), sum(id) from xa a where not exists (select * from xp p where p.r = a.r and k = 1);
select count(*), sum(id) from xa a where exists (select from xv v where v.id = a.r and v.t = 's4') or a.id = 7;
select count(*), sum(id) from xa a where exists (select from xv v, xp p where v.id = a.r and p.id = v.id and p.k = a.id % 3);
select count(*), sum(id) from xa a where exists (select from (values (3), (5), (null)) v(x) where v.x = a.r);
select count(*), sum(id) from xa a where exists (select from generate_series(1, 20) x where x = a.r);
select count(*), sum(id) from xa a where exists (select from xb b, xc c where b.id = a.r and c.id > a.r);
select count(*), sum(id) from xa a where exists (select from xb b, xc c where b.id + c.id = a.r and c.id < 3);
select count(*), sum(id) from xa a where exists (select from xb b, lateral (select b.id + 1 as y) l, xc c where l.y = a.r and c.id = b.c);
select a.id from xa a where a.id < 30 and exists (select 1 from xb b join xc c on c.id = b.c where b.id = a.r and c.t = 's3') order by 1;
select a.id, exists (select 1 from xb b join xc c on c.id = b.c where b.id = a.r and c.t = 's3') from xa a where a.id < 5 order by 1;
with w as (select id, c from xb where c = 4) select count(*), sum(id) from xa a where exists (select 1 from w join xc c on c.id = w.c where w.id = a.r);
select c.relname from pg_class c where exists (select 1 from pg_attribute a join pg_type t on t.oid = a.atttypid where a.attrelid = c.oid and t.typname = 'text') and c.relnamespace = 'public'::regnamespace order by 1;
select count(*) from xa a where exists (select 1 from xb b join xc c on c.id = b.c where b.id = a.r and exists (select 1 from xp p join xp q on p.id = q.r where p.r = b.id and q.k = 2));
delete from xa a where exists (select 1 from xb b join xc c on c.id = b.c where b.id = a.r and c.t = 's3');
select count(*) from xa;
update xa a set n = 'q' where not exists (select 1 from xb b join xc c on c.id = b.c where b.id = a.r);
select n, count(*) from xa group by n order by n;
drop view xv; drop table xa, xb, xc, xp;
-- A name is a column of any level before it is a whole row.
create table project (id int, role text); create table role (slug text, project text);
insert into project values (1, 'a'), (2, 'b'); insert into role values ('a', 'p1'), ('c', 'p2');
select id from project where exists (select 1 from role r where r.slug = role) order by id;
select id, (select role from role where slug = 'a') from project order by id;
update project set role = 'c' where not exists (select 1 from role x where x.slug = role);
select * from project order by id;
drop table project, role;
-- What the catalogs say after each change, within a transaction and after it is taken back.
create view shown as select c.relname::text as rel, c.relkind::text as kind, c.relhasindex, c.relhassubclass, c.relchecks,
  (select string_agg(a.attname || case when a.attnotnull then '!' else '' end, ',' order by a.attnum) from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) as columns,
  (select string_agg(pg_get_constraintdef(n.oid), '; ' order by n.conname) from pg_constraint n where n.conrelid = c.oid and n.contype <> 'n') as constraints,
  (select string_agg(pg_get_expr(d.adbin, d.adrelid), '; ' order by d.adnum) from pg_attrdef d where d.adrelid = c.oid) as defaults,
  obj_description(c.oid, 'pg_class') as comment
  from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname <> 'shown';
create table ca (id int primary key, a text); select * from shown order by rel;
create table cb (id serial primary key, ca int references ca, n int check (n > 0)); select * from shown order by rel;
begin; alter table ca add b int default 7; comment on table ca is 'first'; select * from shown order by rel; savepoint s; alter table ca rename to cc; alter table cb drop n; select * from shown order by rel; rollback to s; select * from shown order by rel; rollback;
select * from shown order by rel;
create table cd () inherits (ca); create index on cb (n); create sequence cs; alter table cb alter n set default nextval('cs'); select * from shown order by rel;
alter sequence cs rename to ct; alter table ca rename to cx; create trigger t before update on cx for each row execute function suppress_redundant_updates_trigger(); select * from shown order by rel;
alter table cd no inherit cx; alter table cb drop constraint cb_ca_fkey; drop table cx; select * from shown order by rel;
create function cf(int) returns bool language sql immutable as 'select $1 > 1'; alter table cb add constraint k check (cf(n)); select * from shown order by rel; alter function cf(int) rename to cg; select * from shown order by rel;
select relname, nspname from pg_class c join pg_namespace n on n.oid = c.relnamespace where nspname like 'cs%'; create schema csa; create table csa.t (a int); alter schema csa rename to csb; select relname, nspname from pg_class c join pg_namespace n on n.oid = c.relnamespace where nspname like 'cs%' order by 1;
drop schema csb cascade; drop view shown; drop table cb, cd; drop sequence ct; drop function cg;
