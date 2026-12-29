import glob,math,sys
C=float(sys.argv[1]) if len(sys.argv)>1 else 4.0
rows={}
for f in sorted(glob.glob('results.txt')):
    for l in open(f):
        w=l.split()
        if w[0]=='row':
            q,n,k=w[1],w[2],int(w[3]); e,m=float(w[4]),float(w[5]); acc,rej,fe,nj,p,nw=map(int,w[6:12])
            rows.setdefault((q,n),[]).append((k,e,m,fe+nj*p*C,acc,rej))
qs=[];ns=[]
for q,n in rows:
    if q not in qs: qs.append(q)
    if n not in ns: ns.append(n)
def cost(r,t):
    # cheapest point or log interpolation between neighbours in tol order
    best=math.inf
    pts=[(math.log10(max(x[1],1e-16)),math.log10(x[3])) for x in r if x[1]==x[1]]
    for e,c in pts:
        if e<=t: best=min(best,c)
    for (e1,c1),(e2,c2) in zip(pts,pts[1:]):
        if e1>t>=e2: best=min(best,c1+(c2-c1)*(e1-t)/(e1-e2))
    return 10**best if best<math.inf else None
for t in (-2,-3,-4,-6):
    print(f"\ncost in evaluations to reach max relative error 1e{t}")
    print(f"{'':13}"+"".join(f"{q[:9]:>10}" for q in qs)+"   geo/best")
    tab={n:[cost(rows[(q,n)],t) if (q,n) in rows else None for q in qs] for n in ns}
    bestq=[min([tab[n][i] for n in ns if tab[n][i]] or [1]) for i in range(len(qs))]
    for n in ns:
        r=[tab[n][i]/bestq[i] for i in range(len(qs)) if tab[n][i]]
        g=math.exp(sum(map(math.log,r))/len(r)) if r else float('nan')
        print(f"{n:13}"+"".join(f"{c:10.0f}" if c else f"{'-':>10}" for c in tab[n])+f"  {g:6.2f} ({len(r)})")
print("\nachieved error at tol 1e-3 and 1e-6 (landed), then mid-step at 1e-6")
for n in ns:
    s=f"{n:13}"
    for k in (3,6):
        s+=" |"+"".join(f"{next((x[1] for x in rows.get((q,n),[]) if x[0]==k),float('nan')):8.0e}" for q in qs)
    print(s)
for n in ns:
    print(f"mid {n:13}"+"".join(f"{next((x[2] for x in rows.get((q,n),[]) if x[0]==6),float('nan')):8.0e}" for q in qs))
