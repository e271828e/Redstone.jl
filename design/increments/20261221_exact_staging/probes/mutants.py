import subprocess,shutil,os,re,sys
W='/Users/miguel/.julia/dev/Redstone.jl-worktrees/exact_staging'
SRC=W+'/wt'; T=W+'/mutants/tree'
def sync():
    if os.path.exists(T): shutil.rmtree(T)
    os.makedirs(T)
    subprocess.run(f"cd {SRC} && git ls-files -z | xargs -0 tar cf - Manifest.toml | tar xf - -C {T}",shell=True,check=True)
D='src/dataplane.jl'; S='src/sim.jl'; V='src/devices.jl'; R='src/roster.jl'; B='src/bindings.jl'; G='src/diagnostics.jl'
LOCKED='''    @lock plane.claimedby.lock stage_writes!(plane.harness, writes, plane.claimedby,
                                             plane.harness_diag, nothing,
                                             sim.model.exec.act.layout)'''
CHECK="        if fieldtype(typeof(write), 2) !== declared    # `_typed_position`'s comparison\n"
M=[
('convert_back',[(D,CHECK,"        value = try convert(declared, value) catch; value end\n        if typeof(value) !== declared\n")],['dataplane','roster']),
('hidden_pair_stands',[(D,CHECK,"        if typeof(value) !== declared\n")],['dataplane']),
('roster_before_type',[(D,CHECK,"        if face_position === nothing\n            push!(findings, ClaimedFaceEntry(face, claimed_by.incumbents[face], value))\n            continue\n        end\n"+CHECK)],['roster']),
('harness_vararg',[(S,"function stage!(sim::Simulation, writes::Vararg{Pair,N}) where {N}","function stage!(sim::Simulation, writes::Pair...)")],['dataplane']),
('map_positions',[(D,"    positions = _typed_positions(writer.faces, writer.types, writes)\n","    faces, types = writer.faces, writer.types\n    positions = map(w -> _typed_position(faces, types, w.first, typeof(w.second)), writes)\n")],['dataplane']),
('harness_no_lock',[(S,LOCKED,LOCKED.replace('@lock plane.claimedby.lock ',''))],['roster']),
('harness_lock_released_early',[(S,LOCKED,"    writer = @lock plane.claimedby.lock plane.harness\n"+LOCKED.replace('@lock plane.claimedby.lock ','').replace('plane.harness,','writer,',1))],['roster']),
('harness_reads_writer_first',[(S,LOCKED,"    writer = plane.harness\n"+LOCKED.replace('plane.harness,','writer,',1))],['roster']),
('reclaim_no_lock',[(R,"    @lock index.lock begin\n        plane.roster = roster","    begin\n        plane.roster = roster")],['roster']),
('condition_no_oftype',[(B,"    oftype(clamped, flipsign(magnitude, clamped))","    flipsign(magnitude, clamped)")],['bindings']),
('cast_unnamed',[(G,"    hasmethod(convert, Tuple{Type{declared},typeof(value)}) ||\n        return","    return")],['diagnostics']),
('hidden_unexplained',[(G,"    typeof(value) === declared &&\n        return","    false &&\n        return")],['diagnostics']),
('no_mask_clear',[(D,"        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)","        _wait_busy!(cell)")],['dataplane']),
('mask_always_cleared',[(D,"        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)","        _wait_busy!(cell); Libc.memset(address + mask_at, 0, mask_size)")],['dataplane']),
('drain_leaves_pending',[(D,"    batch = _held_batch(cell)\n    _leave!(cell, CELL_EMPTY)","    batch = _held_batch(cell)\n    _leave!(cell, CELL_PENDING)")],['devices']),
('late_discard_gone',[(S,"    _wait_pending!(writer.cell) && _discard_held!(writer, cell, frame)\n","    nothing\n")],['trace']),
('binding_no_safepoint',[(V,"binding(handle::DeviceHandle) = (GC.safepoint(); handle.b)","binding(handle::DeviceHandle) = handle.b")],['devices']),
]
names=set(sys.argv[1:])
sync()
for name,edits,files in M:
    if names and name not in names: continue
    saved={}
    for f,a,b in edits:
        p=f'{T}/{f}'; s=open(p).read(); saved.setdefault(p,s)
        assert s.count(a)==1,(name,f,s.count(a))
        open(p,'w').write(s.replace(a,b))
    env=dict(os.environ,JULIA_LOAD_PATH='@')
    r=subprocess.run(['julia','-t','auto','--startup-file=no','--check-bounds=yes','--project=test','test/runtests.jl',*files],cwd=T,env=env,capture_output=True,text=True,timeout=1500)
    out=r.stdout+r.stderr
    open(f'{W}/mutants/{name}.out','w').write(out)
    hits=sorted(set(re.findall(r'^(.*?): (?:Test Failed|Error During Test) at \S*/(test_\w+\.jl:\d+)',out,re.M)))
    print(f"{name}: {'RED' if r.returncode else 'SURVIVED'}",flush=True)
    for h in hits: print('   ',h[1],h[0][:120],flush=True)
    for p,s in saved.items(): open(p,'w').write(s)
