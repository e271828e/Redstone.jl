# Cost ratios to the best method at equal achieved error, geometric mean per group. usage: summary.py metric target [topN]
import sys,math
from equal import load,curves,at
metric,target=sys.argv[1],float(sys.argv[2]); top=int(sys.argv[3]) if len(sys.argv)>3 else 14
C=curves(load(),metric)
G={'H1 50Hz 1e3-1e5':['H1_1e3_50Hz','H1_1e4_50Hz','H1_1e5_50Hz'],'H1 400Hz 1e3-1e5':['H1_1e3_400Hz','H1_1e4_400Hz','H1_1e5_400Hz'],'H1 cont 1e3-1e5':['H1_1e3_cont','H1_1e4_cont','H1_1e5_cont'],
 'H2 1e4-1e5':['H2_1e4','H2_1e5'],'H3':['H3_1e3','H3_1e4','H3_1e5'],'H4 n20':['H4_n20','H4_n20_1e3'],'H4 n50':['H4_n50','H4_n50_1e3'],'H4 n100':['H4_n100','H4_n100_1e3'],'H5 1e3-1e5':['H5_1e3','H5_1e4','H5_1e5']}
ms=sorted({m for (s,m) in C if not m.endswith('_N')})
for p in (1,5,20):
    tab={m:{} for m in ms}
    for g,ss in G.items():
        for m in ms:
            v=[]
            for s in ss:
                w=at(C[(s,m)],target) if (s,m) in C else None
                v.append(math.log(w['nf_step']+p*w['njac']) if w else None)
            tab[m][g]=None if None in v else math.exp(sum(v)/len(v))
    best={g:min(tab[m][g] for m in ms if tab[m][g]) for g in G}
    def sc(m):
        x=[math.log(tab[m][g]/best[g]) if tab[m][g] else math.log(30) for g in G]; return sum(x)/len(x)
    print(f'\nerror {target:g} ({metric}), cost = nf + {p} nJ. First row: best cost. Then ratios to it.')
    print('method'.ljust(17)+''.join(g[:14].rjust(15) for g in G)+'   all'); print('best'.ljust(17)+''.join(f'{best[g]:.3g}'.rjust(15) for g in G))
    for m in sorted(ms,key=sc)[:top]+[x for x in ('BS3','DP5') ]: print(m.ljust(17)+''.join((f'{tab[m][g]/best[g]:.2f}' if tab[m][g] else '-').rjust(15) for g in G)+f'{math.exp(sc(m)):6.2f}')
