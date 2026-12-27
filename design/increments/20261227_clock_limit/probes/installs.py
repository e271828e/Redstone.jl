import sys, json, os, pathlib, statistics, subprocess, time
sys.path.insert(0,'/Users/miguel/.julia/dev/Redstone.jl-worktrees/clock_limit/design/tools/bench')
import compare
from trees import run, julia_binary, julia_env
S=pathlib.Path('/Users/miguel/.julia/dev/Redstone.jl-worktrees/clock_limit_scratch/variants')
names=sys.argv[2].split(','); rounds=int(sys.argv[1]); log=S/sys.argv[3]
subprocess.Popen(["caffeinate","-i","-w",str(os.getpid())])
julia,_=julia_binary()
C=pathlib.Path.home()/'.cache/redstone-bench/84f6c0f846-be945739fc-a9f6a239'
place={'master_tool':(C/'old',C/'depot'),'mine_tool':(C/'new',C/'depot'),'master':(S/'master',S/'depot'),'mine':(S/'mine',S/'depot')}
for n in names:
    code,out=run([julia,"--startup-file=no",f"--project={place[n][0]/'examples'}","-e","using Redstone, RedstoneExamples; print(pkgdir(Redstone))"],julia_env(place[n][1]),900)
    print(n,code,out[-120:],flush=True)
    assert code==0
compare.refuse_a_busy_machine()
subprocess.run(["pmset","displaysleepnow"]); time.sleep(20)
t0=time.time()
for r in range(rounds):
    shift=names[r//2%len(names):]+names[:r//2%len(names)]
    for n in (shift if r%2==0 else shift[::-1]):
        load=os.getloadavg()[0]
        code,out=run([julia,"-t","1","--startup-file=no",f"--project={place[n][0]/'examples'}",str(compare.HERE/'frame.jl'),"25"],julia_env(place[n][1]),300)
        data=[l.split()[1:] for l in out.splitlines() if l.startswith("DATA ")]
        assert code==0 and data, out
        open(log,'a').write(json.dumps(dict(round=r,tree=n,load=load,data=data))+"\n")
subprocess.run(["caffeinate","-u","-t","2"])
print("minutes",(time.time()-t0)/60)
recs=[json.loads(l) for l in open(log)]
for row in [d[0] for d in recs[0]['data'] if d[1]=='ns']:
    v={n:[float(x) for q in recs if q['tree']==n for a,m,x in q['data'] if a==row and m=='ns'] for n in names}
    print(row.ljust(11),"  ".join(f"{n} {statistics.median(v[n]):.0f}{'*' if compare.differs(v['mine'],v[n]) else ''}" for n in names))
    if row=='types_300':
        for n in names: print("   ",n,sorted(round(x) for x in v[n]))
print("load",min(q['load'] for q in recs),max(q['load'] for q in recs))

v={n:[float(x) for q in recs if q['tree']==n for a,m,x in q['data'] if a=='types_300' and m=='ns'] for n in names}
for a,b in (('master_tool','master'),('mine_tool','mine'),('master_tool','mine_tool'),('master','mine')): print(a,b,statistics.median(v[b])-statistics.median(v[a]),compare.differs(v[a],v[b]))
