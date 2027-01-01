-- Of indexes that serve as well, the smallest is taken, and of those the newest; and ways that are switched off.
create table z(id int, k int, t text); insert into z select i,i%50,'x' from generate_series(1,5000) i; create index zk on z(k,id); create index zt on z(k);analyze z;
set enable_seqscan=off;
explain (costs off) select t from z order by k;
explain (costs off) select t from z where k=1;
set enable_indexscan=off;
explain (costs off) select t from z order by k;
explain (costs off) select t from z where k=1;
set enable_bitmapscan=off;
explain (costs off) select t from z order by k;
explain (costs off) select t from z where k=1;
explain (costs off) select t from z where k=1 order by id limit 2;
reset enable_seqscan;
explain (costs off) select t from z where k=1 order by id limit 2;
explain (costs off) select t from z order by k limit 2;
explain (costs off) select max(k) from z;
drop table z;
create table z(id int, k int, t text, u int); insert into z select i,i%50,'x',i%1000 from generate_series(1,50000) i; create index z1 on z(k); create index z2 on z(k,id);create index z3 on z(k,u);create index z4 on z(k);create unique index u1 on z(id);create unique index u2 on z(id);create index z5 on z(u);create index z6 on z(u,k);vacuum analyze z;
explain (costs off) select t from z where k=1;
explain (costs off) select t from z where k=1 and id=5;
explain (costs off) select t from z where id=5;
explain (costs off) select t from z where u=5;
explain (costs off) select t from z where u=5 and k=5;
explain (costs off) select u from z where u=5;
explain (costs off) select k from z where k=5;
explain (costs off) select k from z where u=5;

explain (costs off) select t from z where k<2;
drop table z;
