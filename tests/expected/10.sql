\echo == p1
drop schema public cascade; create schema public;
create table m (id int not null, d date not null, v text default 'x', check (id > 0)) partition by range (d);
create table m1 partition of m for values from ('2024-01-01') to ('2024-02-01');
create table m2 partition of m for values from ('2024-02-01') to ('2024-03-01');
create table m3 partition of m (v default 'three') for values from ('2024-03-01') to (maxvalue);
insert into m values (1,'2024-01-05','a'),(2,'2024-02-05','b'),(3,'2024-03-05','c'),(4,'2024-01-31','d');
insert into m (id,d) values (5,'2024-09-01');
insert into m values (6,'2023-09-01');
insert into m values (0,'2024-02-01');
insert into m1 values (0,'2024-01-01');
insert into m1 values (9,'2024-02-01');
insert into m3 (id,d) values (10,'2024-04-01');
select tableoid::regclass, * from m order by id;
select * from only m;
select count(*) from m where d >= '2024-02-01';
update m set d='2024-02-02' where id=1 returning tableoid::regclass,*;
update m set id=id+100 where v='x';
update m1 set d='2024-02-02';
delete from m where id=103 returning *;
select tableoid::regclass, * from m order by id;
create unique index on m (id);
create unique index on m (id,d);
\d m
\d+ m
\d m1
\d+ m3
insert into m values (1,'2024-02-02','dup');
alter table m add primary key (id,d);
\d m2
create table m4 (id int not null, d date not null, v text);
alter table m attach partition m4 for values from ('2023-01-01') to ('2024-01-01');
alter table m4 add constraint m_id_check check (id > 0);
alter table m attach partition m4 for values from ('2023-01-01') to ('2024-01-02');
insert into m4 values (1,'2025-01-01');
alter table m attach partition m4 for values from ('2023-01-01') to ('2024-01-01');
delete from m4;
alter table m attach partition m4 for values from ('2023-01-01') to ('2024-01-01');
\d m4
insert into m values (6,'2023-09-01','six');
alter table m detach partition m1;
\d m1
insert into m values (6,'2024-01-01');
alter table m add column z int default 7;
alter table m4 add column y int;
alter table m4 drop column z;
alter table m drop column d;
alter table m rename v to w;
select * from m order by 1;
alter table m4 rename w to v;
alter table m alter z type bigint;
alter table m alter w set not null;
alter table m4 alter w drop not null;
\d m4
truncate only m;
truncate m;
select count(*) from m;
drop table m2;
drop table m;
select relname from pg_class where relname like 'm_' order by 1;
create table l (a int, b text) partition by list (b);
create table l1 partition of l for values in ('a','b');
create table l2 partition of l for values in ('c',null);
create table l3 partition of l default;
create table l4 partition of l for values in ('a','z');
create table l4 partition of l default;
insert into l values (1,'a'),(2,'c'),(3,null),(4,'q');
create table l4 partition of l for values in ('q');
select tableoid::regclass,* from l order by a;
\d+ l
\d+ l2
\d+ l3
create table h (a int, b int) partition by hash (a);
create table h0 partition of h for values with (modulus 3, remainder 0);
create table h1 partition of h for values with (modulus 3, remainder 1); -- its oid isn't shown
create table h2 partition of h for values with (modulus 3, remainder 2);
create table h3 partition of h for values with (modulus 6, remainder 2);
create table h3 partition of h for values with (modulus 7, remainder 2);
insert into h select g,g from generate_series(1,100) g;
select tableoid::regclass, count(*), sum(a) from h group by 1 order by 1;

drop table h;

\echo == p2
drop schema public cascade; create schema public;
create table a (x int not null, y text default 'q', check (x>0));
create table b (z int) inherits (a);
create table c (y text default 'cc', w int) inherits (a);
create table d () inherits (b, c);
\d a
\d+ b
\d+ d
insert into a values (1); insert into b values (2,'b',3); insert into c(x) values (3); insert into d values (4,'d',5,6);
select tableoid::regclass, * from a order by x;
select tableoid::regclass, * from only a;
select * from b order by x;
update a set y=y||'!' where x>1;
select * from d;
delete from a where x=3;
alter table a add column n int default 5;
select * from d;
alter table b add column n int;
alter table b drop column x;
alter table a drop column n;
alter table only a drop column y;
\d b
alter table a add constraint ck check (x<100);
\d+ d
alter table b drop constraint ck;
alter table only a add constraint ck2 check (x<100);
alter table a add constraint ck2 check (x<100) no inherit;
\d a
alter table a drop constraint ck;
insert into d values (-1);
alter table a rename x to xx;
select * from d;
alter table b no inherit a;
select * from a order by 1;
\d d
alter table b inherit a;
alter table a inherit d;
drop table a;
drop table a cascade;
create table p1 (i int primary key generated always as identity, j text);
create table p2 (k int) inherits (p1);
\d p2
insert into p2(j) values ('a');
create table q (like p1 including all, m int);
\d q
create table t1 (a int, b int);
create table t2 (b int, a int);
alter table t2 inherit t1;
insert into t1 values (1,2); insert into t2 values (3,4);
select tableoid::regclass,* from t1;
update t1 set a=a+10 returning *;
select t1.*, t2.* from t1 join t2 on t1.a=t2.a;
create index on t1(a);
\d t2
truncate t1;
select count(*) from t2;
drop table t1, t2;
create table r (a int references nope);
create table k (id int primary key, v int) partition by range (id);
create table k1 partition of k for values from (0) to (10);
create table k2 partition of k for values from (10) to (20) partition by list (id);
create table k21 partition of k2 for values in (10,11);
create table k22 partition of k2 default;
create table f (id int references k on delete cascade on update cascade);
insert into k select g,g from generate_series(0,19) g;
insert into f values (1),(11),(15);
insert into f values (99);
delete from k where id=11;
update k set id=5 where id=15;
update k set id=100 where id=1;
update k set id=18 where v=1;
update k set v=0 where id = 1;
delete from k1 where id=1;
select * from f order by 1;
drop table k22;
alter table k2 detach partition k22;
alter table k detach partition k1;
\d f
\d k2
create table g (a int, b int references k(id)) partition by list (a);
create table g1 partition of g for values in (1);
insert into g values (1,3);
insert into g values (1,12);
\d g1
\d g
alter table g1 drop constraint g_b_fkey;
alter table g drop constraint g_b_fkey;
\d g1
select * from pg_partition_tree('k');
select * from pg_partition_ancestors('k21');
select pg_partition_root('k21');
create or replace function trg() returns trigger language plpgsql as $$ begin raise notice '% % % % %', tg_name, tg_table_name, tg_when, tg_op, new; return new; end $$;
create trigger tb before insert or update on k for each row execute function trg();
create trigger ta after insert or update on k for each row execute function trg();
insert into k values (12,1) on conflict (id) do update set v=excluded.v+1 returning *;
update k set id=11 where id=12;
\d k21
drop trigger tb on k21;
drop trigger tb on k;
alter trigger ta on k rename to ta2;
\d k22

\echo == p3
drop schema public cascade; create schema public;
create table rp (a int, b text, c int) partition by range (a, b);
create table rp1 partition of rp for values from (1,'a') to (1,'m');
create table rp2 partition of rp for values from (1,'m') to (2,minvalue);
create table rp3 partition of rp for values from (3,maxvalue) to (maxvalue,maxvalue);
create table rp4 partition of rp for values from (1,'b') to (1,'c');
create table rp4 partition of rp for values from (5,'b') to (4,'c');
create table rp4 partition of rp for values from (minvalue,'b') to (4,'c');
create table rp4 partition of rp for values from (1) to (4,'c');
create table rp4 partition of rp for values in (1);
create table rpd partition of rp default;
\d+ rp1
\d+ rp2
\d+ rp3
\d+ rpd
insert into rp values (1,'a',1),(1,'m',2),(2,'a',3),(3,'z',4),(4,'z',5),(null,'x',6);
select tableoid::regclass,* from rp order by c;
create table z1 partition of nope default;
create table z1 partition of rp1 default;
create table zz (a int, b int) partition by list (a,b);
create table zz (a int, b int) partition by list (c);
create table zz (a int, b int) partition by range ((a+b), abs(a));
\d+ zz
create table zz1 partition of zz for values from (1,1) to (10,10);
insert into zz values (1,2),(5,5);
insert into zz values (1,2),(5,4);
select * from zz;
create unique index on zz (a);
create table zv (a int) partition by range (random());
create table zv (a int) partition by range ((1));
create table zv (a int) partition by range (ctid);
create table zv (a int) partition by foo (a);
create table ii (a int, b int) partition by range (a);
create table i1 partition of ii for values from (1) to (5);
create index ii_idx on only ii (b);
\d ii
create index i1_b on i1 (b);
alter index ii_idx attach partition i1_b;
\d ii
\d i1
drop index i1_b;
create table i2 partition of ii for values from (5) to (9);
\d i2
drop index ii_idx;
\d i1
create index on i1 (a);
create index on ii (a);
\d i1
select relname, relkind, relispartition, relhassubclass from pg_class where relname like 'i%\_%' or relname like 'ii%' order by 1;
copy ii from stdin;
1	2
6	7
\.
copy ii from stdin;
1	2
99	7
\.
select tableoid::regclass,* from ii order by 1;
copy ii to stdout;
copy i1 to stdout;
copy (select * from ii) to stdout;
insert into ii values (1,1) returning tableoid::regclass, *;
with x as (insert into ii values (2,2),(6,6) returning *) select * from x;
insert into ii select * from ii;
select count(*) from ii;
merge into ii using (values (1,100),(8,8)) v(x,y) on ii.a=v.x when matched then update set b=y when not matched then insert values (x,y) returning merge_action(), ii.*;
create table lp (a int, b int default 3, c int generated always as identity, d int generated always as (a*2) stored) partition by list (a);
create table lp1 (d int generated always as (a*2) stored, c int not null, b int, a int);
alter table lp attach partition lp1 for values in (1,2);
create table lp2 partition of lp (b default 9, constraint foo check (b > 1)) for values in (3);
insert into lp(a) values (1),(3),(2);
insert into lp2(a,b) values (3,0);
select tableoid::regclass,* from lp order by c;
insert into lp1(a) values (1);
update lp set a=3 where a=2 returning *;
select * from lp1;
select a,b from lp group by a,b order by 1,2;
delete from lp using lp1 where lp.a=lp1.a returning lp.*;
\d lp2
alter table lp drop column a;
alter table lp drop column d;
\d lp1
analyze lp;
vacuum lp;
lock table lp;
begin; lock table lp; commit;
create table s (a int, primary key (a)) partition by hash (a);
create table s0 partition of s for values with (modulus 2, remainder 0);
create table s1 partition of s for values with (modulus 2, remainder 1);
insert into s select generate_series(1,1000);
select * from s where a in (7,8,9) order by a;
select sum(a), count(*) from s;
select x.a from s x join s y on x.a=y.a+1 where y.a<4 order by 1;
insert into s values (5) on conflict do nothing;
insert into s values (5);
prepare q(int) as select tableoid::regclass, a from s where a=$1;
execute q(5); execute q(6);

\echo == n1
drop schema public cascade; create schema public;
create table a1(a int not null, b int constraint bnn not null, c int not null no inherit, d int primary key);
\d+ a1
select conname, contype, conislocal, coninhcount, connoinherit, convalidated from pg_constraint where conrelid='a1'::regclass order by 1;
create table a2(a int null not null);
create table a2(a int not null null);
create table a2(a int primary key null);
create table a2(a int null primary key);
create table a2(a int not null not null no inherit);
create table a2(a int constraint x not null constraint y not null);
create table a2(a int, not null a, constraint foo not null a);
create table a2(a int, not null b);
create table a2(a int, constraint foo not null a no inherit, b int, not null b);
\d+ a2
create table a3() inherits (a1);
\d+ a3
alter table a3 drop constraint a1_a_not_null;
alter table a3 alter a drop not null;
alter table a1 alter a drop not null;
\d+ a3
alter table a1 alter a set not null;
\d+ a3
alter table a1 drop constraint a1_c_not_null;
\d+ a1
alter table a1 add constraint q not null c;
\d+ a3
alter table a1 rename constraint q to qq;
alter table a3 rename constraint qq to qqq;
\d+ a3
alter table a1 alter constraint qq no inherit;
\d+ a3
alter table a1 alter constraint qq inherit;
\d+ a3
create table v(a int, b int);
insert into v values (1,null),(2,3);
alter table v add constraint vb not null b;
alter table v add constraint vb not null b not valid;
\d+ v
insert into v values (3,null);
alter table v validate constraint vb;
delete from v where b is null;
alter table v validate constraint vb;
\d+ v
alter table v alter constraint vb deferrable;
alter table v alter constraint vb not valid;
alter table v alter constraint nope no inherit;
alter table v add check (a > 0);
alter table v alter constraint v_a_check not enforced;
alter table v alter constraint v_a_check no inherit;
create table p(a int primary key, b int unique);
create table f(x int references p, y int default 5 references p(b));
alter table f alter constraint f_x_fkey deferrable initially deferred;
\d f
alter table f alter constraint f_x_fkey not deferrable initially deferred;
alter table f alter constraint f_x_fkey deferrable not deferrable;
alter table f alter constraint f_x_fkey not enforced;
\d f
insert into f values (77);
alter table f alter constraint f_x_fkey enforced;
delete from f;
alter table f alter constraint f_x_fkey enforced;
\d f
alter table f alter constraint f_x_fkey initially deferred;
\d f
create table pp(a int, b int, primary key (a,b));
create table ff(a int, b int default 0, c int, foreign key (a,b) references pp on delete set null (b));
\d ff
insert into pp values (1,2),(1,0),(1,3);
insert into ff values (1,2,1),(1,3,2);
delete from pp where b=2;
select * from ff order by c;
create table fg(a int, b int default 0, c int, foreign key (a,b) references pp on delete set default (b));
insert into fg values (1,3,2),(1,0,3);
delete from ff;
delete from pp where b=3;
select * from fg order by c;
delete from pp where b=0;
create table fh(a int, b int, foreign key (a,b) references pp on delete set null (c));
create table fh(a int, b int, c int, foreign key (a,b) references pp on delete set null (c));
create table fh(a int, b int, foreign key (a,b) references pp on update set null (a));
create table fh(a int check (a > 0) deferrable);
create table fh(a int, check (a > 0) deferrable);
create table fh(a int, unique (a) not enforced);
create table fh(a int unique not enforced);
create table fh(a int references p deferrable not deferrable);
create table fh(a int references p initially deferred not deferrable);
create table fh(a int, not null a not valid);
\d+ fh
create table lk(like a1 including all);
\d+ lk
create table pt(a int not null, b int not null) partition by list (a);
create table pt1 partition of pt for values in (1);
\d+ pt1
alter table pt1 alter b drop not null;
alter table pt1 drop constraint pt_b_not_null;
create table pt2(a int not null, b int not null no inherit);
alter table pt attach partition pt2 for values in (2);
alter table pt2 alter constraint pt2_b_not_null inherit;
alter table pt attach partition pt2 for values in (2);
\d+ pt2
alter table pt detach partition pt2;
\d+ pt2
alter table only pt alter b drop not null;
alter table pt alter b drop not null;
\d+ pt1
create table g1(a int); create table g2() inherits(g1);
alter table only g1 add primary key (a);
alter table g1 add primary key (a);
\d+ g2
alter table g2 alter a drop not null;
alter table g1 drop constraint g1_pkey;
\d+ g2
select conrelid::regclass, conname, conislocal, coninhcount, connoinherit, convalidated from pg_constraint where contype='n' and connamespace='public'::regnamespace order by 1,2;
alter table a1 add column z int constraint zz not null;
alter table a1 add column z2 int constraint zz not null no inherit;
\d+ a3
create table i1(a int generated always as identity not null no inherit);
create table i1(a serial not null no inherit);

\echo == n2
drop schema public cascade; create schema public;
create table p(a numeric primary key, d float8 unique, t timestamptz unique, v text unique);
create table f(a int references p on update cascade on delete cascade, d numeric references p(d), t date references p(t), v varchar(5) references p(v));
create table bad(a numeric references p(d), b text references p(a));
create table bad(a numeric references p(d));
insert into p values (1,1.5,'2020-01-01','x'),(2.5,2.5,'2020-01-02 10:00','y');
insert into f values (1,1.5,'2020-01-01','x');
insert into f values (3,null,null,null);
insert into f values (null,3,null,null);
insert into f values (null,null,'2020-01-02',null);
update p set a=7 where a=1;
select * from f;
update p set a=7.5 where a=7;
update p set d=9 where d=1.5;
delete from p where a=7;
update p set v='z' where v='x';
update p set a=3 where a=2.5;
select * from f;
alter table f drop constraint f_a_fkey;
insert into f(a) values (100);
alter table f add foreign key (a) references p;
delete from f where a=100;
alter table f add foreign key (a) references p;
create table q(a int, b int, primary key(a,b));
create table r(a int, b int);
insert into r values (null,null),(1,null);
alter table r add foreign key (a,b) references q match full;
alter table r add foreign key (a,b) references q;
\d r
create table i8(a int8 primary key); create table i2(a int2 references i8 on update cascade);
insert into i8 values (5); insert into i2 values (5);
update i8 set a=100000;
create table rs(a int primary key); create table rt(a int references rs on delete restrict);
insert into rs values (1); insert into rt values(1); delete from rs;
create table vv(a text primary key); create table vw(a varchar(3) references vv on update cascade);
insert into vv values ('abc'); insert into vw values('abc');
update vv set a='abcdef';
update vv set a='ab';
select * from vw;
select * from i2;

\echo == n3
drop schema public cascade; create schema public;
create table u(i int unique deferrable initially deferred, t text);
\d u
insert into u values (0,'a'),(1,'b'),(2,'c');
update u set i=i+1; select * from u;
begin; insert into u values (3,'x'); select * from u where i=3; commit;
begin; insert into u values (3,'x'); delete from u where t='c'; commit;
select * from u;
begin; set constraints u_i_key immediate; insert into u values (3,'y'); rollback;
begin; insert into u values (3,'y'); set constraints u_i_key immediate; rollback;
insert into u values (3,'z');
insert into u values (3,'z') on conflict do nothing;
insert into u values (3,'z') on conflict (i) do nothing;
create table w(a int references u(i));
alter table u drop constraint u_i_key, add unique (i) deferrable;
insert into u values (9,'q'),(9,'r');
update u set i = 5-i;
update u set i = 1;
select conname, condeferrable, condeferred from pg_constraint where conrelid='u'::regclass;
select indexrelid::regclass, indimmediate from pg_index where indrelid='u'::regclass;
create table pk(a int primary key deferrable); create table fk(a int references pk);
\d pk
create table lk(like pk including all);
\d lk
create table x(a int not null); create unique index xi on x(a);
alter table x add constraint xpk primary key using index xi deferrable initially deferred;
\d x
create domain dd int; alter domain dd add constraint c check (value > 0) not valid; alter domain dd add constraint c2 check (value>0) deferrable;
\dD dd
create table pu(a int unique deferrable initially deferred) partition by range(a);
create table pu1 partition of pu for values from (0) to (10); create table pu2 partition of pu for values from (10) to (20);
\d pu1
begin; insert into pu values (1),(1); commit;
begin; insert into pu values (1),(2); update pu set a=a+1; update pu set a=a+9; commit; select * from pu order by 1;
create table nn(a int, b int); insert into nn values (null,1),(3,3);
alter table nn add constraint nna not null a not valid;
alter table nn add column d float default 0.5; select a,b from nn;
alter table nn alter a add generated always as identity;
update nn set b=7 where b=1;
update nn set a=100 where b=1; alter table nn validate constraint nna;
create table nl(like nn); create table ni() inherits (nn);

\echo == n6
drop schema public cascade; create schema public;
create temp table t1(a int) on commit delete rows;
begin; insert into t1 values (1),(2); select count(*) from t1; commit; select count(*) from t1;
begin; create temp table t2(a int) on commit drop; insert into t2 values (1); select * from t2; commit; select * from t2;
create temp table t3 on commit drop as select 1; select * from t3;
begin; create temp table t3(a int primary key) on commit delete rows; insert into t3 values (5); create temp table t4(b int references t3) on commit delete rows; insert into t4 values (5); commit; select * from t3; insert into t3 values (5);
create table t5(a int) on commit drop;
select 1 as a, 'x'::text as b into n1; select * from n1; \d n1
select * into temp n2 from n1 where a=1; select * from n2;
select a into unlogged table n3 from n1 union all select 7; select * from n3 order by 1;
select (select 1 into x);
select 1 into n1;
select relname, relpersistence from pg_class where relname in ('n1','n2','n3','t1') order by 1;
create unlogged table ul(a serial primary key, b text) with (fillfactor=70, autovacuum_enabled=false);
\d+ ul
alter table ul set logged; \d ul
alter table ul reset (fillfactor); \d+ ul
alter table ul set (fillfactor=50, foo=1);
create table ul2(a int) with (oids);
create table g(a int, b int generated always as (a*2) virtual, c int generated always as (a+1) stored, d int generated always as (a*3));
\d g
insert into g values (1),(2); select * from g; update g set a=5 where a=1; select * from g order by a;
insert into g(a,b) values (1,2);
alter table g alter b set expression as (a*10); select * from g order by a;
alter table g alter c set expression as (a*100); select * from g order by a;
alter table g alter b drop expression;
alter table g alter c drop expression; \d g
alter table g alter a drop expression; alter table g alter a drop expression if exists;
create table i(a int generated always as identity, b text storage external collate "C");
\d+ i
insert into i(b) values ('x');
alter table i alter a set generated by default set increment by 10 restart with 100; insert into i(b) values ('y'),('z'); select * from i; \d i
alter table i alter b set storage main; alter table i alter a set storage extended; alter table i alter b set statistics 50;
\d+ i
create table ii(a int collate "C"); create table ii(a text collate "nope");
create table f1(a int primary key); create table f2(a int references f1); insert into f1 values (1); insert into f2 values (1);
alter table f1 alter a type bigint; alter table f2 alter a type text; alter table f1 alter a type numeric; \d f2
alter table f2 alter a type int using a+1;
alter table only f1 set without cluster; alter table f1 replica identity using index f1_pkey;
create table dp(a int) partition by list(a); create table dp1 partition of dp for values in (1); create table dpd partition of dp default;
alter table dp detach partition dp1 concurrently; drop table dpd; alter table dp detach partition dp1 concurrently; select * from dp1;
create table eo(x int, a int not null check (a>0)); create table ep(a int not null check (a>0), x int) partition by list (a); alter table ep attach partition eo for values in (-1,2,3);
insert into ep values (-1, 7); insert into eo values (7,-1);
create table lk(like g including all); \d lk

