# Achieved over requested, per method, over the home-domain stiff scenarios
import csv,math,statistics as st
from equal import load
R=[r for r in load() if r['scenario'][0]=='H' and r['scenario']!='HIRES' and not r['method'].endswith('_N')]
ms=[]; [ms.append(r['method']) for r in R if r['method'] not in ms]
print('median [max] over home scenarios. tick/step-end range-scaled error | sampled range-scaled | sampled pointwise (the asked metric); all over the tolerance')
print('method'.ljust(18)+''.join(f'{t} {k}'.rjust(20) for t in ('1e-3','1e-6') for k in ('ends','samples','pointwise')))
f=lambda x:'%.2g'%x
for m in ms:
    l=m.ljust(18)
    for t in (1e-3,1e-6):
        for k in ('err_rng_step','err_rng','err'):
            v=[r[k] for r in R if r['method']==m and abs(r['reltol']/t-1)<1e-6 and r[k]==r[k]]
            l+=(f(st.median(v))+f' [{f(max(v))}]' if v else '-').rjust(20)
    print(l)
