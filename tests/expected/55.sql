-- Triggers of generated columns, moving aggregates, plans of prepared statements, tables that are written anew and more.
create schema t580; set search_path=t580,public;
create table g(a int, b int generated always as (a*2) stored, c int);
create function trf() returns trigger language plpgsql as $$begin raise notice 'fired %', tg_name; return new; end$$;
create trigger t1 before update of b on g for each row execute function trf();
insert into g values(1,default,1); update g set c=2; update g set a=2; 
create function s1(text, anyelement) returns text language sql immutable as $$select coalesce($1,'')||'*'||quote_nullable($2)$$;
create function m1(text, anyelement) returns text language sql immutable as $$select coalesce($1,'')||'+'||quote_nullable($2)$$;
create function i1(text, anyelement) returns text language sql immutable as $$select $1||'-'||quote_nullable($2)$$;
create aggregate la(anyelement)(stype=text,sfunc=s1,mstype=text,msfunc=m1,minvfunc=i1,initcond='I',minitcond='MI');
create aggregate ls(anyelement)(stype=text,sfunc=s1);
create function ss(text,text) returns text language sql strict immutable as $$select $1||'*'||$2$$;
create function sm(text,text) returns text language sql strict immutable as $$select $1||'+'||$2$$;
create function si(text,text) returns text language sql strict immutable as $$select $1||'-'||$2$$;
create aggregate lx(text)(stype=text,sfunc=ss,mstype=text,msfunc=sm,minvfunc=si);
create table w(p int,i int,v text); insert into w values(1,1,null),(1,2,'a'),(1,3,'b'),(1,4,null),(1,5,null),(1,6,'c'),(2,1,null),(2,2,'x'),(3,1,'z');
select p,i,la(v) over q, ls(v) over q, lx(v) over q from w window q as (partition by p order by i rows between 1 preceding and current row) order by p,i;
select p,i,la(v) over q, ls(v) over q, lx(v) over q from w window q as (partition by p order by i) order by p,i;
select p,i,la(v) filter (where i<>3) over q, lx(v) filter(where i<>3) over q from w window q as (partition by p order by i rows between 1 preceding and 1 following exclude current row) order by p,i;
select p,i,la(v) over q, lx(v) over q from w window q as (partition by p order by i rows between 1 following and 2 following) order by p,i;
select la(v||case when random()<0 then '?' else '' end) over (order by p,i rows between 1 preceding and current row) from w;
prepare pp(int) as select $1+1; prepare nn as select 1;
execute pp(1); execute nn; select name,generic_plans,custom_plans from pg_prepared_statements order by 1;
execute pp(1); execute pp(1); execute pp(1); execute pp(1); execute pp(1); select name,generic_plans,custom_plans from pg_prepared_statements order by 1;
set plan_cache_mode=force_custom_plan; execute pp(1); select name,generic_plans,custom_plans from pg_prepared_statements order by 1; reset plan_cache_mode; 
select hash_array_extended(v,0) from (values('{101}'::varbit[])) x(v);
create domain dv as int default random(1,5); create type rt as (a int); create table rt1 of rt; 
create function rw() returns event_trigger language plpgsql as $$begin raise notice 'rewrite % %', pg_event_trigger_table_rewrite_oid()::regclass, pg_event_trigger_table_rewrite_reason(); end$$;
create event trigger erw on table_rewrite execute function rw();
create table r2(a int, b varchar(10), v int generated always as (a+1) virtual);
alter table r2 add d dv; alter table r2 alter b type varchar(20) using b::varchar(20); alter table r2 alter v type float8; alter table r2 alter b type varchar(5); alter type rt alter attribute a type text cascade;
alter table r2 add e int default 5; alter table r2 set access method heap; 
drop event trigger erw;
create type tr as range(subtype=text); alter type tr_multirange owner to postgres; alter type trmultirange owner to postgres; alter type multitr owner to postgres;
select proname, proowner::regrole from pg_proc where proname in ('tr','tr_multirange');
alter operator family integer_ops using btree add storage foo;
create table excluded(key int primary key, data text); insert into excluded values(1,'2') on conflict(key) do update set data=excluded.data returning *;
create table c1(x text collate "C", y text collate "POSIX", z text); 
set enable_sort=on; explain (costs off) select * from c1 order by x,y,z;
explain (costs off) select * from c1 where case when z='a' then 1 else 0 end = 0;
create temp table tt(a int); explain (verbose, costs off) select * from tt;
select currtid2('g','(0,1)'); select currtid2('nosuch','(0,1)');
set search_path=t580,pg_temp; create table tt(a text); select pg_typeof(a) from tt; insert into tt values('q'); select pg_typeof(a) from tt; reset search_path; 
drop rule if exists foo on no_such_schema.bar;
create table ck(a int); create table ck1() inherits(ck); alter table ck1 add constraint k check(a>0); alter table ck add constraint k check(a>0) not valid; alter table ck validate constraint k;
set vacuum_cost_delay='80.1ms'; show vacuum_cost_delay; set vacuum_cost_delay='900us'; show vacuum_cost_delay; set vacuum_cost_delay=2.5; show vacuum_cost_delay;
drop schema t580 cascade;
-- TOAST tables are in the catalogs, and nobody may change them.
create table big(a int, b text); create table small(a int);
select relname, reltoastrelid<>0 as has from pg_class where relname in ('big','small') order by 1;
select replace(t.relname,c.oid::text,'N') as name, t.relkind, t.relnamespace::regnamespace, array(select attname from pg_attribute where attrelid=t.oid and attnum>0 order by attnum) as columns from pg_class c join pg_class t on t.oid=c.reltoastrelid where c.relname='big';
select replace(i.indexrelid::regclass::text,c.oid::text,'N') as name, i.indisprimary, i.indkey from pg_class c join pg_index i on i.indrelid=c.reltoastrelid where c.relname='big';
create role reader; grant usage on schema pg_toast to reader; select has_schema_privilege('reader','pg_toast','usage'); revoke usage on schema pg_toast from reader; select has_schema_privilege('reader','pg_toast','usage'); drop role reader;
do $$begin execute format('drop table %s', (select reltoastrelid::regclass from pg_class where relname='big')); exception when others then raise notice '%', regexp_replace(sqlerrm,'\d+','N','g'); end$$;
-- Files
select pg_filenode_relation(0,pg_relation_filenode('big'))='big'::regclass as is_it; create temp table tf(a int); select pg_filenode_relation(0,pg_relation_filenode('tf')) is null as is_none;
select currtid2('big','(0,1)'); insert into big values(1); select currtid2('big','(0,1)');
-- Tables that aren't full from the start
create table half(a int, b text) with (fillfactor=50); insert into half select g, repeat('x',90) from generate_series(1,200) g; create table full1 as select * from half;
select (select max((ctid::text::point)[0]) from half) > 1.7*(select max((ctid::text::point)[0]) from full1) as is_larger;
-- Cursors
create index on half using hash(a); set enable_seqscan=off; set enable_bitmapscan=off; begin; declare c scroll cursor for select a from half where a=5; fetch from c; fetch from c; fetch backward from c; close c; declare n no scroll cursor for select a from half; fetch 2 from n; fetch backward from n; rollback; reset enable_seqscan; reset enable_bitmapscan;
-- Settings in EXPLAIN
set work_mem='8MB'; explain (settings, costs off) select 1; reset work_mem;
update pg_settings set setting='off' where name='enable_sort'; show enable_sort; reset enable_sort;
create function sets() returns text language sql set work_mem='3MB' set search_path from current as $$select current_setting('work_mem')$$; select sets(); select proconfig from pg_proc where proname='sets';
create rule wr as on insert to small do also with x as (select new.a+1 as v) insert into big select v from x; insert into small values(5); select * from big order by a; select pg_get_ruledef(oid) from pg_rewrite where rulename='wr';
create access method hash2 type index handler hashhandler; drop access method hash2;
create materialized view mv as select 1 as i; create unique index mvi on mv(i); refresh materialized view concurrently mv; select * from mv;
