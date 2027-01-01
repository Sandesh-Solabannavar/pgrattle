-- Cursors: of rows without columns, with rights to some columns only, and with changes in WITH, which they refuse.
create table cta(a int, b text); insert into cta select i, repeat('x', 3000*i) from generate_series(1,3) i;
create table z0(); insert into z0 default values; insert into z0 default values;
begin; declare c scroll cursor for select * from z0; fetch all from c; fetch backward 1 from c; move 1 from c; commit;
create role rc1; grant usage on schema public to rc1; grant select(a) on cta to rc1; set role rc1;
begin; declare c cursor for select a from cta; fetch 2 from c; declare d cursor for select 1 from cta; fetch 1 from d; declare e cursor for select tableoid from cta; rollback;
begin; declare c cursor for select a, b from cta; rollback;
begin; declare c cursor for with x as (update cta set a = 1 returning a) select * from x; rollback;
do $$ declare c cursor for select a from cta; r record; begin for r in c loop raise notice '%', r; end loop; end $$;
reset role;
begin; declare c cursor for with x as (update cta set a = 1 returning a) select * from x; rollback;
begin; declare c cursor for select pg_column_compression(b), pg_column_size(b), a from cta; fetch all from c; rollback;
begin; declare c cursor for select * from cta for update; fetch 1 from c; update cta set a = 10 where current of c; rollback;
\bind
select a from cta \g
drop table cta, z0; revoke usage on schema public from rc1; drop role rc1;
create table s(a int, b text); insert into s values (1, repeat('x', 5000)), (2, 'short'), (3, null);
-- How values are stored, also when the row's place is read too.
select ctid, pg_column_size(b), pg_column_compression(b), a from s;
select a from s where tableoid = 's'::regclass and ctid = '(0,2)' for update;
