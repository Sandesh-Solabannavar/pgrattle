"""indexes.py SEED COUNT: writes tables with many nulls, made at random, and questions for their indexes, for `tables.py compare`."""
import random,sys
r=random.Random(int(sys.argv[1])); n=int(sys.argv[2])
T={'int':['0','1','2','3','-1','7'],'bigint':['0','1','2','5000000000'],'text collate "en_US.utf8"':["''","'a'","'ab'","'b'","'B'","'a b'"],'numeric':['0','1','2.5','-3',"'NaN'"],
 'bool':['true','false'],'float8':['0','1.5',"'NaN'","'Infinity'"],'date':["'2020-01-01'","'infinity'","'2021-05-05'","'-infinity'"],'text collate "C"':["''","'a'","'ab'","'B'"],
 'int4range':["'empty'","'[1,3)'","'[2,)'","'(,4]'"],'uuid':["'00000000-0000-0000-0000-000000000001'","'ffffffff-ffff-ffff-ffff-ffffffffffff'"],'int[]':["'{}'","'{1}'","'{1,NULL}'","'{1,2}'"],'bpchar(3) collate "en_US.utf8"':["'a'","'ab'","''"],'bytea':["''","'\\x00'","'\\xff'","'\\xffff'"],'smallint':['-1','0','3'],'timestamptz':["'2020-01-01 00:00Z'","'infinity'"]}
def val(t): return 'null' if r.random()<.4 else r.choice(T[t])
def con(cs):
    c=r.choice(list(cs)); t=cs[c]; k=r.random()
    if k<.25: return f"{c} is null"
    if k<.35: return f"{c} is not null"
    if k<.6: return f"{c} = {r.choice(T[t])}"
    if k<.8: return f"{c} {r.choice(['<','<=','>','>=','<>'])} {r.choice(T[t])}"
    if k<.88: return f"{c} in ({','.join(val(t) for _ in range(3))})"
    if k<.92: return f"{c} is not distinct from {val(t)}"
    if k<.95: return f"{c} is distinct from {val(t)}"
    same=[d for d in cs if cs[d]==t]
    return f"({c},{r.choice(same)}) {r.choice(['<','>=','='])} ({r.choice(T[t])},{r.choice(T[t])})"
def cond(cs):
    p=[con(cs) for _ in range(r.choice([1,1,2,2,3]))]
    s=' and '.join(p)
    if r.random()<.15: s=f"({s}) or {con(cs)}"
    return s
for i in range(n):
    cs={x:r.choice(list(T)) for x in 'abcd'[:r.choice([2,3,4])]}
    if r.random()<.5:
        t=r.choice(list(T)); cs['a']=cs['b']=t
    q=lambda s:print(s+';')
    print(f"\\echo == {i}")
    part=r.random()<.2
    q(f"drop table if exists t cascade"); q(f"create table t(id int,{','.join(f'{c} {t}' for c,t in cs.items())})"+(" partition by hash(id)" if part else ""))
    if part:
        for m in range(2): q(f"create table t{m} partition of t for values with (modulus 2, remainder {m})")
    rows=r.choice([5,30,30,300])
    def ins(a,b): q("insert into t values "+','.join('('+str(j)+','+','.join(val(t) for t in cs.values())+')' for j in range(a,b)))
    idx=[]
    for j in range(r.choice([1,1,2,3])):
        ks=r.sample(list(cs),r.randint(1,len(cs)))
        ks=[k+r.choice(['','','',' desc',' nulls first',' desc nulls last']) for k in ks]
        if r.random()<.1: ks.append('id')
        idx.append(f"create index on t({','.join(ks)})"+(f" where {con(cs)}" if r.random()<.2 else ""))
    if r.random()<.5: ins(0,rows); [q(x) for x in idx]
    else: [q(x) for x in idx]; ins(0,rows)
    if r.random()<.3: q(f"update t set {r.choice(list(cs))}=null where id%3=0")
    if r.random()<.3: q("delete from t where id%4=1")
    if r.random()<.3: q("analyze t")
    if r.random()<.2: q("vacuum t")
    q("set enable_seqscan="+r.choice(['off','off','on'])); q("set enable_bitmapscan="+r.choice(['off','on'])); q("set enable_sort="+r.choice(['off','on','on']))
    for j in range(8):
        k=r.random(); w=cond(cs); c=r.choice(list(cs))
        if k<.35: q(f"select id from t where {w} order by id")
        elif k<.45: q(f"select count(*),count({c}) from t where {w}")
        elif k<.55:
            m=c if cs[c] not in('bool','uuid','int4range','int[]','bytea') else 'id'
            q(f"select min({m}),max({m}) from t where {w}")
        elif k<.75: q(f"select {c} from t where {w} order by {c}{r.choice(['',' desc',' nulls first',' desc nulls last'])} limit {r.choice([1,3,20])} offset {r.choice([0,0,2])}")
        elif k<.8: q(f"select distinct {c} from t where {w} order by 1")
        elif k<.87: q(f"select x.id,y.id from t x join t y on x.{c}=y.{c} and x.id<y.id and x.{c} is {r.choice(['','not '])}null where y.id<9 order by 1,2")
        elif k<.93: q(f"select x.id,(select count(*) from t y where y.{c} is not distinct from x.{c}) from t x where x.id<9 order by 1")
        else:
            q("begin"); q(r.choice([f"delete from t where {w}",f"update t set {c}={val(cs[c])} where {w}",f"update t set {c}=null where {w}"])); q("select * from t order by id"); q("rollback")
    q("reset all")
