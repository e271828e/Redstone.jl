import csv,math,statistics as st
R=list(csv.DictReader(open('workprec.csv')))
M=[];[M.append(r['method']) for r in R if r['method'] not in M]
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
def cost(m,p,target,price):
    q=sorted([(float(r['err']),price(r)) for r in R if r['method']==m and r['problem']==p and r['status']=='ok' and float(r['err'])<1e8],key=lambda z:z[1])
    # the cheapest run after which every dearer run also meets the target
    best=None
    for e,c in reversed(q):
        if e<=target: best=c
        else: break
    return best
prices={'evaluations + AD Jacobian':lambda r:int(r['nf'])+int(r['njac'])*3*math.ceil(int(r['n'])/8),
        'linear algebra weight: attempts x (factorization = 10 evaluations) added':lambda r:int(r['nf'])+int(r['njac'])*3*math.ceil(int(r['n'])/8)+10*(int(r['acc'])+int(r['rej']))+int(r['nsolve'])}
for t in (10,1,0.01):
  for pn,pr in prices.items():
    print(f'target {t} tolerances of (1e-3,1e-6); {pn}: geometric mean of the cost over the best method per problem; worst; problems missed; wins')
    B={p:min([c for m in M if (c:=cost(m,p,t,pr))] or [0]) for p in P}
    for m in sorted(M,key=lambda m:sum(1 for p in P if B[p] and not cost(m,p,t,pr))*100+st.mean([math.log(cost(m,p,t,pr)/B[p]) for p in P if B[p] and cost(m,p,t,pr)] or [9])):
      v=[cost(m,p,t,pr)/B[p] for p in P if B[p] and cost(m,p,t,pr)]
      if v: print(f'  {m:9s} {math.exp(st.mean(map(math.log,v))):6.2f}  {max(v):6.1f}  {sum(1 for p in P if B[p] and not cost(m,p,t,pr)):2d}  {sum(x<1.0001 for x in v)}')
