# without_first_round.py <runs.jsonl>: the test again without its first round.
import json, math, random, statistics as st, sys
R=[json.loads(l) for l in open(sys.argv[1])]; rng=random.Random(7)
print("load per run:", *[f"{q['load']:.1f}" for q in R])
names=sorted({q["install"] for q in R}); n=len(names)
v={(q["round"],q["install"],a):100*math.log(float(x)) for q in R for a,m,x in q["data"] if m=="ns"}
rows=[a for a,m,x in R[0]["data"] if m=="ns"]
def fit(rounds,row,N=20000):
    y=[[v[r,x,row] for x in names] for r in rounds]; y=[[a-st.mean(q) for a in q] for q in y]; k=len(rounds)
    ss=lambda y: sum((sum(c)/k)**2 for c in zip(*y)); s=ss(y); m=[sum(c)/k for c in zip(*y)]
    mse=sum((a-m[i])**2 for q in y for i,a in enumerate(q))/((n-1)*(k-1)); msa=k*s/(n-1)
    p=(1+sum(ss([rng.sample(q,n) for q in y])>=s-1e-9 for _ in range(N)))/(N+1)
    return mse**.5,(max(msa-mse,0)/k)**.5,p
print(f"{'row':<12}{'all: run, install, chance':>30}{'without round 0':>30}   round medians against round 0, %")
for row in rows:
    a,b=fit((0,1,2),row),fit((1,2),row); md=[st.median(v[r,x,row] for x in names) for r in range(3)]
    print(f"{row:<12}"+"".join(f"{q[0]:>13.2f}{q[1]:>7.2f}{q[2]:>10.4f}" for q in (a,b)),"  ",*[f"{d-md[0]:+.1f}" for d in md[1:]])
print("types_300 by install:")
for x in names: print(x,*[round(math.exp(v[r,x,"types_300"]/100)) for r in range(3)])
