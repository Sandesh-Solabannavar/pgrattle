"""cmp.py WANT GOT N: compares what two servers gave for the same statements, and shows N that differ.

same: the same rows, or the same error. both_err: both refuse it, in other words. only_pg, only_ours: only PostgreSQL or only
pgrattle refuses it. diff: both ran it and gave other rows, which must not be. It fails if there is one."""
import re,sys
def load(p):
    out=[];cur=None
    for l in open(p,errors='replace'):
        l=l.rstrip('\n')
        if re.match(r'^(select|create|insert|update|delete|begin|drop) ',l) and l.endswith(';'): cur=[l,[]]; out.append(cur)
        elif cur: 
            m=re.search(r'(ERROR|FATAL|PANIC): .*',l)
            cur[1].append(m.group(0) if m else l)
    return out
a,b=load(sys.argv[1]),load(sys.argv[2]); n=dict(same=0,both_err=0,only_pg=0,only_ours=0,diff=0); shown=0
assert len(a)==len(b),(len(a),len(b))
for (q,x),(r,y) in zip(a,b):
    assert q==r
    ex=[l for l in x if l.startswith('ERROR')]; ey=[l for l in y if l.startswith(('ERROR','FATAL','PANIC'))]
    k='same' if x==y else 'both_err' if ex and ey else 'only_pg' if ex else 'only_ours' if ey else 'diff'
    n[k]+=1
    if k in('diff','only_ours','only_pg') and shown<int(sys.argv[3]):
        shown+=1; print(k,q,ex,ey,sep='\n  '); 
        if k=='diff': print('\n'.join(x[:6]),'\n---\n','\n'.join(y[:6]))
print(n)
sys.exit(n['diff'] > 0)
