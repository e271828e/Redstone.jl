import csv
R=list(csv.DictReader(open('dense.csv')))
P=['kickprobe','kickprobe_1e5','servo','satloop','H1_1e4_50Hz','H2_1e4','H5_1e4','modes']
M=[]; [M.append(r['method']) for r in R if r['method'] not in M]
f=lambda r,k: float(r[k])
for rt in (1e-3,1e-6):
  print('rtol',rt,' overshoot of a fast state on the step after a tick: worst ratio to the kick / worst in tolerances ; worst interior error in tolerances (after tick ; other steps)')
  for m in M:
    s=f'{m:10s}'
    for k in ('hermite','quad','own'):
      q=[r for r in R if r['method']==m and r['interp']==k and f(r,'rtol')==rt and r['problem'] in P]
      if q: s+=f"| {k[:4]} {max(f(r,'overshoot_max') for r in q):6.2f} /{max(f(r,'over_tol_max') for r in q):7.1f} ; {max(f(r,'err_tol_max') for r in q):7.1f} ;{max(f(r,'other_err_max') for r in q):7.1f} "
    print(s)
print('rejections per tick, by problem, rtol 1e-3 and 1e-6')
print(' '*10,*[f'{p[:13]:>14s}' for p in P])
for m in M:
  s=f'{m:10s}'
  for p in P:
    q=[next((r for r in R if r['method']==m and r['problem']==p and f(r,'rtol')==rt and r['interp']=='hermite'),None) for rt in (1e-3,1e-6)]
    s+='  '+'/'.join(f"{f(r,'rej_after_tick')/f(r,'ticks'):5.2f}" if r else '    -' for r in q).rjust(13)
  print(s)
