create role r1; create role r2; create role r3;
create table t(a int primary key, b int, c int, d int default 5);
insert into t values (1,2,3), (4,5,6);
grant select (a, b), update (b), insert (a, c), references (a) on t to r1;
grant all (d) on t to r2 with grant option;
grant select, insert on t to r3;
grant delete (a) on t to r1;
grant select (zz) on t to r1;
grant select (a) on schema public to r1;
grant r1 (a) to r2;
\dp t
set role r1;
select a from t; select a, b from t where b > 2; select c from t; select * from t; select count(*) from t; select t from t;
select a from t where c = 1; select a from t order by d; select max(b) from t group by c;
select ctid from t;
select a from t join (select 1 as a) x using (a);
select a from t natural join (select 1 as c) x;
select x.a from t x, t y where x.a = y.b;
select x.a from t x, t y where x.a = y.c;
select (select b from t t2 where t2.a = t1.a) from t t1;
select (select c from t t2 where t2.a = t1.a) from t t1;
select (select 1 where t1.c = 1) from t t1;
insert into t(a, c) values (7, 8); insert into t(a) values (9); insert into t(a, b) values (7, 8); insert into t values (7, 8); insert into t default values;
insert into t(a) values (7) on conflict do nothing;
insert into t(a) values (7) on conflict (a) do update set b = 3;
insert into t(a) values (7) on conflict (a) do update set c = 3;
insert into t(a) values (7) on conflict (a) do update set b = t.c;
insert into t(a) values (70) returning a; insert into t(a) values (71) returning c; insert into t(a) values (72) returning *;
update t set b = 1; update t set b = 1 where a = 1; update t set b = c; update t set b = 1 where c = 1; update t set c = 1; update t set b = 2 where a = 1 returning a, b; update t set b = 2 where a = 1 returning d;
update t set b = x.b from t x where x.a = t.a; update t set b = x.c from t x where x.a = t.a;
delete from t;
copy t(a, b) to stdout; copy t to stdout; copy t(a) from stdin;
80
\.
merge into t using (values (1)) v(x) on t.a = v.x when matched then update set b = 4;
merge into t using (values (1)) v(x) on t.a = v.x when matched then update set c = 4;
merge into t using (values (1)) v(x) on t.a = v.x when matched and t.c = 3 then update set b = 4;
select a from t order by a for update;
reset role;
select has_column_privilege('r1', 't', 'a', 'select'), has_column_privilege('r1', 't', 'c', 'select'), has_any_column_privilege('r1', 't', 'select'), has_any_column_privilege('r1', 't', 'insert'), has_any_column_privilege('r2', 't', 'delete'), has_table_privilege('r1', 't', 'select'), has_column_privilege('r1', 't', 1::smallint, 'update'), has_column_privilege('r3','t','a','select');
select has_column_privilege('r2', 't', 'd', 'select with grant option'), has_column_privilege('r1', 't', 'zz', 'select');
select grantee, column_name, privilege_type, is_grantable from information_schema.column_privileges where table_name = 't' and grantee in ('r1','r2') order by 1,2,3;
set role r2;
grant select (d) on t to r1; grant select (d), select (a) on t to r1; grant select (a) on t to r1; grant select on t to r1;
set role r3; grant select (d) on t to r1;
reset role;
\dp t
alter table t drop column b;
\dp t
revoke select on t from r1;
\dp t
revoke all (d) on t from r2;
revoke all (d) on t from r2 cascade;
\dp t
create view v as select a, c + 1 as e, d from t;
grant select (a) on v to r1; grant update (d) on v to r1; grant insert (a) on v to r1;
set role r1;
select a from v order by a; select e from v; select * from v;
update v set d = 3; update v set d = 3 where a = 1; update v set d = 3 where e = 1; insert into v(a) values (90); insert into v(d) values (91);
reset role;
grant update (a) on t to r3;
create table u(x int);
grant create on schema public to r1;
set role r1;
create table u1(x int references t(a)); create table u2(x int references t(c));
reset role;
drop owned by r1;
\dp t
revoke all on t from r2, r3;
drop table u, t cascade;
revoke create on schema public from r1;
drop role r1, r2, r3;
