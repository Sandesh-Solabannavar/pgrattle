-- Columns that go with others, and changes of whole families of tables.
create collation ci (provider = libc, locale = 'C');
create table g1 (id int, "C" text collate ci generated always as (n) stored, n text collate ci, k int);
create index on g1 (n collate ci); create index on g1 ("C"); create index on g1 (k) where n > 'a'; comment on column g1.k is 'k';
insert into g1 values (1, default, 'x', 7);
drop collation ci cascade;
select * from g1; \d+ g1
create table g2 (a int, b int generated always as (d) stored, c text, d int, e int generated always as (d + 1) stored, f int default 7, check (f > 1), unique (c, f));
create view g2v as select f, c from g2; insert into g2 (a, c, d) values (1, 'x', 4);
alter table g2 drop column d; alter table g2 drop column d cascade;
select * from g2v; select * from g2; \d g2
create table p (a int, b int generated always as (d) stored, c text, d int, z int) partition by range (a);
create table p1 partition of p for values from (0) to (10);
create table p2 (z int, d int, c text, b int generated always as (d) stored, a int);
alter table p attach partition p2 for values from (10) to (20);
create view pv as select z, c from p; create view pw as select * from p x(a1, b1, c1, d1, z1);
insert into p (a, c, d, z) values (1, 'x', 4, 5), (11, 'y', 6, 7);
alter table p drop column d; alter table p drop column b cascade;
alter table p rename column z to zz; alter table p rename column c to a; alter table p rename c to cc;
select tableoid::regclass, * from p order by 2; select * from pv order by 1; select pg_get_viewdef('pv'::regclass); \d p2
create table w (a int, b text); create table w1 (c int) inherits (w); create view wv as select a, w1.c from w join w1 using (a); alter table w rename a to n; select pg_get_viewdef('wv'::regclass);
insert into p values (1, 'z', 8), (12, 'q', 1), (12, 'r', 2);
create unique index on p (a); alter table p add primary key (a); create unique index on p (a, zz); \d p2
create function tf() returns trigger language plpgsql as 'begin return new; end';
create table u (a int, b int, c text, d int, i int generated always as identity, v int generated always as (a) virtual, s int generated always as (a) stored);
create trigger t1 before update of b on u for each row execute function tf(); create trigger t2 before update on u for each row when (new.a > old.a) execute function tf(); create trigger t3 after insert on u for each row when (new is not null) execute function tf();
create function fu() returns bigint begin atomic select sum(d) from u; end;
alter table u alter a type bigint; alter table u alter b type bigint; alter table u alter c type varchar(10); alter table u alter d type bigint;
alter table u alter s set default 3; alter table u alter s drop default; alter table u alter v set default 3; alter table u alter v drop default; alter table u alter i set default 3; alter table u alter i drop default;
create table x1 (n int, c bigint generated always as (n + 1) stored, d bigint default 1 + 2, e numeric default 3 * 4, j numeric(5,1) default 1 + 1, h text default 1 || 'a');
\d x1
create table x2 (y int[] default 3); alter table u add z int[] default 4;
create table r (j jsonb); insert into r values (null), ('{}'), ('{"n": null}'), ('{"n": [{"id": 1, "ints": [1, 2]}]}');
select r.j, n.* from r join lateral rows from (jsonb_to_recordset(r.j -> 'n') as (id int, ints jsonb)) with ordinality as n on true where j is distinct from '{"n": null}';
select * from json_to_record(null) as n (id int, ints jsonb); select * from jsonb_to_recordset(null) as n (id int, ints jsonb);
