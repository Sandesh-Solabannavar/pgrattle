-- Cursors over groups and distinct rows, whose first ones come along an index and the rest from all rows together.
create table o(id int primary key, cid int, kind text, amt numeric, note text);
insert into o select i, nullif((i::bigint * 7919) % 2000, 7), 'kind ' || i % 30, (i % 50) / 10.0, md5(i::text) from generate_series(1, 30000) i;
create index on o(cid);
create index on o(kind, amt);
create index on o(amt desc nulls last);
create table c(id int primary key, name text);
insert into c select i, 'name ' || i from generate_series(0, 1999) i;
analyze;
-- All of a cursor's rows against those of the query.
create function same(q text, is_sorted bool default true) returns text language plpgsql as $$
declare r record; c refcursor; got text[]; want text[]; n int := 0;
begin
  for r in execute q loop n := n + 1; got[n] := r::text; end loop;
  execute 'select array_agg(s::text) from (' || q || ' limit all) s' into want;
  if not is_sorted then
    select array_agg(x order by x collate "C") into got from unnest(got) x;
    select array_agg(x order by x collate "C") into want from unnest(want) x;
  end if;
  return n || case when got is not distinct from want then ' same' else ' DIFFERENT' end || ' ' || coalesce(left(md5(got::text), 8), '-');
end $$;
select same('select cid, count(*), sum(amt) from o group by cid order by cid');
select same('select cid, count(*), max(note) from o group by cid order by cid desc');
select same('select cid, array_agg(id order by id) from o group by cid order by cid nulls first');
select same('select cid, amt, count(*) from o group by cid, amt order by cid, amt desc');
select same('select kind, amt, count(distinct cid) from o group by kind, amt order by kind, amt');
select same('select kind, count(*) from o group by kind order by kind desc');
select same('select amt, min(note) from o group by amt order by amt desc nulls last');
select same('select cid, count(*) from o group by cid having min(id) % 3 = 0 order by cid');
select same('select cid + 1, count(*) * 2 from o where id % 2 = 0 group by cid order by cid');
select same('select distinct cid from o order by cid');
select same('select distinct kind, amt from o order by kind, amt');
select same('select c.name, c.id, count(*), sum(o.amt) from c join o on o.cid = c.id group by c.id order by c.id');
select same('select cid, count(*) from o where id < 0 group by cid order by cid');
select same('select cid, count(*) from o where cid = 12 group by cid order by cid');
select same('select cid, count(*), sum(amt) from o group by cid', false);
select same('select kind, amt, count(*) from o group by kind, amt', false);
select same('select amt, cid, count(*) from o group by amt, cid', false);
select same('select amt, note, count(*) from o group by note, amt', false);
select same('select cid, sum(amt) from o group by cid having count(*) > 14', false);
select same('select distinct cid from o', false);
select same('select distinct amt, kind from o', false);
select same('select c.id, c.name, count(*) from c join o on o.cid = c.id group by c.id', false);
-- The same for sorted rows, many of which sort alike.
select same('select cid, id from o order by cid, id');
select same('select cid from o order by cid desc');
select same('select kind, amt from o order by kind, amt');
select same('select amt from o order by amt desc nulls last');
select same('select id, cid, note from o order by cid', false);
select same('select id, kind from o order by kind, amt', false);
select same('select o.id, c.name from c join o on o.cid = c.id order by c.id', false);
select same('select c.id, o.amt from c left join o on o.cid = c.id and o.amt > 4 order by c.id', false);
select same('select id, upper(note) from o where id % 7 = 0 order by id');
begin;
declare k scroll cursor for select cid, count(*), sum(amt) from o group by cid order by cid;
fetch 3 from k;
fetch absolute 1999 from k;
fetch 3 from k;
fetch backward 2 from k;
fetch absolute 1 from k;
declare d cursor for select distinct cid from o order by cid desc;
fetch 3 from d;
move 1000 from d;
fetch 2 from d;
-- Changes after the cursor was opened aren't in it.
declare l cursor for select cid, count(*) from o group by cid order by cid;
fetch 1 from l;
delete from o where cid > 5;
move 1500 from l;
fetch 1 from l;
rollback;
-- One group that is most of the table.
update o set cid = 3 where cid > 10;
vacuum analyze o;
select same('select cid, count(*), sum(amt) from o group by cid order by cid');
select same('select cid, count(*), sum(amt) from o group by cid', false);
select same('select cid, id, count(*) from o group by cid, id order by cid, id desc');
-- An error in a later group comes when that is read.
begin;
declare e cursor for select cid, 1 / (min(cid) - 9) from o group by cid order by cid;
fetch 2 from e;
fetch all from e;
rollback;
