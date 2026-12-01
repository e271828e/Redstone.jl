#!/usr/bin/env python3
"""The page agent's mutants for the pins it added, on the first prototyper's driver: each mutant alone
on a copy of the worktree (design/ and docs/ left out), the examples' longitudinal testset, and the
summary line and the failing testsets. Usage: mutants_page.py [names...]"""
import os, shutil, subprocess, sys, re
from concurrent.futures import ThreadPoolExecutor
WT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4'
ROOT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_retune_probes/mut_page'
SRC = 'examples/src/longitudinal.jl'
MUTANTS = {
    # the default weights: the gains, so the state feedback and the eigenvalues
    'qx_γ_weight': (SRC, 'function lqr_gains(linearization; qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1,',
                    'function lqr_gains(linearization; qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.08,'),
    # the cascade's altitude loop: its climb on chapter 9's model
    'cascade_h_Kp': (SRC, 'h_ctl = pid(Kp = 0.01, Ki = 0.001', 'h_ctl = pid(Kp = 0.011, Ki = 0.001'),
    # the latch at the INS's multiplier: every handover's tick and jump
    'latch_at_ins': (SRC, '''          sample_times = (latch = Relative(sensor_multipliers.air_data),))

"""
    tracker(linearization)''', '''          sample_times = (latch = Relative(sensor_multipliers.ins),))

"""
    tracker(linearization)'''),
    # the tracker reads the true pitch angle: less noise at the tracker's command
    'tracker_reads_plant_θ': (SRC, '"sensing/θ_meas" => "tracker/θ_meas"', '"plant/θ" => "tracker/θ_meas"'),
    # the pitch-rate loop's gain: the cascade's command noise
    'q_ctl_Kp': (SRC, 'q_ctl = pid(Kp = -0.2, Ki = -0.4', 'q_ctl = pid(Kp = -0.25, Ki = -0.4'),
    # a slower elevator lag: the noise behind the actuator
    'δe_lag_slower': (SRC, 'δe_lag = FirstOrderLag(τ = 0.05', 'δe_lag = FirstOrderLag(τ = 0.1'),
    # second round: the pins the first round left green
    'cascade_h_Ki': (SRC, 'h_ctl = pid(Kp = 0.01, Ki = 0.001', 'h_ctl = pid(Kp = 0.01, Ki = 0.002'),
    'V_ctl_Kp': (SRC, 'V_ctl = pid(Kp = 0.2, Ki = 0.05', 'V_ctl = pid(Kp = 0.3, Ki = 0.05'),
    'tracker_Tt_005': (SRC, 'z_trim = y₀, Tt = 0.02,', 'z_trim = y₀, Tt = 0.05,'),
    # third round: the throttle's jump to the tracker at 150.2 s
    'r_δt_weight': (SRC, 'r = map(e -> 1 / e^2, (δe = 0.2, δt = 0.3)))\n    (; A', 'r = map(e -> 1 / e^2, (δe = 0.2, δt = 0.2)))\n    (; A'),
    'V_noise_up': (SRC, 'γ = 5.0e-9, h = 1.8e-3, V = 4.0e-5)', 'γ = 5.0e-9, h = 1.8e-3, V = 1.6e-4)'),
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
        return name, f'PATTERN COUNT {text.count(old)}'
    open(target, 'w').write(text.replace(old, new))
    out = subprocess.run(['julia', '--startup-file=no', '--project=examples/test', 'examples/test/runtests.jl', 'longitudinal'],
                         cwd=dest, capture_output=True, text=True)
    log = out.stdout + out.stderr
    open(os.path.join(ROOT, name + '.log'), 'w').write(log)
    failing = sorted(set(re.findall(r'^(.*?): (?:Test Failed|Error During Test) at', log, re.M)))
    summary = [l for l in log.splitlines() if l.startswith('Longitudinal')]
    shutil.rmtree(dest)
    return name, (summary[-1] if summary else 'NO SUMMARY: ' + log[-300:]), failing

if __name__ == '__main__':
    os.makedirs(ROOT, exist_ok=True)
    names = sys.argv[1:] or list(MUTANTS)
    with ThreadPoolExecutor(max_workers=3) as pool:
        for result in pool.map(run, names):
            name, summary = result[0], result[1]
            print('###', name, '|', re.sub(r'\s+', ' ', summary))
            for f in (result[2] if len(result) > 2 else []):
                print('    red:', f[:150])
            sys.stdout.flush()
