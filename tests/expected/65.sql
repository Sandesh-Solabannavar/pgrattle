-- What the tests of Kysely, Drizzle, PostGraphile and Sequelize found.
-- Types that stand for sequences, in quotes too.
create table s1 (a "serial", b "smallserial", c "bigserial", d "serial4", e serial);
\d s1
create table s2 (a serial[]);
create table s2 (a "SERIAL");
create view s1v as select a, e from s1;
create index s1i on s1 (b);
select pg_get_serial_sequence('s1', 'c'), pg_get_serial_sequence('s1v', 'a'), pg_get_serial_sequence('s1i', 'b'), pg_get_serial_sequence('s1_a_seq', 'last_value');
select pg_get_serial_sequence('s1v', 'b');
select pg_get_serial_sequence('nowhere', 'b');

-- Domains whose checks call functions, for constants and parameters.
create function small(x int) returns bool language plpgsql as 'begin return x < 10; end';
create function starts_small(x int[]) returns bool language sql as 'select x[1] < 10';
create domain digit as int check (small(value));
create domain digits as int[] check (starts_small(value));
create type pair as (a digit, b digits);
create table d1 (a pair, b digit, c digits);
insert into d1 values ('(1,"{2}")', '3', '{4}');
insert into d1 (b) values ('30');
insert into d1 (c) values ('{30}');
insert into d1 (a) values ('(11,"{2}")');
insert into d1 (a) values ('(1,"{12}")');
select digit '3', '4'::digit, '(1,"{2}")'::pair;
select digit '40';
select * from d1 where b = '3';
alter table d1 add d digit default '4';
alter table d1 add e digit default '14';
select $1::digit as x \bind '5' \g
select $1::digit as x \bind '55' \g
insert into d1 (a, b) values ($1, $2) \bind '(1,"{2}")' '6' \g
insert into d1 (a) values ($1) \bind '(1,"{20}")' \g
create function gives_digit() returns digit language plpgsql as $$ declare x digit = '9'; begin x := '3'; return x; end $$;
select gives_digit();
do $$ declare x digit = '19'; begin end $$;
prepare p (digit) as select $1;
execute p ('3');
execute p ('33');
table d1 order by b;

-- An estimate doesn't call an operator of someone who may not read the table.
create role reader;
create table secret (a int);
insert into secret select g % 5 from generate_series(1, 100) g;
analyze secret;
create function tells(int, int) returns bool language plpgsql immutable as $$ begin raise notice 'saw %', $1; return $1 < $2; end $$;
create operator <<< (procedure = tells, leftarg = int, rightarg = int, restrict = scalarltsel);
set role reader;
explain (costs off) select * from secret where a <<< 0;
reset role;
drop table secret;

-- Who may use the types of tables, and arrays.
create schema types;
create table types.t (a int);
create domain types.d as int;
revoke usage on type types.d from public;
create type types.r as range (subtype = int);
select typname, has_type_privilege('reader', oid, 'usage') from pg_type where typnamespace = 'types'::regnamespace order by 1;

-- A part of a vector is an array.
create table v1 (a int, b int, c int);
create index v1i on v1 (a, b) include (c);
select indkey, indkey[:1], indkey[1:], pg_typeof(indkey[:1]), pg_typeof(indclass[0:0]), pg_typeof(indkey[0]) from pg_index where indexrelid = 'v1i'::regclass;

-- What names a key: without the index's own collations, and columns that aren't there.
create table k1 (a int, b text, "C" text);
create unique index on k1 (a, b collate "C" desc);
create unique index k1x on k1 ((b || 'x') collate "C", (b collate "C" || 'y'), "C");
insert into k1 values (1, 'x', 'z');
insert into k1 values (1, 'x', 'z');
insert into k1 values (2, 'x', 'z');
create index on k1 (a) include (z);
create index on k1 (z);
alter table k1 add unique (z);
alter table k1 add primary key (a) include (z);
alter table k1 add exclude using btree (z with =);
create table k2 (a int, unique (z));
create table k2 (a int, exclude using btree (a with =) include (z));
create table k2 (a int, exclude using btree (z with =));
create table k2 (a int, exclude using btree ((z + 1) with =));

-- The tag of a setting that gets its default back.
set work_mem to default;
reset work_mem;
set time zone default;
reset time zone;
set role none;
reset role;
reset all;
