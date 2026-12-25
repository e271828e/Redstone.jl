# Reverts each of the later fixes alone on a copy of the worktree and runs the assertions of test_precompile.jl there.
import subprocess, shutil, os, sys
from concurrent.futures import ThreadPoolExecutor
C='../Redstone.jl-worktrees/precompile-compare'; W=C+'/../precompile'
M={ # name: [(file, new, old)]
'tier_names':[('declare.jl','unique!(Symbol[name for ((_, set_tier), fields) in LEGAL_BUNDLE if set_tier === tier for name in fields])','union((fields for ((_, set_tier), fields) in LEGAL_BUNDLE if set_tier === tier)...)')],
'transparent':[('assembly.jl','any(name -> name === transparent_field, fieldnames(typeof(comp)))','transparent_field in fieldnames(typeof(comp))')],
'resolve_condition':[('conditions.jl','"", structure, decls, diags)::Vector{CEntry}\n    _check','"", structure, decls, diags)\n    _check')],
'stage_face':[('dataplane.jl','face = Symbol(key)::Symbol\n','face = Symbol(key)\n')],
'slot_bytes':[('dataplane.jl','Base.elsize(typeof(block))::Int * sum(length, kept; init = 0)::Int','Base.elsize(typeof(block)) * sum(length, kept; init = 0)')],
'largest_record':[('trace.jl','sum(T -> 4 + sizeof(T)::Int, types','sum(T -> 4 + sizeof(T), types')],
'bundle_names':[('executor.jl','in BN::Tuple{Vararg{Symbol}} ','in BN ')],
'cell_addr':[('table.jl','invokelatest(CellAddr{P,length(offsets)}, offsets)::CellAddr{P}','CellAddr{P,length(offsets)}(offsets)')],
'walk_faces':[('structure.jl','Symbol(face)::Symbol','Symbol(face)')],
'rk_stepper':[('stepper.jl','invokelatest(stepper_type, zeros','stepper_type(zeros'),('stepper.jl','control)::stepper_type','control)')],
'dense':[('stepper.jl','[i]::T','[i]')],
'tolerance':[('deployment.jl','invokelatest(>, localization_tol, 0)::Bool','localization_tol > 0')],
'key_name':[('assembly.jl','key_name = string(key)::String','key_name = string(key)')],
'matrix_lines':[('show.jl','(isempty(row_labels) || isempty(column_labels)) &&','isempty(matrix) &&')],
'component_events':[('build.jl','policies, bundle_fields::Tuple)','policies, bundle_fields)')],
'deployment_kw':[('deployment.jl','Deployment(build(root); values(kw)...)','Deployment(build(root); kw...)')],
'tolerance_names':[('trim.jl','enumerate(tolerance_names)','enumerate(keys(problem.tolerances))')],
'refuse_step':[('sim.jl','invokelatest(string, value)::String * " (§12.6)"','"$value (§12.6)"')],
'route_lines':[('show.jl','         String[rstrip(','         [rstrip(')],
'method':[('roster.jl','which(Tuple{typeof(fn),types...})','which(fn, Tuple{types...})')],
'port_names':[('table.jl','fieldnames(addrs)::Tuple','fieldnames(addrs)')],
'prefix':[('library/junctions.jl','prefix::Symbol','prefix')],
'none':[]}
def run(name):
    d=f'{C}/mutants/{name}'; shutil.rmtree(d,ignore_errors=True); os.makedirs(d)
    for x in ('src','ext','test'): shutil.copytree(f'{W}/{x}',f'{d}/{x}')
    for x in ('Project.toml',): shutil.copy(f'{W}/{x}',d)
    for f,new,old in M[name]:
        p=f'{d}/src/{f}'; s=open(p).read(); assert new in s,(name,new); open(p,'w').write(s.replace(new,old))
    e=f'{d}/env'; shutil.copytree(f'{C}/envs/wt',e)
    for x in ('Project.toml','Manifest.toml'):
        s=open(f'{e}/{x}').read().replace('../Redstone.jl-worktrees/precompile"',f'{d}"'); assert f'{d}"' in s; open(f'{e}/{x}','w').write(s)
    env=dict(os.environ,JULIA_DEPOT_PATH=f'{C}/depots/mut:{C}/depots/wt:{os.path.expanduser("~")}/.julia:',JULIA_NUM_PRECOMPILE_TASKS='2')
    r=subprocess.run(['julia','--startup-file=no',f'--project={e}','-e',f'using Test, Redstone; include("{d}/test/test_precompile.jl"); try test_precompile() catch end'],env=env,capture_output=True,text=True)
    open(f'{C}/logs/mut_{name}.txt','w').write(r.stdout+r.stderr)
    fails=(r.stdout+r.stderr).count('Test Failed'); errs=(r.stdout+r.stderr).count('Error During')
    return f'{name:18s} failed {fails} errors {errs}'
names=sys.argv[1:] or list(M)
with ThreadPoolExecutor(4) as ex:
    for l in ex.map(run,names): print(l,flush=True)
