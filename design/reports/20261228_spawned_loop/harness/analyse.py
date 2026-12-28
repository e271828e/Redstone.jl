# analyse.py <campaign.txt>: a line a row, then the pairs of runs between the rows compared.
import re, collections, statistics as st, sys
R=collections.defaultdict(dict)
for l in open(sys.argv[1]):
    if not l.startswith("RESULT") or "others=0/0 " not in l: continue
    d=dict(kv.split("=",1) for kv in l.split() if "=" in kv); R[(d["where"],d["root"],d["lead"],int(d["load"]))][int(d["rep"])]=d
sh=lambda d:100*int(d["late200"])/int(d["steps"])
print("| loop | root | lead | busy | runs | late % median | each run | worst ms, median (max) | over 1 ms | runs that forgave debt, s | overruns | oversleeps/waits | slow cores % | usual priority % | boundaries seen % |\n|"+"---|"*15)
for k in sorted(R,key=lambda k:(k[1],k[2],k[3],["root","default","sticky","int1","int2"].index(k[0]))):
    v=[R[k][i] for i in sorted(R[k])]; f=lambda n:[float(d[n]) for d in v]
    s=[sh(d) for d in v]; n=sum(f("steps"))
    p31=[100*sum(int(b) for a,b in (x.split("x") for x in d["prio"].split(",")) if a=="31")/int(d["steps"]) for d in v]
    seen=[100*sum(map(int,d["seen"].split("/")))/2/int(d["steps"]) for d in v]
    print(f"| {k[0]} | {k[1]} | {k[2]} | {k[3]} | {len(v)} | {st.median(s):.2f} | {' '.join(f'{x:.2f}' for x in s)} | {st.median(f('late_max')):.2f} ({max(f('late_max')):.1f}) | {sum(f('late1ms')):.0f} | {sum(x>0 for x in f('reanchors'))}, {sum(f('forgiven_s')):.2f} | {sum(f('overruns')):.0f} | {sum(f('oversleeps')):.0f}/{sum(f('waits')):.0f} | {st.median(f('slow_core_pct')):.0f} | {st.median(p31):.0f} | {st.median(seen):.0f} |")
def cmp(a,b):
    A=[sh(d) for d in R[a].values()]; B=[sh(d) for d in R[b].values()]
    lo=sum((x<y)+.5*(x==y) for x in A for y in B); return lo,len(A)*len(B)
print("\npairs in which the first has the smaller share, ties counted half")
def show(a,b): lo,n=cmp(a,b); print(a,"vs",b,f"{lo:g}/{n}", "FIRST" if n-lo<=2 else "SECOND" if lo<=2 else "-")
for r in ("idle","busy"):
    for n in (0,3,6): show(("default",r,"0",n),("int2",r,"0",n))
for l in ("0","0.01"):
    for n in (0,3,6):
        for w in ("default","int1","int2"): show(("root","idle",l,n),(w,"idle",l,n))
for n in (0,3,6): show(("sticky","idle","0",n),("default","idle","0",n)); show(("default","idle","0.01",n),("default","idle","0",n)); show(("default","idle","0.01",n),("int2","idle","0.01",n)); show(("default","idle","0",n),("default","busy","0",n)); show(("int2","idle","0",n),("int2","busy","0",n))
for a,b in [(("sticky","idle","0",6),(w,"idle","0",6)) for w in ("root","int1","int2")]+[(("int2","idle","0.01",n),("int2","idle","0",n)) for n in (3,6)]+[(("root","idle","0.01",6),("root","idle","0",6))]: show(a,b)
