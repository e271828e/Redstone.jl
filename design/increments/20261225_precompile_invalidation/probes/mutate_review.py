# reverts one fix at a time on a copy of new/, by diff hunk number or by text, and runs test_precompile there
import subprocess, shutil, os, sys, re, time
from concurrent.futures import ThreadPoolExecutor
R='../Redstone.jl-worktrees/precompile-review'
diff=subprocess.run(['git','-C',R+'/../precompile','diff','-U0','704ddb74..46ed91e1','--','src'],capture_output=True,text=True).stdout
hunks={};n=0;f=None
for l in diff.split('\n'):
    if l.startswith('+++ '): f=l[6:]
    elif l.startswith(('--- ','diff ','index ')) : pass
    elif l.startswith('@@'):
        n+=1; m=re.match(r'@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@',l); hunks[n]=[f,int(m[3]),int(m[4] or 1),[],[]]
    elif l.startswith('-') and n: hunks[n][3].append(l[1:])
    elif l.startswith('+') and n: hunks[n][4].append(l[1:])
def T(file,new,old,every=False): return (file,new,old)
M={
'key_name':[1,2,3,4],'transparent':[5],'terminal_path':[6],
'cell_addr_all':[7,22,117],'cell_addr_layout':[7],'cell_addr_logged':[22],'cell_addr_location':[117],
'stop_offset_int':[T('build.jl','.offsets[1]::Int + 1]','.offsets[1] + 1]')],
'stop_reason':[T('build.jl','_as_type(String, reason)','reason')],
'stage1_keyed':[9],'component_events':[10],'initial_block':[11],
'compare':[12],'places_dict':[13],'addr_egal':[14],'flat_override':[15],'flat_resolve':[16],
'stage_face':[17],'stage_layout':[18,19],'reserved_dims':[20],'slot_bytes':[21],
'defined_names':[24],'tier_names':[25],'invoke_probed':[26],
'exact':[27],'range_text':[29],'tolerance_gt':[T('deployment.jl','invokelatest(>, localization_tol, 0)::Bool','localization_tol > 0')],
'tolerance_finite':[T('deployment.jl','invokelatest(isfinite, localization_tol)::Bool','isfinite(localization_tol)')],
'deployment_kw':[31],'method_unblocks':[32],'method_claims':[121],'method_loop':[122],'method_all':[32,121,122],
'typespell':[35],'bundle_names':[105],'n_parts':[106],'part_step_dims':[107],'accepts':[109],
'prefix':[110],'realize':[111],'realize_A':[T('library/linear.jl','''[i < order ? Float64(j == i + 1) : -den_tail[order+1-j]
                                        for i in 1:order, j in 1:order]''',"[zeros(order - 1) I(order - 1); -reverse(den_tail)']")],
'realize_B':[T('library/linear.jl','push!(zeros(order - 1), 1)','[zeros(order - 1); 1]')],
'fixed_part':[112],'model_exec':[113],'map_partials':[114],'frames_to':[115],
'step_string':[116],'leaves_dims':[T('readers.jl','LinearIndices(_array_dims(in_hand))','LinearIndices(size(in_hand))')],
'leaves_k_array':[T('readers.jl','[step...]::Int','[step...]')],'leaves_k_field':[119],
'table_rows':[123],'indented':[124],'route_lines':[125],'events_lines':[126],'scope_rows':[127],'source_detail':[128],
'series_lines':[129],'name_column':[130],'bound_marks':[131],'committed_eq':[132],'matrix_empty':[133],'matrix_columns':[134],
'point_columns':[135],'selected_ranges':[136],'refuse_step':[137],'rk_stepper':[138],'attempt_S':[139],'dense':[140,141],
'walk_path':[T('structure.jl','ComponentEntry(path::String,','ComponentEntry(path,')],
'walk_comp':[T('structure.jl','comp::AbstractComponent, declared,\n','comp, declared,\n')],
'walk_scope':[T('structure.jl','link), scope::Timing))','link), scope))')],
'faces_input':[144],'faces_wire':[145],'faces_output':[146],'faces_all':[144,145,146],'spelled':[147],
'gather_len':[149],'port_names':[150],'largest_record':[151],
'decoded_loaded':[T('trace.jl','invokelatest(_loaded, face_type, value_address)','_loaded(face_type, value_address)')],
'decoded_size':[T('trace.jl','4 + sizeof(face_type)::Int','4 + sizeof(face_type)')],
'key_sets':[153],'tolerance_names':[155],'report_tolerances':[156],
'diagnostic_macro':[T('diagnostics.jl','    push!(body.args, __source__, :($kind($(names...)) = new($(values...))))\n','')],
'as_type_convert':[T('diagnostics.jl','invokelatest(convert, F, value)::F','convert(F, value)::F')],
'none':[],
'sugg_method':[T('roster.jl','which(Tuple{typeof(fn),types...})','invokelatest(which, fn, Tuple{types...})::Method')],
'sugg_string':[T('deployment.jl','invokelatest(string, value)::String','invokelatest(sprint, print, value)::String'),T('sim.jl','invokelatest(string, value)::String','invokelatest(sprint, print, value)::String')],
'sugg_dense':[T('stepper.jl','x₀[i]::T + w_ẋ₀ * ẋ₀[i]::T + w_x₁ * x₁[i]::T + w_ẋ₁ * ẋ₁[i]::T','_as_type(T, x₀[i]) + w_ẋ₀ * _as_type(T, ẋ₀[i]) + w_x₁ * _as_type(T, x₁[i]) + w_ẋ₁ * _as_type(T, ẋ₁[i])')]}
def make(name):
    d=f'{R}/mutants/{name}'; shutil.rmtree(d,ignore_errors=True); os.makedirs(d)
    for x in ('src','ext','test'): shutil.copytree(f'{R}/new/{x}',f'{d}/{x}')
    os.makedirs(d+'/examples'); shutil.copytree(f'{R}/new/examples',f'{d}/examples',dirs_exist_ok=True)
    if os.path.isdir(f'{R}/new/docs'): shutil.copytree(f'{R}/new/docs',f'{d}/docs')
    for x in ('Project.toml','Manifest.toml'): shutil.copy(f'{R}/new/{x}',d)
    for h in sorted([x for x in M[name] if isinstance(x,int)],reverse=True):
        file,start,count,old,new=hunks[h]; p=f'{d}/{file}'; L=open(p).read().split('\n')
        i=start-1 if count else start
        assert L[i:i+count]==new,(name,h,L[i:i+count],new); L[i:i+count]=old; open(p,'w').write('\n'.join(L))
    for x in M[name]:
        if isinstance(x,int): continue
        file,new,old=x; p=f'{d}/src/{file}'; s=open(p).read(); assert new in s,(name,new); open(p,'w').write(s.replace(new,old))
    return d
def run(name):
    t=time.time(); d=make(name)
    env=dict(os.environ,JULIA_DEPOT_PATH=f'{R}/depots/mut:{os.path.expanduser("~")}/.julia:',JULIA_NUM_PRECOMPILE_TASKS='2',JULIA_PKG_OFFLINE='true',JULIA_LOAD_PATH='@:@stdlib')
    r=subprocess.run(['julia','--startup-file=no',f'--project={d}/test','-e',f'using Test, Redstone; println("PATH ", pathof(Redstone)); include("{d}/test/test_precompile.jl"); try test_precompile() catch end'],env=env,capture_output=True,text=True)
    out=r.stdout+r.stderr; open(f'{R}/logs/mut_{name}.txt','w').write(out)
    ok='PATH '+d in out
    fails=[l for l in out.split('\n') if 'Test Failed' in l]; errs=out.count('Error During')
    sets=re.findall(r'^\s*(?:declaring|loading a package|a session|the image holds the \S+|loading the package).*$',out,re.M)
    shutil.rmtree(d+'/examples',ignore_errors=True)
    lines=sorted(set(re.findall(r"test_precompile.jl:(\d+)","\n".join(fails))))
    return f'{name:20s} failed {len(fails)} errors {errs} own-tree {ok} {time.time()-t:.0f}s  lines {lines}'
if __name__=='__main__':
    args=sys.argv[1:]
    if args==['check']:
        for k in M: make(k); shutil.rmtree(f'{R}/mutants/{k}')
        print(len(M),'mutants apply; hunks uncovered:',[h for h in hunks if not any(h in v for v in M.values())]); sys.exit()
    names=args or list(M)
    with ThreadPoolExecutor(int(os.environ.get('NJOBS','4'))) as ex:
        for l in ex.map(run,names): print(l,flush=True)
