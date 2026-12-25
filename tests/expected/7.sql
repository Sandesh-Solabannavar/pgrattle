create type comptype as (r float8, i float8);
create domain dcomptype as comptype;
create table dcomptable (d1 dcomptype unique, v varchar(4)[]);
\d+ dcomptable
create domain nn as int not null;
create table z(a nn, b nn default 4);
insert into z values (default);
insert into z(b) values (1);
insert into z values (1);
update z set b = null;
copy z from stdin;
\N	1
\.
select null::nn;
create function f(x nn) returns nn language sql as 'select x + 1';
select f(1), f(null);
create type e as enum('a','b');
alter type e rename value 'a' to 'aa';
select 'aa'::e, enum_range(null::e);
alter type e rename value 'q' to 'aa';
alter type e rename value 'b' to 'aa';
create type c1 as (a int, b text);
create table keeps(x c1, y c1[]);
insert into keeps values ((1,'x'), array[(1,'y')::c1]);
alter type c1 add attribute c int;
select * from keeps;
insert into keeps values ((1,'x',4), array[(1,'y',3)::c1]);
select (x).c, (y[1]).c from keeps;
alter type c1 rename attribute a to z;
select (x).z from keeps;
alter type c1 add attribute k c1[];
drop table keeps;
alter type c1 drop attribute b;
select (1,2)::c1;
create domain dc as c1 check ((value).z > 0);
select '(1,2)'::dc, '(0,2)'::dc;
alter type c1 drop attribute z;
alter type c1 alter attribute z type text;
create domain even as int check (value % 2 = 0);
create domain small as even default 4 check (value < 10);
create table s(a small, b small default 6, c even[]);
insert into s(c) values ('{2,4}');
insert into s(a) values (12);
insert into s(a) values (3);
insert into s(c) values ('{2,5}');
insert into s(a) values (null) returning *;
select sum(a), max(b), pg_typeof(max(a)), pg_typeof(a) from s group by a order by 1;
update s set a = a + 1;
update s set a = a + 2 where a is not null returning a, a::int + 1;
alter domain small add constraint tiny check (value < 5);
alter domain small add constraint tiny check (value < 5) not valid;
alter domain small validate constraint tiny;
insert into s(a) values (6);
drop domain even;
drop domain even cascade;
select * from s;
copy s(b) from stdin with (format csv, on_error ignore, log_verbosity verbose);
1
x
"3"
\.
copy s to stdout (format csv, header, force_quote *);
copy (delete from s where b = 3 returning b) to stdout;
copy s from stdin where b > 2;
2
5
\.
select b from s order by b;
