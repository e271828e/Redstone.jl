import shutil, subprocess, sys, re
root='/Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/'
M={
 'thinning': ('src/dataplane.jl','2k ≤ run_log.log_max && (run_log.next[k] = run_log.order[2k])','2k ≤ run_log.log_max && (run_log.next[k] = run_log.order[2k - 1])'),
 'selection_leaf': ('src/sim.jl','''        P = typeof(cell).parameters[1]
        for (k, L) in enumerate(leaf_eltypes(P))
            push!(wanted[_cell_key(L)], cell.offsets[k] .+ (1:count(==(L), leaf_types(P))))
        end''','''        for (k, L) in enumerate(leaf_eltypes(leaf_type))
            push!(wanted[_cell_key(L)], leaf.offsets[k] .+ (1:count(==(L), leaf_types(leaf_type))))
        end'''),
 'status_boundary': ('src/sim.jl','''                 [stamp.boundary for stamp in stamps],
                 FrameworkStatus[''','''                 [stamp.frame for stamp in stamps],
                 FrameworkStatus['''),
 'not_logged': ('src/dataplane.jl','''        found || return nothing
    end
    CellAddr{P,K}(Tuple(offsets))''','''        found || push!(offsets, addr.offsets[k])
    end
    CellAddr{P,K}(Tuple(offsets))'''),
 'disabled': ('src/sim.jl','''    run_log.signals || throw(DiagnosticError(ArgumentInvalid(call = :series, reason = :disabled)))''',''),
 'release_first': ('src/sim.jl','''    run_log = _reserve_log(sim, :init!, recording''','''    _release!(sim.run.log)
    run_log = _reserve_log(sim, :init!, recording'''),
 'loop_alloc': ('src/dataplane.jl','''    log_page.stamps[column] = LogStamp(snapshot.t, snapshot.frame, snapshot.boundary)''','''    log_page.stamps[column] = copy([LogStamp(snapshot.t, snapshot.frame, snapshot.boundary)])[1]'''),
}
for name,(f,a,b) in M.items():
    src=open(root+'wt/'+f).read()
    assert src.count(a)==1,(name)
    open(root+'wt_mut/'+f,'w').write(src.replace(a,b))
    out=subprocess.run('JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test test/runtests.jl log',shell=True,cwd=root+'wt_mut',capture_output=True,text=True).stdout
    tot=[l for l in out.splitlines() if l.startswith('Redstone:')]
    red=sorted(set(re.sub(r'.*?(test_log.jl:\d+).*',r'\1',l) for l in out.splitlines() if 'Test Failed at' in l or 'Error During Test at' in l))
    print(name, tot, red, flush=True)
    open(root+'wt_mut/'+f,'w').write(src)
