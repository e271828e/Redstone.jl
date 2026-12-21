# Applies each mutant alone to mut_wt, runs the routed subset under the gate's
# flags, and prints the suite's total line and the red lines.
import subprocess, sys, os, re
W = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/review/mut_wt'
M = {
 'M1_page_ignores_largest': ('src/trace.jl', 'page_bytes = max(TRACE_PAGE_BYTES, largest)', 'page_bytes = TRACE_PAGE_BYTES'),
 'M2_decode_lt': ('src/trace.jl', 'while at + 16 ≤ page_end', 'while at + 16 < page_end'),
 'M3_later_page_heap': ('src/trace.jl', 'push!(trc.pages, _reserved(Vector{UInt8}, (trc.page_bytes,)))', 'push!(trc.pages, zeros(UInt8, trc.page_bytes))'),
 'M4_replay_writer_1': ('src/trace.jl', 'thunk = _replay_thunk(table, writer.addrs, batch, record.writer)', 'thunk = _replay_thunk(table, writer.addrs, batch, 1)'),
 'M5_frames_zero': ('src/sim.jl', '(run_trace.header = header; run_trace.frames = frame)', '(run_trace.header = header; run_trace.frames = 0)'),
 'M6_restore_state_ignores_switch': ('src/sim.jl', 'Pair{String,Vector{Symbol}}[], trace)\n    # a fresh trajectory', 'Pair{String,Vector{Symbol}}[], true)\n    # a fresh trajectory'),
 'M7_overlay_ignores_switch': ('src/sim.jl', '_reserve_trace(sim, :overlay!, Pair{String,Vector{Symbol}}[], trace)', '_reserve_trace(sim, :overlay!, Pair{String,Vector{Symbol}}[], true)'),
 'M8_replay_ignores_switch': ('src/sim.jl', '_reserve_trace(sim, :replay!, trc.schemas, trace)', '_reserve_trace(sim, :replay!, trc.schemas, true)'),
 'M10_trace_not_refused_running': ('src/sim.jl', '    assert_stopped(sim, :trace)\n', ''),
 'M9_sort_frame_only': ('src/trace.jl', 'by = r -> (r.frame, r.writer)', 'by = r -> r.frame'),
}
only = sys.argv[1:]
env = dict(os.environ, JULIA_LOAD_PATH='@')
cmd = ['julia', '-t', 'auto', '--startup-file=no', '--check-bounds=yes', '--warn-overwrite=yes',
       '--depwarn=yes', '--project=test', 'test/runtests.jl',
       'trace', 'log', 'dataplane', 'roster', 'devices', 'lifecycle', 'bindings']
for name, (f, a, b) in M.items():
    if only and name not in only: continue
    path = os.path.join(W, f)
    src = open(path).read()
    assert src.count(a) == 1, name
    open(path, 'w').write(src.replace(a, b))
    try:
        out = subprocess.run(cmd, cwd=W, env=env, capture_output=True, text=True, timeout=2400).stdout
    except subprocess.TimeoutExpired:
        out = 'TIMEOUT'
    finally:
        open(path, 'w').write(src)
    open(os.path.join(os.path.dirname(W), 'mut_' + name + '.log'), 'w').write(out)
    tot = [l for l in out.splitlines() if l.startswith('Redstone:')]
    red = [l for l in out.splitlines() if re.search(r'\|\s+\d+\s+\d+', l) and ('Fail' in l or 'Error' in l)]
    died = [l for l in out.splitlines() if 'Process' in l or 'died' in l]
    summ = [l for l in out.splitlines() if re.match(r'^\w+\s+\|', l) and not re.search(r'\|\s+(\d+)\s+\1\s', l)]
    print(name, tot, summ[:8], died[:2], flush=True)
