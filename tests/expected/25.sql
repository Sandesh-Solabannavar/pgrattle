-- Event triggers, and what they can ask.
create table told (n serial, what text);
create function tell() returns event_trigger language plpgsql as $$
declare r record;
begin
    if tg_event = 'ddl_command_end' then
        for r in select * from pg_event_trigger_ddl_commands() where schema_name is distinct from 'pg_toast' loop
            raise notice '% %: % % % %', tg_event, tg_tag, r.command_tag, r.object_type, r.schema_name, r.object_identity;
        end loop;
    elsif tg_event = 'sql_drop' then
        for r in select * from pg_event_trigger_dropped_objects() where schema_name is distinct from 'pg_toast' and object_identity !~ '^"RI_' loop
            raise notice '% %: % % % % % % % % %', tg_event, tg_tag, r.original, r.normal, r.is_temporary, r.object_type, r.schema_name, r.object_name, r.object_identity, r.address_names, r.address_args;
        end loop;
    elsif tg_event = 'table_rewrite' then
        raise notice '% %: % %', tg_event, tg_tag, pg_event_trigger_table_rewrite_oid()::regclass, pg_event_trigger_table_rewrite_reason();
    else
        raise notice '% %', tg_event, tg_tag;
    end if;
end $$;
create event trigger t_start on ddl_command_start execute function tell();
create event trigger t_end on ddl_command_end execute function tell();
create event trigger t_drop on sql_drop execute function tell();
create event trigger t_write on table_rewrite execute function tell();
create event trigger t_start on ddl_command_start execute function tell();
create event trigger x on ddl_begin execute function tell();
create event trigger x on ddl_command_start when food in ('a') execute function tell();
create event trigger x on ddl_command_start when tag in ('CREATE SPOON') execute function tell();
create event trigger x on ddl_command_start when tag in ('CREATE ROLE') execute function tell();
create event trigger x on ddl_command_start execute function now();
select evtname, evtevent, evtfoid::regproc, evtenabled, evttags from pg_event_trigger order by 1;
select tell();
select * from pg_event_trigger_dropped_objects();

create table a (id serial primary key, b text not null default 'x' check (b <> ''), c int unique);
create table f (a int references a, d int generated always as identity);
create index on a (b);
create view v as select b from a;
create materialized view m as select c from a;
refresh materialized view m;
create sequence s;
create type pair as (x int, y int);
create type mood as enum ('ok');
create domain small as int check (value < 10);
create function one(int, text default 'x') returns int language sql as 'select 1';
create aggregate total(int) (sfunc = int4pl, stype = int);
create operator ### (leftarg = int, rightarg = int, function = int4pl);
create schema other create view w as select 1 as x create table q (z int primary key);
create temp table tt (a int default 1);
comment on table a is 'said';
comment on column a.b is 'said too';
grant select on a to public;
alter table a add column e int default 5;
alter table a add column g float default random();
alter table a alter column c type bigint;
alter table a alter column b type varchar;
alter table a rename column e to e2;
alter table a rename to a2;
alter table a2 rename to a;
alter type mood add value 'bad';
alter type pair add attribute w text;
alter sequence s increment 5;
alter function one(int, text) stable;
create rule r as on insert to f do nothing;
alter table f enable row level security;
create policy p on f using (a > 1);
reindex table a;

alter table a drop column c;
alter table a drop constraint a_b_check;
alter table a alter column b drop not null, alter column b drop default;
drop table tt;
drop policy p on f;
drop table a;
alter table a drop column e2, drop column g;
drop index a_b_idx;
drop table a cascade;
drop function one(int, text);
drop aggregate total(int);
drop operator ### (int, int);
drop type pair, mood;
drop domain small;
drop schema other cascade;
drop schema if exists nothing;
drop table if exists nothing.t;

begin;
alter event trigger t_end disable;
create table quiet (a int);
rollback;
alter event trigger t_start disable;
alter event trigger t_end enable always;
set session_replication_role = replica;
create table b1 (a int);
reset session_replication_role;
drop table b1;
set event_triggers = off;
create table b2 (a int);
reset event_triggers;

-- One that refuses.
create function refuse() returns event_trigger language plpgsql as $$ begin raise exception 'no % today', lower(tg_tag); end $$;
create event trigger no_views on ddl_command_start when tag in ('create view', 'drop view') execute function refuse();
create view no as select 1;
create table yes (a int);
do $$ begin create view no as select 1; exception when raise_exception then raise notice 'refused'; end $$;
drop function refuse();
alter event trigger no_views rename to no_view;
comment on event trigger no_view is 'none';
drop event trigger no_view;
drop event trigger no_view;
drop event trigger if exists no_view;
drop event trigger t_start, t_end;
drop event trigger t_drop, t_write;

-- Addresses.
create table ad (id int primary key, b int default 3 check (b > 0));
create function ad_f(int, text) returns int language sql as 'select 1';
select kind, names, args, i.*, pg_describe_object(classid, objid, objsubid), (pg_identify_object_as_address(classid, objid, objsubid)).*
from (values ('table', '{ad}', '{}'), ('table column', '{public,ad,b}', '{}'), ('default value', '{ad,b}', '{}'), ('index', '{ad_pkey}', '{}'),
    ('table constraint', '{ad,ad_b_check}', '{}'), ('function', '{ad_f}', '{int,text}'), ('type', '{pg_catalog.int4}', '{}'), ('type', '{int[]}', '{}'),
    ('schema', '{public}', '{}'), ('role', '{postgres}', '{}'), ('operator', '{+}', '{int,int}'), ('cast', '{int8}', '{int4}'), ('language', '{plpgsql}', '{}'),
    ('access method', '{btree}', '{}'), ('operator class', '{btree,int4_ops}', '{}'), ('operator family', '{btree,integer_ops}', '{}'),
    ('operator of access method', '{btree,integer_ops,1}', '{int4,int4}')) as t (kind, names, args),
  lateral pg_get_object_address(kind, names::text[], args::text[]) as o, lateral pg_identify_object(classid, objid, objsubid) as i;
select pg_get_object_address('table', '{none}', '{}');
select pg_get_object_address('spoon', '{none}', '{}');
select pg_get_object_address('table', '{}', '{}');
select pg_describe_object('pg_class'::regclass, 1, 0), pg_identify_object('pg_class'::regclass, 1, 0);
