import sys
from equal import load,curves,at
R=load(); C=curves(R,'err_rng_step')
ms=['Rodas4P','Rodas4','Rodas5P','Rodas3P','ROS3PRL2','Rosenbrock23','KenCarp3_S','KenCarp4_S','KenCarp4','TRBDF2_S','RadauIIA5','FBDF']
S=['H1_1e4_50Hz','H1_1e4_400Hz','H1_1e4_cont','H2_1e4','H3_1e4','H4_n20','H4_n100','H5_1e4']
f=lambda x:('%.2gk'%(x/1e3) if x<1e4 else '%.0fk'%(x/1e3)) if x>=1000 else '%.0f'%x
for E in (1e-3,1e-6):
    print(f'\nat error {E:g}: nf / nJ / nLU'); print('method'.ljust(13)+''.join(s.rjust(19) for s in S))
    for m in ms: print(m.ljust(13)+''.join((lambda w:(f"{f(w['nf_step'])}/{f(w['njac'])}/{f(w['nW'])}" if w else '-').rjust(19))(at(C[(s,m)],E) if (s,m) in C else None) for s in S))
print('\nattempts per tick, median/quiet, at reltol 1e-3 | 1e-6'); T=['H1_1e3_50Hz','H1_1e4_50Hz','H1_1e5_50Hz','H1_1e4_400Hz','H2_1e4','H4_n50','H5_1e4']
print('method'.ljust(13)+''.join(s.rjust(20) for s in T))
D={(r['scenario'],r['method'],round(r['reltol'],9)):r for r in R}
for m in ['BS3','DP5']+ms:
    print(m.ljust(13)+''.join(' '.join(f"{D[(s,m,t)]['spt_med']:.0f}/{D[(s,m,t)]['spt_quiet']:.0f}" if (s,m,t) in D else '-' for t in (1e-3,1e-6)).rjust(20) for s in T))
print('\nworst home scenario per method (ends error over tol)')
for m in ms+['DP5','BS3']:
    l=m.ljust(13)
    for t in (1e-3,1e-6):
        v=sorted(((r['err_rng_step'],r['scenario']) for r in R if r['method']==m and abs(r['reltol']/t-1)<1e-6 and r['scenario'][0]=='H' and r['scenario']!='HIRES'),reverse=True)[:3]
        l+=' | '+', '.join(f'{s} {e:.2g}' for e,s in v)
    print(l)
print('\nclassics at requested tolerance: nf/nJ/nLU [err ends, range-scaled]')
for m in ['BS3']+ms+['Rosenbrock32','TRBDF2','KenCarp3','ROS3P','Kvaerno5_S','QNDF']:
    l=m.ljust(13)
    for s in ('VDP_1000','ROBER','HIRES'):
        for t in (1e-3,1e-6):
            r=D.get((s,m,t)); l+=(f"{f(r['nf_step'])}/{f(r['njac'])}/{f(r['nW'])} [{r['err_rng_step']:.2g}]" if r else '-').rjust(26)
    print(l)
