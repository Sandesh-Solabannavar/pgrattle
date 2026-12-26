select 1 as a\; create type mood as enum('sad', 'ok')\; create table kk(m mood, n mood[])\; insert into kk values ('ok', '{sad}')\; select * from kk;
create schema new\; create domain new.d as int\; create table new.t(x new.d);
create type half as enum('a')\; select 1::nosuch;
select 'a'::half;
create type half as enum('a')\; create table h(x half)\; selec 1;
select 'a'::half;
do $$ begin execute 'create type inner_ty as (a int); create table it(x inner_ty)'; end $$;
insert into it values (row(1)) returning *;
begin\; create type late as enum('x')\; create table l(x late)\; commit\; select * from l;
-- The rows of a function that takes any number of names, and one with several results, which runs once.
create table pk1(id int primary key, i int, g int generated always as (i*2) stored); create table pk2(id int primary key, v int, hidden text);
create publication pa for table pk1; create publication pb for table pk2 (id, v) where (v > 5); create publication pc for table pk1 with (publish_generated_columns = stored);
select p.pubname, c.relname, gpt.attrs, gpt.qual is null from pg_publication p, lateral pg_get_publication_tables(p.pubname) gpt, pg_class c where c.oid = gpt.relid and p.pubname in ('pa','pb','pc') order by 1,2;
SELECT DISTINCT (CASE WHEN (array_length(gpt.attrs, 1) = c.relnatts) THEN NULL ELSE gpt.attrs END) FROM pg_publication p, LATERAL pg_get_publication_tables(p.pubname) gpt, pg_class c WHERE gpt.relid = 'pk2'::regclass AND c.oid = gpt.relid AND p.pubname IN ('pb');
select pg_typeof(attrs), array_length(attrs,1), array_ndims(attrs) from pg_get_publication_tables('pb');
SELECT a.attnum, a.attname, a.atttypid, a.attnum = ANY(i.indkey), a.attgenerated != '' FROM pg_catalog.pg_attribute a LEFT JOIN pg_catalog.pg_index i ON (i.indexrelid = pg_get_replica_identity_index('pk2'::regclass)) WHERE a.attnum > 0::pg_catalog.int2 AND NOT a.attisdropped  AND a.attrelid = 'pk2'::regclass ORDER BY a.attnum;
SELECT DISTINCT pg_get_expr(gpt.qual, gpt.relid) FROM pg_publication p, LATERAL pg_get_publication_tables(p.pubname) gpt WHERE gpt.relid = 'pk2'::regclass AND p.pubname IN ('pb');
SELECT DISTINCT N.nspname, C.relname, (CASE WHEN (array_length(gpt.attrs, 1) = c.relnatts) THEN NULL ELSE gpt.attrs END) as x FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace, lateral pg_get_publication_tables('pa', 'pb') gpt where gpt.relid=c.oid order by 2;
drop publication pa, pb, pc; drop table pk1, pk2;
