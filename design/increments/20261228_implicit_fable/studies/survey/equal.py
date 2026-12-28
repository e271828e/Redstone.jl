# Work at equal achieved error, by log-log interpolation over the tolerances. usage: equal.py metric(err_rng_step|err_rng) target price scenarios... 
import csv,sys,math,re,os
from collections import defaultdict
def load():
    R=[]
    for f in ('results.csv',):
        if os.path.exists(f):
            for r in csv.DictReader(open(f)):
                if r['retcode']!='Success': continue
                for k in r:
                    if k not in('scenario','method','family','retcode'):
                        try: r[k]=float(r[k])
                        except: r[k]=float('nan')
                R.append(r)
    return R
W=('nf_step','njac','nW','nsolve','naccept')
def curves(R,metric):
    C=defaultdict(dict)
    for r in R:
        E=r[metric]*r['reltol']
        if E==E: C[(r['scenario'],r['method'])][r['reltol']]=(max(E,1e-14),r)
    return C
def at(c,target):
    """interpolated work at achieved error `target`; None when out of reach. The error is made monotone from the tight end:
    a tolerance counts only if every tighter one also meets the errors it claims."""
    pts=sorted(c.items())            # tight to loose
    best=0; mono=[]
    for tol,(E,r) in pts: best=max(best,E); mono.append((best,r,tol))
    if mono[0][0]>target: return None
    if mono[-1][0]<=target: r=mono[-1][1]; return dict({k:r[k] for k in W},tol=mono[-1][2],edge=1)
    for (a,ra,ta),(b,rb,tb) in zip(mono,mono[1:]):
        if a<=target<b:
            s=(math.log(target)-math.log(a))/(math.log(b)-math.log(a))
            g=lambda x,y: math.exp((1-s)*math.log(x)+s*math.log(y)) if x>0 and y>0 else 0
            return dict({k:g(ra[k],rb[k]) for k in W},tol=g(ta,tb),edge=0)
if __name__=='__main__':
    metric,target,price=sys.argv[1],float(sys.argv[2]),float(sys.argv[3]); sc=sys.argv[4:]
    C=curves(load(),metric)
    ms=[];[ms.append(m) for (s,m) in C if m not in ms]
    print('achieved error',target,'metric',metric,'cell: nf/nJ/nLU/nsolve @tol')
    rows=[]
    for m in ms:
        cells=[];tot=[]
        for s in sc:
            w=at(C[(s,m)],target) if (s,m) in C else None
            cells.append('-' if not w else f"{w['nf_step']:.3g}/{w['njac']:.2g}/{w['nW']:.2g}/{w['nsolve']:.2g}@{w['tol']:.0e}"+('*' if w['edge'] else ''))
            tot.append(math.log(w['nf_step']+price*w['njac']) if w else 99)
        rows.append((sum(tot)/len(tot),m,cells))
    print('method'.ljust(14)+''.join(s.rjust(32) for s in sc)+'   geomean(nf+p nJ)')
    for t,m,c in sorted(rows): print(m.ljust(14)+''.join(x.rjust(32) for x in c)+(f'{math.exp(t):12.3g}' if t<50 else '     (gaps)'))
