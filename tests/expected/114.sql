-- Conditions that are the same for every row though they read one.
create table a (x int, y int, t text);
insert into a values (1, 1, 'a'), (2, null, 'b'), (null, 3, 'c');
update a set y = 9 where not (x > 0 and y in (null) and 1 != 1) returning *;
select x, (x > 0 and 1 != 1) is null, (x > 0 or 1 = 1) is true, not (x > 0 or true), (x > 0 and false) = (y > 0 and false) from a order by x;
select (x > 0 and false)::text, (x > 0 and false)::int + 1, coalesce(null, x > 0 and false), nullif(x > 0 and false, true) from a;
select case when (x > 0 and false) is null then 1 else 2 end, greatest(x > 0 and false, false), (x > 0 and false) in (true, false) from a;
select count(*), sum(x) filter (where not (y > 0 and false)) from a group by (x > 0 and false) is null having not (count(*) > 5 and false);
select row_number() over (order by (x > 0 and false) is null, x), not (sum(x) over () > 0 and false) from a;
select not (exists (select from a b where b.x = a.x) and false), not (x in (select y from a) and false) from a;
select not ((select max(x) from a) > 0 and false);
select a.x, b.x from a join a b on not (a.x > b.x and false) and a.x = b.x order by 1;
delete from a where not (x > 0 and 1 != 1) and x = 1 returning *;
prepare p(int) as select x from a where not ($1 > 0 and false) order by x;
execute p(1);
execute p(null);
prepare q(int) as update a set y = 1 where not ($1 > 0 and x > 0 and false) returning x;
execute q(1);
create function f(i int) returns text language plpgsql as $$
begin
    if not (i > 0 and false) then return 'yes ' || ((i > 0 and false) is null); end if;
    update a set t = 'd' where not (i > 0 and x > 0 and false);
    return 'no';
end $$;
select f(1), f(null);
merge into a using (values (2)) v(k) on not (a.x > 0 and false) and a.x = v.k when matched and not (a.y > 5 and false) then update set y = 7 returning a.*;
insert into a values (5, 5, 'e') returning not (x > 0 and false);
create view w as select x, not (x > 0 and false) as n from a;
select * from w where not (n and false) order by x;
alter table a add check (not (x > 100 and false));
create index on a ((not (x > 0 and false)));
-- What fails for every row still fails first.
select x from a where false and 1 / 0 = 1;
select x from a where x = 1 / 0 and x < 0;
drop view w; drop function f; drop table a;
-- An `oidvector` equals one that begins elsewhere.
select count(*) from pg_proc where proname = 'lower' and proargtypes = array['text'::regtype]::oidvector;
select count(*) from pg_proc p join pg_cast c on array[c.casttarget]::oidvector = p.proargtypes where proname = 'lower' and castsource = 'varchar'::regtype;
select array[1, 2]::oidvector, array[1, 2]::oidvector = '1 2', '1 2' in (array[1, 2]::oidvector), '1 2'::int2vector = array[1, 2]::int2vector;
select x, count(*) from (values ('1 2'::oidvector), (array[1, 2]::oidvector)) v(x) group by x;
select * from (values ('1 2'::oidvector)) a(x) join (values (array[1, 2]::oidvector)) b(x) using (x);
