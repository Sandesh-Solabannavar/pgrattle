-- What others see of transactions that are prepared.
set lock_timeout = '100ms';
select gid, owner, database from pg_prepared_xacts order by gid collate "C";
select count(*), count(*) filter (where v = 'changed') from t;
select * from old order by a;
select * from made;
select * from owned;
select 'mood'::regtype;
select count(*) from late;
insert into t values (1500, 'x', 1);
insert into t values (3000, 'x', 1);
update t set v = 'x' where id = 50;
update t set n = n + 1 where id = 150;
delete from t where id = 250;
delete from t where id = 5;
update t set n = 0 where id = 1000;
update t set n = 0 where id = 1001;
select id from t where id = 1001 for share;
select id from t where id = 1000 for share skip locked;
select * from alone;
select pg_try_advisory_lock(7), pg_try_advisory_lock_shared(7), pg_try_advisory_lock(8), pg_try_advisory_lock_shared(8);
drop table child;
create table made(a int);
insert into child(t) values (6);
prepare transaction 'x';
begin;
prepare transaction 'rows';
begin;
commit prepared 'rows';
rollback;
commit prepared 'none';
commit prepared 'in shop';
drop database shop;
\c - joe
rollback prepared 'rows';
\c - ann
commit prepared 'of joe';
