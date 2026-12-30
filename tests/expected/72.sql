-- Tables with more partitions than a plan with parameters keeps, whose rows a statement finds or puts by their keys.
\set ON_ERROR_STOP 0
create table r (a int, b int, c text) partition by range (a);
select format('create table r%s partition of r for values from (%s) to (%s)', i, i * 10, i * 10 + case when i = 7 then 5 else 10 end) from generate_series(0, 49) i \gexec
insert into r select i, i % 7, 'x' || i from generate_series(0, 499) i where i not between 75 and 79;
create table r_rest partition of r default;
insert into r values (77, 1, 'd'), (-5, 2, 'd'), (null, 3, 'd'), (9000, 4, 'd');
create table l (k text collate "C", n int) partition by list (k);
select format('create table l%s partition of l for values in (%L, %L)', i, 'k' || i, 'K' || i) from generate_series(0, 44) i \gexec
create table l_null partition of l for values in (null, 'nothing');
insert into l select case when i % 2 = 0 then 'k' else 'K' end || i % 45, i from generate_series(1, 900) i;
insert into l values (null, 1), ('nothing', 2);
insert into l values ('elsewhere', 3);
create table h (a int, b text, n int) partition by hash (a, b);
select format('create table h%s partition of h for values with (modulus 40, remainder %s)', i, i) from generate_series(0, 39) i \gexec
insert into h select i % 60, 't' || i % 11, i from generate_series(1, 1000) i;
create table t (a int, b int, n int) partition by range (a, b);
select format('create table t%s partition of t for values from (%s, %s) to (%s, %s)', i, i / 3, i % 3 * 10, (i + 1) / 3, (i + 1) % 3 * 10) from generate_series(0, 59) i \gexec
insert into t select i % 20, i % 30, i from generate_series(0, 1999) i where i % 30 < 20 or i % 20 < 19;
-- Conditions of all kinds, as they are and with parameters.
create table asked (id int, text text, args text);
insert into asked values
 (1, 'r where a = $1', '(77)'), (2, 'r where a = $1', '(78)'), (3, 'r where a = $1', '(-5)'), (4, 'r where a = $1', '(null)'),
 (5, 'r where a > $1', '(480)'), (6, 'r where a >= $1', '(74)'), (7, 'r where a < $1', '(20)'), (8, 'r where a <= $1', '(20)'), (9, 'r where $1 > a', '(3)'),
 (10, 'r where a between $1 and $1 + 12', '(68)'), (11, 'r where a is null and $1 > 0', '(1)'), (12, 'r where a in ($1, 5, 499)', '(77)'),
 (13, 'r where a = $1 or a = 9000', '(12)'), (14, 'r where a <> $1', '(12)'), (15, 'r where not a > $1', '(33)'), (16, 'r where a = any (array[$1, 12, null])', '(75)'),
 (17, 'r where a > $1 and a < 100', '(200)'), (18, 'r where a::bigint = $1', '(33)'), (19, 'r where a = $1 and b = 5', '(33)'), (20, 'r where a = (select $1)', '(41)'),
 (21, 't where a = $1', '(3)'), (22, 't where a = $1 and b = 11', '(3)'), (23, 't where a >= $1 and b < 4', '(18)'), (24, 't where a = $1 and b >= 10 and b < 12', '(19)'),
 (25, 't where (a, b) >= ($1, 15)', '(17)'), (26, 't where a < $1', '(1)'), (27, 't where b = $1', '(29)'),
 (28, 'h where a = $1', '(5)'), (29, 'h where a = $1 and b = ''t3''', '(14)'), (30, 'h where a = $1 and b in (''t3'', ''t4'')', '(14)'), (31, 'h where a = $1 and b is null', '(14)');
select format('select %s as id, count(*), min(x::text collate "C"), max(x::text collate "C") from %s', id, replace(replace(text, '$1', case args when '(null)' then 'null::int' else args end), ' where', ' x where')) from asked order by id \gexec
select format('prepare q%s(int) as select count(*), min(x::text collate "C"), max(x::text collate "C") from %s', id, replace(text, ' where', ' x where')) from asked order by id \gexec
select format('execute q%s%s', id, args) from asked, generate_series(1, 2) order by id \gexec
prepare k(text) as select count(*), sum(n), min(tableoid::regclass::text) from l where k = $1;
execute k('k3'); execute k('K3'); execute k(null); execute k('nothing'); execute k('elsewhere');
select count(*), sum(n) from l where k is null;
select count(*), sum(n) from l where k in ('k1', 'K44', null);
select count(*), sum(n) from l where k > 'k40';
-- Functions plan them too.
create function got(n int) returns bigint language plpgsql as $$ declare s bigint; begin select sum(b) into s from r where a = n; return s; end $$;
select n, got(n) from (values (1), (77), (76), (499), (null)) v(n);
create function each(low int) returns setof int language plpgsql as $$ declare x record; begin for x in select a from r where a >= low order by a loop return next x.a; end loop; end $$;
select * from each(495);
-- Joins look partitions up.
select r.a, r.b from (values (3), (77), (444)) v(n) join r on r.a = v.n order by 1;
set enable_hashjoin = off; set enable_mergejoin = off;
select count(*), sum(t.n) from (values (3), (5)) v(n) join t on t.a = v.n and t.b = 7;
reset enable_hashjoin; reset enable_mergejoin;
-- Changes, and rows that move.
prepare u(int, int) as update r set b = b + 100 where a = $1 returning tableoid::regclass, a, b, $2 as two;
execute u(33, 1); execute u(77, 2); execute u(78, 3);
update r set a = 34, c = 'moved' where a = 77 returning tableoid::regclass, *;
update r set a = 9001 where a = 34 returning tableoid::regclass, *;
prepare d(int) as delete from r where a = $1 returning tableoid::regclass, a;
execute d(9001); execute d(9001);
insert into r values (12, 5, 'more'), (76, 5, 'more'), (8000, 5, 'more') returning tableoid::regclass, *;
insert into r50 values (1);
insert into r3 values (1, 1, '');
insert into r_rest values (1, 1, '');
insert into l values ('k77', 1);
insert into t values (20, 0, 0);
insert into t values (null, 0, 0);
alter table r add constraint positive check (b >= 0);
insert into r values (12, -1, 'bad');
update r set b = -1 where a = 12;
-- Keys that all partitions have, and one more index on only some of them.
create table p (a int primary key, b int unique, c int) partition by hash (a);
create table p (a int primary key, b int, c int, check (c < 50)) partition by hash (a);
select format('create table p%s partition of p for values with (modulus 40, remainder %s)', i, i) from generate_series(0, 39) i \gexec
insert into p select i, i, 0 from generate_series(1, 100) i;
insert into p values (5, 0, 0), (105, 0, 0) on conflict do nothing;
insert into p values (5, 0, 7), (106, 0, 8) on conflict (a) do update set c = excluded.c + 1 returning a, b, c;
prepare up(int, int) as insert into p values ($1, 0, $2) on conflict (a) do update set c = excluded.c returning a, b, c;
execute up(6, 1); execute up(6, 2); execute up(200, 3); execute up(200, 50);
insert into p values (5, 0, 7);
insert into p values (5, 0, 7) on conflict (b) do nothing;
create index only_p on only p (b);
select indisvalid from pg_index where indexrelid = 'only_p'::regclass;
select format('create index on p%s (b)', i) from generate_series(0, 39) i \gexec
select format('alter index only_p attach partition p%s_b_idx', i) from generate_series(0, 38) i \gexec
select indisvalid from pg_index where indexrelid = 'only_p'::regclass;
alter index only_p attach partition p39_b_idx;
select indisvalid from pg_index where indexrelid = 'only_p'::regclass;
create table f (a int references p on delete cascade on update cascade, n int);
insert into f select i, i from generate_series(1, 100) i;
insert into f values (300, 1);
delete from p where a = 7;
update p set a = 1007 where a = 8;
select * from f where n in (7, 8);
-- Triggers of partitions, and partitions of partitions.
create table deep (a int, b text, c int) partition by range (a);
create table deep_1 (c int, b text, a int) partition by list (b);
alter table deep attach partition deep_1 for values from (0) to (100);
create table deep_1_x (b text, a int, c int);
alter table deep_1 attach partition deep_1_x for values in ('x');
create table deep_1_rest partition of deep_1 default;
create table deep_rest partition of deep default partition by list (b);
create table deep_rest_y partition of deep_rest for values in ('y');
create function tell() returns trigger language plpgsql as $$ begin raise notice '% % % %', tg_table_name, tg_op, new, old; return new; end $$;
create trigger t1 before insert or update on deep for each row execute function tell();
create trigger t2 before insert on deep_1_x for each row execute function tell();
insert into deep values (1, 'x', 5), (2, 'z', 6), (500, 'y', 7);
insert into deep values (500, 'x', 7);
select tableoid::regclass, * from deep order by a;
update deep set a = 600, b = 'y' where a = 1;
update deep set b = 'x' where a = 2;
select tableoid::regclass, * from deep order by a, c;
alter table deep detach partition deep_1;
\c -
insert into deep values (3, 'y', 8);
create table deep_2 partition of deep for values from (0) to (100);
select tableoid::regclass, * from deep where a < 100;
drop table deep, deep_1;
-- What publications say of the partitions whose rows a statement may change.
create table w (a int primary key, b int) partition by range (a);
create table w1 partition of w for values from (0) to (10);
create table w2 partition of w for values from (10) to (20);
insert into w values (1, 1);
alter table w2 replica identity nothing;
create publication pub for table w;
update w set b = 2 where a = 1;
update w set b = 2;
update w set b = 2 where a = 11;
delete from w where a = 11;
insert into w values (12, 1);
insert into w values (12, 1) on conflict (a) do update set b = 3;
insert into w values (1, 1) on conflict (a) do update set b = 3;
drop publication pub;
update w set b = 3;
-- The collation of a range type counts.
create type words as range (subtype = text, collation = "en-x-icu");
select words('a', 'B'), words('a', 'c') && words('B', 'B', '[]'), 'b'::text <@ words('A', 'C'), words('a', 'M') * words('B', 'z');
create table e (r words, exclude using gist (r with &&));
insert into e values ('[a,m]');
insert into e values ('[B,c]');
insert into e values ('[M,z]');
insert into e values ('[N,z]');
insert into e values ('[n,o]');
select * from e;
-- Only the session's own advisory locks go.
begin;
select pg_advisory_lock(1), pg_advisory_xact_lock(2);
select pg_advisory_unlock_all();
select objid, mode from pg_locks where locktype = 'advisory';
commit;
select count(*) from pg_locks where locktype = 'advisory';
-- A function in SQL with arguments of any type evaluates only what it needs.
create function pick(bool, anyelement, anyelement) returns anyelement language sql as 'select case when $1 then $2 else $3 end';
create function loud(n int) returns int language plpgsql as $$ begin raise notice 'loud %', n; return n; end $$;
select pick(true, loud(1), loud(2)), pick(false, 1.5, 2);
