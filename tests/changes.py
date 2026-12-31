"""changes.py make SEED COUNT: writes statements that change rows, made at random, each followed by all that the tables have.
changes.py compare SQL WANT GOT: shows the first ones after which PostgreSQL and pgrattle differ, and fails if there are any.

They change plain, partitioned and inherited tables and a view, by all of INSERT, UPDATE, DELETE and MERGE, with subqueries, WITH,
ON CONFLICT, foreign keys that cascade, functions and triggers. Of an error, only its first line counts, and not which of two
foreign keys of a table it names, as that depends on the order in which rows are found. So does whether a key is still there when
one part of a statement deletes it and another refers to it, or while MERGE deletes and adds rows. Those are counted, but don't fail."""
import difflib,random,re,sys
if sys.argv[1]=='compare':
    def load(p):
        out={}; now=None
        for l in open(p,errors='replace'):
            l=l.rstrip('\n')
            if re.fullmatch(r'\d+',l): now=out.setdefault(int(l),[])
            elif now is not None and not re.match(r'DETAIL|WARNING|HINT|LINE| *\^|ERROR:  current trans',l): now.append(re.sub('f_[ab]_fkey','fkey',l))
        return out
    want,got=load(sys.argv[3]),load(sys.argv[4]); text={}; now=0; differ=0; by_order=0; block=-1
    for l in open(sys.argv[2]):
        if l.startswith('\\echo'): now=int(l.split()[1])
        elif l.startswith('with'): text[now]=l.strip()
    for i in want:
        # The tables start again after eight statements. Until then, one difference makes others.
        if want[i]!=got.get(i) and i//8!=block:
            block=i//8
            one=lambda what: sum(any(what in l for l in x) for x in (want[i],got.get(i,[])))==1
            if 'w0 as' in text[i] and one('violates foreign key') or 'not matched by source' in text[i] and one('duplicate key'): by_order+=1; continue
            differ+=1
            if differ<4: print(i,text[i],*list(difflib.unified_diff(want[i],got.get(i,[]),lineterm='',n=0))[2:14],sep='\n')
    print(f'{len(want)} statements, {sum(any("ERROR" in l for l in x) for x in want.values())} of them refused, {differ} blocks of 8 differ, {by_order} more by the order of rows')
    sys.exit(differ>0 or not want)
R=random.Random(int(sys.argv[2])); N=int(sys.argv[3])
# t: key, two numbers and a text. p: partitioned. c: child of h. v: view. All have k, a, b, s.
T=['t','u','p','h','v','p1','c','f','f']
def lit(): return str(R.randint(-3,12))
def num(al,d):
    r=R.random()
    if r<.06: return f'{R.choice(["sta","ps"])}({al}.k)'
    if r<.3: return f'{al}.{R.choice(["a","b","k"])}'
    if r<.5: return lit()
    if r<.65: return f'({num(al,d)} {R.choice(["+","-","*"])} {num(al,0)})' if d else lit()
    if r<.72: return f'coalesce({num(al,0)}, {lit()})'
    if r<.78: return f'case when {cond(al,0)} then {num(al,0)} else {lit()} end'
    if d<=0: return f'{al}.a'
    return sub(al,d-1)
cnt=[0]
def fresh():
    cnt[0]+=1; return f'q{cnt[0]}'
def src():
    return R.choice(T+CTE)
def sub(al,d):
    q=fresh(); f=R.choice(['count(*)','max(%s.a)','min(%s.b)','sum(%s.a)','sum(%s.k)','max(%s.k)'])
    f=f%q if '%s' in f else f
    w=f' where {cond2(q,al,d)}' if R.random()<.8 else ''
    return f'(select {f} from {src()} {q}{w})::int'
def cond2(q,al,d):
    l=f'{q}.{R.choice(["k","a","b"])} {R.choice(["=","<>","<",">",">="])} {al}.{R.choice(["k","a","b"])}'
    return l if R.random()<.6 else f'{l} {R.choice(["and","or"])} {cond(q,d)}'
def cond(al,d):
    r=R.random()
    if r<.35 or d<=0: return f'{al}.{R.choice(["k","a","b"])} {R.choice(["=","<>","<",">","<=",">="])} {lit()}'
    if r<.45: return f'{al}.{R.choice(["a","b","s"])} is {R.choice(["","not "])}null'
    if r<.6: q=fresh(); return f'{R.choice(["","not "])}exists (select 1 from {src()} {q} where {cond2(q,al,d-1)})'
    if r<.72: q=fresh(); return f'{al}.{R.choice(["k","a"])} {R.choice(["","not "])}in (select {q}.{R.choice(["k","a"])} from {src()} {q} where {cond(q,0)})'
    if r<.8: return f'{num(al,d)} > {num(al,0)}'
    return f'({cond(al,d-1)} {R.choice(["and","or"])} {cond(al,d-1)})'
def txt(al): return R.choice(["'x'","'y'",f'{al}.s',f"{al}.s || 'z'",'null',f'upper({al}.s)'])
def sets(al,t):
    o=[]
    for c in R.sample(['a','b','s']+(['k'] if t in('t','u','f') and R.random()<.2 else []),R.randint(1,2)):
        if c=='s': o.append(f's = {txt(al)}')
        elif c=='k': o.append(f'k = {al}.k + 100')
        else: o.append(f'{c} = {num(al,2)}')
    if R.random()<.12: return f'(a, b) = (select max(z.a), count(*) from {src()} z where z.k <> {al}.k)'
    return ', '.join(o)
def ret(al):
    return f' returning {al}.k, {al}.a, {al}.b, {al}.s'+(f', {num(al,2)} x' if R.random()<.5 else ', 0 x')
FAM={'f':'f','t':'t','v':'t','u':'u','p':'p','p1':'p','h':'h','c':'h'}
USED=set()
def change():
    # Which part of a statement changes a row first is open, so each has tables of its own.
    t=R.choice([x for x in T if FAM[x] not in USED]); USED.add(FAM[t]); r=R.random(); al='m'
    if r<.3:
        frm=''; w=cond(al,2)
        if R.random()<.3:
            g=R.choice(['k','a']); frm=f' from (select g.{g} j, max(g.b) n, count(*) o from {src()} g group by 1) f'; w=f'f.j = m.k and ({w})'
            s=sets(al,t); s=s if s.startswith('(') else s+(', a = f.n' if 'a =' not in s else '')
        else: s=sets(al,t)
        return f'update {t} m set {s}{frm} where {w}{ret(al)}'
    if r<.42:
        u=''; w=cond(al,2)
        if R.random()<.3: u=f' using (select distinct g.a j from {src()} g) f'; w=f'f.j = m.k and ({w})'
        return f'delete from {t} m{u} where {w}{ret(al)}'
    if r<.7:
        if t in('p1','c','h','p','v') or R.random()<.4:
            q=fresh(); s=src()
            k=f'{q}.k + {R.choice([20,40,200])}' if t!='p1' else f'abs({q}.k) % 10'
            return f'insert into {t} as m (k, a, b, s) select {k}, {num(q,2)}, {num(q,1)}, {q}.s from {s} {q} where {cond(q,1)}{ret(al)}'
        rows=', '.join(f'({k}, {num0()}, {num0()}, {R.choice(["null",chr(39)+"n"+chr(39)])})' for k in R.sample(range(0,14),R.randint(1,4)))
        if t in('t','u','f'):
            c=R.random()
            if c<.4: conf=' on conflict (k) do nothing'
            else: conf=f' on conflict (k) do update set a = {R.choice([num(al,2),"excluded.a","m.a + excluded.a"])}, b = {R.choice([num(al,2),"excluded.b"])}'+(f' where {cond(al,2)}' if R.random()<.5 else '')
        else: conf=''
        return f'insert into {t} as m (k, a, b, s) values {rows}{conf}{ret(al)}'
    if t in('v',): t='t'
    ws=[]
    if R.random()<.8: ws.append(f'when matched{" and "+cond(al,1)} then {R.choice(["delete","do nothing","update set "+f"a = {num(al,2)}, b = f.n"])}')
    if R.random()<.6: ws.append(f'when matched then update set b = coalesce(f.n, 0) + {num(al,1)}')
    if R.random()<.6: ws.append(f'when not matched{" and f.n > 2" if R.random()<.4 else ""} then insert (k, a, b, s) values ({"f.j + 300" if t!="p1" else "abs(f.j) % 10"}, f.n, {num0()}, \'i\')')
    if R.random()<.4: ws.append(f'when not matched by source and {cond(al,1)} then {R.choice(["delete","update set a = "+num(al,2)])}')
    if not ws: ws=['when matched then delete']
    return f'merge into {t} m using (select g.k j, max(g.b) n from {src()} g where g.k is not null group by 1) f on m.k = f.j {" ".join(ws)} returning m.k, m.a, m.b, m.s, length(merge_action()) x'
def num0():
    r=R.random()
    if r<.6: return lit()
    q=fresh(); return f'(select {R.choice(["count(*)",f"max({q}.a)",f"sum({q}.b)"])} from {src()} {q} where {cond(q,1)})::int'
TR=''
for t in ['t','u','p','h','f','c']:
    for w,e in (('before','insert or update or delete'),('after','insert or update or delete')):
        if R.random()<.35: TR+=f'create trigger a{w} {w} {e} on {t} for each row execute function tr();\n'
    if R.random()<.3 and t!='p': TR+=f'create trigger s1 after update on {t} referencing old table as o new table as n for each statement execute function ts();\n'
    if R.random()<.3: TR+=f'create trigger s2 after insert or delete on {t} for each statement execute function ts();\n'
print('''set statement_timeout = '60s';
create table t (k int primary key, a int, b int, s text); create index on t (a);
create table u (k int primary key, a int, b int, s text); create unique index on u (k) where a > 3;
create table p (k int not null, a int, b int, s text) partition by list (k); create table p1 partition of p for values in (0,1,2,3,4,5,6,7,8,9); create table p2 partition of p default;
create table h (k int, a int, b int, s text); create table c () inherits (h);
create table f (k int primary key, a int references t on delete cascade on update cascade, b int references u on delete set null on update cascade, s text, g int generated always as (k * 2 + coalesce(b, 0)) stored);
create table l (n serial, x text);
create function sta(int) returns int language sql stable as 'select count(*)::int + sum(a)::int from t where k <> $1';
create function ps(int) returns int language plpgsql stable as 'begin return (select count(*) from h where k > $1); end';
create function tr() returns trigger language plpgsql as $$ begin
 insert into l(x) select concat_ws(' ', tg_op, tg_when, tg_table_name, case when tg_op <> 'DELETE' then new.k end, case when tg_op <> 'INSERT' then old.k end);
 if tg_when = 'BEFORE' and tg_op <> 'DELETE' then new.b := new.b + 1; if new.a = 11 then return null; end if; end if;
 if tg_op = 'DELETE' then return old; end if; return new; end $$;
create function ts() returns trigger language plpgsql as $$ begin
 if tg_op = 'UPDATE' then insert into l(x) select 'ts ' || tg_table_name || ' ' || (select count(*) from o) || ' ' || coalesce((select sum(a) from n), 0);
 else insert into l(x) select 'ts ' || tg_op; end if; return null; end $$;
-- TRIGGERS
create view v as select k, a, b, s from t where a is distinct from 99;'''.replace('-- TRIGGERS\n',TR))
INIT='''truncate t, u, p, h, c, f; truncate l restart identity; insert into t select g, g % 4, g * 2 % 7, 't' || g from generate_series(1, 10) g; insert into u select g, g % 3, 10 - g, case when g % 3 > 0 then 'u' || g end from generate_series(3, 12) g;
insert into p select g, g % 5, g % 2, 'p' from generate_series(1, 14) g; insert into h select g, g, g % 3, 'h' from generate_series(1, 5) g; insert into c select g, g % 4, 5, 'c' from generate_series(4, 9) g; insert into f (k, a, b, s) select g, g, g + 2, 'f' from generate_series(1, 9) g;'''
CTE=[]
for i in range(N):
    if i%8==0: print(INIT)
    CTE=[]; w=[]; USED.clear()
    if i%8==4 and R.random()<.5: print('begin;')
    for j in range(R.choice([0,0,0,1,1,2])):
        w.append(f'w{j} as ({change()})')
        CTE=CTE+[f'w{j}']
    last=change()
    print(f'\\echo {i}')
    print(f'with {", ".join(w+["z as ("+last+")"])} select * from z order by z::text collate \"C\";')
    CTE=[]
    print("select * from (select 't' collate \"C\" n, * from t union all select 'u', * from u union all select 'p' || tableoid::regclass, * from p union all select tableoid::regclass::text, * from h union all select 'f' || g, k, a, b, s from f union all select 'l', 0, 0, 0, x from l) q order by q::text collate \"C\";")
    if i%8==7: print(R.choice(['commit','rollback','commit'])+';')
