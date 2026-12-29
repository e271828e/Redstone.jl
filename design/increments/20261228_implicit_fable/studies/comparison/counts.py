# From a_breakeven.out: evaluations a tick by count, and the time of one attempt, whose spread shows a disturbed run.
# A Jacobian pass (8 states) is priced at 2.5 and 5.7 evaluations. The factorization and the solves are left out.
import re, math, collections
rows=collections.OrderedDict(); cur=None
for l in open('a_breakeven.out'):
    m=re.match(r'T=(\S+) n=(\d+) λ=(\S+) λT=(\S+)',l)
    if m: cur=(float(m[1]),int(m[2]),float(m[4])); rows[cur]={}; continue
    m=re.match(r'\s+(.+?)\s+([\d.]+) \((\S+)\) \[\s*([\d.]+)\]',l)
    if m and cur: rows[cur][m[1]]=(float(m[2]),float(m[4]))
per=collections.defaultdict(list)
for (T,n,lt),r in rows.items():
    for k,(us,a) in r.items(): per[(k,n)].append(us*T/a)
print('time of one attempt, µs, least and most over the rows')
for k,v in per.items(): print(f'{k[0]:15s} n={k[1]:3d} {min(v):7.3f} {max(v):7.3f}')
print('evaluations a tick, 10 ms ticks')
for (T,n,lt),r in rows.items():
    if T!=0.01: continue
    p=math.ceil(n/8); c=lambda q:9+q*p
    ex=lambda k: f'{4*r[k][1]:7.0f}' if k in r else '      -'
    f=lambda k: f'{r[k][1]*c(2.5):6.0f} to {r[k][1]*c(5.7):6.0f}'
    print(f'n={n:3d} λT={lt:7.0f} RK4 {ex("RK4")} BS3 {ex("BS3")} | Rodas5P {f("Rodas5P")} | at 1e-6 {f("Rodas5P 1e-6")} | fixed {f("fixed Rodas5P")}')
