# Each mutant alone on probes/wt_mut, a copy of wt, then the files that should
# go red. Prints the name, the suite's total line and the red lines.
import subprocess, sys, re
root = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/'
G = 'JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --project=test test/runtests.jl '
M = {
 # the exact fit test, both ways
 'fit_ge': ('src/trace.jl', 'if trc.used + bytes > trc.page_bytes', 'if trc.used + bytes >= trc.page_bytes', 'trace'),
 'fit_overrun': ('src/trace.jl', 'if trc.used + bytes > trc.page_bytes', 'if trc.used + bytes > trc.page_bytes + 1', 'trace'),
 'no_cursor_reset': ('src/trace.jl', '        trc.used = 0\n', '', 'trace'),
 # the layout's two readers
 'zero_mark': ('src/trace.jl', '                writer_index == 0 && break\n', '', 'trace'),
 'entry_stride': ('src/trace.jl', 'at += $(4 + sizeof(T))', 'at += $(5 + sizeof(T))', 'trace'),
 'position': ('src/trace.jl', 'unsafe_store!(Ptr{Int32}(at), Int32($i))', 'unsafe_store!(Ptr{Int32}(at), Int32($i == 1 ? 2 : $i))', 'trace'),
 'entry_count': ('src/trace.jl', 'unsafe_store!(Ptr{Int32}(at + 12), Int32(n))', 'unsafe_store!(Ptr{Int32}(at + 12), Int32(max(n - 1, 0)))', 'trace'),
 'frame_stamp': ('src/trace.jl', 'unsafe_store!(Ptr{Int64}(at), trc.frames)', 'unsafe_store!(Ptr{Int64}(at), trc.frames - 1)', 'trace'),
 # the types by position
 'decode_types': ('src/trace.jl', 'types = [_face_types(layout, faces) for (_, faces) in trc.schemas]',
                  'types = [Any[Float64 for _ in faces] for (_, faces) in trc.schemas]', 'trace'),
 # nothing allocated by a record, live or replayed
 'record_alloc': ('src/trace.jl', '    bytes, n = _record_size(batch)\n',
                  '    bytes, n = _record_size(batch)\n    Base.donotdelete(Vector{Int}(undef, 2))\n', 'trace'),
 'replay_alloc': ('src/trace.jl', '    trc -> _record_and_apply!(table, addrs, batch, trc, writer_index)',
                  '    trc -> (Base.donotdelete(Vector{Int}(undef, 2)); _record_and_apply!(table, addrs, batch, trc, writer_index))', 'trace'),
 'replay_unrecorded': ('src/trace.jl', '    trc -> _record_and_apply!(table, addrs, batch, trc, writer_index)',
                       '    trc -> _record_and_apply!(table, addrs, batch, nothing, writer_index)', 'trace'),
 # the door's first page, and none under the switch
 'door_unmapped': ('src/trace.jl', '    RunTrace(nothing, schemas, [_reserved(Vector{UInt8}, (page_bytes,))], page_bytes, 0, 0)',
                   '    RunTrace(nothing, schemas, Vector{UInt8}[], page_bytes, page_bytes, 0)', 'trace log'),
 'off_maps': ('src/sim.jl', '    trace_switch || return nothing\n',
              '    trace_switch || (RunTrace(sim.model.exec.act.layout, _writer_schemas(sim.data_plane)); return nothing)\n', 'trace log'),
 # the order, which only a refused page shows (probes/page_refused.jl)
 'apply_first': ('src/dataplane.jl', '''    trc === nothing || _record!(trc, writer_index, batch)
    _apply!(table, addrs, batch)''', '''    _apply!(table, addrs, batch)
    trc === nothing || _record!(trc, writer_index, batch)''', 'trace dataplane'),
}
only = sys.argv[1:]
for name, (f, a, b, files) in M.items():
    if only and name not in only: continue
    src = open(root + 'wt/' + f).read()
    assert src.count(a) == 1, name
    open(root + 'probes/wt_mut/' + f, 'w').write(src.replace(a, b))
    try:
        p = subprocess.run(G + files, shell=True, cwd=root + 'probes/wt_mut', capture_output=True, text=True, timeout=3000)
        out = p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        out = 'TIMEOUT'
    tot = [l for l in out.splitlines() if l.startswith('Redstone:')]
    red = sorted(set(re.sub(r'.*?((test_\w+)\.jl:\d+).*', r'\1', l) for l in out.splitlines()
                     if 'Test Failed at' in l or 'Error During Test at' in l))
    died = [l for l in out.splitlines() if 'Process' in l and ('Exited' in l or 'Signaled' in l)]
    print(name, tot, red, died[:2], 'TIMEOUT' if out == 'TIMEOUT' else '', flush=True)
    open(root + 'probes/wt_mut/' + f, 'w').write(src)
