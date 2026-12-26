-- A statement sees none of its own changes, and a WITH query that changes rows does so once and to the end.
create schema first; set search_path = first;
CREATE TABLE accounts (accountid text PRIMARY KEY, balance numeric not null, balance2 numeric GENERATED ALWAYS AS (balance * 2) STORED);
INSERT INTO accounts VALUES ('checking', 600), ('savings', 600);
WITH upsert AS (UPDATE accounts SET balance = balance + 500 WHERE accountid = 'savings' RETURNING accountid)
 INSERT INTO accounts SELECT 'savings', 500 WHERE NOT EXISTS (SELECT 1 FROM upsert);
select * from accounts;
WITH upsert AS (UPDATE accounts SET balance = balance + 500 WHERE accountid = 'savings' RETURNING accountid)
 select 1  WHERE NOT EXISTS (SELECT 1 FROM upsert);
select * from accounts;
create table t(a int); insert into t values(0);
with u as (update t set a=a+1 returning a) select a from u limit 1;
select * from t order by a;
with u as (update t set a=a+1 returning a) select * from generate_series(1,5) g where exists (select 1 from u);
select * from t order by a;
with u as (update t set a=a+1 returning a) select * from generate_series(1,5) g where exists (select 1 from u where a<>g);
select * from t order by a;
insert into t select 7 from generate_series(1,9);
with u as (delete from t where a=7 returning a) select (select a from u limit 1), (select count(*) from u);
select * from t order by a;
with r as (select random() x from generate_series(1,10)) select (select x from r limit 1) = (select x from r limit 1), (select count(*) from r where x = (select x from r limit 1));
with recursive r as (select 1 x union all select x+1 from r) select (select x from r limit 1), (select max(x) from (select x from r limit 5) q);
create view v as select a, a as b from t; create rule r as on update to v do instead update t set a = new.a returning t.*, t.a;
with u as (update v set a=a+1 returning a) select a from u limit 1;
select * from t order by a;
with u as (insert into t values(100),(101) returning a), w as (update t set a=a+1 returning a) select 1 where exists(select from u) and exists(select from w);
select * from t order by a;
create schema second; set search_path = second;
create table t(a int); insert into t values(1);
with u as (insert into t values(100),(101) returning a) select * from t;
with u as (insert into t values(200) returning a), w as (update t set a=a+1 returning a) select * from w;
select * from t order by 1;
with u as (insert into t values(300) returning a), w as (update t set a=a+1 returning a) select 1 where exists(select from u) and exists(select from w);
select * from t order by 1;
with u as (insert into t values(400) returning a) update t set a=a+1 where exists(select from u);
select * from t order by 1;
with u as (insert into t values(500) returning a) update t set a=a+1 from u;
select * from t order by 1;
with u as (insert into t values(600) returning a) delete from t using u;
select * from t order by 1;
insert into t values(1);
with u as (insert into t values(700) returning a) delete from t where exists(select from u);
select * from t order by 1;
create table z(); insert into z default values; insert into z default values;
insert into t values(1),(2);
delete from t using z;
select * from t order by 1;
insert into t values(1),(2);
update t set a=5 from z; select * from t;
create table n(); insert into n default values;
delete from n using z; select count(*) from n;
delete from z using t returning t.a;
merge into z using t on true when matched then delete when not matched then insert default values;
select count(*) from z;
create schema third; set search_path = third;
create table t(a int, b int); insert into t select g, 0 from generate_series(1,6) g;
begin;
update t set a = a + (select count(*) from t t2 where t2.a > t.a);
select * from t;
update t set b = (select sum(a) from t t2 where t2.a <> t.a), a = a + 1 where a <= (select max(a) from t t3 where t3.b = t.b);
select * from t;
insert into t select a + 1, (select count(*) from t t2 where t2.a >= t.a) from t;
select count(*), sum(b) from t;
insert into t values (1, (select count(*) from t)), (2, (select count(*) from t where a > 0)), (3, (select count(*) from t t2 where t2.a > length(clock_timestamp()::text)-1000));
select count(*), sum(b) from t;
update t set b = b+1 returning a, b, (select sum(b) from t), (select sum(b) from t t2 where t2.a = t.a);
delete from t where a = 7 returning a, b, (select count(*) from t), (select count(*) from t t2 where t2.a >= t.a);
delete from t using (select distinct a from t) x where x.a = t.a and t.a < 5 returning t.a, (select count(*) from t t2 where t2.a = x.a);
insert into t values (1,1),(2,2) returning a, (select count(*) from t), (select count(*) from t t2 where t2.a = t.a);
merge into t using (values (1),(2),(77)) v(x) on t.a = v.x when matched then update set b = (select count(*) from t t2 where t2.b = t.b) when not matched then insert values (v.x, (select count(*) from t t2 where t2.a <> v.x)) returning t.*, (select count(*) from t);
commit;
create table k(a int primary key, b int); insert into k select g, g from generate_series(1,5) g;
insert into k select g, 0 from generate_series(4,8) g on conflict (a) do update set b = excluded.b + (select sum(b) from k k2 where k2.a <> k.a) returning *, (select count(*) from k);
select * from k order by a;
create table p(a int, b int) partition by list(a); create table p1 partition of p for values in (1,2); create table p2 partition of p for values in (3,4);
insert into p values (1,1),(2,2),(3,3),(4,4);
insert into p values (1, (select count(*) from p1)), (3, (select sum(b) from p2)), (2, (select count(*) from p x where x.b > 0));
select * from p order by 1,2;
with u as (update p set b = (select sum(b) from p1 where p1.b <> p.b) returning *) select * from u order by 1, 2;
update p1 set b = b + (select sum(b) from p where p.b <> p1.b) returning *;
with u as (update p set a = a % 4 + 1, b = (select count(*) from p2 where p2.a = p.a) returning *) select * from u order by 1, 2;
with u as (update p set b = v.x + (select sum(b) from p q where q.a = p.a) from (values (1),(2),(3),(4)) v(x) where v.x = p.a returning *) select * from u order by 1, 2;
select * from p order by 1,2;
create view pv as select * from p where b <> 100;
with u as (update pv set b = b + (select max(b) from p1 where p1.a <= pv.a) returning *) select * from u order by 1, 2;
insert into pv values (4, (select max(b) from pv)), (4, (select max(b) + 1 from pv)), (4, (select count(*) from pv));
select * from p order by 1,2;
with u as (delete from p where a = 1 returning *), i as (insert into p select 2, b from u returning b) select (select count(*) from p), (select sum(b) from i), (select sum(b) from u);
select * from p order by 1,2;
create function vol(int) returns bigint language sql volatile as 'select count(*) from k where b = $1';
create function sta(int) returns bigint language sql stable as 'select count(*) from k where b = $1';
select * from k order by a;
update k set b = 77 returning a, vol(77), sta(77), (select count(*) from k where b = 77);
-- Window functions over ranges, and joins.
create schema fourth; set search_path = fourth;
create temp table numerics(
    id int,
    f_float4 float4,
    f_float8 float8,
    f_numeric numeric
);

insert into numerics values
(0, '-infinity', '-infinity', '-infinity'),
(1, -3, -3, -3),
(2, -1, -1, -1),
(3, 0, 0, 0),
(4, 1.1, 1.1, 1.1),
(5, 1.12, 1.12, 1.12),
(6, 2, 2, 2),
(7, 100, 100, 100),
(8, 'infinity', 'infinity', 'infinity'),
(9, 'NaN', 'NaN', 'NaN');

select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             1 preceding and 1 following);
select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             1 preceding and 1.1::float4 following);
select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             'inf' preceding and 'inf' following);
select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             'inf' preceding and 'inf' preceding);
select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             'inf' following and 'inf' following);
select id, f_float4, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float4 range between
             1.1 preceding and 'NaN' following);  -- error, NaN disallowed

select id, f_float8, first_value(id) over w, last_value(id) over w
from numerics
window w as (order by f_float8 range between
             1 preceding and 1 following);
select id, f_float8, first_value(id) over w, last_value(id) over w
;
create schema fifth; set search_path = fifth;
create table o1(a int primary key, b int); insert into o1 values (1,2),(2,3);
create table o2(a int primary key, b int); insert into o2 values (1,2);
create view ov as select t.a, o from o1 t left join o2 o on t.a=o.a;
select count(o), count(*) from o1 t left join o2 o on t.a=o.a;
select t.a, o, row_to_json(o), o is null, o is not distinct from null from o1 t left join o2 o on t.a=o.a order by 1;
select t.a, json_agg(o) from o1 t left join o2 o on t.a=o.a group by t.a order by 1;
select t.a, o from o1 t left join (select a, b from o2) o on t.a=o.a order by 1;
select t.a, o from o1 t left join (values (1,2)) o(x,y) on t.a=o.x order by 1;
select t.a, o from o1 t left join (values (null::int,null::int)) o(x,y) on true order by 1;
select t.a, o from o1 t left join generate_series(1,1) o on t.a=o order by 1;
select t.a, o from o1 t left join generate_series(1,1) with ordinality o on t.a=o.generate_series order by 1;
select o, t from o2 o right join o1 t on t.a=o.a order by t.a;
select o, t from o2 o full join (select a+1 a from o1) t on t.a=o.a order by t.a;
select t.a, o, p from o1 t left join (o2 o join o2 p on o.a=p.a) on t.a=o.a order by t.a;
select * from ov order by a;
select pg_get_viewdef('ov');
select t.a, (select o) from o1 t left join o2 o on t.a=o.a order by 1;
select t.a, (select row_to_json(o)) from o1 t left join o2 o on t.a=o.a order by 1;
select t.a, coalesce(o, row(0,0)::o2) from o1 t left join o2 o on t.a=o.a order by 1;
select t.a, j from o1 t left join (o2 o join o2 p using (a)) as j on t.a=j.a order by 1;
select t.a, o.ctid, o.tableoid::regclass from o1 t left join o2 o on t.a=o.a order by 1;
with x as (select * from o2) select t.a, x from o1 t left join x on t.a=x.a order by 1;
select t.a, to_jsonb(o) from o1 t left join lateral (select o2.b, 1 as k from o2 where o2.a=t.a) o on true order by 1;
select t.a, o from o1 t left join o2 o on t.a=o.a where o is null;
select t.a from o1 t left join o2 o on t.a=o.a where o is distinct from null;
select t.a, o.* from o1 t left join o2 o on t.a=o.a order by 1;
select t.a, (o).b, (o).* from o1 t left join o2 o on t.a=o.a order by 1;
select u from (select o from o1 t left join o2 o on t.a=o.a) u order by u;
;
-- Statement triggers on tables that cascades reach, and the order in which WITH queries run.
create schema sixth; set search_path = sixth;
create table t(k int primary key, u int unique); create table f(k int, a int references t on delete cascade on update cascade, b int references t(u) on delete set null on update cascade);
create function ts() returns trigger language plpgsql as $$ begin raise notice '% % %', tg_op, tg_when, tg_table_name; return null; end $$;
create trigger s1 after insert or update or delete on f for each statement execute function ts();
create trigger s0 before insert or update or delete on f for each statement execute function ts();
insert into t select g, g from generate_series(1,9) g;
insert into f values (1,1,1),(2,2,3),(3,3,1);
delete from t where k = 9;
delete from t where k in (7,8);
delete from t where k = 1;
delete from t where k in (2,6);
delete from t where k in (5,3);
update t set k = 11 where k = 4;
update t set k = k+20;
delete from t;
delete from t;
delete from f;
create sequence s; create table z(a int, n int);
with a as (insert into z values (1,nextval('s'))), b as (insert into z values(2,nextval('s'))), c as (insert into z values(3,nextval('s'))) insert into z values(4, nextval('s'));
select * from z;
truncate z;
with a as (insert into z values (1,nextval('s')) returning a), b as (insert into z values(2,nextval('s')) returning a), c as (insert into z select a+2,nextval('s') from a) insert into z select 4, nextval('s') from b;
select * from z;
-- A trigger that says no, and rows that another part of the statement has changed.
create schema seventh; set search_path = seventh;
create table t (k int primary key, a int); insert into t values (1, 1), (2, 2), (3, 3);
create function no() returns trigger language plpgsql as 'begin if new.a = 11 then return null; end if; return new; end';
create trigger no before update on t for each row execute function no();
insert into t values (1, 11), (2, 5), (4, 11) on conflict (k) do update set a = excluded.a returning *;
with u as (update t set a = a + 1 where k < 3 returning k) merge into t using (values (1), (2), (3), (9)) v (x) on t.k = v.x when matched then delete when not matched then insert values (v.x, 0);
with u as (update t set a = a + 1 where k < 3 returning k) merge into t using (select 1 x, count(*) from u union all values (2, 2), (9, 9)) v on t.k = v.x when matched and t.a > 100 then delete when not matched then insert values (v.x, 0) returning *;
select * from t order by k;
-- Rows that are gone when their foreign keys are checked.
create schema eighth; set search_path = eighth, public;
create table t(k int primary key); create table f(k int, a int references t deferrable initially deferred);
begin; insert into f values (1, 5); delete from f; commit;
begin; insert into f values (1, 5); update f set a = null; commit;
begin; insert into f values (1, 5); insert into t values(5); commit;
begin; insert into f values (2, 6); insert into f values (3,6); delete from f where k = 2; commit;
select * from f;
create table g(k int primary key, a int references t on delete cascade); insert into g values (1,5);
with u as (update g set k = 2, a = 5 returning k) delete from t where k = 5;
with u as (update g set k = 2, a = 5 where k=1 returning k) delete from t where k = 5;
delete from f; with u as (insert into g values (7,5)) delete from t where k = 5;
select * from g;
create table t2(a int, b int, primary key (a,b)); create table f2(k int, a int, b int, foreign key (a,b) references t2 match full deferrable initially deferred);
begin; insert into f2 values (1, 5, null); delete from f2; commit;
begin; insert into f2 values (1, 5, null); update f2 set b = 7; insert into t2 values(5,7); commit;
begin; insert into f2 values (1, 5, null); commit;
create table pf(k int, a int references t deferrable initially deferred) partition by list(k); create table pf1 partition of pf for values in (1); create table pf2 partition of pf for values in (2);
begin; insert into pf values (1, 77); update pf set k = 2; delete from pf; commit;
begin; insert into pf values (1, 77); update pf set k = 2; commit;
begin; insert into pf1 values (1, 77); savepoint a; delete from pf; rollback to a; commit;
begin; insert into pf1 values (1, 77); savepoint a; delete from pf; release a; commit;
select * from pf;
create extension btree_gist;
create table tt(a int, p int4range, primary key (a, p without overlaps)); create table ff(a int, p int4range, foreign key (a, period p) references tt (a, period p) deferrable initially deferred);
begin; insert into ff values (1, '[1,5)'); delete from ff; commit;
begin; insert into ff values (1, '[1,5)'); commit;

-- Equal jsonb values with other texts are one.
create schema ninth; set search_path = ninth;
create table jd(id int, j jsonb);
insert into jd values (1,'1'),(2,'1.0'),(3,'1.00'),(4,'"1.0"'),(5,'"1.00"'),(6,'{"a":1.50,"b.0":"x.0"}'),(7,'{"b.0":"x.0","a":1.5}'),(8,'[1.10,2.0,-0.0]'),(9,'[1.1,2,0]'),(10,null),(11,null),(12,'"a\"1.0"'),(13,'"a\"1.00"'),(14,'10'),(15,'10.0'),(16,'100'),(17,'1e2');
select count(*) from (select distinct j from jd) x;
select distinct j::text ~ '1' t, count(*) over () from jd order by 1;
select * from (select distinct j from jd) x order by j;
select distinct j from jd order by j;
select distinct j, id > 8 b from jd order by j, b;
select count(*) from (select distinct array[j] from jd) x;
select count(*) from (select distinct j, id/4 from jd limit 5) x;
select count(*) from (select j from jd union select j from jd) x;
