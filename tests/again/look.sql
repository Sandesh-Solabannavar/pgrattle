\d+ s1.t
\d+ refs
\d+ v
\d+ mv
\d sq
\dT+
\dD+
\df+ public.*
\du+
\dn+
\dp *.*
\drds
\dd *.*
select conname, pg_get_constraintdef(oid), obj_description(oid) from pg_constraint where connamespace not in (11, 12) and conname !~ '^pg_' order by 1;
select tgname, pg_get_triggerdef(oid) from pg_trigger order by 1;
select polname, obj_description(oid, 'pg_policy') from pg_policy order by 1;
select obj_description(oid, 'pg_proc') from pg_proc where proname = 'twice';
select * from s1.t order by id; select * from refs order by id; select * from v; select * from mv; select * from sq;
select nextval('sq') > 10;
select oid::regclass, relname from pg_class where relname like 'gone%';
insert into refs(t, note) values (2, 'later'); insert into s1.t(id, n) values (99, 3000);
delete from refs where note like 'later%' returning note;
set role ann; select id, m from s1.t order by 1; select p from s1.t; select twice(1); reset role;
set role bob; select count(*) from refs where note <> 'later!'; reset role;
call p(1); select 0::posint; select (1,null)::pairs;
\d+ ag_p
\d+ ag_p2
\d ag_p21
select tableoid::regclass, * from ag_p order by a;
\d ag_f
delete from ag_p where a = 5;
\d+ ag_h1
select tableoid::regclass, * from ag_h order by a;
\d+ ag_u
select * from ag_u;
\d ag_d
select * from ag_d order by a;
select datname, pg_get_userbyid(datdba), shobj_description(oid, 'pg_database') from pg_database order by 1;
select has_database_privilege('keeper', 'target', 'create');
\c target
show work_mem;
select count(*), max(id), count(distinct m) from noted;
select plain(n) from noted n where length(note) = 9 and m = 'sad' and note like 'o%';
select * from noted where id = 2500;
\c source
select count(*), max(id), count(distinct m) from noted;
\c postgres
select xmin, count(*), min(a), max(a) from versions group by xmin order by min(a);
set enable_seqscan = off; set enable_bitmapscan = off;
explain (costs off) select * from conditions where s in ('a', 'b') order by id;
explain (costs off) select * from conditions where n not in (1, 2.5) order by id;
explain (costs off) select * from conditions where v like 'a%' order by id;
explain (costs off) select * from conditions where s not ilike 'a%' order by id;
explain (costs off) select * from conditions where s is not distinct from 'x' order by id;
explain (costs off) select * from conditions where r && int4range(1, 3) and a @> array[1, 2] order by id;
explain (costs off) select * from conditions where s similar to 'a%' order by id;
explain (costs off) select * from conditions order by (s in ('a', 'b'));
begin; insert into conditions values (1, 'a') on conflict (id) where s in ('a', 'b') do nothing; rollback;
select * from calls.v; begin; insert into calls.t values (2) returning *; rollback;
select pg_get_viewdef('calls.v'::regclass), pg_get_indexdef('calls.t_f_idx'::regclass);
