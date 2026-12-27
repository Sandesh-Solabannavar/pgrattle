-- Errors and notices that say more than that something is wrong.
create table t (a int primary key, b text, c int generated always as (a * 2) stored);
create table s (a int, b text);
-- Names that are there, but not here
insert into t (a, b) values (1, 'x') on conflict (a) do update set t.b = 'y';
insert into t (a, b) values (1, 'x') on conflict (b) do update set nothing = 'y';
insert into t (a, b) values (1, 'x') on conflict (b) do update set b = 'y';
insert into t (a, b) values (1, 'x') on conflict (a) do update set b = excluded.b returning excluded.b;
merge into t using t on t.a = t.a when matched then do nothing;
merge into t using s on t.a = s.a when not matched by source and s.a = 1 then delete;
merge into t using s on t.a = s.a when matched then update t set b = 'x';
with recursive w as (select 1 a) merge into t using w on t.a = w.a when matched then delete;
select * from (t join s using (a)) as j where t.b = 'x';
select * from t join s using (a) as j where j.a = 1;
update t set t.b = 'x';
select * from t where count(*) > 1;
-- Functions
create function f(x int, y int default 2) returns int language sql as 'select x + y';
create procedure p(x int) language sql as 'select 1';
select f(1, z := 2); select * from f(z => 1); select p(1);
drop function if exists g(int, text, int[]); drop aggregate if exists g(int); drop table if exists nowhere.t; drop trigger if exists x on nowhere.t; drop operator if exists nowhere.+ (int, int);
create function kind_of(s.a%type) returns s.b%type language sql as 'select $1::text';
-- Constraints
create table n (a int primary key, not null a no inherit); create table n (a int not null no inherit, not null a);
create table p1 (a int, constraint c check (a > 0)); create table n (constraint c check (a > 0) not enforced) inherits (p1);
create table n (constraint c check (a > 0)) inherits (p1); select conname, convalidated, conenforced, coninhcount from pg_constraint where conrelid = 'n'::regclass;
-- Triggers and columns that are computed
create function show() returns trigger language plpgsql as $$ begin raise notice '% % %', tg_op, old, new; return new; end $$;
create trigger t1 before insert or update on t for each row execute function show();
insert into t values (5, 'five'); update t set a = 6;
-- Cursors keep their tables
begin; declare c cursor for select * from t; fetch c; savepoint x; drop table t; rollback to x; truncate t; rollback to x; alter table t add d int; rollback to x; close c; drop table t cascade; rollback;
-- SET in a function that has settings of its own
create function sets() returns void language plpgsql set work_mem = '3MB' as $$ begin set statement_timeout = '77s'; set work_mem = '5MB'; end $$;
select sets(); show statement_timeout; show work_mem; reset statement_timeout;
select 'a\b', 'it\'s' ; set standard_conforming_strings = off; select 'a\\b'; select 'it\'s'; reset standard_conforming_strings;
create role r54 sysid 5; drop role r54;
copy s from stdin (on_error ignore, log_verbosity verbose);
1	x
y	z
\.
