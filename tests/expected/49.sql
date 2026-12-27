-- ca
\c -
create schema of_ca; set search_path=of_ca;
select '{abcde,a}'::char(4)[], '{abcde,a}'::varchar(4)[], '{1.234,2}'::numeric(5,1)[], '{2020-01-01 01:02:03.456789}'::timestamp(2)[], '{101}'::bit(5)[];
create table ca(a char(4)[], n numeric(5,1)[], v varchar(3)[], t timestamp(1)[]);
insert into ca values ('{ab,abcd}','{1.25,3}','{abc}','{2020-01-01 01:02:03.456789}');
insert into ca values ('{abcde}');
insert into ca values (array['ab','c'],array[1.25,3],array['ab ','abc   ']);
select a, n, v, t, a[1]||'|', a[1]='ab', a = '{ab,abcd}', a = array['ab','abcd'], a @> '{ab}', 'ab'=any(a), array_to_string(a,','), to_json(a), octet_length(a[1]), a::text, a||'x', unnest(a) from ca;
select array_agg(c), min(c)||'|', octet_length(max(c)), array_agg(c)::text from (values ('ab'::char(4)),('abcd')) t(c);
select array['ab'::char(4)], array['ab'::char(4),'c'::char(2)], array['ab'::char(4)] = array['ab'::char(9)], array['ab'::char(4)] = '{ab}';
select format_type(atttypid,atttypmod) from pg_attribute where attrelid='ca'::regclass and attnum>0;
select 'ab  '::bpchar, octet_length('ab  '::bpchar), 'ab  '::bpchar||'|', 'ab  '::bpchar = 'ab', to_json('ab  '::bpchar), length('ab  '::bpchar);
create table cb(b bpchar); insert into cb values('ab  '),('c'); select b, octet_length(b), b='ab' from cb; select distinct b from (select b from cb union all select 'ab') x order by 1;
drop table ca, cb;

-- srt
\c -
create schema of_srt; set search_path=of_srt;
set enable_hashagg=off;
select string_agg(i::text,',') from (select i from generate_series(1,50) i order by (i*7)%5 ) x;
select string_agg(i::text,',') from (select i from generate_series(1,50) i order by (i*7)%5 limit 8) x;
select string_agg(i::text,',') from (select i from generate_series(1,50) i order by (i*7)%5 limit 30) x;
select string_agg(i::text,',') from (select i from generate_series(1,1900) i order by (i*7919)%11 desc) x;
select string_agg(i::text,',') from (select i from generate_series(1,1900) i order by (i*7919)%11 desc limit 100) x;
select string_agg(i::text,',' order by i%3) from generate_series(1,45) i;
select i, rank() over (partition by i%4 order by i%3) from generate_series(1,45) i;
select i, sum(i) over (order by i%3 desc rows 2 preceding) from generate_series(1,45) i;
select distinct on (i%4) i%4, i from generate_series(1,45) i order by i%4, i%3;
select md5(string_agg(i::text,',')) from (select i from generate_series(1,2000) i order by hashint4(i)%7, hashint4(i)%2 desc) x;

-- ord
\c -
create schema of_ord; set search_path=of_ord;
create table u(a int, b int); insert into u values (1,1),(2,2),(3,3);
update u set b=5 where a=1; select ctid,* from u; update u set b=6 where a=2 returning ctid,*; select ctid,* from u;
create table u2(a int primary key, b int); insert into u2 values (1,1),(2,2),(3,3);
update u2 set b=5 where a=1; select ctid,* from u2; update u2 set b=6 where a=2 returning ctid,*; select ctid,* from u2; update u2 set b=6 where a=2 returning ctid,*;  select ctid,* from u2; insert into u2 values (4,4);  select ctid,* from u2; vacuum u2; select ctid,* from u2; insert into u2 values (5,5), (6,6), (7,7), (8,8), (9,9);  select ctid,* from u2;
begin; update u2 set b=b+1; select ctid,* from u2; rollback; select ctid,* from u2; delete from u2 where a=6; insert into u2 values (10,10); select ctid,* from u2;

-- don
\c -
create schema of_don; set search_path=of_don;
create table d(a int, b int, c text); insert into d select i%4, i%7, i::text from generate_series(1,40) i;
select distinct on (a) a, b, generate_series(1,3) g from d order by a, b;
select distinct on (a) a, generate_series(1,3) g from d order by a, b desc, c;
select distinct on (a) a, generate_series(1,3) g from d;
select distinct on (a) a, generate_series(1,3) g from d order by a, g desc;
select distinct on (a+1) c, generate_series(1,2) g from d order by a+1, c;
select distinct on (1) a, generate_series(1,2) g from d order by 1, b, c;
select distinct on (a) a, row_number() over (order by c) r, unnest(array[1,2]) from d order by a, c;
explain (costs off, verbose) select distinct on (a) a, b, generate_series(1,3) g from d order by a, b;

-- nx
\c -
create schema of_nx; set search_path=of_nx;
create table na(a int, b int); create table nb(a int, b int); create table nc(a int,b int);
insert into na select i%10, i%3 from generate_series(1,30) i; insert into nb select i%12, i%5 from generate_series(1,40) i; insert into nc select i%7, i%4 from generate_series(1,20) i;
SELECT * FROM na WHERE EXISTS (SELECT 1 FROM nb WHERE nb.a=na.a AND NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a AND nc.b=na.b)) order by 1,2;
SELECT * FROM na WHERE not EXISTS (SELECT 1 FROM nb WHERE nb.a=na.a AND NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a AND nc.b=na.b)) order by 1,2;
SELECT na.*, (SELECT count(*) FROM nb WHERE nb.a=na.a AND NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a and nc.b=na.b)) c from na order by 1,2,3;
SELECT na.*, (SELECT count(*) FROM nb WHERE nb.a=na.a AND NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a and nc.b+1=na.b)) c from na order by 1,2,3;
SELECT na.*, (SELECT count(*) FROM nb WHERE NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a and nc.b=na.b and nc.b<nb.b)) c from na order by 1,2,3;
SELECT na.*, (SELECT count(*) FROM nb WHERE NOT EXISTS (SELECT nc.a+0 FROM nc, nb n2 WHERE n2.a=nc.b and nc.a=nb.a and nc.b=na.b)) c from na order by 1,2,3;
create index on nc(a); create index on nc(b);
SELECT na.*, (SELECT count(*) FROM nb WHERE nb.a=na.a AND NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a and nc.b=na.b)) c from na order by 1,2,3;
prepare p(int) as SELECT count(*) FROM nb WHERE NOT EXISTS (SELECT FROM nc WHERE nc.a=nb.a and nc.b=$1); execute p(2); execute p(null); execute p(1);

-- lat
\c -
create schema of_lat; set search_path=of_lat;
create table a(x int, y int); create table b(x int, y int); create table c(x int,y int);
insert into a select i, i%3 from generate_series(1,5) i; insert into b select i+2, i%2 from generate_series(1,5) i; insert into c select i+1, i%4 from generate_series(1,6) i;
select * from a right join lateral (select a.x) q on true;
select * from a full join lateral (select a.x) q on true;
select * from a right join (b left join lateral (select c.y from c where c.x=b.x) l on true) on a.x=b.x order by 1,2,3,4,5;
select * from a full join (b left join lateral (select c.y from c where c.x=b.x) l on true) on a.x=b.x order by 1,2,3,4,5;
select * from c, (a full join lateral (select c.y+b.x z from b) l on a.x=l.z) order by 1,2,3,4,5;
select * from c, lateral (select * from a full join (select c.y+b.x z from b) l on a.x=l.z) q order by 1,2,3,4,5;
select * from c, (a right join lateral (select c.y+b.x z from b) l on a.x=l.z) order by 1,2,3,4,5;
select * from c left join (a full join (b join lateral (select b.y+b.x z) l on true) on a.x=l.z) on c.x=a.x order by 1,2,3,4,5,6,7;
select * from c, (b full join (a join lateral (select b.y+a.x z) l on true) on a.x=l.z);
select * from (b join lateral (select b.x+1 k) l on true) full join (a join lateral (select a.y+a.x z) m on true) on l.k=m.z order by 1,2,3,4,5,6;
select * from c, (lateral (select c.x w) o full join lateral (select c.y+b.x z from b) l on o.w=l.z) order by 1,2,3,4;

-- r2
\c -
create schema of_r2; set search_path=of_r2;
create type tt1 as (a int, b int);
create domain dc as tt1 check ((value).a <= (value).b);
create function mk(int,int) returns dc language sql as 'select row($1,$2)::tt1';
create function mk2(int,int) returns setof dc language sql as 'select row($1,$2)::tt1 union all select row(3,4)::tt1';
create function mk3(int,int) returns dc language plpgsql as 'begin return row($1,$2); end';
select * from mk(1,2) m;
select * from mk(1,2);
select a from mk(1,2) m;
select m, m is not null from mk(1,2) m;
select * from mk2(1,2);
select * from mk3(1,2);
select * from mk3(2,1);
select (mk(1,2)).*;
select (mk3(1,2)).b;
select * from mk(1,2) with ordinality;
select * from rows from (mk(1,2), mk2(5,6)) x;
drop function mk, mk2, mk3; drop domain dc; drop type tt1;

-- x6
\c -
create schema of_x6; set search_path=of_x6;
select cu, day, count(*) from od group by cu, day having count(*) > 1 order by 1, 2 limit 5;
select cu, day, count(*) from od group by cu, day having count(*) > 0 order by 1, 2 desc limit 5;
select id, total, sum(total) over (order by id) from od order by id limit 5;
select id, day, sum(total) over (order by day), count(*) over (order by day rows 3 preceding), lag(id) over (order by day) from od where id % 7 = 0 order by day limit 0;
select day, sum(total) over (order by day) from od order by day limit 5;
select day, sum(id) over (order by day), count(*) over (order by day) from od order by day offset 1427 limit 3;
select cu, day, id, sum(id) over (partition by cu order by day, id), rank() over (partition by cu order by day, id), first_value(id) over (partition by cu order by day,id) from od order by cu, day, id limit 13;
select cu, day, id, lead(id) over (partition by cu order by day, id) from od order by cu, day, id limit 13;
select id, sum(id) over (order by id rows between current row and 2 following) from od order by id limit 3;
select dev, last_value(val) over (partition by dev order by ts), count(*) over (partition by dev order by ts range '1 hour' preceding) from ev where dev in (5, 6) limit 3;
select * from (select cu, id, row_number() over (partition by cu order by id) n from od) x where n < 2 limit 3;
select * from (select total, id, sum(id) over (order by total desc nulls last, id) n from od) x limit 3;
explain (costs off) select id, total, sum(total) over (order by id) from od order by id limit 5;
explain (costs off) select dev, last_value(val) over (partition by dev order by ts) from ev where dev in (5, 6) limit 3;
select * from (select cu, id, row_number() over (partition by cu order by id) n from od) x where n between 2 and 3 order by cu, id limit 5;
select * from (select cu, id, row_number() over (partition by cu order by id) n from od) x where n > 10 limit 3;
select * from (select cu, id, total - lag(total) over (partition by cu order by id) n from od) x where n > 0 order by cu, id limit 3;

-- fu
\c -
create schema of_fu; set search_path=of_fu;
select c.id from cust c left join cust s on s.id=c.id and s.name='x' where c.id<3 for update of s;
select c.id from cust c left join cust s on s.id=c.id where c.id<3 for update;
select c.id from cust c left join cust s on s.id=c.id where c.id<3 for no key update of c;
select c.id from cust c left join cust s on s.id=c.id where s.id<3 for update;
select c.id from cust c left join (select * from cust) s on s.id=c.id where c.id<3 for share of s;
select c.id from cust c right join (cust d join cust e using(id)) on d.id=c.id where e.id<3 for share of e;
select c.id from cust c right join (cust d join cust e using(id)) on d.id=c.id where e.id<3 for share of c;

-- jr
\c -
create schema of_jr; set search_path=of_jr;
explain (costs off) select c.id from cust c left join cust s on s.id=c.id;
explain (costs off) select c.id from cust c left join (select id, 1 as one from cust) s on s.id = c.id and s.one = 1;
explain (costs off) select c.id from cust c left join (select id, count(*) from cust group by id) s on s.id = c.id;
explain (costs off) select c.id from cust c left join cust s on s.id=c.id left join cust t on t.id=s.id;
explain (costs off) select c.id from cust c left join cust s on s.id=c.id left join cust t on t.id=s.id where s.name is null;
explain (costs off) select count(*) from cust c left join orders o on o.cust_id=c.id;
explain (costs off) select count(*) from cust c left join (orders o join cust d on d.id=o.cust_id) on o.id=c.id;
explain (costs off) select c.id from cust s right join cust c on s.id=c.id and s.name='x';
explain (costs off) select c.id from cust c left join cust s on s.id=c.id and s.name='x' for update of s;

-- jq
\c -
create schema of_jq; set search_path=of_jq;
select '{"a\nb":1, "a\"c": 2, "é": 3, "x": {"y": [10,{"z":null}]}}'::jsonb #>> '{x,y,0}', '{"a\nb":1, "a\"c": 2}'::jsonb -> E'a\nb', '{"a\nb":1, "a\"c": 2}'::jsonb -> 'a"c', '{"é": 3}'::jsonb->'é', '{"a": 1, "a": 2}'::json->'a', '{ "b" : [1 , 2 ] , "a" : 2}'::json->'a',  '{}'::jsonb->'a', '{"x":{"y":[1]}}'::jsonb #> '{x,y,-1}', '{"x":1}'::jsonb #> '{x,null}', '{"x":1}'::jsonb #> '{}', '[1,2]'::jsonb#>>'{b}', '{"\u00e9":1}'::json->'é', jsonb_extract_path_text('{"a":{"b":"c"}}','a','b'), jsonb_extract_path_text('{"a":{"b":"c"}}',variadic array['a']), '{"":5}'::jsonb->'';

-- cx
\c -
create schema of_cx; set search_path=of_cx;
\set SHOW_CONTEXT always
create function cxi() returns int language plpgsql as $$ begin drop table if exists nothere; raise notice 'in'; return 1; end $$;
create function cxo() returns int language plpgsql as $$ declare x int; begin raise warning 'before'; x := cxi(); perform cxi(); if cxi() = 1 then raise notice 'x'; end if; execute 'drop table if exists nope2'; return x; end $$;
select cxo();
create function cxs() returns int language sql as $$ select cxi(); select cxi() + 1 $$;
select cxs();
drop function cxs, cxo, cxi;
do $$ begin raise notice 'a'; end $$;


\c -
create schema of_bl; set search_path=of_bl;
create table bl(c char(3), d char(5), b bpchar, v varchar(4), id int);
insert into bl values('a','a','a  ','a ',1),('ab','ab','ab','ab',2),('abc','abcde','a','abc',3),(null,'x','x ','x',4),('b',null,null,null,5);
select c, coalesce(c,'x')||'|', coalesce(c,'x  '), coalesce(c,d), nullif(c,'a'), nullif(c,v), case when id<3 then c else 'zz' end from bl order by id;
select min(c), max(c), min(d), count(distinct c), count(distinct b), count(distinct coalesce(c,b)), array_agg(b order by b, id), string_agg(b,',' order by id) from bl;
select b, count(*) from bl group by b order by b;
select coalesce(c,b), count(*) from bl group by 1 order by 1;
select coalesce(c,b), count(*) from bl group by coalesce(c,b) having coalesce(c,b) > 'a' order by coalesce(c,b);
select distinct b from bl order by b;
select distinct on (b) b, id from bl order by b, id;
select count(*) from (select c from bl union select d from bl) x;
select c from bl union all select d from bl order by 1;

select d from bl except select c from bl order by 1;
select x.id, y.id from bl x join bl y on x.c = y.b order by 1,2;
select x.id, y.id from bl x join bl y on x.b = y.d order by 1,2;
select x.id, y.id from bl x left join bl y on x.b = y.b order by 1,2;
select id from bl where b = 'a' order by 1; select id from bl where b in ('a','x') order by 1; select id from bl where b = any('{a,x}') order by 1; select id from bl where c = any(array['a','b  ']) order by 1; select id from bl where c = any(array[b,d]) order by 1;
select id from bl where b in (select c from bl) order by 1; select id from bl where c in (select b from bl) order by 1; select id from bl where exists (select 1 from bl y where y.b = bl.c) order by 1; select id from bl where b not in (select c from bl where c is not null) order by 1;
select id from bl where b like 'a' order by 1; select id from bl where b like 'a%' order by 1; select b||'|', length(b), octet_length(b), b::text||'|', b::varchar||'|', b::char(2)||'|', b::name from bl order by id;
create index on bl(b); create unique index on bl(c); create index on bl(coalesce(c,b)); set enable_seqscan=off;
explain (costs off) select * from bl where b = 'a'; select id from bl where b = 'a  ' order by id; explain (costs off) select * from bl where c = 'a'; explain (costs off) select * from bl where coalesce(c,b) = 'x'; select id from bl where coalesce(c,b) = 'x';
prepare p(char) as select id from bl where c = $1; execute p('a'); prepare p2 as select id from bl where b = $1 order by 1; execute p2('a '); explain (costs off, generic_plan) select id from bl where c = $1;
insert into bl(c) values('a  '); insert into bl(c,id) values('b',9) on conflict (c) do update set id=excluded.id returning c, id;
\d bl
select array[c,d], array[c,b], array[c,'q'] from bl order by id; select (array[c])[1], unnest(array[c,'zz ']) from bl where id=1;
select row(c,b), to_json(bl), to_json(coalesce(c,b)), json_build_object('k',b), hashtext(b), md5(b), pg_typeof(coalesce(c,'x')), format('%s|',b), concat(b,'|') from bl where id=1;
create view blv as select coalesce(c,'x') k, max(b) m, c||d as j, c='a' as e, c in ('a','b') i from bl group by c,d; \d+ blv
select * from blv order by 1,2,3; create table bl2 as select coalesce(c,'x') k, c, max(d) from bl group by c; select k||'|', octet_length(k), k from bl2 order by k; \d bl2
create function blf(bpchar) returns text language sql as $$ select octet_length($1)||'|'||$1||'|' $$; select blf(c), blf(b), blf('q  ') from bl where id=1;
create function blp() returns text language plpgsql as $$ declare x bpchar; y char(4); r record; begin select c, b into y, x from bl where id=1; select coalesce(c,'x') k, c into r from bl where id=1; return x||'|'||y||'|'||octet_length(x)||octet_length(y)||(x=y)||(r.k=y)||(x='a')||octet_length(r.k)||octet_length(r.c); end $$; select blp();
alter table bl alter c type bpchar; select c, octet_length(c) from bl order by id; select id from bl where c='a'; update bl set b='zz  ' where b='x' returning b||'|', octet_length(b);
copy bl to stdout; select id from bl where (c,b)=('a','a') ; select id from bl where row(c,b) < row('ab','b') order by 1; drop table bl cascade; drop table bl2;

-- A window that leaves out groups can be stopped.
set statement_timeout='300ms';
select sum(a::numeric) over (order by a groups between unbounded preceding and unbounded following exclude group) from generate_series(1,200000) a;
reset statement_timeout;
create temp table bo(b bpchar, n int); create index on bo(b); select indexdef from pg_indexes where tablename='bo';
