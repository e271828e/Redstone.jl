# same_folder_types_300.py <same_folder.jsonl>: the chance on `types_300` over more shuffles, with and without `s09`.
import json,math,random,sys
rng=random.Random(5); R=[json.loads(l) for l in open(sys.argv[1])]
v={(q["round"],q["install"]):math.log(float(x)) for q in R for a,m,x in q["data"] if (a,m)==("types_300","ns")}
def p(names,N):
    y=[[v[r,x] for x in names] for r in range(4)]; ss=lambda y:sum(sum(c)**2 for c in zip(*y)); t=ss(y)
    return sum(ss([rng.sample(q,len(q)) for q in y])>=t-1e-12 for _ in range(N))/N
names=sorted({x for _,x in v}); print("all 16, 300000 shuffles",p(names,300000)); print("without s09, 50000",p([x for x in names if x!="s09"],50000))
