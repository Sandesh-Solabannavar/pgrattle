-- What PostgreSQL 18.7 repaired and tests, and what 0.13.0 repaired.
create schema n3; set search_path=n3;
select right('hello', -2147483648), right('hello',-2147483647), left('hello', -2147483648), left('héllo',2147483647), right('héllo', 2147483647);
select to_char(1234567890, '999999999999V99'), to_char(12, '99V9999999999');
select to_char(92233720368547758::bigint, '9999999999999999999V999');
-- distinct on with srf
create table d (a int, b int); insert into d values (1,1),(1,2),(2,1),(2,3);
select d.* from d, (select distinct on (a) a, generate_series(1,2) g from d order by a) s where d.a=s.a order by 1,2;
select d.a, d.b, s.a from d left join (select distinct on (a) a, generate_series(1,2) g from d order by a) s on d.a=s.a order by 1,2;
select d.a from d left join (select distinct a, generate_series(1,2) g from d) s on d.a=s.a order by 1;
-- min/max with ties
create table mm (x int primary key, y int); insert into mm select g, g%3 from generate_series(1,100) g;
create index on mm(y); analyze mm;
select max(y) from mm order by 1 fetch first 1 row with ties;
select min(y) from mm order by max(y) fetch first 1 row with ties;
select max(x), min(y) from mm order by 2 fetch first 2 rows with ties;
select (select max(y) from mm where mm.x < d.a+10 order by 1 fetch first 1 row with ties) from d order by 1;
-- nondeterministic
create collation ci (provider = icu, locale = 'und-u-ks-level2', deterministic = false);
create table ca (x text); insert into ca values ('abc'),('ABC'),('def');
create table cb (x text); insert into cb values ('abc'),('ABC'),('Abc'),('ghi');
select * from ca where x collate ci in (select x from cb) order by x collate "C";
select * from ca where x in (select x collate ci from cb) order by x collate "C";
select count(*) from ca, cb where ca.x = cb.x collate ci;
select count(*) from ca where exists (select 1 from cb where cb.x = ca.x collate ci);
select count(*) from ca left join (select distinct x from cb) s on s.x = ca.x collate ci;
select count(*) from ca left join (select x from cb group by x) s on s.x = ca.x collate ci;
create table cu (x text primary key); insert into cu values ('abc'),('ABC'),('Abc');
select count(*) from ca left join cu on cu.x = ca.x collate ci;
select count(*) from cu a join cu b on a.x = b.x collate ci;
select count(*) from cu a join cu b on a.x = b.x;
select x, count(*) from (select x collate ci as x from cb) s group by x having x = 'ABC' order by 2;
select * from (select distinct x collate ci as x from cb) s where x collate "C" = 'ABC';
select * from (select x collate ci as x, count(*) from cb group by 1) s where (case x collate "C" when 'ABC' then true else false end);
select * from (select x collate ci as x, row_number() over (partition by x collate ci order by x collate "C") n from cb) s where x collate "C" = 'abc' order by n;
select x from cb order by x collate ci, x collate "C";
select x from cb order by x collate ci, x collate "C" desc;
select x collate ci as y from cb order by x collate ci, x collate "C" desc limit 2;
select array_agg(x order by x collate ci, x collate "C" desc) from cb;
select array_agg(x order by x collate ci desc, x collate "C") from cb;
-- partition pruning
create table rp (a int, b int, c int) partition by range (a, b, c);
create table rp1 partition of rp for values from (minvalue, minvalue, minvalue) to (1, 5, 10);
create table rp2 partition of rp for values from (1, 5, 10) to (1, maxvalue, maxvalue);
create table rp3 partition of rp for values from (1, maxvalue, maxvalue) to (2, minvalue, minvalue);
create table rp4 partition of rp for values from (2, 1, 1) to (3, minvalue, 0);
create table rpd partition of rp default;
insert into rp select a, b, c from generate_series(0,4) a, generate_series(0,10,5) b, generate_series(0,20,10) c;
select tableoid::regclass, count(*) from rp group by 1 order by 1;
select count(*) from rp where a = 1;
select count(*) from rp where a <= 1;
select count(*) from rp where a < 1;
select count(*) from rp where a > 1;
select count(*) from rp where a >= 1;
select count(*) from rp where a = 1 and b = 5;
select count(*) from rp where a = 1 and b <= 5;
select count(*) from rp where a = 1 and b < 5;
select count(*) from rp where a = 1 and b > 5;
select count(*) from rp where a = 1 and b >= 5;
select count(*) from rp where a = 2 and b = 0;
select count(*) from rp where a = 2 and b < 1;
select count(*) from rp where a = 2;
select count(*) from rp where a > 2;
select count(*) from rp where a >= 3;
select count(*) from rp where a = 3;
select count(*) from rp where a = 3 and b < 1;
select count(*) from rp where a = 2 and b = 1 and c < 1;
select count(*) from rp where a = 1 and b = 5 and c < 10;
select count(*) from rp where a = 1 and b = 5 and c >= 10;
select count(*) from rp where a = 1 and c = 10;
select count(*) from rp where b = 5;
create table r2 (a int, b int) partition by range (a, b);
create table r2a partition of r2 for values from (1, minvalue) to (1, maxvalue);
create table r2b partition of r2 for values from (2, 10) to (4, maxvalue);
create table r2c partition of r2 for values from (5, maxvalue) to (7, minvalue);
create table r2d partition of r2 default;
insert into r2 select a,b from generate_series(0,8) a, generate_series(0,20,10) b;
select a, count(*), (select count(*) from r2 x where x.a = r2.a) from r2 group by a order by a;
select v, (select count(*) from r2 where a < v), (select count(*) from r2 where a <= v), (select count(*) from r2 where a > v), (select count(*) from r2 where a >= v), (select count(*) from r2 where a = v and b < 10), (select count(*) from r2 where a = v and b >= 10) from generate_series(-1,9) v;
select count(*) from r2 where a = 5; select count(*) from r2 where a = 7;
select count(*) from r2 where a >= 7; select count(*) from r2 where a > 4; select count(*) from r2 where a > 4 and a <= 5;
select count(*) from r2 where a <= 4; select count(*) from r2 where a = 4 and b > 100;
-- jsonpath with gin
create table j (id int, v jsonb); insert into j values (1,'"scalar"'),(2,'["scalar"]'),(3,'{"a":"scalar"}'),(4,'{"a":42}'),(5,'42'),(6,'{"a":1,"b":2}'),(7,'{"a":1}'),(8,'{"b":2}'),(9,'{"a":[1,2]}');
create index j1 on j using gin (v);
set enable_seqscan=off;
select id from j where v @@ 'strict $ == "scalar"' order by id;
select id from j where v @@ '$ == "scalar"' order by id;
select id from j where v @? 'strict $ ? (@ == "scalar")' order by id;
select id from j where v @@ '!($.a == 1 && $.b == 2)' order by id;
select id from j where v @@ '!($.a == 1 || $.b == 2)' order by id;
select id from j where v @@ '!(!($.a == 1) || $.b == 2)' order by id;
select id from j where v @@ '$.a == "42".double()' order by id;
select id from j where v @@ '$ == "42".double()' order by id;
select id from j where v @@ '$.a == -(-42)' order by id;
select id from j where v @@ '$.a[*] == 2' order by id;
create index j2 on j using gin (v jsonb_path_ops); drop index j1;
select id from j where v @@ 'strict $ == "scalar"' order by id;
select id from j where v @@ '!($.a == 1 && $.b == 2)' order by id;
select id from j where v @@ '$.a == "42".double()' order by id;
select id from j where v @@ '$.a[*] == 2' order by id;
reset enable_seqscan;
-- json
select json_value(v, '$.a' returning jsonb) from j order by id;
select json_value(v, '$.a' returning json) from j order by id;
select json_value(v, '$.a' default 'none' on empty default 'bad' on error) from (values (1,'{"a":1}'::jsonb),(2,null),(3,'{}'),(4,null),(5,'{"a":[1]}'),(6,null)) t(i,v) order by i;
select json_query(v, '$.a' default '"none"' on empty) from (values (1,'{"a":1}'::jsonb),(2,'{}'),(3,null)) t(i,v) order by i;
select json_value('{}', '$.a' returning int default (1/0) on empty);
select * from json_table('[1,2,3]'::jsonb, '$[*] ? (@ > $x)' passing (select 1) as x columns (a int path '$'));
select * from json_table('["a","b"]'::jsonb, '$[*] ? (@ > $x)' passing 'a' || '' as x columns (a text path '$'));
select * from json_table('[1,2,3]'::jsonb, '$[*] ? (@ > $x)' passing (select max(a) from d) as x columns (a int path '$'));
-- insert with subselect subscripts
create table ar (a int[], b int); insert into ar (a[(select 1)], b) values (1,1),(2,2);
insert into ar (a[(select max(b) from ar)], b) values (5,(select 7)),(6,8);
select * from ar order by b;
-- copy where negated
copy d from stdin where not a = 1;
1	5
9	9
\.
copy d from stdin where not (a in (1,2) or b > 100);
1	5
7	7
8	101
\.
select * from d order by 1,2;
-- not null no inherit
create table nn (a int not null no inherit, b int);
create table np (like nn including constraints) partition by range (b);
create table np (like nn including all) partition by range (b);
create table np (like nn) partition by range (b);
select conname, connoinherit from pg_constraint where conrelid = 'np'::regclass;
-- drop, add, primary key
create table pk (a int not null, b int); insert into pk values (1,1);
alter table pk drop column a, add column a int, add primary key (a);
alter table pk drop column a, add column a serial, add primary key (a);
select * from pk;
-- polymorphic
create function mf(anycompatiblemultirange, anycompatible) returns anycompatiblemultirange language plpgsql as $$declare x $0%type; y $1%type; begin y := $1; x := $1 + multirange(range_x) from (select int4range(1,2)) s(range_x); return x; end$$;
select mf(int4multirange(int4range(5,6)), 1);
create function mg(anycompatiblemultirange) returns anycompatiblerange language plpgsql as $$begin return range_merge($1); end$$;
select mg('{[1,2],[7,9]}'::int4multirange), mg('{[1,2],[7,9.5]}'::nummultirange);
create function mh(x anycompatiblerange, out y anycompatiblemultirange) language plpgsql as $$begin y := multirange(x); end$$;
select mh(int4range(1,5)), pg_typeof(mh(int4range(1,5)));
create function anyf() returns "any" language sql as 'select 1';
create function anyf(int) returns "any" language plpgsql as 'begin return 1; end';
create function anyf(x "any") returns int language sql as 'select 1';
create function anyf(out x "any") language sql as 'select 1';
-- bpchar
create table bp (x bpchar); insert into bp values ('a'),('a  '),('a '),('b'),('b '); create index on bp(x); vacuum analyze bp;
set enable_seqscan=off; set enable_bitmapscan=off;
select octet_length(x) from bp where x = 'a' order by 1;
select x, count(*) from bp group by x order by x;
reset enable_seqscan; reset enable_bitmapscan;
-- cluster after aborted subtransaction's update
create table cl (a int primary key, b int); insert into cl select g,g from generate_series(1,5) g;
begin; update cl set b=0 where a=1; savepoint s; update cl set b=100 where a<=3; rollback to s; cluster cl using cl_pkey; select * from cl order by a; commit;
select * from cl order by a;
begin; savepoint s; update cl set b=100; rollback to s; alter table cl alter b type bigint; update cl set b=b+1; commit; select * from cl order by a;
-- memoize-ish
create table m1 (a int, p int); insert into m1 select g%5, g%3 from generate_series(1,40) g; create table m2 (k int, w int); insert into m2 select g, g*2 from generate_series(0,20) g; create index on m2(k); analyze m1; analyze m2;
select sum(c) from (select (select count(*) from m1 x join m2 on m2.k = x.a + o.p where x.p = o.p) c from m1 o) s;
select (select count(*) from m1 x join m2 on m2.k = abs(o.p - x.a) + o.p) c, o.p from m1 o group by o.p order by 2;
reset enable_seqscan; reset enable_bitmapscan; set client_min_messages = warning;
-- $0
create function z1(anyelement) returns anyelement language plpgsql as $$begin $0 := $1; return $0; end$$;
select z1(5), z1('a'::text);
create function z2(anyelement) returns anyarray language plpgsql as $$declare r $0%type; begin r := array[$1]; return r; end$$;
select z2(5);
create function z3(int) returns int language plpgsql as $$begin $0 := $1; return $0; end$$;
select z3(5);
create function z4(anyelement) returns setof anyelement language plpgsql as $$declare x $0%type := $1; begin return next x; return next $0; end$$;
select z4(5);
create function z5(a anyelement, out b anyelement) language plpgsql as $$declare x $0%type; begin b := a; end$$;
select z5(5);
create function z6(anyelement) returns anyelement language plpgsql as $$declare x $0%type; y alias for $0; begin y := $1; return $0; end$$;
select z6(1.5);
select $0;
select $0 + 1;
create function z7(anyelement, x int[]) returns int language plpgsql as $$declare a $1%type; b $2%type := '{1,2}'; begin a := $1; return b[2]; end$$;
select z7('a'::text, '{4}');
create or replace function z8(anyrange) returns anymultirange language plpgsql as $$begin $0 := multirange($1); $0 := $0 + $0; return $0; end$$;
select z8(int4range(1,3));
-- Types with their own casts to JSON
drop schema if exists n1 cascade; create schema n1; set search_path=n1;
create type e1 as enum('a','b');
create function ej(e1) returns json language sql as $$ select json_build_object('is', $1::text) $$;
create cast (e1 as json) with function ej(e1);
create type c1 as (x int, e e1);
select to_json('a'::e1), to_jsonb('b'::e1), to_json(array['a','b']::e1[]), to_json(row(1,'a')::c1), row_to_json(row(1,'a'::e1)), json_agg(e) from (values ('a'::e1),('b'),(null)) v(e);
create domain d1 as e1;
select to_json('a'::d1), json_build_array('a'::e1, 1), json_build_object('k','a'::e1), json_object('k': 'a'::e1), json_array('a'::e1,'b'::d1), jsonb_agg(row(1,'b'::e1)::c1), json_scalar('a'::e1);
select json_build_object('a'::e1, 1);
select json_object_agg('z','a'::e1);
create table big as select i, (array['a','b'])[i%2+1]::e1 e from generate_series(1,300000) i;
select md5(string_agg(to_json(e)::text,'' order by i)) from big;
select count(*) from big where to_json(e)->>'is' = 'a';
create function f(int) returns bool language plpgsql immutable as $$ begin return $1 >= 0; end $$;
create domain dd as int check (f(value));
select count(i::dd) from big;
select count(*) from big where i::dd > 5;
select sum(i::dd) from big;
create function mk() returns void language plpgsql security definer set search_path=n1 as $$ begin create temp table tt(a int); insert into tt values (1); end $$;
select mk(); select * from tt; create temp table t3(a int); select * from pg_temp.t3; 
-- Foreign keys through a cast
drop schema if exists n2 cascade; create schema n2; set search_path=n2;
create type e as enum('one','two','three');
create function e2i(e) returns int language plpgsql immutable as $$ begin return case $1::text when 'one' then 1 when 'two' then 2 else 1 end; end $$;
create cast (e as int) with function e2i(e) as implicit;
create table p(id int primary key); insert into p values (1),(2),(3);
create table k(a e references p on delete cascade, b int); insert into k values ('one',1),('two',2),('three',3);
delete from p where id=2; select * from k;
delete from p where id=3; select * from k;
delete from p where id=1; select * from k;
insert into k values ('two',1);
insert into p values (1),(2);
create table k2(a e, b int); insert into k2 values ('one',1),('two',2),('three',3);
alter table k2 add constraint k2f foreign key(a) references p;
delete from p where id=1;
update p set id=5 where id=1;
update k2 set a='one' where b=2; delete from p where id=2; table p;
create table pp(a e, b int) partition by list(a); create table pp1 partition of pp for values in ('one'); create table pp2 partition of pp for values in ('two','three');
insert into p values (1); insert into pp values ('one',1),('three',2); alter table pp add foreign key(a) references p on delete cascade; insert into pp values ('two',1); delete from p; select * from pp;
-- Names, points and boxes, letter by letter
create temp table nm(n name, t text); insert into nm values ('abc','x');
update nm set n[1]='z'; update nm set n[62]='z'; update nm set n[63]='z'; update nm set n[-1]='z'; select n, n[0], n[1], n[3] from nm;
update nm set n[0]='é'; update nm set n[1:2]='{a,b}';
create temp table pt(p point, b box); insert into pt values ('(1,2)','(1,2),(3,4)');
update pt set p[0]=5; update pt set p[1]=6, b[0]='(9,9)'; select * from pt; update pt set p[2]=1; select p[0], p[2], b[1], b[0][1] from pt;
-- JSON of many levels, and what is wrong with it
select length((repeat('[',14000)||repeat(']',14000))::jsonb::text), length((repeat('{"a":',9000)||1||repeat('}',9000))::json::text);
select count(*) from jsonb_path_query((repeat('{"a":',3000)||1||repeat('}',3000))::jsonb, '$.**') x;
select '[,1]'::json;
select '[,1]'::jsonb;
select '[}'::json;
select '[1,]'::json;
select '[1,}'::json;
select '[1 1]'::json;
select '{,}'::json;
select '{"a",}'::json;
select '{"a":}'::json;
select '{"a":,}'::jsonb;
select '{"a":1,}'::json;
select '{"a":1 1}'::json;
select '{1:1}'::json;
select '['::json;
select '[1'::json;
select '[1,'::json;
select '{'::json;
select '{"a"'::json;
select '{"a":'::json;
select '{"a":1'::json;
select '{"a":1,'::json;
select ''::json;
select ','::json;
select '1 1'::json;
select '[:]'::json;
select '[[,]]'::json;
select '{"a":[,]}'::json;
select '[xx]'::json;
select '[1,xx]'::jsonb;
select '[1,:]'::jsonb;
select ']'::json;
select '}'::json;
select ':'::json;
-- Arrays differ if their shapes do
select array[1,2] = array[[1],[2]], array[1,2] < array[[1],[2]], count(distinct a) from (values (array[1,2]),(array[[1],[2]]),('[2:3]={1,2}')) t(a);
-- A view's rows that aren't seen can't be changed through it
create table vb (a int primary key, b text, c text); insert into vb values (1, 'hidden', 'x'), (2, 'seen', 'y');
create view vv as select * from vb where b = 'seen';
insert into vv values (1, 'seen', 'new') on conflict (a) do update set c = excluded.c;
insert into vv values (2, 'seen', 'new') on conflict (a) do update set c = excluded.c;
insert into vv values (2, 'seen', 'new') on conflict (a) do update set b = 'gone' returning *;
select * from vb order by a;
-- Policies of partitions that have their columns in another order
create role n9u; grant usage on schema n2 to n9u;
create table rl (a int, b text, c int, primary key (a)) partition by list (a);
create table rl1 (c int, x int, b text, a int not null); alter table rl1 drop column x; alter table rl attach partition rl1 for values in (1, 2, 3);
alter table rl enable row level security; grant all on rl to n9u;
create policy r on rl for select using (c < 10); create policy i on rl for insert with check (c < 100); create policy u on rl for update using (c < 5) with check (c < 50);
insert into rl values (1, 'one', 1), (2, 'two', 7), (3, 'three', 20);
set role n9u;
insert into rl values (1, 'x', 2) on conflict (a) do update set c = excluded.c returning *;
insert into rl values (1, 'x', 60) on conflict (a) do update set c = excluded.c;
insert into rl values (2, 'x', 2) on conflict (a) do update set c = excluded.c;
insert into rl values (3, 'x', 2) on conflict (a) do update set c = excluded.c where excluded.a = 0;
merge into rl using (values (1, 60)) s(a, c) on rl.a = s.a when matched then update set c = s.c;
merge into rl using (values (1, 3)) s(a, c) on rl.a = s.a when matched then update set c = s.c returning rl.*;
merge into rl using (values (3, 3)) s(a, c) on rl.a = s.a when not matched then insert values (3, 'm', 200);
select * from rl order by a;
reset role; drop table rl; revoke all on schema n2 from n9u; drop role n9u;
-- What the catalogs say about domains, arrays and the columns of indexes
create domain dt as text collate "C"; create domain da as int[]; create table ct (d dt, m macaddr8, t text, n name, ar int[], p polygon);
create index c1 on ct using hash (t); create index c2 on ct (n, d); create index c3 on ct using gin (ar); create index c4 on ct using gist (p);
select attrelid::regclass, attname, atttypid::regtype, attlen, attbyval, attalign, attstorage, attcollation::regcollation from pg_attribute where attrelid in ('ct'::regclass, 'c1'::regclass, 'c2'::regclass, 'c3'::regclass, 'c4'::regclass) and attnum > 0 order by 1, attnum;
select typname, typcategory, typispreferred, typalign, typndims, typoutput, typsend, typanalyze from pg_type where typname in ('dt', 'da', '_dt', '_da', 'e', '_e') and typnamespace = 'n2'::regnamespace order by 1;
-- Statements that were taken though they shouldn't
create index on vb (a) where random() > 0.5;
insert into k2 values ('one', 1) on conflict (a) do update set b = b;
create table lk (like vb including nosuch);
create table hr (r k2, x int) partition by list (r); create table hr1 partition of hr for values in (row('one', 1)::k2); alter table k2 alter b type bigint; alter table k2 add z int;
-- Sorting by an operator that is named
create table so (a text collate "en-US-x-icu", b varchar(5) collate "en-US-x-icu", c char(5), n int);
insert into so values ('b', 'b', 'b', 1), ('A', 'A', 'A', 2), ('a', 'a', 'a', 3), ('B', 'B', 'B', 4), ('_', '_', '_', 5);
select string_agg(a, '' order by a), string_agg(a, '' order by a using ~<~), string_agg(distinct a, '' order by a using ~<~), string_agg(b, '' order by b using ~>~) from so;
select a from so order by a using ~<~; select a x from so order by x using ~>~; select n from so order by a using operator(pg_catalog.~<~);
select c from so order by c using ~<~; select a, row_number() over (order by a using ~<~) from so order by 2;
select n from so order by n using <=; select n from so order by n using ~~; select n from so order by n using @@@;
select point '(1,1)' p order by p using <<; select json '1' j order by j using <;
drop schema n1, n2, n3 cascade;
