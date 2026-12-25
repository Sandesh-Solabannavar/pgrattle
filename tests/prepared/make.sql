create role joe login;
create role ann login;
create database shop;
create table t(id int primary key, v text, n int);
create index t_v on t(v);
insert into t select g, 'v' || g, g from generate_series(1, 2000) g;
create table old(a int);
insert into old values (1), (2);
create table child(id serial primary key, t int references t);
create table owned(id serial primary key, x int);
insert into owned(x) values (1), (2);
create table alone(a int);
create function low(text) returns text language plpgsql immutable as 'begin return lower($1); end';
grant all on t, child, child_id_seq to joe;

-- Rows, with savepoints.
begin;
insert into t select g, 'v' || g, g from generate_series(2001, 5000) g;
savepoint a;
update t set v = 'changed' where id <= 100;
savepoint b;
delete from t where id between 101 and 200;
rollback to b;
savepoint c;
delete from t where id between 201 and 300;
prepare transaction 'rows';

-- New tables, functions, indexes and sequences.
begin;
create table made(id serial primary key, name text unique, m int);
insert into made(name, m) select 'Name' || g, g from generate_series(1, 1000) g;
create function mine(text) returns text language plpgsql immutable as 'begin return upper($1); end';
create index made_low on made(low(name));
create index made_mine on made(mine(name));
create type mood as enum ('sad', 'happy');
create table moods(m mood);
insert into moods values ('happy');
create view seen as select m, count(*) from moods group by m;
create role made_too;
grant select on made to made_too;
comment on table made is 'made by a prepared transaction';
prepare transaction 'new tables';

-- Changes of what is there.
begin;
drop table old;
alter table owned add column y int default 7;
alter table owned alter column x type bigint;
create index owned_y on owned(y);
alter table owned owner to joe;
insert into owned(x) values (3);
prepare transaction 'changes';

-- Locks only.
begin;
select v from t where id = 1000 for update;
select v from t where id = 1001 for share;
lock table alone;
select pg_advisory_xact_lock(7), pg_advisory_xact_lock_shared(8);
prepare transaction 'locks';

-- One of another role, and one in another database.
\c postgres joe
begin;
insert into child(t) values (5);
prepare transaction 'of joe';
\c shop postgres
create table things(a int unique);
insert into things values (1);
begin;
insert into things values (2);
prepare transaction 'in shop';

-- One that is to go on after a restart that finds it in the log's middle.
\c postgres postgres
create table late(a int primary key);
begin;
insert into late select generate_series(1, 10);
prepare transaction 'gone';
rollback prepared 'gone';
begin;
insert into late select generate_series(5, 20);
prepare transaction 'done';
commit prepared 'done';
select gid, owner, database from pg_prepared_xacts order by gid collate "C";
