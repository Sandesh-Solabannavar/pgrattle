"""families.py SEED COUNT: writes changes of partitioned tables, made at random, each case in a schema of its own, for `tables.py compare`.

They attach, detach, create and drop partitions, change their rows, columns, indexes, keys, checks and triggers, and do so in
transactions and savepoints, some of which are rolled back."""
import random,sys
seed,count=int(sys.argv[1]),int(sys.argv[2])
for n in range(seed*100000,seed*100000+count):
    r=random.Random(n); s=f"f{n}"
    print(f"\\echo == {s}\nset client_min_messages=warning; create schema {s}; set search_path={s}; create sequence sq;")
    print("create function tf() returns trigger language plpgsql as $$begin insert into lg values(nextval('sq'), tg_name||' '||tg_table_name||' '||tg_op||' '||tg_when); return coalesce(new,old); end$$; create table lg(id int, t text);")
    how=r.choice(["range","list","hash"])
    print(f"create table p(a int, b int, c text, d int) partition by {how}(a);")
    tables=["p"]; parts=[]; num=0
    def bound(i):
        if how=="range": return f"for values from ({i*6}) to ({i*6+6})"
        if how=="list": return "for values in ("+",".join(str(i+4*k) for k in range(6))+")"
        return f"for values with (modulus 4, remainder {i})"
    def cols_of(shuffled=False):
        o=["a int","b int","c text","d int"]
        if shuffled: r.shuffle(o)
        return ", ".join(o)
    ops=[]
    for step in range(r.randint(14,30)):
        x=r.random(); t=r.choice(tables+["p","p"]) ; e=[]
        if x<.16:
            i=r.choice([0,1,2,3]); num+=1; nm=f"p{num}"
            if r.random()<.5: e.append(f"create table {nm} partition of p{r.choice(['',' (b not null)',' (c default $$z$$)',' (constraint k check (d<50))'])} {bound(i)}"+(f" partition by {r.choice(['list(b)','range(b)','hash(b)'])}" if r.random()<.25 else "")+";")
            else:
                e.append(f"create table {nm}({cols_of(True)});")
                if r.random()<.3: e.append(f"alter table {nm} add column gone int; alter table {nm} drop column gone;")
                if r.random()<.4: e.append(f"insert into {nm}(a,b,c) values({r.randint(0,23)},{r.randint(0,9)},'pre');")
                if r.random()<.3: e.append(f"create index on {nm}(b);")
                if r.random()<.2: e.append(f"alter table {nm} add primary key(a,b);")
                e.append(f"alter table p attach partition {nm} {bound(i)};")
            tables.append(nm); parts.append(nm)
        elif x<.2 and how!="hash": num+=1; nm=f"p{num}"; e.append(f"create table {nm} partition of p default;"); tables.append(nm); parts.append(nm)
        elif x<.26 and parts: e.append(f"alter table p detach partition {r.choice(parts)};")
        elif x<.31 and parts:
            q=r.choice(parts); num+=1; nm=f"p{num}"; tables.append(nm)
            e.append(f"create table {nm} partition of {q} "+r.choice(["for values in (1,2,3)","for values from (0) to (5)","for values with (modulus 2, remainder 0)","for values with (modulus 2, remainder 1)","default"])+";")
        elif x<.50:
            e.append(f"insert into {t}(a,b,c,d) values "+",".join(f"({r.randint(0,24)},{r.choice([str(r.randint(0,9)),'null'])},'v{r.randint(0,9)}',{r.choice([str(r.randint(0,60)),'null'])})" for _ in range(r.randint(1,4)))+r.choice([""," on conflict do nothing"," returning tableoid::regclass,*"])+";")
        elif x<.57: e.append(f"update {t} set {r.choice(['a=a+1','a=(a+6)%24','b=b+1','d=null','b=a,d=b','c=c||1'])} where {r.choice(['a>5','b<5','d is null','true','a=(select min(a) from p)'])};")
        elif x<.61: e.append(f"delete from {t} where {r.choice(['a%5=0','b=3','d>30','a<3'])};")
        elif x<.67: e.append(r.choice([f"create unique index u{step} on {t}(a,b);",f"create index i{step} on {t}({r.choice(['b','d,b','(a+d)','c'])});",f"create index o{step} on only p(d);",f"alter table {t} add primary key(a,b);",f"alter table {t} add constraint uq{step} unique(a,{r.choice('bcd')});"]))
        elif x<.75:
            z=r.random()
            if z<.4: e.append(f"create table r{step}(x int, y int, foreign key(x,y) references {t}(a,b) {r.choice(['','on delete cascade','on update cascade on delete set null','deferrable initially deferred'])}); insert into r{step} select a,b from {t} where b is not null limit 2;")
            elif z<.6: e.append("create table k(a int primary key, w text); insert into k select g,'w' from generate_series(0,20) g;")
            elif z<.8: e.append(f"alter table {t} add constraint fk{step} foreign key({r.choice('ad')}) references k {r.choice(['','not valid','on delete cascade','on delete set null','on update cascade'])};")
            elif z<.9: e.append(f"delete from k where a={r.randint(0,20)}; update k set a=a+100 where a={r.randint(0,20)};")
            else: e.append(f"alter table {t} validate constraint fk{r.randint(0,step)};")
        elif x<.81: e.append(r.choice([f"alter table {t} add constraint c{step} check ({r.choice(['a>=0','d<55','b<>7','a+b<30'])}){r.choice(['',' not valid',' no inherit'])};",f"alter table {t} alter {r.choice('abcd')} set not null;",f"alter table {t} alter {r.choice('bcd')} drop not null;",f"alter table {t} drop constraint c{r.randint(0,step)};",f"alter table {t} drop constraint uq{r.randint(0,step)} cascade;",f"alter table {t} drop constraint fk{r.randint(0,step)};",f"alter table {t} rename constraint c{r.randint(0,step)} to rn{step};"]))
        elif x<.87: e.append(r.choice([f"create trigger g{step} {r.choice(['before','after'])} {r.choice(['insert','update','delete','insert or update of b'])} on {t} for each row execute function tf();",f"create trigger h{step} after {r.choice(['insert','update','truncate'])} on {t} for each statement execute function tf();",f"alter table {t} disable trigger all;",f"alter table {t} enable trigger all;"]))
        elif x<.93: e.append(r.choice([f"alter table {t} add column n{step} int default {step};",f"alter table {t} alter {r.choice('bd')} type bigint;",f"alter table {t} drop column if exists {r.choice('cd')} cascade;",f"alter table {t} alter d set default 5;",f"alter table {t} add g{step} int generated always as (a*2) stored;"]))
        elif x<.97: e.append(r.choice([f"drop table if exists {r.choice(tables[1:] or ['zz'])} cascade;",f"truncate {t};",f"truncate {t} cascade;",f"alter table {t} rename to {t}; ",f"alter table if exists {t} set (fillfactor=70);",f"drop index if exists i{r.randint(0,step)};",f"alter index o{r.randint(0,step)} attach partition i{r.randint(0,step)};"]))
        else: e.append(r.choice([f"vacuum full {t};",f"reindex table {t};",f"cluster;",f"analyze {t};"]))
        ops.append(" ".join(e))
    i=0
    while i<len(ops):
        k=r.randint(1,5); g=ops[i:i+k]; i+=k; z=r.random()
        if z<.45: print("\n".join(g))
        else:
            print("begin;")
            for q in g:
                sv=r.random()<.8
                print(("savepoint s; " if sv else "")+q)
                if sv: print(r.choice(["\\if :ERROR \n rollback to s;\n\\endif","\\if :ERROR \n rollback to s;\n\\endif","rollback to s;"]))
            print(r.choice(["commit;","commit;","commit;","rollback;"]))
        if r.random()<.4: print("select tableoid::regclass::text t,* from p order by p::text collate \"C\",1;")
    print('select tableoid::regclass::text t,* from p order by p::text collate "C",1;')
    print("select c.relname,c.relkind,c.relispartition,pg_get_expr(c.relpartbound,c.oid) b,(select string_agg(i.inhparent::regclass::text||i.inhseqno||i.inhdetachpending,',') from pg_inherits i where inhrelid=c.oid) par from pg_class c where relnamespace=current_schema::regnamespace and relkind in('r','p') order by 1;")
    print("select conrelid::regclass::text t,conname,contype,convalidated v,conislocal l,coninhcount i,conparentid<>0 h,pg_get_constraintdef(oid) d from pg_constraint where connamespace=current_schema::regnamespace order by 1,2,9;")
    print("select indrelid::regclass::text t,indexrelid::regclass::text i,indisunique u,indisprimary p,indisvalid v,(select inhparent::regclass::text from pg_inherits where inhrelid=indexrelid) h,pg_get_indexdef(indexrelid) d from pg_index x join pg_class c on c.oid=indrelid where relnamespace=current_schema::regnamespace order by 1,2;")
    print("select tgrelid::regclass::text t,tgname,tgenabled,tgparentid<>0 h,pg_get_triggerdef(oid) d from pg_trigger where not tgisinternal and tgrelid in (select oid from pg_class where relnamespace=current_schema::regnamespace) order by 1,2;")
    print("select attrelid::regclass::text t,string_agg(attname||':'||format_type(atttypid,atttypmod)||case when attnotnull then '!' else '' end||case when attislocal then 'l' else '' end||attinhcount||coalesce('='||pg_get_expr(adbin,adrelid),''),' ' order by attnum) from pg_attribute a join pg_class c on c.oid=attrelid left join pg_attrdef on adrelid=attrelid and adnum=attnum where relnamespace=current_schema::regnamespace and relkind in('r','p') and attnum>0 and not attisdropped group by 1 order by 1;")
    print("select * from lg order by id;")
    print("select r.oid::regclass::text t, (xpath('//x/text()',query_to_xml('select string_agg(q::text,''|'' order by q::text collate \"C\") x from '||r.oid::regclass||' q',true,true,'')))[1]::text from pg_class r where relnamespace=current_schema::regnamespace and relkind='r' and relname<>'lg' order by 1;")
