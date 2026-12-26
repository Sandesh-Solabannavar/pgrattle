-- What ANALYZE finds, as the catalogs show it, and how many rows the planner expects by it.
create database d8;
\c d8
create table t(a int, b text, c float8, d int[], e date, f bool, g int4range, h jsonb, k numeric);
insert into t select i, 'x'||(i%50), case when i%10=0 then null else (i*7919%1000)/10.0 end, array[i%7,i%3], date '2020-01-01'+(i%365), i%4=0, int4range(i%100,i%100+10), jsonb_build_object('a',i%5), (i%20)*1.5 from generate_series(1,5000) i;
analyze t;
select relpages>0 as p, reltuples from pg_class where relname='t';
select attname,inherited,null_frac,avg_width,n_distinct from pg_stats where tablename='t' order by attname;
select attname,most_common_vals::text::varchar(200),most_common_freqs::text::varchar(200) from pg_stats where tablename='t' order by attname;
select attname,histogram_bounds::text::varchar(300),correlation from pg_stats where tablename='t' order by attname;
select attname,most_common_elems::text::varchar(200),most_common_elem_freqs::text::varchar(200),elem_count_histogram::text::varchar(200) from pg_stats where tablename='t' order by attname;
select attname,range_length_histogram::text::varchar(200),range_empty_frac,range_bounds_histogram::text::varchar(200) from pg_stats where tablename='t' order by attname;
select staattnum,stakind1,stakind2,stakind3,stakind4,stakind5,staop1,staop2,staop3,stacoll1,stacoll2 from pg_statistic where starelid='t'::regclass order by 1;
create function est(q text) returns table(rows text) language plpgsql as $$ declare l text; begin for l in execute 'explain '||q loop rows := substring(l from 'rows=(\d+)'); return next; return; end loop; end $$;
select w, (select rows from est('select * from t where '||w)) from (values
('a<100'),('a>4900'),('a between 100 and 200'),('a=5'),('a<>5'),('b=''x1'''),('b=''nope'''),('b like ''x1%'''),('b like ''%1'''),('b ~ ''^x2'''),('b in (''x1'',''x2'')'),('b<''x3'''),
('c is null'),('c is not null'),('c<50'),('c>=50 and c<60'),('f'),('not f'),('f is not true'),('f is null'),('f=true'),('d @> array[1]'),('d && array[1,2]'),('1=any(d)'),
('e>=''2020-06-01'''),('h @> ''{"a":1}'''),('h ? ''a'''),('k=3'),('k>10'),('k=any(array[1.5,3])'),('a=5 or b=''x1'''),('a%2=0'),('a+1=5'),('a<100 and b=''x1'''),('(a,k)<(100,3)'),('a is distinct from 5'),('coalesce(a,0)=1'),('a=c'),('a<c'),('b~~*''X1%'''),('ctid=''(0,1)'''),('not (a<100)'),('a in (1,2,3,4,5)'),('a not in (1,2,3)'),('a is null or a<10')) v(w);
select w, (select rows from est(w)) from (values
('select b,count(*) from t group by b'),('select b,k,count(*) from t group by 1,2'),('select distinct k from t'),('select f,k from t group by 1,2'),('select a%10 from t group by 1'),('select * from t x join t y using(a)'),('select * from t x join t y using(b)'),('select * from t x left join t y on x.a=y.a and y.a<100'),('select * from t x where exists(select 1 from t y where y.a=x.k)'),('select * from t limit 10'),('select * from t union all select * from t'),('select * from t x, t y where x.a<y.a'),('select * from t x join t y using(b,k)'),('select * from generate_series(1,50)'),('select * from (values(1),(2)) v'),('select k from t union select k from t'),('select b,count(*) from t group by b having count(*)>5')) v(w);
-- Extended statistics, partitions, and what makes statistics go away.
create database d9;
\c d9
create table e(a int, b int, c text, d date);
insert into e select i%100, i%50, 'c'||(i%25), date '2020-01-01'+(i%10) from generate_series(1,5000) i;
analyze e;
create function est(q text) returns table(rows text) language plpgsql as $$ declare l text; begin for l in execute 'explain '||q loop rows := substring(l from 'rows=(\d+)'); return next; return; end loop; end $$;
create view q as select w, (select rows from est(w)) from (values ('select * from e where a=1 and b=1'),('select * from e where a=1 and b=1 and c=''c1'''),('select * from e where a=1 or b=2'),('select a,b from e group by 1,2'),('select a,b,c from e group by 1,2,3'),('select * from e where a in (1,2) and b in (1,2)'),('select * from e where a<10 and b<10'),('select * from e where a+b=2'),('select a+b from e group by 1'),('select * from e where a is null and b=1')) v(w);
select * from q;
create statistics sd (ndistinct,dependencies) on a,b,c from e;
analyze e;
select * from q;
select stxdndistinct, stxddependencies from pg_statistic_ext_data;
drop statistics sd;
create statistics sm (mcv) on a,b,c from e;
create statistics sx on (a+b) from e;
analyze e;
select * from q;
select m.* from pg_statistic_ext_data, pg_mcv_list_items(stxdmcv) m where stxdmcv is not null order by index limit 5;
select statistics_name,attnames,exprs,kinds,n_distinct from pg_stats_ext order by 1;
select statistics_name,expr,null_frac,avg_width,n_distinct,most_common_vals::text::varchar(60) from pg_stats_ext_exprs;
alter table e alter b set (n_distinct=7); alter table e alter a set statistics 5;
analyze e;
select attname,n_distinct,array_length(most_common_vals,1),array_length(histogram_bounds,1) from pg_stats where tablename='e' order by 1;
create table p(a int, b int) partition by range(a); create table p1 partition of p for values from (0) to (100); create table p2 partition of p for values from (100) to (200);
insert into p select i%200, i%7 from generate_series(1,3000) i;
analyze p;
select tablename,attname,inherited,n_distinct from pg_stats where tablename in ('p','p1','p2') order by 1,2,3;
select relname,reltuples from pg_class where relname in ('p','p1','p2') order by 1;
select * from est('select * from p where a=5'); select * from est('select b from p group by 1'); select * from est('select * from p1 where b=3');
delete from p where a=5; vacuum p; select relname,reltuples from pg_class where relname in ('p','p1','p2') order by 1;
create table em(x int); analyze em; select relpages,reltuples from pg_class where relname='em'; select * from est('select * from em');
alter table e alter c type varchar(10); select attname from pg_stats where tablename='e' order by 1;
truncate e; select relpages,reltuples from pg_class where relname='e';
alter table e drop column a; select attname from pg_stats where tablename='e' order by 1;
drop table e; select count(*) from pg_statistic where starelid>16383 and starelid not in (select oid from pg_class);
-- Statistics of an index, and those that are given.
create database d10;
\c d10
create type ct as (a int,b real);
create table test(id int primary key, comp ct);
insert into test select i, row(i,1)::ct from generate_series(1,4) i;
create index is_odd on test(((comp).a%2=1));
create table test_clone(like test);
create index is_odd_clone on test_clone(((comp).a%2=1));
analyze test;
select tablename,attname,null_frac,most_common_vals,most_common_freqs,correlation from pg_stats where tablename in ('test','is_odd') order by 1,2;
select pg_restore_attribute_stats('schemaname','public','relname','is_odd_clone','attname','expr','inherited',false,'null_frac',0::real,'avg_width',1,'n_distinct',-0.5::real,'most_common_vals','{f,t}'::text,'most_common_freqs','{0.5,0.5}'::real[],'correlation',0.5::real);
select tablename,attname from pg_stats where tablename in ('is_odd_clone','is_odd') order by 1;
select s.tablename, r from pg_stats s, lateral pg_restore_attribute_stats('schemaname','public','relname',s.tablename::text||'_clone','attname',s.attname::text,'inherited',s.inherited,'null_frac',s.null_frac) r where tablename in ('test','is_odd') order by 1,2;
select relname, relhassubclass from pg_class where relname in ('test');
create table ty(a int); create type cty as (a int, b int);
create statistics s1 on a, b from is_odd;
create statistics s1 on a, b from cty;
create statistics s1 on (tableoid) from ty;
create statistics s1 on (tableoid::int+1) from ty;
create statistics s1 on nope, a from ty;
create index i2 on nope2(a);
create statistics s3 on (id+1), (id*2), (id::text||'x'), abs(id), (comp).a, (case when id>1 then 1 end) from test;
select pg_get_statisticsobjdef(oid), pg_get_statisticsobjdef_columns(oid), pg_get_statisticsobjdef_expressions(oid) from pg_statistic_ext;
