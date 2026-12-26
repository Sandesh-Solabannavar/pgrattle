-- Joins that multiply rows: what they give, and that they can be stopped (and don't fill the memory meanwhile).
create table j1 as select g, g%3 k, g%7 v from generate_series(1,1500) g;
select count(*), sum(a.v), sum(b.g), max(c.v) from j1 a join j1 b using (k) join (select * from j1 where g<=60) c using (k);
select k, count(*), sum(b.g) from j1 a join j1 b using (k) group by k order by k;
select count(*), sum(b.v) from j1 a join j1 b on a.k=b.k where a.g<b.g and b.v>2;
select count(*), sum(c.g) from j1 a join j1 b on a.k=b.k join j1 c on c.g=b.g where a.v=c.v;
create table big1 as select g, g%3 k from generate_series(1,822) g;
set statement_timeout='300ms';
select count(*) from big1 a cross join big1 b cross join big1 c cross join big1 d;
select count(*) from big1 a join big1 b using (k) join big1 c using (k) join big1 d using(k);
select count(*) from big1 a left join big1 b using (k) left join big1 c using (k) left join big1 d using(k);
select count(*) from big1 a, big1 b, big1 c, big1 d where a.g+b.g+c.g=d.g+70000;
select count(*) from generate_series(1,100000) a, generate_series(1,100000) b, generate_series(1,100000);
reset statement_timeout;
select distinct (select count(*) filter (where t2.g<10 and t2.k=0) from big1 t1 where t1.g=6) from big1 t2;
select array_agg(g order by g using operator(pg_catalog.>)) from big1 where g<5;
select array_agg(g order by g using =) from big1 where g<5;
