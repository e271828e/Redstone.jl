# Sums a --trace-compile-timing file by the outermost Redstone function each line names.
import re,sys,collections
for f in sys.argv[1:]:
    t=collections.Counter(); n=collections.Counter(); tot=0
    for l in open(f):
        m=re.match(r"#=\s+([\d.]+) ms =# precompile\(Tuple\{(.*)",l)
        if not m: continue
        ms=float(m[1]); s=m[2]; tot+=ms
        k=re.match(r'typeof\(([\w.!⁺]+)\)',s); c=re.search(r'Redstone\.var"([^"]+)"',s[:260])
        key=k[1] if k and k[1].startswith("Redstone") else ("closure "+re.sub(r'\d+','',c[1]) if c else (k[1] if k else s[:40]))
        t[key]+=ms; n[key]+=1
    print("==",f,round(tot)); 
    for k,v in t.most_common(28): print(f"  {v:8.0f} ms {n[k]:5d}  {k}")
