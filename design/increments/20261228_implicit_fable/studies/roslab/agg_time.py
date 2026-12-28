import csv,statistics as st,os
R=[r for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))) if r['part']=='3-time']
D={(r['problem'],r['method'],r['rtol'],r['variant']):r for r in R}
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
V=['zero','sqrt_eps_t','full_h','rel_t','h_over_100','geometric']
for rt in ('0.001','1.0e-6'):
  for t0 in ('0.0','1000.0','1.7e9'):
    print('rtol',rt,'t0',t0,' against the exact derivative at the same start: worst attempts ratio (model) ; worst error ratio among errors above 1 (model error) ; runs unfinished that the exact one finished')
    for v in V:
      s=f'  {v:11s}'
      for m in ('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P'):
        a=[(0,'')];e=[(0,'')];bad=0
        for p in P:
          x=D[(p,m,rt,f't0={t0};exact')]; r=D[(p,m,rt,f't0={t0};{v}')]
          if x['status']!='ok': continue
          if r['status']!='ok': bad+=1; continue
          a.append((int(r['attempts'])/int(x['attempts']),p)); er=float(r['err'])
          if er>1: e.append((er/max(1e-2,float(x['err'])),p+f' {float(x["err"]):.2g}->{er:.2g}'))
        s+=f" | {m[:8]} {max(a)[0]:.3g} {max(a)[1][:11]} ; {max(e)[0]:.2g} {max(e)[1]} ; {bad}"
      print(s)
print('exact derivative: the error itself, by start')
for rt in ('0.001','1.0e-6'):
  for m in ('ROS34PW2','Rodas5P'):
    for p in P: print(rt,m,p,[ (lambda r:(r['attempts'],r['err'] if r['status']=='ok' else r['status']))(D[(p,m,rt,f't0={t};exact')]) for t in ('0.0','1000.0','1.7e9')])
