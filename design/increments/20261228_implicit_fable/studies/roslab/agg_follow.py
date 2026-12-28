import csv,sys,statistics as st,collections
R=list(csv.DictReader(open('followup.csv')))
f=float; I=lambda r,k:int(r[k])
def part(p): return [r for r in R if r['part']==p]
def keep():
    D={(r['problem'],r['rtol'],r['variant']):r for r in part('6-keep')}
    for rt in ('0.001','1.0e-6'):
        out=[];eq=0
        for (p,t,v),r in D.items():
            if t!=rt or v!='kept': continue
            q=D[(p,t,'per_attempt')]; n=I(r,'n'); c=lambda r:I(r,'nf')+n*I(r,'njac'); out.append((1-c(r)/c(q),p)); eq+=r['err']==q['err']
        out.sort(); print('keep',rt,'saved share: median %.3f'%st.median(o[0] for o in out),'range',[(round(a,3),b) for a,b in (out[0],out[-3],out[-2],out[-1])],'identical errors',eq,'of',len(out))
def budget():
    B=part('4-budget'); M=['ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P','ode23s']
    D={(r['problem'],r['method'],r['variant']):r for r in B}
    P=[];[P.append(r['problem']) for r in B if r['problem'] not in P]
    tick={r['problem'] for r in B if r['variant'].startswith('hmax=tick')}
    V=[];[V.append(r['variant'].split(';')[1]) for r in B if r['variant'].split(';')[1] not in V]
    for h in ('tick','1s','10s'):
        print('hmax =',h,': per method  steps at the floor after a rejection / budgets spent [runs with either] | attempts and error against no floor and no budget, medians over the runs with either under the default, worst error ratio')
        for v in V:
            if v=="free": continue
            s=f'  {v:18s}'
            for m in M:
                a=b=n=0;w=[];e=[];bad=0
                for p in P:
                    r=D.get((p,m,f'hmax={h};{v}')); d=D.get((p,m,f'hmax={h};default')); x=D.get((p,m,f'hmax={h};free'))
                    if not r: continue
                    a+=I(r,'floor_rej'); b+=I(r,'floor_budget'); n+=I(r,'floor_rej')+I(r,'floor_budget')>0
                    if r['status']!='ok': bad+=1; continue
                    if x['status']=='ok' and I(d,'floor_rej')+I(d,'floor_budget')>0: w.append(I(r,'attempts')/I(x,'attempts')); e.append(f(r['err'])/max(1e-2,f(x['err'])))
                s+=f" | {m[:8]:8s} {a:4d}/{b:4d} [{n:2d}] "+(f"{st.median(w):.2f} {st.median(e):.2g} ({max(e):.2g})" if w else '-')+(f" !{bad}" if bad else '')
            print(s)
    print('default, by problem (floor/budget, attempts, err vs free err)')
    for h in ('tick','1s','10s'):
        for p in P:
            o=[]
            for m in M:
                r=D.get((p,m,f'hmax={h};default'))
                if r and I(r,'floor_rej')+I(r,'floor_budget')>0:
                    x=D[(p,m,f'hmax={h};free')]; o.append(f"{m}:{r['floor_rej']}/{r['floor_budget']} of {r['acc']} steps, err {x['err']}->{r['err']}")
            if o: print(' ',h,p,'; '.join(o))
if __name__=='__main__':
    for a in sys.argv[1:]: globals()[a]()
