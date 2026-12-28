import csv,os,statistics as st
R=[r for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))) if r['part']=='1-tight']
D={(r['problem'],r['method'],float(r['rtol']),r['variant']):r for r in R}
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
M=('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P')
print('differences against exact: attempts median/worst; error median/worst; every run whose attempts rise 5 % or whose error doubles above 1 tolerance')
for rt in (1e-3,1e-6,1e-8,1e-10):
  for m in M:
    a=[];e=[];w=[];un=[]
    for p in P:
      if rt==1e-10 and p=='H5_1e4': continue
      x,r,q=(D[(p,m,rt,v)] for v in('exact','fd','fd_nudged'))
      if x['status']!='ok': un.append(p); continue
      if r['status']!='ok': w.append(p+' fd '+r['status']); continue
      A=int(r['attempts'])/int(x['attempts']); E=float(r['err'])/max(1e-2,float(x['err'])); a.append(A); e.append(E)
      if A>1.05 or (E>2 and float(r['err'])>1): w.append(f"{p} {x['attempts']}->{r['attempts']}({q['attempts']}) err {float(x['err']):.2g}->{float(r['err']):.2g}({float(q['err']):.2g})")
    print(f'{rt:.0e} {m:9s} n={len(a)} att {st.median(a) if a else 0:.3f}/{max(a,default=0):.3f} err {st.median(e) if e else 0:.2g}/{max(e,default=0):.2g} | {"; ".join(w)} | exact unfinished: {" ".join(un)}')
print('error with the exact Jacobian, in tolerances')
for m in M:
  for rt in (1e-8,1e-10): print(m,rt,' '.join(f"{p}:{float(D[(p,m,rt,'exact')]['err']):.2g}" for p in P if D[(p,m,rt,'exact')]['status']=='ok'))
