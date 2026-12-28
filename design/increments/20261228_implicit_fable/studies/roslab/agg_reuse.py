# Question 4: the cost of a run under reuse, against a fresh Jacobian, at n >= 40.
import sys
exec(open('agg.py').read().split("if __name__")[0])
import os
if os.path.exists('extra.csv'):
    for r in csv.DictReader(open('extra.csv')): D[(r['problem'],r['method'],float(r['rtol']),r['variant'])]=r
ages=['exact','age2','age5','age20','ageinf','pertick']
F=lambda r,k:int(r[k])
for p in ('rod40','H4_n50','H4_n100'):
  n=int(D[(p,'ode23s',1e-3,'exact')]['n'])
  for name,cj in (('AD',3*math.ceil(n/8)),('FD',n)):
    print(f'{p} n={n} Jacobian at {cj} evaluations ({name}). cost relative to fresh [error ratio]; then share of the Jacobian in the fresh cost; factorizations relative')
    for m in ('ode23s','Rodas23W','ROS34PW2','ROS34PRw','Rodas4P2','Rodas4PW','Rodas5P'):
      for rt in (1e-3,1e-6):
        x=D[(p,m,rt,'exact')]
        if x['status']!='ok': continue
        c=lambda r:F(r,'nf')+cj*F(r,'njac')
        s=f'  {m:9s} {rt:.0e} fresh {c(x):8d} (J {cj*F(x,"njac")/c(x):.2f}) '
        for v in ages[1:]:
          r=D.get((p,m,rt,v)); 
          if r is None: s+=' -'.ljust(20); continue
          s+=(f"{v[3:]}: {c(r)/c(x):.2f} [{f(r['err'])/f(x['err']):.2g}] lu {F(r,'nfact')/F(x,'nfact'):.2f}" if r['status']=='ok' else f"{v[3:]}: {r['status']}").ljust(31)
        print(s)
print('\nSteps of a repeated length (to 1e-9 / to the bit) over attempts, and rejections over attempts, exact Jacobian')
tp=['servo','satloop','modes','rod40','H1_1e4_50Hz','H1_1e4_400Hz','H2_1e4','H4_n50','H4_n100','H5_1e4']
print(' '*15,*[t[:13].rjust(15) for t in tp])
for m in ('ode23s','Rodas23W','ROS34PW2','ROS34PRw','Rodas4P2','Rodas4PW','Rodas5P'):
  for rt in (1e-3,1e-6):
    s=f'{m:9s}{rt:.0e}'
    for p in tp:
      r=D[(p,m,rt,'exact')]; a=F(r,'attempts'); s+=f"{F(r,'hsame')/a:.2f}/{F(r,'hsame_bits')/a:.2f}/{F(r,'rej')/a:.2f}".rjust(16)
    print(s)
print('\nfd rows that differ')
for (p,m,rt,v),r in D.items():
  if v=='fd':
    x=D[(p,m,rt,'exact')]
    if r['status']!=x['status'] or (r['status']=='ok' and f(r['err'])>1.5*f(x['err']) and f(r['err'])>1): print(p,m,rt,x['err'],'->',r['err'],r['status'],x['attempts'],r['attempts'])
print([ (k,r['status']) for k,r in D.items() if r['status'] in('floor','nonfinite')])
