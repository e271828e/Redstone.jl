# Kept for its list of edits, with mutate_review.py, whose list it reads. Both ran in scratch folders since cleared.
# reverts one fix at a time on a copy of the worktree. mutate.py check | test <names> | matrix <names>
import subprocess, shutil, os, sys, re, time
from concurrent.futures import ThreadPoolExecutor
W='../Redstone.jl-worktrees'; R=W+'/precompile-fix'; N=os.environ.get('BASE',W+'/precompile')
src=open(W+'/precompile-review/mutate.py').read().split("def make")[0]
ns={}; exec(src,ns); OM, OH = ns['M'], ns['hunks']     # the reviewer's names and hunks, of 46ed91e1
def T(file,new,old): return (file,new,old)
def parse(diff):
    H={};n=0;f=None
    for l in diff.split('\n'):
        if l.startswith('+++ '): f=l[6:]
        elif l.startswith(('--- ','diff ','index ')): pass
        elif l.startswith('@@'):
            n+=1; m=re.match(r'@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@',l); H[n]=[f,int(m[3]),int(m[4] or 1),[],[]]
        elif l.startswith('-') and n: H[n][3].append(l[1:])
        elif l.startswith('+') and n: H[n][4].append(l[1:])
    return H
hunks=parse(subprocess.run(['git','-C',N,'diff','-U0','704ddb74','--','src'],capture_output=True,text=True).stdout)
def same(h):
    f,_,_,old,new=OH[h]
    return [k for k,v in hunks.items() if v[0]==f and v[3]==old and v[4]==new]
GONE=['transparent','defined_names','realize','realize_A','realize_B','scope_rows','bound_marks','matrix_empty','matrix_columns','point_columns','frames_to','deployment_kw','dense','stage_layout','sugg_method','sugg_string','sugg_dense']
SP='invokelatest(sprint, print, value)::String'
M={
'range_text':[T('deployment.jl','$('+SP+')','$value')],
'refuse_step':[T('sim.jl','"spelling — got ") * '+SP+' * " (§12.6)"))','"spelling — got ") * "$value (§12.6)"))')],
'typespell':[T('diagnostics.jl','join(String[p isa Type ? _typespell(p) : invokelatest(sprint, print, p)::String for p in type.parameters], ", ")','join((p isa Type ? _typespell(p) : string(p) for p in type.parameters), ", ")')],
'method_invoke':[T('roster.jl','invokelatest(which, fn, Tuple{types...})::Method','which(fn, Tuple{types...})')],
'accepts':[T('leaves.jl','(P::DataType).parameters, (V::DataType).parameters','P.parameters, V.parameters')],
'accepts_whole':'hunk:leaves.jl:declared_parameters',
'name_column':'hunk:show.jl:_name_column(header::String, name_list) =',
'name_column_vcat':[T('show.jl','pushfirst!(String[String(name) for name in name_list], header)','[header; String[String(name) for name in name_list]]')],
'array_dims':[T('leaves.jl','invokelatest(size, P)::Dims','size(P)')],
'string_deployment':[T('deployment.jl',SP,'invokelatest(string, value)::String')],
'string_sim':[T('sim.jl',SP,'invokelatest(string, value)::String')],
'method_error':[T('roster.jl','invokelatest(which, fn, Tuple{types...})::Method','which(Tuple{typeof(fn),types...})')],
}
missing=[]
for k,v in list(M.items()):
    if isinstance(v,str):
        _,f,t=v.split(':',2); hit=[h for h,x in hunks.items() if x[0]=='src/'+f and any(t in l for l in x[4])]; assert len(hit)==1,(k,hit); M[k]=hit
for k,v in OM.items():
    if k in GONE or k in M: continue
    out=[]
    for x in v:
        if isinstance(x,int):
            h=same(x)
            if len(h)!=1: missing.append((k,x,h,OH[x][0],OH[x][4][:2])); continue
            out+=h
        else: out.append(x)
    M[k]=out
def make(name):
    d=R+'/mutants/'+os.environ.get("TAG","")+name; shutil.rmtree(d,ignore_errors=True); os.makedirs(d)
    for x in ('src','ext','test','examples','docs'): shutil.copytree(f'{N}/{x}',f'{d}/{x}',ignore=shutil.ignore_patterns('build','node_modules'))
    for x in ('Project.toml','Manifest.toml'): shutil.copy(f'{N}/{x}',d)
    if os.environ.get('TESTFILE'): shutil.copy(os.environ['TESTFILE'],f'{d}/test/test_precompile.jl')
    for h in sorted([x for x in M[name] if isinstance(x,int)],reverse=True):
        file,start,count,old,new=hunks[h]; p=f'{d}/{file}'; L=open(p).read().split('\n'); i=start-1 if count else start
        assert L[i:i+count]==new,(name,h,L[i:i+count],new); L[i:i+count]=old; open(p,'w').write('\n'.join(L))
    for x in M[name]:
        if isinstance(x,int): continue
        file,new,old=x; p=f'{d}/src/{file}'; s=open(p).read(); assert new in s,(name,new); open(p,'w').write(s.replace(new,old))
    return d
ENV=dict(os.environ,JULIA_DEPOT_PATH=f'{R}/depots/mut:{os.path.expanduser("~")}/.julia:',JULIA_NUM_PRECOMPILE_TASKS='2',JULIA_PKG_OFFLINE='true',JULIA_LOAD_PATH='@:@stdlib')
def jl(d,*a): return subprocess.run(['julia','--startup-file=no',f'--project={d}/test',*a],env=ENV,capture_output=True,text=True)
def test(name):
    t=time.time(); d=make(name)
    r=jl(d,'-e',f'using Test, Redstone; println("PATH ", pathof(Redstone)); include("{d}/test/test_precompile.jl"); try @testset "all" begin test_precompile() end catch end')
    out=r.stdout+r.stderr; open(R+'/logs/'+os.environ.get("TAG","mut")+f'_{name}.txt','w').write(out)
    fails=[l for l in out.split('\n') if 'Test Failed' in l]; errs=out.count('Error During')
    lines=sorted(set(re.findall(r"test_precompile.jl:(\d+)","\n".join(fails)))); shutil.rmtree(d,ignore_errors=True)
    return f'{name:20s} {"RED  " if fails or errs else "green"} failed {len(fails)} errors {errs} own-tree {"PATH "+d in out} {time.time()-t:.0f}s  lines {lines}'
def matrix(name):
    t=time.time(); d=make(name); r=jl(d,'-e','using Redstone, ComponentArrays; print(pathof(Redstone))'); assert d in r.stdout,(name,r.stderr[-800:])
    n=int(jl(d,f'{R}/probes/standins.jl',f'{d}/test/test_precompile.jl').stdout); out=[]
    for i in range(1,n+1):
        q=jl(d,f'{R}/probes/standins.jl',f'{d}/test/test_precompile.jl',str(i)); out.append(q.stdout.strip('\n') if q.returncode==0 else f'{i} ERR {q.stderr[-300:]}')
    open(f'{R}/logs/matrix_{name}.txt','w').write('\n'.join(out)+'\n'); shutil.rmtree(d,ignore_errors=True)
    return f'{name:20s} {time.time()-t:.0f}s'
if __name__=='__main__':
    os.makedirs(R+'/logs',exist_ok=True); mode,args=sys.argv[1],sys.argv[2:]
    print('unmatched:',*missing,sep='\n  ')
    if mode=='check':
        for k in M: make(k); shutil.rmtree(f'{R}/mutants/{k}')
        print(len(M),'mutants apply; hunks uncovered:',[(h,hunks[h][0],hunks[h][4][:1]) for h in hunks if not any(h in v for v in M.values())]); sys.exit()
    names=args or list(M)
    with ThreadPoolExecutor(int(os.environ.get('NJOBS','4'))) as ex:
        for l in ex.map({'test':test,'matrix':matrix}[mode],names): print(l,flush=True)
