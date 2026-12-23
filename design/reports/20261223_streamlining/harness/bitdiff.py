import sys
def rd(f):
    d={}
    for l in open(f):
        p=[x.strip() for x in l.split(' | ')]; assert (p[0],p[1]) not in d,(p); d[p[0],p[1]]=p[2:]
    return d
a,b=rd(sys.argv[1]),rd(sys.argv[2])
both=[k for k in a if k in b]; bad=[k for k in both if a[k]!=b[k]]
print(f'{sys.argv[1]}: {len(set(k[0] for k in both))} runs, {len(both)} digests in both, {len(bad)} differ, {len(a)-len(both)} only in the first, {len(b)-len(both)} only in the second; boundaries {sum(int(v[1]) for k,v in a.items() if k[1]=="grid")}')
for k in bad[:25]: print('  differs',k,a[k],b[k])
oa=sorted({k[1] for k in a if k not in b}); ob=sorted({k[1] for k in b if k not in a}); print('  first only',oa[:12]); print('  second only',ob[:12])
