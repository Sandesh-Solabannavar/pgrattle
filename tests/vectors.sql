create extension vector;
-- Vectors in 40 heaps, always the same for a number.
create function made(id int, d int) returns float4[] immutable parallel safe language sql as $$ select array_agg((sin((id % 40) * 1000 + i) + (hashint4(id * 1000 + i) % 1000) / 1500.0)::float4 order by i) from generate_series(1, d) i $$;
create function few(id int) returns sparsevec immutable parallel safe language sql as $$ select ('{' || string_agg(k || ':' || v, ',') || '}/20000')::sparsevec from (select distinct on (k) 1 + ((id % 40) * 7919 + i * i * 31 + abs(hashint4(id * 100 + i)) % 3 * 1000) % 20000 as k, 1 + abs(hashint4(id + i)) % 10 as v from generate_series(1, 30) i order by k) x $$;
-- Which part of the 10 nearest rows an index finds for each of some queries.
create function recall(t text, op text, qs text) returns numeric language plpgsql as $$
declare q text; far float8; n int; every int; good int := 0; total int := 0;
begin
  for q in execute qs loop
    perform set_config('enable_indexscan', 'off', true);
    execute format('select max(d) from (select e %s %L as d from %I order by 1 limit 10) x', op, q, t) into far;
    perform set_config('enable_indexscan', 'on', true);
    execute format('select count(*) filter (where d <= $1 + 1e-5 * abs($1)), count(*) from (select e %s %L as d from %I order by 1 limit 10) x', op, q, t) into n, every using far;
    if every <> 10 then raise 'only % rows', every; end if;
    good := good + n; total := total + 10;
  end loop;
  return round(good * 1.0 / total, 3);
end $$;
-- How many of 200 rows a search for just their vectors in all lists doesn't find.
create function lost(t text, op text) returns int language plpgsql as $$
declare r record; is_there bool; n int := 0;
begin
  perform set_config('hnsw.ef_search', '1000', true), set_config('ivfflat.probes', '32768', true);
  for r in execute format('select id, e::text as e from %I order by hashint4(id) limit 200', t) loop
    execute format('select exists (select from (select id from %I order by e %s %L limit 30) x where id = $1)', t, op, r.e) into is_there using r.id;
    n := n + (not is_there)::int;
  end loop;
  return n;
end $$;
-- An index that is made for rows that are there, and one that they come into, of which most have to be split off.
create function trying(ty text, op text, class text, method text, value text) returns text language plpgsql as $$
declare qs text := format('select (%s)::text from generate_series(100001, 100030) id', value); a numeric; b numeric; l int;
begin
  execute format('create table x(id int, e %s)', ty);
  execute format('insert into x select id, %s from generate_series(1, 6000) id', value);
  execute format('create index on x using %s (e %s)', method, class);
  a := recall('x', op, qs); l := case when op = '<#>' then 0 else lost('x', op) end;
  drop table x;
  execute format('create table x(id int, e %s)', ty);
  execute format('create index on x using %s (e %s)', method, class);
  execute format('insert into x select id, %s from generate_series(1, 6000) id', value);
  b := recall('x', op, qs); l := l + case when op = '<#>' then 0 else lost('x', op) end;
  drop table x;
  return format('%s %s %s: %s', method, ty, op, case when least(a, b) >= case when ty like 'sparse%' then 0.9 else 0.95 end and l = 0 then 'good' else format('%s and %s, lost %s', a, b, l) end);
end $$;
create table y(id int primary key, e vector(100), f halfvec(100));
create index on y using hnsw (e vector_l2_ops);
create index on y using ivfflat (f halfvec_cosine_ops) with (lists = 10);
create view z as select id, f as e from y;
insert into y select id, made(id, 100)::vector, made(id, 100)::halfvec from generate_series(1, 3000) id;
