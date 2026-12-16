# Round 2's mutants, each applied alone to wt_mut (synced from wt first), with
# the test files named beside it run under the gate's flags.
import subprocess, re, sys
root = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/'
M = {
 'unmap_array': ('src/dataplane.jl', '_unmap!(array::Array) = finalize(array.ref.mem)', '_unmap!(array::Array) = finalize(array)', 'log'),
 'no_count': ('src/dataplane.jl', '    Threads.atomic_add!(LOG_MAPPED, bytes)\n', '', 'log'),
 'no_mapped_list': ('src/dataplane.jl', '    push!(mapped, array)\n', '', 'log'),
 'partial_release': ('src/dataplane.jl', '''    catch
        _release!(run_log)
        rethrow()''', '''    catch
        rethrow()''', 'log'),
 'no_exclusion': ('src/sim.jl', '(LOG_MAPPED[] - _mapped_bytes(old_log))', 'LOG_MAPPED[]', 'log'),
 'no_gc': ('src/sim.jl', '''    bytes > Int(total) ÷ 2 - (LOG_MAPPED[] - _mapped_bytes(old_log)) || return false
    GC.gc()
''', '''    bytes > Int(total) ÷ 2 - (LOG_MAPPED[] - _mapped_bytes(old_log)) || return false
''', 'log'),
 'no_door_collect': ('src/sim.jl', '        _collect_dropped_logs(sim.run.log, _reservation_bytes(run_log), Sys.total_memory())\n', '', 'log'),
 'uint_total': ('src/sim.jl', 'bytes > Int(total) ÷ 2', 'bytes > total ÷ 2', 'log'),
 'skip_release_door': ('src/sim.jl', '''    sim.run = Run(run_log, trc, feed, nothing, frame, boundary, false)
    _release!(old_log)''', '''    sim.run = Run(run_log, trc, feed, nothing, frame, boundary, false)''', 'log'),
 'nospec_reserve': ('src/sim.jl', 'Base.@nospecializeinfer function _reserve_log(', 'function _reserve_log(', 'log'),
 'nospec_check': ('src/sim.jl', 'Base.@nospecializeinfer function _check_recording(', 'function _check_recording(', 'log'),
 'log_memory_door': ('src/sim.jl', '    _report_log_memory!(sim.plane, run_log, Sys.total_memory())\n', '', 'log'),
 'log_memory_threshold': ('src/sim.jl', 'reserved > total ÷ 2', 'reserved ≥ total ÷ 2', 'log'),
 'open_after_door': ('src/sim.jl', '''    _open_run!(sim, run_log, nothing, Pair{String,Vector{Symbol}}[], nothing, 0, 0, trace)
    _reset_periphery!(sim)
    init!(sim.model, plan; t0, hooks = LoopHooks(sim, sim.plane.roster, nothing, Bool[]))
''', '''    _reset_periphery!(sim)
    init!(sim.model, plan; t0, hooks = LoopHooks(sim, sim.plane.roster, nothing, Bool[]))
    _open_run!(sim, run_log, nothing, Pair{String,Vector{Symbol}}[], nothing, 0, 0, trace)
''', 'log'),
 'series_word': ('src/show.jl', 'count_label = _count(length(t), "boundary", "boundaries")', 'count_label = _count(length(t), "snapshot")', 'show'),
}
names = sys.argv[1:] or list(M)
for name in names:
    f, a, b, files = M[name]
    src = open(root + 'wt/' + f).read()
    assert src.count(a) == 1, name
    open(root + 'wt_mut/' + f, 'w').write(src.replace(a, b))
    out = subprocess.run('JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl ' + files,
                         shell=True, cwd=root + 'wt_mut', capture_output=True, text=True).stdout
    tot = [l for l in out.splitlines() if l.startswith('Redstone:')]
    red = sorted(set(re.sub(r'.*?(test_\w+\.jl:\d+).*', r'\1', l) for l in out.splitlines()
                     if 'Test Failed at' in l or 'Error During Test at' in l))
    print(name, tot, red, flush=True)
    open(root + 'wt_mut/' + f, 'w').write(src)
