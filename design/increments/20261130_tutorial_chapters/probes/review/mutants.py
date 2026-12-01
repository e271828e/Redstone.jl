# Apply each mutant alone to the review worktree, run the examples' longitudinal runner, record the
# failing expressions, restore the file with `git checkout`. Run from anywhere:
#   python3 -I mutants.py [names...]
import subprocess, os, re, sys
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3_review"
probes = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3_review_probes"
L = "examples/src/longitudinal.jl"
# (name, file, old, new, anchor)
mutants = [
    # section 4 of the notes
    ("S01_pitch_hold_reads_gamma", L, '"plant/θ" => "θ_ctl/y"', '"plant/γ" => "θ_ctl/y"', 'function pitch_hold('),
    ("S02_pitch_hold_Kp_-2.5", L, 'gains = (Kp = -2.0, Ki = -1.0)', 'gains = (Kp = -2.5, Ki = -1.0)', 'function pitch_hold('),
    ("S03_Iyy_2000", L, 'Iyy::Float64 = 1800.0', 'Iyy::Float64 = 2000.0', 'struct Longitudinal'),
    ("S04_pitch_hold_anchor_1_100", L, 'θ_ctl = Absolute(1//50)', 'θ_ctl = Absolute(1//100)', 'function pitch_hold('),
    ("S05_discrete_tier_dropped", L, 'discrete ? DiscretePID(; gains...) : PID(; gains...)', 'PID(; gains...)', 'function pitch_hold('),
    ("S06_q_ctl_Absolute_1_200", L, 'q_ctl = Relative(sensor_multipliers.imu)', 'q_ctl = Absolute(1//200)', 'function cascade('),
    ("S07_h_ctl_Kp_0.012", L, 'h_ctl = pid(Kp = 0.01,', 'h_ctl = pid(Kp = 0.012,', 'function cascade('),
    ("S08_h_noise_seed_8", L, 'GaussianWhiteNoise(seed = 7,', 'GaussianWhiteNoise(seed = 8,', 'function sensing('),
    ("S09_Cmq_-13", L, 'Cmq::Float64 = -12.0', 'Cmq::Float64 = -13.0', 'struct Longitudinal'),
    ("S10_q_ctl_Kp_-0.25", L, 'q_ctl = pid(Kp = -0.2,', 'q_ctl = pid(Kp = -0.25,', 'function cascade('),
    ("S11_cascade_Tt_0.05", L, 'Tt = 0.02, hold = true', 'Tt = 0.05, hold = true', 'function cascade('),
    ("S12_default_prefix", L, 'input_passthrough(g, "vehicle"; prefix = "")', 'input_passthrough(g, "vehicle")', 'approach(solution; noise_psd'),
    ("S13_V_ctl_Ki_0", L, 'V_ctl = pid(Kp = 0.2, Ki = 0.05,', 'V_ctl = pid(Kp = 0.2, Ki = 0.0,', 'function cascade('),
    ("S14_Bool_guard", L, 'gear.h_ground - u.h     # sign form', 'u.h <= gear.h_ground     # sign form', 'struct GroundContact'),
    ("S15_piloted_inputs_swapped", L, 'input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",\n                         "δe_pilot"',
     'input_wires = ("V_ref" => "cascade/V_ref", "h_ref" => "cascade/h_ref",\n                         "δe_pilot"', 'piloted(solution; noise_psd'),
    ("S16_checkpoint_boundary_plus_1", "src/sim.jl", 'Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary)\nend',
     'Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary + 1)\nend', 'function checkpoint(sim::Simulation)'),
    # the reviewer's own
    ("O01_h_ground_0.5", L, 'GroundContact(; h_ground = 0.0)', 'GroundContact(; h_ground = 0.5)', 'struct GroundContact'),
    ("O02_latch_at_ins", L, 'sample_times = (latch = Relative(sensor_multipliers.air_data),)', 'sample_times = (latch = Relative(sensor_multipliers.ins),)', 'selection(solution) ='),
    ("O03_cascade_Tt_0.03", L, 'Tt = 0.02, hold = true', 'Tt = 0.03, hold = true', 'function cascade('),
    ("O04_h_psd_2.0e-3", L, 'h = 1.8e-3,', 'h = 2.0e-3,', 'const sensor_noise_psd'),
    ("O05_elevator_lag_0.1", L, 'δe_lag = FirstOrderLag(τ = 0.05,', 'δe_lag = FirstOrderLag(τ = 0.1,', 'actuators(solution) ='),
    ("O06_h_ctl_limit_0.2", L, 'u_min = -0.26, u_max = 0.26', 'u_min = -0.2, u_max = 0.2', 'function cascade('),
    ("O07_theta_ctl_limit_0.4", L, 'θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5)', 'θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.4, u_max = 0.4)', 'function cascade('),
    ("O08_elevator_rate_0.5", L, 'RateLimiter(rising = 1.0,', 'RateLimiter(rising = 0.5,', 'actuators(solution) ='),
    ("O09_throttle_lag_0.6", L, 'δt_lag = FirstOrderLag(τ = 0.5,', 'δt_lag = FirstOrderLag(τ = 0.6,', 'actuators(solution) ='),
    ("O10_command_delay_at_ins", L, 'sample_times = (latch = Relative(sensor_multipliers.air_data),)',
     'sample_times = (latch = Relative(sensor_multipliers.air_data), command_δe = Relative(sensor_multipliers.ins))', 'selection(solution) ='),
    ("O11_V_ctl_Kp_0.25", L, 'V_ctl = pid(Kp = 0.2,', 'V_ctl = pid(Kp = 0.25,', 'function cascade('),
    ("O13_Cmdelta_e_sign", L, 'Cmδe::Float64 = -1.2', 'Cmδe::Float64 = 1.2', 'struct Longitudinal'),
    ("O14_CD0_0", L, 'CD0::Float64 = 0.03', 'CD0::Float64 = 0.0', 'struct Longitudinal'),
    ("O12_h_ctl_Ki_0.0008", L, 'h_ctl = pid(Kp = 0.01, Ki = 0.001,', 'h_ctl = pid(Kp = 0.01, Ki = 0.0008,', 'function cascade('),
]

def mutate(text, old, new, anchor):
    i = text.index(anchor); j = text.index(old, i)
    return text[:j] + new + text[j + len(old):]

wanted = set(sys.argv[1:])
out = open(os.path.join(probes, "mutants.out"), "a")
for name, rel, old, new, anchor in mutants:
    if wanted and name not in wanted:
        continue
    path = os.path.join(root, rel)
    original = open(path, encoding="utf-8").read()
    try:
        open(path, "w", encoding="utf-8").write(mutate(original, old, new, anchor))
        diff = subprocess.run(["git", "diff", "--stat"], cwd=root, capture_output=True, text=True).stdout.strip()
        r = subprocess.run(["julia", "--startup-file=no", "--project=examples/test", "examples/test/runtests.jl", "longitudinal"],
                           cwd=root, capture_output=True, text=True)
        text = r.stdout + r.stderr
        open(os.path.join(probes, "mutant_logs", name + ".log"), "w").write(text)
        fails = re.findall(r"Test Failed at (\S+)\n\s+Expression: (.*)", text)
        errors = re.findall(r"Error During Test at (\S+)", text)
        summary = [l for l in text.splitlines() if re.match(r"^(Longitudinal|Test Summary)", l)]
        out.write(f"=== {name}  [{diff}]\n" + "\n".join(summary) + "\n")
        for loc, expr in fails:
            out.write(f"  FAIL {loc.split('/')[-1]}  {expr}\n")
        for loc in errors:
            out.write(f"  ERROR {loc.split('/')[-1]}\n")
        out.write("\n"); out.flush()
    finally:
        subprocess.run(["git", "checkout", "--", rel], cwd=root)
out.close()
