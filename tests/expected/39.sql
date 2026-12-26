-- Functions in SQL that go into the statement, and joins of several tables in whatever order is best.
create function a1(x int) returns int language sql as 'select x+1';
create function a2(x int) returns int language sql strict as 'select coalesce(x,7)';
create function a3(x int) returns int language sql strict as 'select x*2';
create function a4(x int) returns int language sql as 'select x+x';
create function a5(x int) returns bigint language sql as 'select 1';
create function a7(x text) returns text language sql immutable return upper(x)||'!';
create function a8(x int) returns int language sql as 'select a8(x-1)';
create function b1(x int, y int) returns int language sql as 'select 10/x + $2';
create function b2(x int) returns int language sql security definer as 'select x+1';
explain (verbose, costs off) select a1(g),a2(g),a3(g),a4(g),a4(g*2),a4(a2(g)),a7(g::text),b1(g,3),b2(g) from generate_series(1,3) g;
explain (verbose, costs off) select a8(g) from generate_series(1,3) g;
select a1(g),a2(g),a3(g),a4(g),a5(g),a7(g::text),b1(g,3),b2(g) from generate_series(1,3) g;
select a1(null), a2(null), a3(null), a7(null), b1(null,1);
create table t(a int);
create index on t(a1(a)); create index on t(a7(a::text));
insert into t select generate_series(1,2000);
analyze t;
explain (costs off) select * from t where a7(a::text)='5!';
select * from t where a7(a::text)='5!';
create view v as select a1(a) from t where a < 3;
\d+ v
create or replace function a1(x int) returns int language sql as 'select x+100';
select * from v order by 1;
prepare p as select a1(5);
execute p;
create or replace function a1(x int) returns int language sql as 'select x+200';
execute p;
create role inline_user;
create function b3() returns int language sql as 'select 3';
revoke all on function b3() from public;
create function b4(x int) returns int language sql as 'select b3()+x';
grant select on t to inline_user;
set role inline_user;
select b4(1);
select b4(a) from t limit 1;
reset role;
select a4((select count(*)::int from t)), a4(sum(a)::int) from t;
drop function b3();
drop function a1(int);

create table big(id int primary key, a int, b int, c int, note text);
insert into big select g, g%100, g%1000, g%7, 'n'||g%50 from generate_series(1,20000) g;
create index on big(b, c);
create table mid(a int, b int, name text, primary key (a, b));
insert into mid select g%100, g%1000, 'm'||g from generate_series(0,999) g;
create table small(a int primary key, kind text);
insert into small select g, 'k'||g%10 from generate_series(0,99) g;
create table one(kind text, w int);
insert into one values ('k3', 1), ('k4', 2), (null, 3);
analyze big; analyze mid; analyze small; analyze one;
-- One class of equal columns, a key of two columns, and a chain.
select count(*), sum(big.id), min(name) from big, mid, small, one where big.a = mid.a and big.b = mid.b and small.a = mid.a and one.kind = small.kind and w = 1;
select count(*), sum(big.id) from one join small using (kind) join mid on mid.a = small.a join big on big.a = small.a and big.b = mid.b;
select big.id, mid.name from big, mid where big.id = 77 and mid.b = big.b and mid.a = big.a;
select count(*), sum(x.id) from big x, big y, small s where x.b = y.b and y.a = s.a and x.a = s.a and s.a = x.c;
-- What all sides of an OR say, and what they say of one table.
select count(*), sum(big.id) from big, small where (big.a = small.a and kind = 'k1' and c = 1) or (big.a = small.a and kind = 'k2' and c between 2 and 3) or (small.a = big.a and kind = 'k9' and note = 'n9');
select count(*) from big, small where (big.a = small.a and kind = 'k1') or (big.a = small.a);
select count(*) from small s, one o where (s.kind = o.kind and w = 1) or (s.kind = 'k7' and w = 3);
-- Queries for each row, before or after the joins.
select count(*), sum(b.id) from big b, small s, one o where b.a = s.a and s.kind = o.kind and exists (select from mid m where m.b = b.b and m.a <> 3) and not exists (select from big x where x.b = b.b and x.c = 1 and x.id > b.id);
select s.a, (select max(id) from big where big.a = s.a) from small s, one o where s.kind = o.kind and (select count(*) from big where big.a = s.a and big.c < o.w) > 50 order by 1;
-- Outer joins among them, and lateral ones.
select count(*), count(m.name), sum(b.id) from small s left join mid m on m.a = s.a and m.b < 500 join big b on b.b = m.b and b.a = s.a;
select count(*), count(m.name), count(o.w) from one o right join small s on s.kind = o.kind left join mid m on m.a = s.a and m.b = o.w * 100 + s.a;
select s.a, l.id from small s, one o, lateral (select id from big where big.a = s.a and big.c = o.w order by id limit 1) l where o.kind = s.kind order by 1;
select count(*) from big b left join mid m on m.a = b.a and m.b = b.b left join one o on o.kind = m.name where o.kind is null and b.id < 100;
select count(*) from small a, small b, small c, small d, small e, small f, small g, small h, small i, small j where a.a = b.a and b.a = c.a and c.a = d.a and d.a = e.a and e.a = f.a and f.a = g.a and g.a = h.a and h.a = i.a and i.a = j.a and a.kind = 'k5';
-- Two columns of one table in the same class.
select count(*) from big, small where big.a = small.a and small.a = big.c;
select count(*) from (values (1, 1), (2, 3), (null, null)) v(p, q), small where v.p = small.a and small.a = v.q;
