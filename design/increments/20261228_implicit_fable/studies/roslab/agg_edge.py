import csv,os
R=[r for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))) if r['part']=='2-edge']
D={(r['problem'],r['method'],r['rtol'],r['variant']):r for r in R}
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
def c(r): return '-' if r is None else (f"{r['attempts']}:{float(r['err']):.3g}" if r['status']=='ok' else r['status'][:11]+f"@{r['attempts']}")+(f"[{r['floor_rej']}/{r['floor_budget']}]" if int(r['floor_rej'])+int(r['floor_budget']) else '')
print('attempts:error[steps at the floor/budgets spent]')
for p in sorted(P):
  if 'noise' in p: continue
  for rt in ('0.001','1.0e-6'):
    print(p,rt)
    for v in ('ad','fd','fd_guard','fd_floor'):
      print(f'   {v:9s}','  '.join(f"{m} {c(D.get((p,m,rt,v)))}".ljust(34) for m in ('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P')))
print('noise: attempts and error with differences over those with the exact Jacobian, both noisy; worst model')
for a in ('1.0e-12','1.0e-10','1.0e-8'):
  for rt in ('0.001','1.0e-6'):
    s=f'{a} {rt} '
    for m in ('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P'):
      A=[];E=[];bad=[]
      for p in P:
        if not p.endswith('noise'+a): continue
        x=D[(p,m,rt,'ad')];r=D[(p,m,rt,'fd')]
        if x['status']!='ok': bad.append('ad '+p[:8]); continue
        if r['status']!='ok': bad.append(p[:8]); continue
        A.append((int(r['attempts'])/int(x['attempts']),p.split('_noise')[0])); E.append((float(r['err'])/max(1e-2,float(x['err'])),p.split('_noise')[0],x['err'],r['err']))
      s+=f"| {m[:8]} {max(A)[0]:.3g} {max(A)[1][:8]} err {max(E)[0]:.3g} {max(E)[1][:8]} {max(E)[2]}->{max(E)[3]} {bad} "
    print(s)
