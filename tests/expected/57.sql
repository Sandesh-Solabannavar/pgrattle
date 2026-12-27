-- What depends on what, the system's own descriptions and constraints, and who owns a built-in function.
create schema d57;
set search_path = d57;
create table a(id int primary key, b text not null default 'x', c int check (c > 0), g int generated always as (c * 2) stored);
create table p(id int, k int) partition by range (id);
create table p1 partition of p for values from (0) to (10);
create index p_k on p(k);
create type comp as (x int, y a);
create domain dom as int constraint filled not null check (value > 1);
create function f(a) returns int language sql as 'select ($1).id';
create view v as select id, b from a;
create materialized view m as select * from a group by id;
create trigger t before update of c on a for each row when (old.b <> new.b) execute function suppress_redundant_updates_trigger();
create statistics st on b, c from a;
create publication pub57 for table a (id, b);
create view deps as
  select pg_describe_object(classid, objid, objsubid) as what, pg_describe_object(refclassid, refobjid, refobjsubid) as on_what, deptype
  from pg_depend where classid <> 'pg_trigger'::regclass or deptype <> 'i';
select * from deps where what !~ 'deps' and (what ~ 'd57|\ma\M|\mp1?\M|pub57' or on_what ~ 'd57') order by what collate "C", on_what collate "C", deptype;
select what, on_what from deps where deptype = 'e' order by 1;

-- A role that may not use the schema doesn't change what others see.
create role r57;
alter table a alter c drop not null;
set role r57;
select count(*) > 0 from pg_depend;
select count(subname) from pg_subscription;
select subconninfo from pg_subscription;
select * from pg_subscription;
reset role;
select what, on_what from deps where what ~ 'view m$' order by 1, 2 collate "C";

-- Comments on what the system has.
comment on schema public is null;
select obj_description('public'::regnamespace, 'pg_namespace');
begin;
comment on schema public is 'other';
select description from pg_description where objoid = 'public'::regnamespace and classoid = 'pg_namespace'::regclass;
rollback;
comment on schema public is 'standard public schema';
comment on function abs(int) is 'mine';
select obj_description('abs(int)'::regprocedure, 'pg_proc');
comment on function abs(int) is 'absolute value';
comment on table pg_class is 'relations';
comment on column pg_class.oid is 'number';
select objsubid, description from pg_description where objoid = 'pg_class'::regclass order by 1;
comment on table pg_class is null;
comment on column pg_class.oid is null;
comment on column pg_class.nix is null;
comment on table v is 'x';
comment on view a is 'x';
comment on index a is 'x';
comment on constraint filled on domain dom is 'never null';
select obj_description(oid, 'pg_constraint') from pg_constraint where conname = 'filled';

-- The system's constraints and columns.
select conname, contype, pg_get_constraintdef(oid) from pg_constraint where conrelid = 'pg_am'::regclass order by 1;
select conname, pg_get_constraintdef(oid) from pg_constraint where contypid::regtype::text ~ 'information_schema' order by 1;
select attname, attnum from pg_attribute where attrelid = 'pg_class'::regclass and attnum < 0 order by 2;

-- A built-in function can be given away.
alter function abs(int) owner to r57;
select proowner::regrole = 'r57'::regrole from pg_proc where oid = 'abs(int)'::regprocedure;
alter function abs(int) owner to current_user;

-- Common rows, whichever side is empty or larger.
select generate_series(1, 5) intersect select generate_series(3, 5000) order by 1;
select generate_series(1, 5000) intersect select generate_series(3, 6) order by 1;
select generate_series(1, 5000) intersect select 1 where false;
select 1 where false intersect select generate_series(1, 5000);

set client_min_messages = warning;
drop schema d57 cascade;
drop publication pub57;
drop role r57;
