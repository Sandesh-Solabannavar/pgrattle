-- Long values that are compressed, dates against points in time, and rows that are inserted as they are read.
create table z (id int primary key, a text, b bytea, c varchar collate "C", n int default 0);
insert into z select i, repeat(chr(65+i%26)||md5(i::text), 1+i%150), decode(repeat(md5((i*7)::text),i%99),'hex'), case when i%3=0 then repeat('ab'||i, i) end from generate_series(1,600) i;
select id, pg_column_size(a), pg_column_compression(a), pg_column_size(b), pg_column_compression(b), pg_column_size(c), pg_column_compression(c) from z where pg_column_size(a)<2000 and pg_column_size(b) < 2000 and pg_column_size(c) < 2000 and id % 7 = 0 order by id;
select md5(string_agg(a||coalesce(c,'-')||encode(b,'hex'), ',' order by id)) from z;
update z set n = n+1 where id % 2 = 0;
update z set a = a || 'x' where id % 5 = 0;
select id, pg_column_compression(a), pg_column_compression(c) from z where id between 90 and 200 order by id;
select md5(string_agg(a||coalesce(c,'-')||encode(b,'hex'), ',' order by id)) from z;
select count(*) from z where a like '%x';
select count(*) from z where a = repeat('B'||md5('1'),2);
select count(*) from z where c like 'ab5%';
select id, substr(a,100,40), length(a), octet_length(b) from z where id in (105, 149) order by id;
set default_toast_compression = '';
set default_toast_compression = 'x';
set default_toast_compression = lz4;
create table y (id int, a text, b text compression pglz, c text storage external, d int[]);
insert into y select i, repeat(md5(i::text), i), repeat(md5(i::text), i), repeat(md5(i::text), i), array(select k%10 from generate_series(1, i*20) k) from generate_series(1, 150) i;
select id > 100, pg_column_compression(a), pg_column_compression(b), pg_column_compression(c), pg_column_compression(d), count(*) from y where id < 5 or id > 100 group by 1,2,3,4,5 order by 1,2,3,4,5;
select md5(string_agg(a||b||c||d::text, ',' order by id)) from y;
alter table y alter a set compression pglz, alter b set compression default;
select attname, attcompression, attstorage from pg_attribute where attrelid = 'y'::regclass and attnum > 0 order by attnum;
alter table y alter id set compression lz4;
create table x (a text compression zstd);
create table x1 () inherits (y);
select attname, attcompression from pg_attribute where attrelid = 'x1'::regclass and attnum > 0 order by attnum;
create table x2 (a text compression lz4) inherits (y);
create table x3 (like y including compression);
create table x4 (like y);
select attrelid::regclass, attname, attcompression from pg_attribute where attrelid in ('x3'::regclass, 'x4'::regclass) and attnum > 0 order by 1, attnum;
drop table x1;
create index on z (c);
create index on z (md5(a));
select count(*) from z where c = repeat('ab300',300);
select count(*) from z where md5(a) = md5(repeat('B'||md5('1'),2));
select pg_column_size('abc'::text), pg_column_compression('abc');
vacuum full z;
select md5(string_agg(a||coalesce(c,'-')||encode(b,'hex'), ',' order by id)) from z;
alter table z alter n type bigint;
select md5(string_agg(a||coalesce(c,'-')||encode(b,'hex'), ',' order by id)) from z;
reset default_toast_compression;

-- A view that is refreshed beside its readers keeps the rows that are the same.
create table base (id int primary key, t text);
insert into base select i, repeat(md5(i::text),i) from generate_series(1,200) i;
create materialized view mv as select * from base;
create unique index on mv(id);
create temp table was as select id, ctid as place from mv;
update base set t = t||'x' where id = 150;
delete from base where id = 149;
insert into base values (201, repeat('ab',4000));
refresh materialized view concurrently mv;
select count(*), md5(string_agg(t,'' order by id)) from mv;
select count(*) from mv join was on was.id = mv.id and was.place = mv.ctid;
create table base2 as select * from base;
insert into base2 select id+1, t from base2;
select count(*), md5(string_agg(t,'' order by id, t)) from base2;
insert into base2 select b.id, b2.t from base b join base2 b2 on b.id=b2.id and b2.id < 100;
select count(*), md5(string_agg(t,'' order by id, t)) from base2;
create table pt (id int, t text) partition by range(id);
create table pt1 partition of pt for values from (0) to (100);
create table pt2 partition of pt default;
insert into pt select * from base;
insert into pt1 select id - 150, t from pt where id > 150;
insert into pt select id, t from pt1;
insert into pt with w as materialized (select * from pt2) select id + 1000, t from w where id < 160;
select tableoid::regclass, count(*), md5(string_agg(t,'' order by id, t)) from pt group by 1 order by 1;

create table dt (d date, n int);
insert into dt select date '2024-01-01' + i, i from generate_series(-40,40) i;
insert into dt values (null,1000),('infinity',1001),('-infinity',1002),('4713-01-01 BC',1003);
create index on dt (d);
do $$
declare op text; t text; r text; s text;
begin
  foreach op in array array['<','<=','>','>=','=','<>'] loop
    foreach t in array array['2024-01-05','2024-01-05 00:00:00.000001','2024-01-05 23:59','1999-12-31 12:00','4713-01-02 BC','infinity','-infinity'] loop
      execute format('select count(*)||'' ''||coalesce(sum(n),0) from dt where d %s timestamp %L',op,t) into r;
      execute format('select count(*)||'' ''||coalesce(sum(n),0) from dt where timestamp %L %s d',t,op) into s;
      raise notice '% % % / %',op,t,r,s;
    end loop;
  end loop;
end $$;
select count(*) from dt where d between date '2023-12-01' + interval '1 day' and date '2023-12-01' + interval '10 days';
create table dp (d date, n int) partition by range (d);
create table dp1 partition of dp for values from ('2024-01-01') to ('2024-02-01');
create table dp2 partition of dp for values from ('2024-02-01') to ('2024-03-01');
insert into dp select date '2024-01-01'+i,i from generate_series(0,59) i;
select tableoid::regclass, count(*) from dp where d < date '2024-01-01' + interval '1 month' group by 1;

-- Different integers, few and many of them, with nulls and by groups.
create table c (g int, v bigint, s smallint);
insert into c select i % 7, case when i % 11 = 0 then null else i * 7919 % 1000 end, i % 30 from generate_series(1, 20000) i;
insert into c values (1, 9223372036854775807, -32768), (1, -9223372036854775808, 32767), (8, null, null);
select count(distinct v), sum(distinct v), min(distinct v), max(distinct v), count(distinct s), sum(distinct s) from c;
select g, count(distinct v), count(distinct s), avg(distinct s) from c group by g order by g;
select count(distinct v) filter (where g = 3) from c;
