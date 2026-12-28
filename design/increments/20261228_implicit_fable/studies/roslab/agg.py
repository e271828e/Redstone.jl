import csv,sys,statistics as st,math
R=list(csv.DictReader(open('results.csv')))
M=[];P=[]
for r in R:
    if r['method'] not in M: M.append(r['method'])
D={(r['problem'],r['method'],float(r['rtol']),r['variant']):r for r in R}
PO=['vdp','robertson','hires','prothero','tracker','servo','servo_forced','satloop','modes','rod40','H1_1e3_50Hz','H1_1e4_50Hz','H1_1e4_400Hz','H1_1e4_cont','H2_1e4','H3_1e4','H4_n20','H4_n50','H4_n100','H5_1e4']
f=float
med=lambda v: st.median(v) if v else float('nan')
def g(x): return f"{x:.2g}" if x<1e4 else f"{x:.0e}"
def exact():
  for rt in (1e-3,1e-6):
    print('EXACT J, rtol',rt,': acc+rej (rej) err'); print(' '*10,*[p[:11].rjust(16) for p in PO])
    for m in M:
      s=f'{m:10s}'
      for p in PO:
        r=D.get((p,m,rt,'exact'))
        s+=(f"{int(r['attempts'])}({r['rej']}) {g(f(r['err'])) if r['status']=='ok' else r['status'][:5]}").rjust(17) if r else '-'.rjust(17)
      print(s)
def variant(v):
  # per method: over problems, median and max attempt ratio, median and max error ratio, fails, silent
  print(f'VARIANT {v}: attempts ratio med/max | error ratio med/max | not finished | silent (ok, err>10 and >5x exact)')
  for rt in (1e-3,1e-6):
    print(' rtol',rt)
    for m in M:
      a=[];e=[];bad=[];sil=[];n=0
      for p in PO:
        r=D.get((p,m,rt,v)); x=D.get((p,m,rt,'exact'))
        if not r or x['status']!='ok': continue
        n+=1
        if r['status']!='ok': bad.append(p+':'+r['status'][:5]); continue
        a.append(f(r['attempts'])/f(x['attempts'])); er=f(r['err'])/max(f(x['err']),1e-3); e.append(er)
        if f(r['err'])>10 and er>5: sil.append(f"{p}:{g(f(r['err']))}")
      if a: print(f"  {m:10s} n={n:2d} att {med(a):6.2f}/{max(a):7.1f} | err {med(e):6.2f}/{g(max(e)):>7s} | {' '.join(bad)} | {' '.join(sil)}")
      else: print(f"  {m:10s} n={n:2d} | {' '.join(bad)}")
if __name__=='__main__':
  for v in sys.argv[1:]:
    exact() if v=='exact' else variant(v)
