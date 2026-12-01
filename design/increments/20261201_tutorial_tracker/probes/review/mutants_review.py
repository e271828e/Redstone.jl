#!/usr/bin/env python3
"""The reviewer's mutants: each alone on a copy of the review worktree (.git, design, docs left out),
the examples' longitudinal testset, the summary and the failing testsets. Usage: mutants_review.py [names...]"""
import os, shutil, subprocess, sys, re
from concurrent.futures import ThreadPoolExecutor
WT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_review'
ROOT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_review_probes/mut'
SRC = 'examples/src/longitudinal.jl'
MUTANTS = {
    # mine
    'K_fwd_M22_only': (SRC, 'K_fwd = SMatrix{size(M_22)...}(M_22 + K_x * M_12)', 'K_fwd = SMatrix{size(M_22)...}(M_22)'),
    'tracker_δe_min_wider': (SRC, 'u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 1.0), hold = true, tracking = true)',
                             'u_min = SVector(-0.6, 0.0), u_max = SVector(0.5, 1.0), hold = true, tracking = true)'),
    'tracker_δt_max_lower': (SRC, 'u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 1.0), hold = true, tracking = true)',
                             'u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 0.9), hold = true, tracking = true)'),
    'mode_command_δe_init_zero': (SRC, '             command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt),\n             cascade_engaged',
                                  '             command_δe = UnitDelay(0.0), command_δt = UnitDelay(solution.δt),\n             cascade_engaged'),
    'latch_init_CASCADE': (SRC, 'latch = UnitDelay(MANUAL)', 'latch = UnitDelay(CASCADE)'),
    'throttle_never_engaged': (SRC, 'engaged -> SVector(engaged, engaged)', 'engaged -> SVector(engaged, false)'),
    'cascade_engaged_unless_manual': (SRC, 'cascade_engaged = Fn{FlightMode, Bool}(==(CASCADE))', 'cascade_engaged = Fn{FlightMode, Bool}(!=(MANUAL))'),
    # the record's, spot-checked
    'tracker_reads_plant_γ': (SRC, '"sensing/γ_meas" => "tracker/γ_meas",', '"plant/γ" => "tracker/γ_meas",'),
    'qx_V_weight': (SRC, 'qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),\n                   qξ',
                    'qx = map(e -> 1 / e^2, (V = 4.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),\n                   qξ'),
    'latch_at_ins': (SRC, '''          sample_times = (latch = Relative(sensor_multipliers.air_data),))

"""
    tracker(linearization)''', '''          sample_times = (latch = Relative(sensor_multipliers.ins),))

"""
    tracker(linearization)'''),
}

def run(name):
    path, old, new = MUTANTS[name]
    dest = os.path.join(ROOT, name)
    if os.path.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(WT, dest, ignore=shutil.ignore_patterns('.git', 'design', 'docs'))
    target = os.path.join(dest, path)
    text = open(target).read()
    if text.count(old) != 1:
        shutil.rmtree(dest)
        return name, f'PATTERN COUNT {text.count(old)}'
    open(target, 'w').write(text.replace(old, new))
    out = subprocess.run(['julia', '--startup-file=no', '--project=examples/test', 'examples/test/runtests.jl', 'longitudinal'],
                         cwd=dest, capture_output=True, text=True)
    log = out.stdout + out.stderr
    open(os.path.join(ROOT, name + '.log'), 'w').write(log)
    failing = sorted(set(re.findall(r'^(.*?): (?:Test Failed|Error During Test) at', log, re.M)))
    lines = sorted(set(re.findall(r'test_longitudinal\.jl:(\d+)', log)), key=int)
    summary = [l for l in log.splitlines() if l.startswith('Longitudinal')]
    shutil.rmtree(dest)
    return name, (summary[-1] if summary else 'NO SUMMARY: ' + log[-300:]), failing, lines

if __name__ == '__main__':
    os.makedirs(ROOT, exist_ok=True)
    names = sys.argv[1:] or list(MUTANTS)
    with ThreadPoolExecutor(max_workers=4) as pool:
        for result in pool.map(run, names):
            name, summary = result[0], result[1]
            print('###', name, '|', re.sub(r'\s+', ' ', summary))
            for f in (result[2] if len(result) > 2 else []):
                print('    red:', f[:150])
            if len(result) > 3:
                print('    lines:', ' '.join(result[3]))
            sys.stdout.flush()
