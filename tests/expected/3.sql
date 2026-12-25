create role joe; create role ann; create role bob; create role boss createrole; create role grp; create role top;
grant grp to joe with inherit false; grant grp to ann with set false; grant grp to bob with admin true;
grant top to grp;
create schema s; create table s.t(x int); insert into s.t values (1); grant select on s.t to grp; grant usage on schema s to grp;
create table tt(x int); insert into tt values (5); grant select on tt to top;
select r.rolname, m.rolname, g.rolname, admin_option, inherit_option, set_option from pg_auth_members a join pg_roles r on r.oid=roleid join pg_roles m on m.oid=member join pg_roles g on g.oid=grantor where r.oid>16000 order by 1,2,3;
set role joe; select * from s.t; set role none; set session authorization joe; set role grp; select * from s.t; reset role; select * from s.t; set role top; reset role; reset session authorization;
set session authorization ann; select * from s.t; select * from tt; set role grp; set role top; reset session authorization;
set session authorization bob; grant grp to boss; grant grp to boss; grant grp to boss with admin option; revoke admin option for grp from boss; revoke grp from boss; revoke grp from joe; revoke grp from joe granted by postgres; grant top to boss; reset session authorization;
select pg_has_role('joe','grp','usage'), pg_has_role('joe','grp','member'), pg_has_role('joe','grp','set'), pg_has_role('ann','grp','set'), pg_has_role('bob','grp','member with admin option'), pg_has_role('ann','top','usage');
-- admin chains
grant grp to boss with admin option granted by bob; grant grp to joe granted by boss; revoke admin option for grp from bob; revoke admin option for grp from bob cascade;
select r.rolname, m.rolname, g.rolname, admin_option from pg_auth_members a join pg_roles r on r.oid=roleid join pg_roles m on m.oid=member join pg_roles g on g.oid=grantor where r.oid>16000 order by 1,2,3;
grant grp to grp; grant joe to grp;
-- created by a non-superuser
set session authorization boss; create role kid login; select r.rolname, g.rolname, admin_option, inherit_option, set_option from pg_auth_members a join pg_roles r on r.oid=roleid join pg_roles g on g.oid=grantor where r.rolname='kid';
set role kid; grant kid to boss with set true, inherit false; set role kid; reset role; alter role kid password 'x' valid until '2030-01-01'; alter role kid createdb; alter role kid rename to kiddo; grant kiddo to ann; drop role kiddo; create role k2 in role grp; create role k3 role ann admin bob; reset session authorization;
drop role k3;
-- grant options
grant select, insert on tt to joe with grant option; grant update on tt to joe;
set role joe; grant select, insert on tt to bob with grant option; grant select, delete on tt to ann; grant delete on tt to ann;  reset role;
set role bob; grant select on tt to joe with grant option; grant select on tt to public; grant select on tt to ann; reset role;
\dp tt
revoke select on tt from joe; revoke grant option for select on tt from joe cascade; 
\dp tt
revoke insert on tt from joe cascade;
\dp tt
set role joe; revoke update on tt from joe; reset role; set role ann; reset role;
grant select on tt to public with grant option; grant usage on tt to joe; grant execute on tt to joe; grant select on schema s to joe;
-- the owner's own rights
create table own(x int); alter table own owner to joe; set role joe; select * from own; revoke all on own from joe; select * from own; insert into own values(1); grant select on own to joe; select * from own; insert into own values (1); drop table own; reset role;
-- database
grant create on database postgres to joe; set role joe; create schema js; create table js.a(x int); create view js.v as select * from js.a; create function js.f() returns int language sql as 'select 1'; create sequence js.q; create type js.e as enum ('a'); reset role;
revoke create on database postgres from joe; set role joe; create temp table tj(x int); reset role; grant temporary on database postgres to public;
select datacl is null, has_database_privilege('joe',current_database(),'create'), has_database_privilege('joe',current_database(),'temp'), has_database_privilege('joe', current_database(),'connect') from pg_database where datname=current_database();
-- owned
drop role joe;
reassign owned by joe to ann; reassign owned by postgres to ann;
select relname, r.rolname from pg_class c join pg_roles r on r.oid=relowner where relnamespace='js'::regnamespace order by 1;
drop owned by ann; drop owned by joe; drop role joe;
select count(*) from pg_namespace where nspname='js';
set role bob; drop owned by ann;  reset role;
-- plans follow the role
create schema priv; create table priv.z(x int); insert into priv.z values (3); create table z(x int); insert into z values (4); grant select on z, priv.z to ann; set search_path=priv,public;
prepare q as select * from z; execute q; set role ann; execute q; select * from z; select * from priv.z; select 'priv.z'::regclass; select 'z'::regclass; reset role; execute q;
create view zv as select * from priv.z; grant select on zv to ann; reset search_path; set role ann; select * from priv.zv; reset role; alter view priv.zv set schema public; set role ann; select * from zv; reset role;
grant usage on schema priv to ann; set role ann; select * from priv.z; drop schema priv; reset role;
create function priv.pf() returns int language sql as 'select 8'; create table dd(x int default priv.pf(), y int check (y > priv.pf())); grant insert, select on dd to bob; set role bob; insert into dd(y) values (9); insert into dd(y) values (1); select * from dd; select priv.pf(); create temp table bt(x int default priv.pf()); reset role;
revoke all on function priv.pf() from public; set role ann; select priv.pf(); \df+ priv.pf
reset role;
set role ann; set log_statement='all'; set session_replication_role=replica; set shared_buffers='1GB'; set port=1; set block_size=1; set log_connections=on; show is_superuser; reset role; show is_superuser;
alter role ann set log_statement='all'; alter role ann set work_mem='2MB';
set role ann; begin; lock table tt in access exclusive mode; rollback; begin; lock table z in access share mode; rollback; begin; lock table z; rollback; checkpoint; reset role;
grant pg_checkpoint to ann; set role ann; checkpoint; reset role; grant pg_write_server_files to ann; set role ann; reset role;
drop view zv; drop schema priv cascade; drop schema s cascade; drop table tt, z, dd cascade;
drop owned by ann, bob, boss; revoke all on database postgres from ann; drop role ann, bob, boss, grp, top, k2, k3, kid;
