-- Collations: objects, languages, what an expression has, letters, equal texts that differ, indexes, partitions and functions.
create database d10;
\c d10
create collation ci (provider=icu, locale='und-u-ks-level2', deterministic=false);
create collation accents (provider=icu, locale='@colStrength=primary;colCaseLevel=yes', deterministic=false);
create collation numbers (provider=icu, locale='en-u-kn-true');
create collation odd (provider=icu, locale='', rules='&a<g');
create collation wrong (provider=icu, locale='', rules='!!x');
create collation wrong (provider=foo, locale='x');
create collation wrong (locale='C.UTF-8', deterministic=false);
create collation c3 from "C";
create collation if not exists c3 (locale='C');
select collname, collprovider, collisdeterministic, collencoding, collcollate, collctype, colllocale, collicurules, collversion from pg_collation where oid>=16384 order by collname collate "C";
create table w(t text);
insert into w values('a'),('B'),('b'),('Z'),('z'),('ä'),('é'),('e'),('E'),('co-op'),('coop'),('co op'),('ñ'),('n'),('o'),('ö'),('zz'),('x10'),('x9'),('ß'),('ss'),('ch'),('cz'),('d'),('g'),('ł'),('l'),('あ'),('ア'),('中'),('1'),('_'),('Å'),('i'),('ı'),('I');
select string_agg(t,' ' order by t collate "en-x-icu") from w;
select string_agg(t,' ' order by t collate "sv-x-icu") from w;
select string_agg(t,' ' order by t collate "cs-x-icu") from w;
select string_agg(t,' ' order by t collate "tr-x-icu") from w;
select string_agg(t,' ' order by t collate numbers) from w;
select string_agg(t,' ' order by t collate odd) from w;
select string_agg(t,' ' order by t collate "C") from w;
select string_agg(t,' ' order by t collate "en_US") from w;
select min(t collate "en-x-icu"), max(t collate "en-x-icu"), min(t collate "C"), max(t collate "C") from w;
select t from w order by t collate "de-x-icu" desc limit 3;
-- What an expression has.
create table t(a text collate "en-x-icu", b text collate "C", c text, i int);
insert into t values('a','B','c',1),('B','a','C',2),('b','A','B',3);
select pg_collation_for(a), pg_collation_for(b), pg_collation_for(c), pg_collation_for('x'), pg_collation_for(a||c), pg_collation_for(a||b), pg_collation_for(a||(b collate "C")) from t limit 1;
select a||b from t order by 1;
select distinct a||b from t;
select a from t where a < b;
select a from t where a < b collate "C";
select a from t where a collate "C" < b collate "en-x-icu";
select a from t union select b from t order by 1;
select a from t union all select b from t order by 1;
select a collate "C" from t union select b from t order by 1;
select greatest('a','B' collate "en-x-icu"), least('a','B' collate "C"), 'a' < 'B' collate "en-x-icu", ('a','b') < ('B' collate "en-x-icu",'c');
select i collate "C" from t;
with recursive r(x) as (select 'a' collate "C" union all select (x||'b') collate "en-x-icu" from r where length(x)<3) select * from r;
-- Letters.
select initcap('hello woRLD foo''s BAR-baz ǆx ßa' collate "en-x-icu"), initcap('ijsland Ijs' collate "nl-x-icu"), upper('άλφα ΐ ὅ' collate "el-x-icu"), upper('ß' collate "en-x-icu");
select lower('ΑΣ İI' collate "tr-x-icu"), upper('iı' collate "tr-x-icu"), casefold('İIıẞς' collate "pg_unicode_fast"), casefold('İIıẞς' collate "pg_c_utf8"), lower('ÁA' collate "C"), upper('áa' collate "C");
select 'ÁA' ilike 'áa' collate "C", 'İA' ilike 'ia' collate "tr-x-icu", 'á' ~* 'Á' collate "C", 'á' ~ '\w' collate "C", 'á' ~ '\w' collate "en-x-icu";
-- Texts that differ and are equal.
create table n(x text collate ci primary key, y int);
insert into n values('abc',1),('Def',2);
insert into n values('ABC',3);
insert into n values('ABC',3) on conflict(x) do update set y=n.y+10 returning *;
select * from n where x='DEF'; select * from n where x in ('aBc','q'); select * from n where x like 'AB%'; select * from n where x like '%b_';
select * from n where x ~ 'a';
select * from n where x ilike 'a';
create index on n(x text_pattern_ops);
create table f(z text collate ci references n on update cascade, k int);
insert into f values('ABC',1),('dEF',2),('nope',3);
insert into f values('ABC',1),('dEF',2);
update n set x='Abc' where x='abc'; table f;
delete from n where x='def';
create table g(z text references n);
select x, count(*) from (values('a' collate ci),('A'),('b')) v(x) group by x order by x;
select count(distinct x) from (values('a' collate ci),('A'),('b')) v(x);
select distinct x from (values('a' collate ci),('a'),('b')) v(x) order by x;
select x, rank() over(order by x), count(*) over(partition by x) from (values('a' collate ci),('b'),('B')) v(x) order by 2,3;
select v.x, w.x from (values('a' collate ci),('B')) v(x) join (values('A' collate ci),('b')) w(x) using(x) order by 1;
select 'a' collate ci in (select 'A'), 'e' = 'é' collate accents, 'e' = 'E' collate accents;
select replace('aXbxc' collate ci,'x','-'), strpos('aXbxc' collate ci,'BX'), split_part('aXbxc' collate ci,'x',2), string_to_array('aXbxc' collate ci,'x','A'), array_position(array['abc'],'ABC' collate ci), array_remove(array['abc','d'],'ABC' collate ci), array_replace(array['abc','d'],'ABC' collate ci,'e'), array['a'] @> array['A' collate ci];
-- Tables, indexes and types.
create index t1 on t(a); create index t2 on t(a collate "C"); create index t3 on t((a||c) collate "C"); create index t4 on t(a collate "en-x-icu", b);
create index t5 on t(i collate "C");
select pg_get_indexdef(oid) from pg_class where relname ~ '^t[1-4]$' order by relname;
create domain dom as text collate ci check (value <> 'BAD');
select 'bad'::dom; select 'x'::dom = 'X';
create type pair as (p text collate "C", q int);
create view v as select a, b collate "POSIX" as b2, ('4' collate "C")::int as n from t where c > 'a' collate "C";
\d v
select pg_get_viewdef('v'::regclass);
create table l(like t); alter table l alter a type text collate "de-x-icu", add z text default 'x' collate "C";
\d l
-- Partitions.
create table p(x text collate ci) partition by list(x);
create table p1 partition of p for values in ('abc','ABC'); create table p2 partition of p for values in ('Abc'); create table p3 partition of p default;
insert into p values('ABC'),('abc'),('b'); select tableoid::regclass, x from p order by x collate "C"; select * from p where x='Abc' order by x collate "C";
create table r(x text collate "en-x-icu") partition by range(x);
create table r1 partition of r for values from ('a') to ('F'); create table r2 partition of r for values from ('E') to ('G'); create table r2 partition of r for values from ('F') to ('Z');
insert into r values('B'),('b'),('f'),('E'); insert into r values('zz'); select tableoid::regclass, x from r order by x; select * from r where x<'c' order by x;
\d+ r1
create table h(x text collate ci) partition by hash(x); create table h1 partition of h for values with (modulus 2, remainder 0); create table h2 partition of h for values with (modulus 2, remainder 1);
insert into h values('a'),('A'),('b'),('B'); select count(distinct tableoid) from h where x='a';
-- Functions.
create function lt(x text, y text) returns bool language plpgsql as $$ declare z text := x; w text collate "C" := y; begin return z < y; end $$;
create function lt2(x text, y text) returns bool language plpgsql as $$ declare w text collate "POSIX" := y; begin return x < w; end $$;
create function lt3(text, text) returns bool language sql as 'select $1 < $2 limit 1';
select lt('a','B' collate "en-x-icu"), lt('a','B' collate "C"), lt2('a','B'), lt3('a','B' collate "en-x-icu"), lt3('a','B' collate "C");
select lt2('a','B' collate "en-x-icu");
create function bad() returns int language plpgsql as $$ declare z int collate "C"; begin return 1; end $$;
select json_value('{"a":"A"}','$.a' returning dom)='a', json_value('{"a":"A"}','$.a' returning text default 'b' collate "C" on error);
-- What needs a collation.
create collation gone from "C"; create view v1 as select 'a' collate gone as x; create type p5 as (q int, s text collate gone); create table t9(a text collate gone, b int); create index i9 on t9((b::text) collate gone);
drop collation gone;
drop collation gone cascade;
\d p5
\d t9
alter collation c3 rename to "odd"; alter collation c3 rename to c4; create schema s; alter collation c4 set schema s; drop schema s cascade;
alter collation "en-x-icu" refresh version; alter collation "default" refresh version;
\c postgres
