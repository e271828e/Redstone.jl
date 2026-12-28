# Best explicit against best one-step stiff method at equal achieved error, per scenario.
import sys,math,csv
from equal import load,curves,at
C=curves(load(),'err_rng_step')
rk={}
for r in csv.DictReader(open('rk4.csv')):
    if r['nf']: rk[(r['scenario'],r['criterion'])]=float(r['nf'])
EX=['BS3','DP5','Tsit5']; ST=['Rosenbrock23','Rodas3','Rodas3P','Rodas23W','ROS3PRL2','ROS34PW2_J1','ROS34PRw_J1','Rodas4','Rodas4P','Rodas5P','TRBDF2_S','Kvaerno3_S','KenCarp3','KenCarp3_S','KenCarp4','KenCarp4_S','Kvaerno4_S','Kvaerno5_S','ESDIRK54I8L2SA_S','RadauIIA5','TRBDF2','Kvaerno3','Kvaerno4','Kvaerno5']
S=[('H1_30_50Hz',30,.02),('H1_1e2_50Hz',1e2,.02),('H1_1e3_50Hz',1e3,.02),('H1_1e4_50Hz',1e4,.02),('H1_1e5_50Hz',1e5,.02),
('H1_1e2_400Hz',1e2,.0025),('H1_1e3_400Hz',1e3,.0025),('H1_1e4_400Hz',1e4,.0025),('H1_1e5_400Hz',1e5,.0025),
('H1_1e2_cont',1e2,0),('H1_1e3_cont',1e3,0),('H1_1e4_cont',1e4,0),('H2_1e3',1e3,.001),('H2_1e4',1e4,.001),('H2_1e5',1e5,.001),
('H4_n20_1e3',1e3,.02),('H4_n20',1e4,.02),('H4_n100_1e3',1e3,.02),('H4_n100',1e4,.02),('H5_1e2',1e2,.01),('H5_1e3',1e3,.01),('H5_1e4',1e4,.01),('H5_1e5',1e5,.01),('H3_1e3',1e3,0),('H3_1e4',1e4,0),('H3_1e5',1e5,0)]
for E,tag in ((1e-3,'tol1e-3'),(1e-6,'tol1e-6')):
    print(f'\nerror {E:g}: nf of the best adaptive explicit, of RK4 at its largest passing step; best stiff cost nf+p nJ and the ratio adaptive-explicit/stiff')
    print('scenario'.ljust(14)+'wf*Ts'.rjust(7)+'explicit'.rjust(16)+'RK4'.rjust(10)+''.join(f'p={p}'.rjust(32) for p in (1,5,20)))
    for s,wf,Ts in S:
        x=[(at(C[(s,m)],E)['nf_step'],m) for m in EX if (s,m) in C and at(C[(s,m)],E)]
        x=min(x) if x else (float('nan'),'-'); l=s.ljust(14)+(f'{wf*Ts:g}' if Ts else 'none').rjust(7)+f'{x[0]:.3g} {x[1]}'.rjust(16)+f"{rk.get((s,tag),float('nan')):.3g}".rjust(10)
        for p in (1,5,20):
            y=[]
            for m in ST:
                w=at(C[(s,m)],E) if (s,m) in C else None
                if w: y.append((w['nf_step']+p*w['njac'],m))
            y=min(y) if y else (float('nan'),'-'); l+=f'{y[0]:.3g} {y[1]} {x[0]/y[0]:.2f}'.rjust(32)
        print(l)
# kick probe
K=list(csv.DictReader(open('kick.csv')))
print('\nkick probe: nf per tick of the best explicit (BS3, DP5) over the best stiff cost (err/tol at ticks <= 2 required)')
for rt in ('0.001','1e-06'):
    for k in ('1','10','100','1000'):
        l=f'reltol {rt} K/reltol {k}'.ljust(30)
        for wT in ('1','3','10','30','100','1000'):
            q=[r for r in K if r['reltol']==rt and r['K_over_tol']==k and r['wfTs']==wT and float(r['err_rng_tick'])<=2]
            ex=[float(r['nf_per_tick']) for r in q if r['family']=='explicit']; o=[]
            for p in (1,5,20):
                st=[(float(r['nf_per_tick'])+p*float(r['njac_per_tick']),r['method']) for r in q if r['family'] in('rosenbrock','rosenbrock-W','sdirk','firk')]
                o.append(f'{min(ex)/min(st)[0]:.1f}' if ex and st else '-')
            l+=f' | wT={wT}: '+'/'.join(o)
        print(l)
