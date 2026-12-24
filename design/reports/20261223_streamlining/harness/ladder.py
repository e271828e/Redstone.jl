# ladder.py <metric,...> <tree> ... : per scenario and metric, each tree's minimum over the ladder's repeats and its ratio to the first
import sys,glob,collections
metrics=sys.argv[1].split(','); trees=sys.argv[2:]
v=collections.defaultdict(list); keys=[]
for t in trees:
    for f in sorted(glob.glob(f'results/ladder/{t}.[0-9]*.txt.raw')):
        for l in open(f):
            s,m,k,x=l.split()[:4]
            if (s,m,k) not in keys: keys.append((s,m,k))
            v[t,s,m,k].append(x)
print(f'{"":36}'+''.join(f'{t:>15}' for t in trees))
for k in keys:
    if k[2] not in metrics and not (k[2].startswith('hash') and 'hash' in metrics): continue
    row=f'{k[0]:9}{k[1]:5}{k[2]:22}'
    b=None
    for t in trees:
        xs=v.get((t,)+k)
        if not xs: row+=f'{"-":>15}'; continue
        if k[2].startswith('hash'):
            b=b or xs[0]; row+=f'{"same" if set(xs)=={b} else "DIFFERS":>15}'
        else:
            x=min(map(float,xs)); b=b or x; row+=f'{x:>9.4g} x{x/b:<4.2f}'
    print(row)
