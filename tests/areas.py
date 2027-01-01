"""areas.py SEED COUNT: writes tables of ranges, shapes, networks, cubes and segments, made at random, with GiST and SP-GiST indexes and
exclusion constraints, and changes and questions for them, for `tables.py compare`."""
import random,sys
r=random.Random(int(sys.argv[1])); n=int(sys.argv[2]); c=r.choice
q=lambda s:print(s+';')
WIDE=1
def num(): return r.randint(0,60*WIDE)
def pair(most=6):
    a=num(); return a,a+c([0,1,2,most,most*4])
def span(f=str):
    a,b=pair(); return "'"+c(['[[','[(','((','(['])[0]+('' if r.random()<.05 else f(a))+','+('' if r.random()<.05 else f(b))+c('])')+"'" if r.random()>.05 else "'empty'"
word=lambda i:'w%04d'%i+c(['','','x'*12])
def cube(dims=None):
    dims=dims or c([1,2,2,2,3]); lo=[num()/c([1,2]) for _ in range(dims)]
    return "'("+','.join(map(str,lo))+")"+("" if r.random()<.4 else ",("+','.join(str(x+c([0,1,-2,5.5])) for x in lo)+")")+"'"
def seg():
    a,b=pair(); return c([f"'{a} .. {b}.5'",f"'{a}'",f"'{a}(+-)2'",f"'< {a}'",f"'{a} ..'",f"'.. {b}'",f"'~{a}.0'"][:c([3,7])])
def box():
    a,b=pair(); x,y=pair(); return f"'(({a},{x}),({b},{y}))'"
inet=lambda:f"'10.{num()%4}.{num()}.{num()}/{c([32,32,24,16,8])}'"
SPAN=['&&','@>','<@','=','<<','>>','&<','&>','-|-']
T={'int4range':(span,SPAN),'numrange':(span,SPAN),'textrange':(lambda:span(word),SPAN),'daterange':(lambda:span(lambda i:f"{2000+i}-01-01"),SPAN),
 'int4multirange':(lambda:"'{"+','.join(span().strip("'") for _ in range(c([0,1,2])))+"}'",SPAN),
 'cube':(cube,['&&','@>','<@','=']),'seg':(seg,['&&','@>','<@','=','<<','>>','&<','&>']),
 'box':(box,['&&','@>','<@','~=','<<','>>','<<|','|>>']),'circle':(lambda:f"'<({num()},{num()}),{c([0,1,3])}>'",['&&','@>','<@','~=','<<','>>']),
 'inet':(inet,['&&','>>=','<<=','='])}
q("create extension if not exists cube; create extension if not exists seg; create extension if not exists btree_gist")
q("drop type if exists textrange cascade; create type textrange as range(subtype=text, collation=\"C\")")
q("set intervalstyle=postgres; set extra_float_digits=0; set client_min_messages=error")
for i in range(n):
    ty=c(list(T)); make,ops=T[ty]; WIDE=c([1,1,5,50]); val=lambda:'null' if r.random()<.05 else make()
    print(f"\\echo == {i} {ty}")
    q(f"drop table if exists t; create table t(id int, k int, v {ty})")
    # inet_ops isn't the default class for gist.
    of='v inet_ops' if ty=='inet' else 'v'; rule=r.random()
    row=lambda j:f"({j},{c(['null',1,2,3]+list(range(4,9)))},{val()})"
    if rule<.5:
        # PostgreSQL's index misses conflicts of cubes with different numbers of dimensions.
        if ty=='cube': dims=c([1,2,3]); make=lambda:cube(dims)
        end=c(['','','',' deferrable initially deferred'])
        what=c([f"{of} with &&",f"k with =, {of} with &&",f"{of} with &&, k with =",f"k with <>, {of} with &&"])
        rule=f"alter table t add constraint x exclude using gist ({what}){end}{c(['','',' where (id%3>0)']) if not end else ''}"
        first=r.random()<.3
        if first:
            for j in range(c([2,5])): q(f"insert into t values {row(j)}")
        q(rule)
        for j in range(10,10+c([20,80,300])): q(f"insert into t values {row(j)}"+('' if end or r.random()<.7 else ' on conflict do nothing'))
        for j in range(8): q(c([f"update t set v={val()} where id={r.randint(10,60)}",f"update t set k={r.randint(1,8)} where id={r.randint(10,60)}",f"delete from t where id={r.randint(10,60)}"]))
        q("begin"); q(f"insert into t values {row(1000)}, {row(1001)}"); q("delete from t where id=1000"); q("commit")
        if r.random()<.2: q("reindex table t")
        q("select count(*),sum(id) from t")
    else:
        index=f"create index on t using {c(['gist','gist','spgist']) if ty in ('int4range','numrange','textrange','daterange','box','inet') else 'gist'} (" 
        index+=(f"{of}" if 'spgist' in index or r.random()<.6 else c([f"k,{of}",f"{of},k"]))+")"
        rows=['insert into t values '+','.join(row(j) for j in range(s,s+100)) for s in range(0,c([100,500,2000]),100)]
        if r.random()<.5: rows.append(index)
        else: rows.insert(0,index)
        for x in rows: q(x)
        if r.random()<.4: q(f"delete from t where id%5=2"); q(c(["vacuum t","analyze t"]))
        if r.random()<.4: q(f"update t set v={val()} where id%7=3")
    q("set enable_seqscan=off; set enable_bitmapscan="+c(['on','off']))
    # PostgreSQL's indexes on cubes of different dimensions and on empty multiranges miss rows that its plain scans find, so it uses those.
    q("do $$ begin if version() !~ 'pgrattle' then set enable_seqscan=on; set enable_indexscan=off; set enable_indexonlyscan=off; set enable_bitmapscan=off; end if; end $$")
    for j in range(10):
        w=f"v {c(ops)} {make()}"
        if ty in('int4range','numrange') and r.random()<.2: w=f"v @> {num()}{'::numeric' if ty=='numrange' else ''}"
        if r.random()<.3: w+=f" and k={r.randint(1,8)}"
        elif r.random()<.2: w=f"({w} or v {c(ops)} {make()})"
        q(f"select id from t where {w} order by id")
    if ty in('cube','circle','box'):
        far={'cube':f"v {c(['<->','<#>','<=>'])} {cube()}",'circle':f"v <-> point '({num()},{num()})'",'box':f"v <-> point '({num()},{num()})'"}[ty]
        q(f"select round(({far})::numeric,6) from t where v is not null order by {far} limit {c([1,5,50])}")
    q(f"select count(*) from t a join t b on a.v && b.v and a.id<b.id")
    q("reset enable_seqscan; reset enable_bitmapscan; reset enable_indexscan; reset enable_indexonlyscan")
