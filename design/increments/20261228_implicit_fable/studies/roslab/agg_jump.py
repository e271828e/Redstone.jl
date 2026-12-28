import csv,statistics as st,os
R=list(csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))))
M=('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P')
for part in('2-jumpguard','2-jumpguard20'):
    D={(r['problem'],r['method'],r['rtol'],r['variant']):r for r in R if r['part']==part}
    P=sorted({k[0] for k in D})
    for rt in('0.001','1.0e-6'):
        if part=='2-jumpguard':
            for p in P: print(p,rt,' '.join(f"{m}: {D[(p,m,rt,'fd')]['attempts']}/{float(D[(p,m,rt,'fd')]['err']):.3g} -> {D[(p,m,rt,'fdjump')]['attempts']}/{float(D[(p,m,rt,'fdjump')]['err']):.3g};" for m in M))
        else:
            for m in M:
                a=[];e=[];x=[]
                for p in P:
                    q,r=D[(p,m,rt,'fd')],D[(p,m,rt,'fdjump')]
                    if q['status']!='ok' or r['status']!='ok': continue
                    n=int(q['n']); a.append((int(r['attempts'])/int(q['attempts']),p)); e.append((float(r['err'])/max(.01,float(q['err'])),p,q['err'],r['err'])); x.append((((int(r['nf'])+n*int(r['njac']))/(int(q['nf'])+n*int(q['njac']))),p))
                print(part,rt,m,'attempts worst %.3g %s'%max(a),'err worst',max(e),'evals med %.3f worst %.3f %s'%(st.median(z[0] for z in x),*max(x)))
