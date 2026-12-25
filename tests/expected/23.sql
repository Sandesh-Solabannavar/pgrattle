-- What apps and database tools do: audit triggers, upserts, time zones, settings with units, and their own catalog queries.
create table t(id int primary key, d jsonb, tags text[], a inet, n numeric, r int4range); insert into t values (1,'{}','{}',null,1,null);
create function tr() returns trigger language plpgsql as $$ begin raise notice 'changed %', new.id; return new; end $$;
create function st() returns trigger language plpgsql as $$ begin raise notice 'old % new %', (select count(*) from o), (select sum(n) from n); return null; end $$;
create trigger w before update on t for each row when (old.d is distinct from new.d or old.a is distinct from new.a or old.r is distinct from new.r) execute function tr();
create trigger s after update on t referencing old table as o new table as n for each statement execute function st();
update t set n=2; update t set d='{"a":1}'; update t set a='1.2.3.4'; update t set r='[1,2)'; update t set tags='{x}';
select pg_get_triggerdef(oid) from pg_trigger where tgname='w';
drop trigger w on t; drop trigger s on t;
insert into t(id,n) values (1,0),(2,0) on conflict (id) do update set n=excluded.n returning id, xmax=0 as inserted, (xmax<>0) updated;
select a is distinct from b, a is not distinct from a, null::jsonb is distinct from a, null::jsonb is not distinct from null from (values ('{"a":1}'::jsonb,'{"a":2}'::jsonb)) t(a,b);
select a at time zone 'UTC' at time zone 'Asia/Kolkata' from (values (timestamp '2024-01-01 12:00')) t(a);
select timestamptz '2024-01-01 00:00+00' at time zone -interval '5 hours' at time zone 'UTC', timestamp '2024-01-01' at time zone 'UTC'::text + interval '1 day';
show work_mem; select current_setting('work_mem'), current_setting('shared_buffers'); show checkpoint_timeout; select setting, unit from pg_settings where name='work_mem';
create table a(id int primary key, x text unique); create table b(id int, a int references a, x text references a(x));
select unique_constraint_name from information_schema.referential_constraints order by 1;
select age(xmin)>=0, tableoid::regclass from pg_namespace limit 1; select c.xmin is null, c.ctid is null, c.xmax from pg_catalog.pg_class c where c.relname='pg_type';
select age('3'::xid)>0, age('0'::xid); select pg_advisory_unlock(1);
