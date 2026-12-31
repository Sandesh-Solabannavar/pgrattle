-- PL/pgSQL: expressions of numbers and truths at their limits, loops over queries, items of arrays, and settings of functions.
create table pt(id int, v text); insert into pt select g, 'x' || g from generate_series(1, 350) g;
create function try_int(a int, b int, op text) returns text language plpgsql as $$
declare r int; s smallint; big bigint; begin
  case op when '+' then r := a + b; when '-' then r := a - b; when '*' then r := a * b; when '/' then r := a / b; when '%' then r := a % b;
    when 's' then s := a + b; r := s; when 'b' then big := a; big := big * big * b; return big; end case;
  return r;
exception when others then return sqlstate || ' ' || sqlerrm; end $$;
select op, a, b, try_int(a, b, op) from unnest(array['+', '-', '*', '/', '%', 's', 'b']) op,
  (values (1, 2), (2147483647, 1), (-2147483648, -1), (-2147483648, 1), (7, 0), (-7, 2), (32767, 1), (32767, 0), (null, 1), (3, null), (2147483647, 2147483647)) v(a, b) order by op, a, b;
create function try_float(a float8, b float8, op text) returns text language plpgsql as $$
declare r float8; i int; begin
  case op when '+' then r := a + b; when '-' then r := a - b; when '*' then r := a * b; when '/' then r := a / b; when 'i' then i := a + b; return i;
    when '<' then return a < b; when '=' then return a = b; when '>=' then return a >= b; end case;
  return r;
exception when others then return sqlstate || ' ' || sqlerrm; end $$;
select op, a, b, try_float(a, b, op) from unnest(array['+', '-', '*', '/', 'i', '<', '=', '>=']) op,
  (values (1.5, 2), (1e308, 1e308), (1e-300, 1e-300), (0, 0), (-0.0, 1), ('nan', 1), ('nan', 'nan'), ('inf', 1), ('inf', '-inf'), (1, 0), (2.5, 0), (3.5, 0), (null, 1), (1e200, 1e-200), (3e9, 0)) v(a, b) order by op, a, b;
create function truths(a bool, b bool, c int) returns text language plpgsql as $$ declare r text := ''; begin
  if a and b then r := r || '1'; end if; if a or b then r := r || '2'; end if; if not a then r := r || '3'; else r := r || '4'; end if;
  if c > 1 and b then r := r || '5'; elsif c <= 1 or a then r := r || '6'; end if; if c = 0 or 1 / c > 0 then r := r || '7'; end if;
  while c < 3 loop c := c + 1; exit when c = 2 and a; continue when b; r := r || c; end loop; return r; end $$;
select a, b, c, truths(a, b, c) from (values (true), (false), (null)) x(a), (values (true), (false), (null)) y(b), (values (0), (1), (5), (null)) z(c) order by 1, 2, 3;
-- The type of a variable, not of the expression, is what counts, also for a row's fields.
create function kinds() returns text language plpgsql as $$ declare r record; p pt; n numeric; s smallint := 3; v varchar(3); begin
  select 1 as a, 2.5::float8 as b, true as c into r; r.a := r.a + 1; n := r.a; n := n / 4; p.id := r.a * 3; p.v := r.b; s := s * 2; v := r.b * 2;
  if r.c then select 'text' as a, 7 as b into r; end if; return r.a || r.b || '|' || n || p || s || '|' || v || pg_typeof(r.a) || pg_typeof(s + 1); end $$;
select kinds();
-- Loops over more rows than are fetched at a time, left early, changed inside and with an error behind.
create function each_of(n int, stop int) returns text language plpgsql as $$ declare r record; x int; y text; s bigint := 0; old record; begin
  for r in select * from pt order by id limit n loop s := s + r.id; if r.id = 101 then old := r; end if; exit when r.id = stop; end loop;
  for x, y in select id, v from pt where id <= n order by id desc loop s := s + x; continue when x > 5; s := s + length(y); end loop;
  return s || ' ' || found || ' ' || coalesce(r::text, '-') || case when n > 101 then old::text else '' end; end $$;
select n, stop, each_of(n, stop) from (values (0), (1), (99), (100), (101), (200), (201), (350)) a(n), (values (0), (100), (101)) b(stop) order by 1, 2;
create function fails_late() returns int language plpgsql as $$ declare r record; n int := 0; begin
  for r in select 100 / (260 - id) as x from pt order by id loop n := n + 1; end loop; return n; exception when division_by_zero then return -n; end $$;
select fails_late() < 0;
create function kept() returns text language plpgsql as $$ declare r record; list pt[]; p pt; begin
  for r in select * from pt order by id limit 3 loop list := list || row(r.id, r.v)::pt; end loop; for p in select * from pt order by id limit 3 loop list := p || list; p.id := 9; end loop; return list::text; end $$;
select kept();
create function changes() returns bigint language plpgsql as $$ declare r record; begin
  for r in select * from pt loop update pt set id = id + 1000 where id = r.id; insert into pt values (5000, 'new'); end loop; return (select sum(id) from pt); end $$;
begin; select changes(); rollback;
-- Items of arrays.
create function items() returns text language plpgsql as $$ declare a int[]; b text[] := '{x,y}'; c int[] := '[5:6]={1,2}'; d int[] := '{{1,2},{3,4}}'; e bigint[] := '{}'; f int[] := '{1}'; g int[]; begin
  a[1] := 5; a[2] := null; a[4] := 7; b[3] := 'z'; b[1] := 'q'; c[7] := 3; c[4] := 0; c[5] := 9; d[2][1] := 8; for i in 1..5 loop e[i] := i * 2; end loop; e[0] := -1;
  g := f; f[1] := 2; f[2] := 3; begin d[3] := 1; exception when others then b[4] := sqlerrm; end; begin f['a'] := 1; exception when others then b[5] := sqlerrm; end;
  return concat_ws(' ', a, b, c, d, e, f, g); end $$;
select items();
-- Settings of functions, and what they leave behind.
create or replace function fs() returns text language plpgsql set search_path = pg_catalog as 'begin return current_setting(''search_path''); end';
create or replace function fs2() returns text language plpgsql set search_path = pg_catalog as 'begin perform set_config(''work_mem'', ''7MB'', false); perform set_config(''search_path'', ''a'', false); return current_setting(''search_path''); end';
create or replace function fs3() returns text language plpgsql set search_path = pg_catalog as 'begin perform set_config(''work_mem'', ''8MB'', true); perform set_config(''search_path'', ''b'', true); return current_setting(''search_path''); end';
create or replace function fd() returns text language plpgsql security definer set search_path = pg_catalog as 'begin return current_user || current_setting(''search_path''); end';
begin; set local search_path = x; select public.fs(); show search_path; commit; show search_path;
begin; set search_path = y; select public.fs(); show search_path; rollback; show search_path;
begin; set local search_path = x; select public.fs2(); show search_path; show work_mem; commit; show search_path; show work_mem; reset all;
begin; set local search_path = x; select public.fs3(); show search_path; show work_mem; commit; show search_path; show work_mem; reset all;
begin; select public.fs2(); select public.fs(); rollback; show search_path; show work_mem;
select public.fs2(); show search_path; show work_mem; reset all;
select public.fs3(); show search_path; show work_mem; reset all;
create role ptr1; create role ptr2; grant all on schema public to ptr2; set role ptr2; create function fo() returns text language sql security definer as 'select current_user::text'; reset role; select fo(); alter role ptr2 rename to ptr3; select fo(); alter function fo() owner to ptr1; select fo(); alter function fo() set work_mem = '3MB'; select fo();
select public.fd(), public.fd(); set search_path = q; select public.fd(); show search_path; reset search_path; select public.fd();
drop function fo(); revoke all on schema public from ptr3; drop role ptr1, ptr3;
begin; select public.fs3(); commit; show search_path; show work_mem;
begin; set local work_mem='2MB'; select public.fs2(); show work_mem; rollback; show work_mem;
create or replace function fe() returns int language plpgsql set search_path = pg_catalog as 'begin perform set_config(''work_mem'', ''9MB'', false); return 1/0; end';
begin; set local search_path = z; savepoint a; select public.fe(); rollback to a; show search_path; commit; show search_path; show work_mem;
create or replace function fbad() returns int language plpgsql set work_mem = '1MB' set role = 'nobody_there' as 'begin return 1; end'; select public.fbad(); show work_mem;
create or replace function deep(n int) returns text language plpgsql set work_mem = '5MB' as 'begin if n = 0 then return current_setting(''work_mem''); end if; return public.deep(n-1) || current_setting(''work_mem''); end'; select public.deep(3); show work_mem;
alter function deep(int) set work_mem = '6MB'; select public.deep(2);
drop table pt cascade;
-- Settings for later may name what isn't there yet.
create function later() returns int language sql set default_tablespace = 'nots' as 'select 1';
create role ptz login; alter role ptz set default_tablespace = 'nots'; alter role ptz set role = 'nobody_there'; alter role ptz set default_text_search_config = 'nocf'; alter role ptz set default_table_access_method = 'nome';
select unnest(setconfig) from pg_db_role_setting where setrole = 'ptz'::regrole; drop role ptz;
create function const_error(y int) returns int language plpgsql as $$ declare x int; begin x := 5 / 0; return x; end $$; select const_error(0);
create function var_error(y int) returns int language plpgsql as $$ begin return length(y::text) + (y / 0); end $$; select var_error(0);
