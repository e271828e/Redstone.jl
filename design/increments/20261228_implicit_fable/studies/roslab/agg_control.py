import csv,sys,statistics as st
R=list(csv.DictReader(open(sys.argv[1])))
V=[];[V.append(r['variant']) for r in R if r['variant'] not in V]
M=[];[M.append(r['method']) for r in R if r['method'] not in M]
P=[];[P.append(r['problem']) for r in R if r['problem'] not in P]
D={(r['problem'],r['method'],float(r['rtol']),r['variant']):r for r in R}
# cost: evaluations + the Jacobian at 6 evaluations + nothing for the factorization; attempts and rejections beside it
for rt in (1e-3,1e-6):
  print('rtol',rt,': median over problems of attempts against PI / rejected share / evaluations against PI / error against PI (max)')
  print(' '*14,*[m.rjust(27) for m in M])
  for v in V:
    s=f'{v:14s}'
    for m in M:
      a=[];rj=[];nf=[];e=[]
      for p in P:
        r=D[(p,m,rt,v)];x=D[(p,m,rt,'PI')]
        if r['status']!='ok' or x['status']!='ok': continue
        a.append(int(r['attempts'])/int(x['attempts']));rj.append(int(r['rej'])/int(r['attempts']));nf.append(int(r['nf'])/int(x['nf']));e.append(float(r['err'])/max(1e-3,float(x['err'])))
      s+=(f"{st.median(a):.2f} {st.median(rj):.2f} {st.median(nf):.2f} {st.median(e):.2f}({max(e):.1f})" if a else '-').rjust(28)
    print(s)
