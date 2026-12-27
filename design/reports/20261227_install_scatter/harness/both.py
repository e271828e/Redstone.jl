# both.py: the test and the repeat together, from ../results.
import json, math, pathlib, random, statistics as st, sys, itertools
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[3] / "tools/bench"))
from compare import differs
S=str(pathlib.Path(__file__).resolve().parents[1] / "results") + "/"; rng=random.Random(3)
A,B=[[json.loads(l) for l in open(S+f)] for f in ("runs.jsonl","repeat.jsonl")]
print("repeat load:",*[f"{q['load']:.1f}" for q in B])
v={(s,q["round"],q["install"],a):float(x) for s,R in enumerate((A,B)) for q in R for a,m,x in q["data"] if m=="ns"}
rows=[a for a,m,x in A[0]["data"] if m=="ns"]; names=sorted({q["install"] for q in A})
def corr(x,y):
    a,b=st.mean(x),st.mean(y); d=math.sqrt(sum((i-a)**2 for i in x)*sum((j-b)**2 for j in y)); return sum((i-a)*(j-b) for i,j in zip(x,y))/d
def rank(x):
    o=sorted(x); return [o.index(a) for a in x]
print(f"{'row':<12}{'corr of install medians, test vs repeat':>40}{'chance':>9}{'run sd':>8}{'inst sd':>8}{'chance, 6 rounds':>18}{'pairs of installs marked by the tool, 6 runs each':>52}")
est={}
for row in rows:
    med=[[st.median(v[s,r,x,row] for r in range(3)) for x in names] for s in (0,1)]
    a,b=rank(med[0]),rank(med[1]); c=corr(a,b); N=20000
    p=(1+sum(corr(a,rng.sample(b,16))>=c-1e-9 for _ in range(N)))/(N+1)
    y=[[100*math.log(v[s,r,x,row]) for x in names] for s in (0,1) for r in range(3)]; y=[[z-st.mean(q) for z in q] for q in y]
    ss=lambda y: sum((sum(c)/6)**2 for c in zip(*y)); t=ss(y); m=[sum(c)/6 for c in zip(*y)]
    mse=sum((z-m[i])**2 for q in y for i,z in enumerate(q))/75; msa=6*t/15
    p6=(1+sum(ss([rng.sample(q,16) for q in y])>=t-1e-9 for _ in range(N)))/(N+1)
    est[row]=(mse**.5,(max(msa-mse,0)/6)**.5)
    runs={x:[v[s,r,x,row] for s in (0,1) for r in range(3)] for x in names}
    k=sum(differs(runs[a],runs[b]) for a,b in itertools.combinations(names,2))
    print(f"{row:<12}{c:>40.2f}{p:>9.4f}{est[row][0]:>8.2f}{est[row][1]:>8.2f}{p6:>18.4f}{k:>40} of 120")
print("types_300, medians by install, test and repeat")
for i,x in enumerate(names): print(x,*[round(st.median(v[s,r,x,"types_300"] for r in range(3))) for s in (0,1)], "  aircraft",*[round(st.median(v[s,r,x,"aircraft"] for r in range(3)),1) for s in (0,1)])
# resample the real installs: a side is n installs, k runs each, none reused across sides
def side(xs,row,k,loss): return [st.median(rng.sample([v[s,r,x,row] for s in (0,1) for r in range(3)],k))*(1+loss/100) for x in xs]
print("share marked with real installs drawn at random, 8 a side, 1 run each / 2 runs each, by true loss 0 3 5 8 %")
for row in rows:
    o=[]
    for k in (1,2):
        for loss in (0,3,5,8):
            h=0
            for _ in range(2000):
                p=rng.sample(names,16); h+=differs(side(p[:8],row,k,0),side(p[8:],row,k,loss))
            o.append(f"{h/20:6.1f}")
    print(f"{row:<12}"," ".join(o[:4])," | "," ".join(o[4:]))

print("types_300 in the repeat alone, 400000 shuffles")
y=[[math.log(v[1,r,x,"types_300"]) for x in names] for r in range(3)]
t=sum(sum(c)**2 for c in zip(*y)); k=sum(sum(sum(c)**2 for c in zip(*[rng.sample(q,16) for q in y]))>=t-1e-12 for _ in range(400000)); print(k/400000, "bar", 1/400)
for x in names: print(x,[round(v[1,r,x,"types_300"]) for r in range(3)])
