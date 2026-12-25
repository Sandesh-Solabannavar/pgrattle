-- Inverted indexes: what they find is what a scan finds.
create extension pg_trgm; create extension hstore; create extension btree_gin; create extension btree_gist;
create table doc (id int primary key, kind text, body text, tags int[], j jsonb, h hstore, n int);
insert into doc select g, 'k' || g % 7, string_agg(w, ' ' order by w collate "C", k), array[g % 50, g % 77 + 100, null], jsonb_build_object('n', g % 40, 'list', jsonb_build_array(g % 9, 'x' || g % 11), 'deep', jsonb_build_object('k' || g % 5, g % 3 = 0)),
  hstore('a' || g % 13, (g % 4)::text) || case when g % 10 = 0 then 'z=>null' else '' end::hstore, g % 100
  from generate_series(1, 6000) g, lateral (select k, (array['stone','river','cloud','Forest','ember','quartz','Ölberg','naïve'])[1 + (g * 7 + k * k * 3 + g / 5) % 8] || (g * k) % 60 w from generate_series(1, 5) k) w group by g;
insert into doc values (6001, null, null, null, null, null, null), (6002, '', '', '{}', '{}', '', 0), (6003, 'k1', 'a b', '{null}', '[1, "x3", {"n": 4}]', 'a1=>null', 5), (6004, 'k2', '%_\', '{7}', '"x3"', '"q r"=>"s"', 6);
create view found as select 0 q, 0 id where false;
create function hits(cond text) returns table (hits bigint, same bool) language plpgsql as $$
declare a bigint; b bigint; sa bigint; sb bigint;
begin
  set local enable_seqscan = off; set local enable_bitmapscan = on;
  execute 'select count(*), sum(id) from doc where ' || cond into a, sa;
  set local enable_seqscan = on; set local enable_bitmapscan = off; set local enable_indexscan = off;
  execute 'select count(*), sum(id) from doc where ' || cond into b, sb;
  set local enable_indexscan = on;
  return query select a, a = b and sa is not distinct from sb;
end $$;
create table conds (n serial, c text);
insert into conds (c) values ($$body like '%iver1%'$$), ($$body like '%st_ne3%'$$), ($$body ilike '%FOREST2%'$$), ($$body like 'cloud%'$$), ($$body like '%zz%'$$), ($$body like '%\%\_%'$$), ($$body like '%a%'$$),
 ($$body ~ 'river(12|34)'$$), ($$body ~ 'ember[1-3] '$$), ($$body ~* 'ölberg1'$$), ($$body ~ '^cloud1.*quartz'$$), ($$body ~ 'stone(1|2)?3'$$), ($$body ~ 'q{1}uar'$$), ($$body ~ '(ab)?|x'$$), ($$body ~ '\mriver\M'$$), ($$body !~ 'river'$$), ($$body % 'river12 cloud24'$$), ($$'river12' <% body$$),
 ($$tags @> '{7}'$$), ($$tags @> '{7,107}'$$), ($$tags @> '{}'$$), ($$tags @> '{null}'$$), ($$tags && '{3,110}'$$), ($$tags <@ '{1,2,3}'$$), ($$tags = '{7}'$$), ($$tags && '{}'$$), ($$7 = any(tags)$$),
 ($$j @> '{"n": 5}'$$), ($$j @> '{"list": ["x3"]}'$$), ($$j @> '{"list": [4], "n": 4}'$$), ($$j @> '{"deep": {"k1": true}}'$$), ($$j @> '{}'$$), ($$j @> '[]'$$), ($$j @> '"x3"'$$), ($$j ? 'n'$$), ($$j ? 'x3'$$), ($$j ?| array['n','q']$$), ($$j ?& array['n','deep']$$), ($$j ?& '{}'$$),
 ($$j @? '$.deep.k1 ? (@ == true)'$$), ($$j @@ '$.n == 12'$$), ($$j @@ '$.n > 35'$$), ($$j @? '$.list[*] ? (@ == "x9")'$$), ($$j @@ '$.n == 1 || $.list[*] == 8'$$),
 ($$h ? 'a3'$$), ($$h @> 'a3=>1'$$), ($$h ?& array['a3','z']$$), ($$h ?| array['a3','z']$$), ($$h @> 'z=>null'$$),
 ($$to_tsvector('simple', body) @@ 'river12'$$), ($$to_tsvector('simple', body) @@ 'river:* & !cloud1'$$), ($$to_tsvector('simple', body) @@ '!river12'$$), ($$to_tsvector('simple', body) @@ 'river12 | stone3 & ember9'$$), ($$to_tsvector('simple', body) @@ 'cloud1 <-> cloud2'$$),
 ($$n = 5 and kind = 'k3'$$), ($$n between 5 and 7 and tags @> '{6}'$$), ($$kind = 'k3' and body like '%river3%' and j @> '{"n": 5}'$$), ($$body like '%river3%' or tags @> '{7}'$$), ($$n is null$$), ($$n = 5 or j ? 'q' or h ? 'a4'$$);
select n, c, h.* from conds, hits(c) h order by n;
create index on doc using gin (body gin_trgm_ops); create index on doc using gin (tags); create index on doc using gin (j); create index on doc using gin (j jsonb_path_ops);
create index on doc using gin (h); create index on doc using gin (to_tsvector('simple', body)); create index on doc using gin (n, kind, tags); create index part on doc using gin (tags) where n < 10;
analyze doc;
select n, c, h.* from conds, hits(c) h order by n;
-- New, changed and deleted rows, first those that wait for their leaves.
begin;
insert into doc select id + 10000, kind, body || ' extra' || id % 5, tags || 7, j || '{"new": 1}', h || 'new=>1', n + 1 from doc where id % 3 = 0;
update doc set body = 'river12 changed' || id, tags = array[id % 7], j = j || jsonb_build_object('n', id % 6) where id % 11 = 0 and id < 6000;
delete from doc where id % 13 = 0;
select n, h.* from conds, hits(c) h order by n;
savepoint a; delete from doc where n < 50; insert into doc (id, tags) select g, '{7,8}' from generate_series(20000, 20100) g;
select count(*) from doc where tags @> '{7,8}'; rollback to a; select count(*) from doc where tags @> '{7,8}';
commit;
select n, h.* from conds, hits(c) h order by n;
vacuum doc;
select n, h.* from conds, hits(c) h order by n;
insert into doc select id + 40000, kind, body, tags, j, h, n from doc where id < 3000;
checkpoint;
select n, h.* from conds, hits(c) h order by n;
reindex table doc;
select n, h.* from conds, hits(c) h order by n;
begin; delete from doc; rollback;
select count(*) from doc where n < 10 and tags @> '{7}';
-- Changing the table keeps them right.
alter table doc add extra int default 3; alter table doc drop kind; update doc set extra = 4 where id < 100;
select h.* from hits($$tags @> '{7}' and extra = 4$$) h union all select h.* from hits($$body like '%river1%' and extra = 3$$) h;
create temp table small as select id, tags from doc where id < 500; create index on small using gin (tags); insert into small select id, tags from doc where id between 500 and 900;
set enable_seqscan = off; select count(*), sum(id) from small where tags @> '{3}'; truncate small; select count(*) from small where tags @> '{3}'; insert into small values (1, '{3}'); select * from small where tags @> '{3}'; reset enable_seqscan;
create table parts (id int, tags int[]) partition by range (id); create table parts1 partition of parts for values from (0) to (1000); create index on parts using gin (tags); create table parts2 partition of parts for values from (1000) to (10000);
insert into parts select id, tags from doc where id between 0 and 5000; select count(*), sum(id) from parts where tags @> '{3}'; update parts set id = id + 1000 where tags @> '{3}' and id < 1000; select tableoid::regclass, count(*) from parts where tags @> '{3}' group by 1 order by 1;
create index on doc using gin (n, body); create index on doc using gin (id gin_trgm_ops); create unique index on doc using gin (tags); create index on doc using gin (tags desc);
create table r (id int primary key, t text);
insert into r select g, repeat(chr(65 + g % 26), g % 40 + 1) from generate_series(1, 60) g;
delete from r where id between 10 and 20; vacuum r;
delete from r where id between 30 and 40; select count(*) from r;
insert into r select g, repeat('new', g % 9 + 1) from generate_series(200, 208) g;
vacuum r;
select sum(id), count(*) from r where t || '' like '%new%'; select sum(length(t)) from r where id < 1000; select md5(string_agg(t, ',' order by id)) from r;
vacuum r\; select 1;
