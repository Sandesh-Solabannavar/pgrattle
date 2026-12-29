-- Rows over 1 MB that come and go between small tables, with checkpoints in between, so that they go into gaps of the
-- data file that are about as large as they are.
create function bytes(n int, seed text) returns bytea language sql as $$ select string_agg(sha512((seed || g)::bytea), '') from generate_series(1, n / 64) g $$;
create table large (id int primary key, sum bytea, data bytea);
create table small (id int primary key, t text);
create procedure change(round int) language plpgsql as $$
begin
  insert into large select g, sha256(b), b from (select g, bytes(900000 + (g * 7919 * 97) % 700000, g::text) b from generate_series(round * 8, round * 8 + 7) g) x;
  insert into small select g, 'row ' || g || repeat('.', 500) from generate_series(round * 1000, round * 1000 + 999) g;
  execute format('create table s%s as select g, md5(g::text) m from generate_series(1, 300) g', round);
  execute format('create index on s%s (m)', round);
  update small set t = t || '!' where id % 7 = round % 7;
  delete from large where id < round * 8 and id % 3 <> 0;
end $$;
