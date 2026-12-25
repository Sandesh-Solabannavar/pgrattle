# What pg_dump writes of a small database, and which of psql's commands work.
export PGHOST=127.0.0.1 PGUSER=postgres PGDATABASE=postgres
psql -Xq <<'X'
create schema app; create type app.mood as enum ('ok','sad'); create type pt as (x int, y text);
create sequence s1 start 5; create table app.a(id serial primary key, name varchar(20) not null unique, m app.mood default 'ok', t timestamptz default '2024-05-06 07:08:09+00', constraint pos check (id > 0));
create table b(id int generated always as identity, a int references app.a on delete cascade, n numeric(10,2) default 1.5, twice numeric generated always as (n*2) stored, j jsonb, arr text[], primary key(id));
create index b_a on b(a) where n > 1; create index b_low on app.a (lower(name) desc);
create view v as select a.name, sum(n) s from b join app.a on a.id = b.a group by 1; create materialized view mv as select * from v; create unique index on mv(name);
insert into app.a(name) values ('x'),('y''z'),(E'tab\there'); insert into b(a,n,j,arr) select 1+g%3, g, '{"a": [1, null]}', array['q', null] from generate_series(1,10) g;
comment on table b is 'the b'; comment on column b.n is 'num'; create role reader; grant select on b to reader; grant usage on schema app to reader; alter table b replica identity full;
X
pg_dump > /tmp/d.sql; echo "exit $?"; 
# A view's query stays as it was written here, while PostgreSQL writes it anew, so views are left out.
grep -v '^--\|^$\|^SET\|restrict ' /tmp/d.sql | sed '/^CREATE.* VIEW/,/;$/d'
pg_dump -Fc -f /tmp/d.c; echo "custom $?"; pg_dump --data-only --inserts | grep -c INSERT; pg_dumpall --globals-only | grep -i role; pg_dump -s -t b | grep -c CREATE
# The dump goes back in where the tables were.
psql -Xq -c 'drop schema app cascade; drop table b; drop sequence s1; drop type pt' 2> /dev/null; psql -Xq -v ON_ERROR_STOP=1 -f /tmp/d.sql > /dev/null; echo "restored $?"; pg_dump | grep -v 'restrict ' | cmp - <(grep -v 'restrict ' /tmp/d.sql) && echo "and the same"
for d in '\d' '\d b' '\d+ app.a' '\dn' '\du' '\dT app.*' '\df' '\di' '\dv' '\ds' '\l' '\dp b' '\dx' '\dt+ app.*' '\d+ v' '\sv v' '\drds' '\ddp' '\dm' '\dC' '\dO' '\dF' '\dD' '\dconfig' '\dy' '\db' '\dA' '\do' '\da' '\dRp' '\dX' '\dL' '\dg' '\dAc'; do psql -X -c "$d" > /tmp/o 2>&1 || { echo "FAIL $d"; head -3 /tmp/o; }; done
