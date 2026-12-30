-- A comment on a foreign key whose index has the same name.
create table parent(id int primary key);
create table child(id int constraint child_fk references parent);
create index child_fk on child(id);
comment on index child_fk is 'an index';
comment on constraint child_fk on child is 'a key';
select conname, obj_description(oid, 'pg_constraint'), obj_description('child_fk'::regclass) from pg_constraint where conname = 'child_fk';
-- Nobody has any privilege.
create table mine(a int);
revoke all on mine from current_user;
select relacl, array_length(relacl, 1), cardinality(relacl) from pg_class where relname = 'mine';
\dp mine
insert into parent values (1) on conflict do update set id = 2;
-- Only the table that has this name is locked.
create view locked as select * from (select 1 as f1), parent as unnamed_subquery where f1 = id for update of unnamed_subquery;
select pg_get_viewdef('locked');
