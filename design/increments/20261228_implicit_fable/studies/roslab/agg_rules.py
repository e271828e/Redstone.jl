import csv,os,statistics as st
R=[r for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))) if r['part']=='a-rules']
D={(r['problem'],r['method'],r['rtol'],r['atol'],r['variant']):r for r in R}
M=('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P'); V=('hairer','floor1e-3','floor1','tied','hybrid')
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
T=[];[T.append((r['rtol'],r['atol'])) for r in R if (r['rtol'],r['atol']) not in T]; T.sort(key=lambda t:(-float(t[0]),-float(t[1])))
S=('robertson_small','exp_small_fast','coulomb_cart_rest','sqrt_empty_tank','body_at_zero','contact_offset','contact_zero')
f=float
def cmp(p,m,t,v):
    x=D.get((p,m,*t,'exact')); r=D.get((p,m,*t,v))
    if not r: return None
    if x['status']!='ok': return 'x'
    if r['status']!='ok': return 'fail'
    return int(r['attempts'])/int(x['attempts']), f(r['err'])/max(1e-2,f(x['err'])), f(r['err']), f(x['err'])
print('the 20 models: attempts mean/worst (model) ; runs whose error more than doubled and is above 1 ; runs lost')
for t in T:
  for m in M:
    s=f'{t[0]:>7s},{t[1]:>7s} {m:9s}'
    for v in V:
      a=[];w=[];lost=[]
      for p in P:
        if p in S: continue
        c=cmp(p,m,t,v)
        if c is None or c=='x': continue
        if c=='fail': lost.append(p); continue
        a.append((c[0],p)); 
        if c[1]>2 and c[2]>1: w.append(f"{p[:9]}:{c[3]:.2g}>{c[2]:.2g}")
      s+=f" | {v} {st.mean(z[0] for z in a):.3f}/{max(a)[0]:.2f} {max(a)[1][:9] if max(a)[0]>1.05 else ''} ; {len(w)} {' '.join(w[:2])} ; {' '.join(lost)}"
    print(s)
print('special models: attempts:error for exact and each rule')
for p in S:
  for t in T:
    for m in ('ROS34PW2','Rodas5P'):
      if (p,m,*t,'exact') not in D: continue
      g=lambda r:(f"{r['attempts']}:{f(r['err']):.2g}" if r['status']=='ok' else r['status'][:11])
      print(f'{p:17s} {t[0]:>7s},{t[1]:>7s} {m:9s}','  '.join(f"{v}={g(D[(p,m,*t,v)])}" for v in ('exact',)+V))
