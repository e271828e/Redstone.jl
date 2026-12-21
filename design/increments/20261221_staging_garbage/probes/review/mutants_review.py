# mutants_review.py: the reviewer's own mutants, each alone on review_mut, then
# reverted by `git checkout`. Runs the named test files under the gate's flags,
# and for the ordering mutants the stress probe p5_stress.jl at -t auto twice.
# Prints the name, the total line, the red lines and the stress results.
#   python3 mutants_review.py [names...]  > mutants_review.out
import subprocess, sys, re
root = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/'
wt = root + 'review_mut/'
G = ('JULIA_LOAD_PATH="@" perl -e "alarm 1500; exec @ARGV" julia -t auto --startup-file=no '
     '--check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl ')
S = 'JULIA_LOAD_PATH="@" perl -e "alarm 600; exec @ARGV" julia -t auto --project=test --startup-file=no ../review/p5_stress.jl 20000'
DP = 'dataplane devices roster'
M = {}
def mut(name, edits, files, stress=False):
    M[name] = (edits, files, stress)
mut('pending_tries', [('src/devices.jl', '        _wait_pending!(cell) || return false',
                       '        _try_pending!(cell) || return false')], DP)
mut('reader_no_take', [('src/devices.jl', '        _wait_pending!(cell) || return false',
                        '        unsafe_load(_cell_address(cell)) == CELL_EMPTY && return false'),
                       ('src/devices.jl', '        _leave!(cell, CELL_PENDING)\n        staged',
                        '        staged')], DP)
mut('pending_leaves_empty', [('src/devices.jl', '        _leave!(cell, CELL_PENDING)', '        _leave!(cell, CELL_EMPTY)')], DP)
mut('drain_leaves_pending', [('src/dataplane.jl', '    _leave!(cell, CELL_EMPTY)\n    _record_and_apply!',
                              '    _leave!(cell, CELL_PENDING)\n    _record_and_apply!')], 'dataplane')
mut('leave_monotonic', [('src/dataplane.jl', 'unsafe_store!(_cell_address(cell), state, :release)',
                         'unsafe_store!(_cell_address(cell), state, :monotonic)')], 'dataplane', True)
mut('cas_monotonic', [('src/dataplane.jl', ':acquire, :monotonic', ':monotonic, :monotonic', 3)], 'dataplane', True)
mut('leave_before_copy', [('src/dataplane.jl', '    batch = _held_batch(cell)\n    _leave!(cell, CELL_EMPTY)',
                           '    _leave!(cell, CELL_EMPTY)\n    batch = _held_batch(cell)')], 'dataplane', True)
mut('type_check_dropped', [('src/dataplane.jl', '    position > 0 && types[position] === value_type ? position : 0',
                            '    position')], DP)
mut('findings_no_merge', [('src/dataplane.jl', '    isempty(standing) || _merge_cell!(writer.cell, Tuple(positions), Tuple(standing))',
                           '    nothing')], DP)
mut('mask_clear_always', [('src/dataplane.jl', '        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)',
                           '        _wait_busy!(cell); Libc.memset(address + mask_at, 0, mask_size)')], DP)
mut('wait_busy_no_yield', [('src/dataplane.jl', '                return state\n            yield()',
                            '                return state\n            nothing')], 'dataplane')
mut('empty_cell_keeps', [('src/sim.jl', '    (_wait_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)',
                          '    (_wait_pending!(cell) && _leave!(cell, CELL_PENDING); nothing)')], 'dataplane lifecycle')
mut('discard_held_keeps', [('src/sim.jl', '    _leave!(writer.cell, CELL_EMPTY)', '    _leave!(writer.cell, CELL_PENDING)')], 'trace')
mut('empty_stage_merges', [('src/dataplane.jl', '    isempty(writes) && return nothing', '    nothing')], DP + ' trace')
mut('pending_no_second_check', [('src/devices.jl', '        _copy_slot!(cell, bit_at, value_at, pointer(value_bytes), value_size) || return nothing',
                                 '        _copy_slot!(cell, bit_at, value_at, pointer(value_bytes), value_size)')], DP)
mut('no_workload_stage', [('src/precompile.jl', '    stage!(sim, "disturbance" => 0.1)\n', '')], 'precompile')
mut('no_precompile_stmt', [('src/precompile.jl', 'precompile(stage_writes!, (Writer, Tuple{Pair{String,Float64}}, ClaimIndex, DiagCell, String, Nothing))\n', '')], 'precompile')

only = sys.argv[1:]
for name, (edits, files, stress) in M.items():
    if only and name not in only: continue
    touched = set()
    for e in edits:
        f, a, b = e[0], e[1], e[2]
        n = e[3] if len(e) > 3 else 1
        src = open(wt + f).read()
        assert src.count(a) == n, (name, f, src.count(a))
        open(wt + f, 'w').write(src.replace(a, b))
        touched.add(f)
    try:
        p = subprocess.run(G + files, shell=True, cwd=wt, capture_output=True, text=True, timeout=1600)
        out = p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        out = 'TIMEOUT'
    tot = [l for l in out.splitlines() if l.startswith('Redstone:')]
    red = sorted(set(re.sub(r'.*?((test_\w+)\.jl:\d+).*', r'\1', l) for l in out.splitlines()
                     if 'Test Failed at' in l or 'Error During Test at' in l))
    died = [l for l in out.splitlines() if 'died' in l or 'Alarm' in l or 'ProcessSignaled' in l or 'ProcessExited' in l]
    st = []
    if stress:
        for _ in range(2):
            q = subprocess.run(S, shell=True, cwd=wt, capture_output=True, text=True, timeout=900)
            st.append([l for l in (q.stdout + q.stderr).splitlines() if l.startswith('(threads')][-1:] or (q.stdout + q.stderr)[-300:])
    print(name, tot, red, died[:2], 'TIMEOUT' if out == 'TIMEOUT' else '', st, flush=True)
    subprocess.run(['git', 'checkout', '--'] + sorted(touched), cwd=wt, check=True)
