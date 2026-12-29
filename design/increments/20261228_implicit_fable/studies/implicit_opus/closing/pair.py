import io,contextlib,sys,math
for w in (4,7,10):
    sys.argv=['x',str(w)]
    g={}
    with contextlib.redirect_stdout(io.StringIO()): exec(open('summ.py').read(),g)
    for t in (-2,-3,-4,-6):
        out=[]
        for n in ('KenCarp4','RadauIIA5','Kvaerno5','Rodas4P2','Rodas4'):
            r=[]
            for q in g['qs']:
                a,b=g['cost'](g['rows'][(q,n)],t) if (q,n) in g['rows'] else None, g['cost'](g['rows'][(q,'Rodas5P')],t)
                if a and b: r.append(a/b)
            out.append(f"{n} {math.exp(sum(map(math.log,r))/len(r)):.2f}({len(r)})")
        print(w,t,'cost over Rodas5P:',*out)
