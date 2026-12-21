# mutants_delta.py: the three lasting pins' mutants on review_mut at 79764489.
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
mut('door_tries', [('src/sim.jl', '    (_wait_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)',
                    '    (_try_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)')], 'dataplane')
mut('empty_stage_merges', [('src/dataplane.jl', '    isempty(writes) && return nothing', '    nothing')], 'dataplane')
mut('no_workload_stage', [('src/precompile.jl', '    stage!(sim, "disturbance" => 0.1)\n', '')], 'precompile')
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

