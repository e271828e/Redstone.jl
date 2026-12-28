# Whole cost at equal achieved error, priced with the measured f!, J, LU (own) and solve of lu_cost.txt, in ms.
# "heavy" multiplies f! and J by 20, as for a framework model whose f! is far dearer than these bare loops.
from equal import load,curves,at
T={'H1_1e4_50Hz':(4.3,90,68,52),'H5_1e4':(8.9,68,48,40),'H4_n20':(18.8,794,567,240),'H4_n50':(42,4661,6079,688),'H4_n100':(115.1,19021,34292,1648)}
C=curves(load(),'err_rng_step')
M=['BS3','DP5','Tsit5','Rodas3P','Rodas4','Rodas4P','Rodas5P','ROS34PW2_J1','TRBDF2','TRBDF2_S','KenCarp3','KenCarp3_S','KenCarp4','KenCarp4_S','Kvaerno4_S','Kvaerno5_S','ESDIRK54I8L2SA_S','RadauIIA5','QNDF','FBDF']
for E in (1e-3,1e-6):
    print(f'\nerror {E:g}: ms, light | heavy (x20 f! and J)'); print('method'.ljust(18)+''.join(s.rjust(18) for s in T))
    for m in M:
        l=m.ljust(18)
        for s,(f,j,lu,so) in T.items():
            w=at(C[(s,m)],E) if (s,m) in C else None
            if not w: l+='-'.rjust(18); continue
            a,b=(5,2.5) if m=='RadauIIA5' else (1,1)
            la=w['nW']*lu*a+w['nsolve']*so*b
            l+=f"{(w['nf_step']*f+w['njac']*j+la)/1e6:.3g} | {(20*(w['nf_step']*f+w['njac']*j)+la)/1e6:.3g}".rjust(18)
        print(l)
