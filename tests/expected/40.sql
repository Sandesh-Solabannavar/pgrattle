-- Ordered-set aggregates, over enough groups that several threads finish them.
create table p(g int, i int, b bigint, f float8, t text, iv interval, n numeric);
insert into p select x%70, case when x%13=0 then null else (x*7919)%101 end, x*100000000000, case when x%17=0 then 'NaN' when x%19=0 then '-Infinity' else sin(x)*100 end, (x%31)::text, make_interval(mins=>x), (x%9)/3.0 from generate_series(1,5000) x;
insert into p(g) select 100;
select g, percentile_cont(0.3) within group (order by i), percentile_cont(array[0,0.25,1]) within group (order by f desc), percentile_disc(0.7) within group (order by i desc), percentile_disc(array[[0.1,0.9],[0.5,null]]) within group (order by b), mode() within group (order by i), mode() within group (order by i desc), mode() within group (order by t), percentile_cont(0.5) within group (order by iv), array_agg(i order by i desc) = array_agg(i order by i desc nulls first) from p group by g order by g % 60, g limit 6;
select g, percentile_cont((g/100.0)::float8) within group (order by b) filter (where i > 5) from p group by g order by g % 60, g limit 6;
select g, percentile_cont((g/80.0)::float8) within group (order by b) from p group by g order by g % 60, g limit 6;
select percentile_cont(1.5) within group (order by b) from p; select percentile_cont(null) within group (order by b) from p;
select percentile_cont(1.5) within group (order by b) from p where false;
select percentile_disc(0.5) within group (order by array[i]) from p; select mode() within group (order by array[g]) from p;
select g, array_agg(i order by i) filter (where i < 20) from p group by g order by g limit 3;
select mode() within group (order by 5) from p; select mode() within group (order by 5) from p where false;
