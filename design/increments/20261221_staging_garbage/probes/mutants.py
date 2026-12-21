# Each mutant alone on probes/wt_mut, a copy of wt, then the files that should
# go red, under the gate's flags. Prints the name, the total line and the red lines.
import subprocess, sys, re
root = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/'
G = 'JULIA_LOAD_PATH="@" perl -e "alarm 1200; exec @ARGV" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --project=test test/runtests.jl '
M = {
 'vararg': ('src/devices.jl', 'function stage!(handle::DeviceHandle, writes::Vararg{Pair,N}) where {N}',
            'function stage!(handle::DeviceHandle, writes::Pair...)', 'dataplane'),
 'closure_offsets': ('src/dataplane.jl', '    value_ats = _value_offsets(values_type, values_at, positions)',
            '    value_ats = ntuple(i -> values_at + Int(fieldoffset(values_type, positions[i])), length(positions))', 'dataplane'),
 'merge_alloc': ('src/dataplane.jl', '        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)',
            '        _wait_busy!(cell) == CELL_EMPTY ? Libc.memset(address + mask_at, 0, mask_size) : Base.donotdelete(Ref{Any}(0))', 'dataplane'),
 'wide_alloc': ('src/dataplane.jl', '    value_ats = _value_offsets(values_type, values_at, positions)',
            '    value_ats = _value_offsets(values_type, values_at, positions)\n    mask_size > 32 && Base.donotdelete(Ref{Any}(0))', 'dataplane'),
 'map_input_alloc': ('src/bindings.jl', '    String(entry.face) => _condition(datum[channel], entry)',
            '    String(entry.face) * "" => _condition(datum[channel], entry)', 'dataplane'),
 'drain_ignores_busy': ('src/dataplane.jl', '    _try_pending!(cell) || return false   # a stage in flight leaves its batch to the next frame top',
            '    GC.@preserve cell (unsafe_load(_cell_address(cell)) == CELL_EMPTY && return false)', 'dataplane'),
 'stager_no_take': ('src/dataplane.jl', '        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)',
            '        unsafe_load(address) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)', 'dataplane'),
 'door_tries': ('src/sim.jl', '    (_wait_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)',
            '    (_try_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)', 'dataplane'),
 'replay_ignores_busy': ('src/sim.jl', '    _try_pending!(writer.cell) && _discard_held!(writer, cell, frame)',
            '    (GC.@preserve writer unsafe_load(_cell_address(writer.cell)) != CELL_EMPTY) && _discard_held!(writer, cell, frame)', 'trace'),
 'late_tries': ('src/sim.jl', '    _wait_pending!(writer.cell) && _discard_held!(writer, cell, frame)',
            '    _try_pending!(writer.cell) && _discard_held!(writer, cell, frame)', 'trace'),
 'pending_alloc_first': ('src/devices.jl', '    _copy_slot!(cell, bit_at, value_at, Ptr{UInt8}(C_NULL), value_size) || return nothing',
            '    Base.donotdelete(Vector{UInt8}(undef, value_size))\n    _copy_slot!(cell, bit_at, value_at, Ptr{UInt8}(C_NULL), value_size) || return nothing', 'dataplane'),
 'pending_bit_ignored': ('src/devices.jl', '        staged = unsafe_load(address + bit_at) != 0x00',
            '        staged = true', 'dataplane'),
 'no_mask_clear': ('src/dataplane.jl', '        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)',
            '        _wait_busy!(cell)', 'dataplane devices roster'),
}
only = sys.argv[1:]
for name, (f, a, b, files) in M.items():
    if only and name not in only: continue
    src = open(root + 'wt/' + f).read()
    assert src.count(a) == 1, name
    open(root + 'probes/wt_mut/' + f, 'w').write(src.replace(a, b))
    try:
        p = subprocess.run(G + files, shell=True, cwd=root + 'probes/wt_mut', capture_output=True, text=True, timeout=1500)
        out = p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        out = 'TIMEOUT'
    tot = [l for l in out.splitlines() if l.startswith('Redstone:')]
    red = sorted(set(re.sub(r'.*?((test_\w+)\.jl:\d+).*', r'\1', l) for l in out.splitlines()
                     if 'Test Failed at' in l or 'Error During Test at' in l))
    died = [l for l in out.splitlines() if 'died' in l or 'Alarm' in l]
    print(name, tot, red, died[:2], 'TIMEOUT' if out == 'TIMEOUT' else '', flush=True)
    open(root + 'probes/wt_mut/' + f, 'w').write(src)
