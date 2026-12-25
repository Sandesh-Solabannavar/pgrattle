#!/bin/bash
# inverted.sh BIN [ROUNDS]: clients change a table with inverted indexes while others search it, and the table is
# vacuumed. Then the server is killed. All the time, what the indexes find has to be what a scan finds.
bin=$1; rounds=${2:-3}; d=$(mktemp -d); port=5562; p="-h 127.0.0.1 -p $port -U postgres"; failed=0
trap 'kill -9 $server 2>/dev/null; wait 2>/dev/null; rm -rf "$d"' EXIT
up() {
    "$bin" -D "$d/data" -p $port 2>> "$d/log" & server=$!
    for _ in $(seq 300); do psql -X $p -c 'select 1' > /dev/null 2>&1 && return; sleep .05; done
    echo "inverted: it does not start"; tail "$d/log"; exit 1
}
mkdir "$d/data"; up
psql -X -q $p <<'S'
create extension pg_trgm; create table g (id int primary key, body text, tags int[], j jsonb);
insert into g select g, 'w' || g % 1000 || ' x' || g % 77, array[g % 500, g % 91], jsonb_build_object('a', g % 300, 'b', g % 7) from generate_series(1, 50000) g;
create index on g using gin (body gin_trgm_ops); create index on g using gin (tags); create index on g using gin (j); create index on g using gin (to_tsvector('simple', body));
create function same(k int) returns bool language plpgsql as $f$
declare a bigint[]; b bigint[];
begin
  set local enable_seqscan = off;
  a := array[(select sum(id) from g where body like '%w' || k || ' %'), (select sum(id) from g where tags @> array[k % 500]), (select sum(id) from g where j @> jsonb_build_object('a', k % 300)), (select sum(id) from g where to_tsvector('simple', body) @@ ('w' || k)::tsquery)];
  b := array[(select sum(id) from g where body || '' like '%w' || k || ' %'), (select sum(id) from g where tags || '{}' @> array[k % 500]), (select sum(id) from g where j || '{}' @> jsonb_build_object('a', k % 300)), (select sum(id) from g where to_tsvector('simple', body || '') @@ ('w' || k)::tsquery)];
  if a is distinct from b then raise 'k % index % scan %', k, a, b; end if;
  return true;
end $f$;
S
cat > "$d/write.sql" <<'S'
\set id random(1, 60000)
\set n random(1, 999)
insert into g values (:id, 'w' || :n || ' x' || :n % 77 || ' new', array[:n % 500, :id % 91], jsonb_build_object('a', :n % 300, 'b', :id % 7)) on conflict (id) do update set body = excluded.body, tags = excluded.tags, j = excluded.j;
delete from g where id = :id + 1 and id % 5 = 0;
S
cat > "$d/read.sql" <<'S'
\set n random(1, 999)
begin transaction isolation level repeatable read;
select same(:n);
commit;
S
check() { [[ $(psql -X -At $p -c 'select bool_and(same(k)) from generate_series(1, 20) k' 2>&1) == t ]] || { echo "inverted: wrong after $1"; tail -3 "$d/log"; failed=1; }; }
for r in $(seq "$rounds"); do
    pgbench -n $p -c 4 -T 5 -f "$d/write.sql" postgres > "$d/w.txt" 2>&1 & w=$!
    pgbench -n $p -c 2 -T 5 -f "$d/read.sql" postgres > "$d/r.txt" 2>&1 & e=$!
    sleep 2; psql -X -q $p -c 'vacuum g'; [[ $((r % 2)) == 0 ]] && psql -X -q $p -c checkpoint; sleep 2
    kill -9 $server; wait $w $e $server 2>/dev/null
    grep "index.*scan" "$d/r.txt" && failed=1
    up; check "round $r"
done
for sql in 'vacuum g' 'reindex table g' 'vacuum g' checkpoint; do psql -X -q $p -c "$sql"; check "$sql"; done
[[ $failed == 0 ]] && echo "inverted: passed" || { echo "inverted: FAILED"; exit 1; }
