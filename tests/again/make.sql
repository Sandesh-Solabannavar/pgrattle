create role ann login password 'x'; create role bob in role ann; create role own createrole;
create schema s1 authorization own;
create type mood as enum ('sad','ok'); alter type mood add value 'happy';
create type pair as (a int, b varchar(3)[]);
create domain posint as int default 7 constraint pos check (value > 0) constraint nn not null;
create domain pairs as pair check ((value).a > 1);
create table s1.t(id serial primary key, m mood default 'ok', p pair, d posint, ds posint[], names varchar(4)[], c char(3) default 'ab', twice int generated always as (id * 2) stored, n numeric(8,2) not null, constraint big check (n < 1000));
create table refs(id int generated always as identity, t int references s1.t on delete cascade, note text collate "C", unique nulls not distinct (t, note));
create index low on refs (lower(note)) where t is not null;
insert into s1.t(p, ds, names, n) values ((3,'{abc}'), '{1,2}', '{abcd,ef}', 1.5), (null, null, null, 7);
insert into refs(t, note) values (1, 'One'), (2, 'Two'), (null, null);
create view v with (security_barrier) as select id, m, names from s1.t where id < 100 with check option;
create materialized view mv as select count(*) c from refs;
create sequence sq increment 5 start 10 maxvalue 1000 cycle; select nextval('sq'), nextval('sq');
create function twice(x int, y int default 2) returns int language sql immutable strict as 'select x * y';
create function stamp() returns trigger language plpgsql as $$begin new.note := new.note || '!'; return new; end$$;
create procedure p(inout a int) language plpgsql security definer set search_path = s1 as $$begin a := a + 1; end$$;
create trigger stamped before insert or update of note on refs for each row when (new.note <> '') execute function stamp();
comment on table refs is 'the refs'; comment on column refs.note is 'a note'; comment on domain posint is 'positive';
comment on type mood is 'a mood'; comment on function twice(int, int) is 'two times'; comment on schema s1 is 'one'; comment on role ann is 'Ann';
comment on constraint big on s1.t is 'not too big'; comment on trigger stamped on refs is 'adds a mark';
grant select (id, m), update (m) on s1.t to ann with grant option; grant usage on schema s1 to public; grant all on refs to bob; revoke execute on function twice from public;
create policy mine on refs using (note = current_user or t in (select id from s1.t where n > 5));
create policy few on refs as restrictive for insert to ann, bob with check (t < 10); comment on policy few on refs is 'only a few';
alter table refs enable row level security; alter table refs force row level security;
alter role ann set work_mem = '8MB'; alter role bob bypassrls connection limit 3 valid until '2030-01-01';
begin; create table gone(a int); alter table refs add column lost int; rollback;
begin; savepoint a; create table gone2(a int); rollback to a; alter table refs add column kept int default 5; commit;
insert into refs(t, note) values (1, 'more');

-- Partitions, inheritance, and what tables and constraints are marked with.
create table ag_p(a int, b text, primary key (a)) partition by range (a);
create table ag_p1 partition of ag_p for values from (0) to (10);
create table ag_p2 partition of ag_p for values from (10) to (20) partition by list (a);
create table ag_p21 partition of ag_p2 for values in (10, 11);
create table ag_pd partition of ag_p default;
insert into ag_p select g, 'r' || g from generate_series(1, 11) g; insert into ag_p values (100, 'far');
create index ag_p_b on ag_p(b);
create table ag_f(a int references ag_p deferrable initially deferred, x int);
insert into ag_f values (5, 1), (100, 2);
create table ag_h(a int not null, c int check (c > 0)); create table ag_h1(z text) inherits (ag_h);
insert into ag_h values (1, 1); insert into ag_h1 values (2, 2, 'z');
create table ag_u(a int, b int generated always as (a * 2) virtual, c text collate "C") with (fillfactor = 70);
alter table ag_u alter column c set storage external, alter column a set statistics 50;
insert into ag_u values (4);
create table ag_d(a int unique deferrable initially deferred, b int constraint ag_nn not null no inherit);
insert into ag_d values (1, 1), (2, 2); update ag_d set a = 3 - a;
-- Another database, made from one that has something, and one that has gone.
create role keeper;
create database source;
\c source
create type mood as enum ('sad', 'glad');
create table noted (id serial primary key, m mood, note text);
create function plain(n noted) returns text language sql immutable as 'select upper(n.note)';
create index on noted (length(note));
insert into noted (m, note) select 'glad', 'note ' || g from generate_series(1, 3000) g;
create database target template source owner keeper;
alter database target set work_mem = '3MB';
comment on database target is 'a copy';
create database gone template source;
\c target
delete from noted where id > 2500;
insert into noted (m, note) values ('sad', 'only here');
\c postgres
drop database gone;

-- Which transaction wrote a row stays known.
create table versions (a int primary key, b text);
insert into versions select g, md5(g::text) from generate_series(1, 700) g;
insert into versions values (701, 'one more');
update versions set b = 'changed' where a % 100 = 0;
begin; insert into versions values (702, 'x'); savepoint s; insert into versions values (703, 'y'); rollback to s; insert into versions values (704, 'z'); commit;
vacuum versions;
update versions set b = 'again' where a = 5;
-- Conditions of indexes that are written otherwise in the catalog than in a query.
create table conditions(id int, s text, v varchar(9), n numeric, r int4range, a int[]);
create unique index conditions_in on conditions(id) where s in ('a', 'b');
create index conditions_not_in on conditions(id) where n not in (1, 2.5);
create index conditions_like on conditions(id) where v like 'a%';
create index conditions_ilike on conditions(id) where s not ilike 'a%';
create index conditions_same on conditions(id) where s is not distinct from 'x';
create index conditions_constant on conditions(id) where r && int4range(1, 3) and a @> array[1, 2];
create index conditions_similar on conditions(id) where s similar to 'a%';
create index conditions_key on conditions((s in ('a', 'b')));
-- Calls that other functions could be taken for since.
create schema calls; create function calls.f(a int, b int default 5) returns int language sql immutable as 'select a + b';
create function calls.g(a anyelement) returns text language sql immutable as $$select 'any'$$;
create table calls.t(a int, b int default calls.f(1), c text default calls.g(1), check (calls.f(a) > 5)); create index on calls.t(calls.f(a));
create view calls.v as select calls.f(a) as f, calls.g(a) as g from calls.t; insert into calls.t values (1);
create function calls.f(a int) returns int language sql immutable as 'select -1';
create function calls.g(a int) returns text language sql immutable as $$select 'int'$$;
