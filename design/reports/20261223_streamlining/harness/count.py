import sys,glob,re,os
root=sys.argv[1];tot=0
for f in sorted(glob.glob(root+'/**/*.jl',recursive=True)):
    ind=False;k=0
    for l in open(f):
        s=l.strip();n=l.count('"""')
        if ind: ind = ind ^ (n%2==1)
        elif n: ind=(n%2==1)
        elif not s or s.startswith('#') or re.match(r'^"[^"].*"$',s): pass
        else: k+=1
    tot+=k; print(f"{os.path.relpath(f,root):34}{k:6}")
print('total',tot)
