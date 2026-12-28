import csv,sys,math,re
from collections import defaultdict
def load(f):
    out=[]
    for r in csv.DictReader(open(f)):
        for k,v in r.items():
            if k in('scenario','method','family','retcode'): continue
            try: r[k]=float(v)
            except: r[k]=float('nan')
        out.append(r)
    return out
R=load(sys.argv[1]) if len(sys.argv)>1 else []
def show(rows,cols,fmt=None,key=None):
    rows=sorted(rows,key=key) if key else rows
    print(' '.join(c[:11].rjust(12 if c!='method' else 15) for c in cols))
    for r in rows: print(' '.join((('%.3g'%r[c]) if isinstance(r[c],float) else str(r[c])).rjust(12 if c!='method' else 15) for c in cols))
if __name__=='__main__' and len(sys.argv)>3:
    sc,tol=sys.argv[2],float(sys.argv[3])
    cols=['method','retcode','naccept','nreject','nf_step','njac','nW','nsolve','nnewtfail','err','err_step','err_rng','err_rng_step','spt_med','spt_quiet']
    show([r for r in R if r['scenario']==sc and r['reltol']==tol],cols,key=lambda r:r['nf_step'])
