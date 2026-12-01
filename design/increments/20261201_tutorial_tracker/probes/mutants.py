#!/usr/bin/env python3
"""Run each mutant alone on a copy of the worktree (design/ left out), the examples' longitudinal
testset, and report the summary line and the failing testsets. Usage: mutants.py [names...]"""
import os, shutil, subprocess, sys, re
from concurrent.futures import ThreadPoolExecutor
WT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4'
ROOT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_retune_probes/mut_model'
SRC = 'examples/src/longitudinal.jl'
MUTANTS = {
    # lqr_gains
    'weights_by_position': (SRC, '    [weights[label] for label in labels]', '    collect(values(weights))'),
    'no_name_check': (SRC, '''    Set(keys(weights)) == Set(labels) || throw(ArgumentError(
        "`$keyword` names $(keys(weights)), where the linearization's labels are $labels"))
''', ''),
    'K_int_negated': (SRC, 'K_int = SMatrix{size(K_ξ)...}(K_ξ))', 'K_int = SMatrix{size(K_ξ)...}(-K_ξ))'),
    'qx_V_weight': (SRC, 'qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),\n                   qξ',
                    'qx = map(e -> 1 / e^2, (V = 4.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),\n                   qξ'),
    # K11: the weights before the retune
    'qx_old_weights': (SRC, 'qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),\n                   qξ',
                       'qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.05, θ = 0.05, q = 0.2, h = 20.0)),\n                   qξ'),
    # tracker
    'x_trim_off': (SRC, 'x_trim = x₀,', 'x_trim = x₀ .+ [0, 0, 0, 0, 1],'),
    'tracker_at_ins': (SRC, 'sample_times = (lqr = Relative(sensor_multipliers.imu),))', 'sample_times = (lqr = Relative(sensor_multipliers.ins),))'),
    'tracker_Tt_2': (SRC, 'z_trim = y₀, Tt = 0.02,', 'z_trim = y₀, Tt = 2.0,'),
    'tracker_reads_plant_γ': (SRC, '"sensing/γ_meas" => "tracker/γ_meas",', '"plant/γ" => "tracker/γ_meas",'),
    'tracker_always_engaged': (SRC, 'engaged -> SVector(engaged, engaged)', 'engaged -> SVector(true, true)'),
    # selection
    'latch_default': (SRC, '''          sample_times = (latch = Relative(sensor_multipliers.air_data),))

"""
    tracker(linearization)''', '''          sample_times = (;))

"""
    tracker(linearization)'''),
    'flags_swapped': (SRC, 'cascade_engaged = Fn{FlightMode, Bool}(==(CASCADE)), tracker_engaged = Fn{FlightMode, Bool}(==(TRACKER))',
                      'cascade_engaged = Fn{FlightMode, Bool}(==(TRACKER)), tracker_engaged = Fn{FlightMode, Bool}(==(CASCADE))'),
    'selects_swapped': (SRC, '"δe_cascade" => "select_δe/CASCADE",\n                         "δe_tracker" => "select_δe/TRACKER",',
                        '"δe_cascade" => "select_δe/TRACKER",\n                         "δe_tracker" => "select_δe/CASCADE",'),
    # γ sensing
    'γ_seed_shared': (SRC, 'GaussianWhiteNoise(seed = 13, psd = noise_psd.γ)', 'GaussianWhiteNoise(seed = 5, psd = noise_psd.γ)'),
    'γ_density_up': (SRC, 'γ = 5.0e-9, h = 1.8e-3', 'γ = 2.0e-8, h = 1.8e-3'),
    'γ_from_θ': (SRC, '"γ" => "γ_meas/truth"', '"θ" => "γ_meas/truth"'),
    'γ_at_air_data_rate': (SRC, '''    ins = Group((; θ_noise''', '''    ins = Group((; θ_noise'''),  # placeholder, replaced below
    'flight_modes_drops_noise_psd': (SRC, 'Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),\n             tracker = tracker(linearization)',
                                     'Group((; plant = Longitudinal(), sensing = sensing(), cascade = cascade(standby = true),\n             tracker = tracker(linearization)'),
    'tracker_no_label_check': (SRC, """    (x_labels, u_labels, y_labels) == ((:V, :γ, :θ, :q, :h), (:δe, :δt), (:h, :V)) || throw(ArgumentError(
        "the tracker packs the labels (V, γ, θ, q, h), (δe, δt) and (h, V); the linearization has " *
        "$x_labels, $u_labels and $y_labels"))
""", ''),
}
del MUTANTS['γ_at_air_data_rate']

def run(name):
    path, old, new = MUTANTS[name]
    dest = os.path.join(ROOT, name)
    if os.path.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(WT, dest, ignore=shutil.ignore_patterns('.git', 'design'))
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
    with ThreadPoolExecutor(max_workers=4) as pool:
        for result in pool.map(run, names):
            name, summary = result[0], result[1]
            print('###', name, '|', re.sub(r'\s+', ' ', summary))
            for f in (result[2] if len(result) > 2 else []):
                print('    red:', f[:150])
            sys.stdout.flush()
