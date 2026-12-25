-- Several databases on one server.
\set VERBOSITY default
create role db_joe login;
create role db_ann login createdb;
create database first_db;
create database first_db;
create database "Second DB" owner db_joe connection limit 3 is_template true;
create database bad template nothing;
create database bad owner nobody_there;
create database bad encoding 'klingon';
create database bad connection limit -5;
create database bad colour 'red';
create database bad owner db_joe owner db_joe;
create database bad strategy 'slow';
create database bad is_template 'perhaps';
create database bad tablespace nowhere;
begin;
create database bad;
rollback;
begin;
drop database first_db;
rollback;
select datname, pg_get_userbyid(datdba), datistemplate, datallowconn, datconnlimit from pg_database where datname <> 'postgres' order by 1;
create table only_here (a int);
\c first_db
select current_database();
select * from only_here;
create type mood as enum ('sad', 'glad');
create domain small as int check (value < 100);
create sequence numbers start 5;
create table parent (id int primary key, m mood default 'sad', name text not null);
create table child (id serial primary key, p int references parent on delete cascade, s small, unique (p, s));
create function twice(n int) returns int language sql immutable as 'select n * 2';
create function noted() returns trigger language plpgsql as $$ begin new.name := new.name || '!'; return new; end $$;
create trigger note before insert on parent for each row execute function noted();
create index on parent (twice(id));
create view both_of as select p.id, p.m, p.name, c.s from parent p join child c on c.p = p.id;
insert into parent select g, case when g % 2 = 0 then 'glad'::mood end, 'n' || g from generate_series(1, 500) g;
insert into child (p, s) select g, g % 100 from generate_series(1, 500) g;
create table parts (a int, b text) partition by range (a);
create table parts_1 partition of parts for values from (0) to (10);
insert into parts values (3, 'three');
create materialized view kept as select count(*) as n from parent;
select nextval('numbers');
comment on table parent is 'about it';
comment on database first_db is 'the first one';
select shobj_description(oid, 'pg_database') from pg_database where datname = 'first_db';
create database copy template first_db;
\c copy
select current_database(), nextval('numbers'), (select n from kept), (select b from parts);
select count(*), sum(s), min(name), max(m) from both_of;
select name from parent where twice(id) = 40;
insert into parent values (501, 'sad', 'new') returning *;
insert into parent values (501, 'sad', 'new');
insert into child (p, s) values (501, 7) returning id;
insert into child (p, s) values (501, 200);
insert into child (p, s) values (9999, 1);
delete from parent where id = 1;
select count(*) from child;
select obj_description('parent'::regclass);
alter table parent add column extra int default 3;
drop table child cascade;
\c first_db
select count(*) from child;
select * from parent where id in (1, 501);
select count(*) from both_of;
-- Names, owners, options and settings.
alter database first_db rename to other;
alter database copy rename to first_db;
alter database copy rename to copied;
alter database copy rename to copied;
alter database copied owner to db_ann;
alter database copied connection limit 7 is_template false;
alter database copied nonsense 1;
alter database copied set work_mem = '3MB';
alter database copied set search_path = pg_catalog, public;
alter database copied set nonsense = 3;
alter database copied set work_mem = 'much';
alter role db_ann in database copied set work_mem = '5MB';
alter role db_ann set work_mem = '4MB';
alter role all in database copied set statement_timeout = '9s';
select datname, setrole::regrole, setconfig from pg_db_role_setting s join pg_database d on d.oid = setdatabase order by 1, setrole;
\c copied db_joe
show work_mem;
show statement_timeout;
show search_path;
\c copied db_ann
show work_mem;
drop database "Second DB";
alter database "Second DB" owner to db_ann;
create database hers;
alter database copied rename to mine;
\c hers
alter database copied reset work_mem;
alter database copied reset all;
drop role db_joe;
drop database hers;
\c first_db postgres
select datname, setrole::regrole, setconfig from pg_db_role_setting s join pg_database d on d.oid = setdatabase order by 1, setrole;
-- Who may come in.
revoke connect on database copied from public;
grant create on database copied to db_joe with grant option;
select datname, datacl from pg_database where datname = 'copied';
select has_database_privilege('db_joe', 'copied', 'connect'), has_database_privilege('db_ann', 'copied', 'connect'), has_database_privilege('db_joe', 'copied', 'create with grant option'), has_database_privilege('db_joe', 'postgres', 'temp');
select has_database_privilege('nothing', 'connect');
drop role db_joe;
alter database copied allow_connections false;
alter database first_db allow_connections false;
drop database "Second DB";
alter database "Second DB" is_template false;
drop database "Second DB";
drop database "Second DB";
drop database if exists "Second DB";
drop database first_db;
\c postgres
drop table only_here;
drop database first_db;
drop database copied with (force);
drop database hers;
select datname from pg_database where datname not in ('postgres', 'template0', 'template1');
drop role db_joe, db_ann;
create schema "Odd one"
  create table t (a int);
create role "Odd role";
grant usage on schema "Odd one" to "Odd role";
drop schema "Odd one";
drop role "Odd role";
drop schema "Odd one" cascade;
drop role "Odd role";
