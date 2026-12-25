select gid from pg_prepared_xacts;
select count(*), sum(n), count(*) filter (where v = 'changed') from t;
set enable_seqscan = off;
select id, v, n from t where id in (5, 50, 150, 250, 1000, 1001, 3000) order by id;
select count(*) from t where v = 'changed';
select count(*) from t where v = 'v7';
update t set n = n + 1 where id in (50, 150, 250, 1000);
insert into t values (3000, 'x', 1);
select * from old order by a;
insert into owned(x) values (10);
select x, y from owned order by x;
\d owned
select count(*), sum(m) from made;
select id, name from made where low(name) = 'name500';
select id, name from made where mine(name) = 'NAME501';
insert into made(name, m) values ('one more', 1);
insert into made(name, m) values ('Name7', 1);
select count(*) from made where id > 1000;
\d made
select obj_description(to_regclass('made'));
select * from seen;
select rolname from pg_roles where rolname = 'made_too';
insert into child(t) values (7);
select t from child order by t;
delete from t where id in (5, 7);
begin;
lock table alone, t, owned nowait;
select pg_try_advisory_xact_lock(7), pg_try_advisory_xact_lock(8);
rollback;
select count(*), min(a) from late;
\c shop
select * from things order by a;
\c postgres
drop database shop;
