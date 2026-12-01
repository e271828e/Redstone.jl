# Apply each source mutant to examples/src/longitudinal.jl, run the examples' tests, restore.
import subprocess, os, re
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3a"
src = os.path.join(root, "examples/src/longitudinal.jl")
original = open(src, encoding="utf-8").read()
mutants_all = [
    ("pitch_hold Kp -2.5", 'gains = (Kp = -2.0, Ki = -1.0)', 'gains = (Kp = -2.5, Ki = -1.0)'),
    ("pitch_hold anchor 1//100", 'θ_ctl = Absolute(1//50)', 'θ_ctl = Absolute(1//100)'),
    ("Longitudinal Iyy 2000", 'Iyy::Float64 = 1800.0', 'Iyy::Float64 = 2000.0'),
    ("q_ctl anchored at 1//200", 'q_ctl = Relative(sensor_multipliers.imu)', 'q_ctl = Absolute(1//200)'),
    ("h_ctl Kp 0.012", 'h_ctl = pid(Kp = 0.01,', 'h_ctl = pid(Kp = 0.012,'),
    ("h noise seed 8", 'GaussianWhiteNoise(seed = 7,', 'GaussianWhiteNoise(seed = 8,'),
]
# Round 3, each replaced at its first occurrence after `anchor`.
mutants = [
    ("pitch_hold reads γ", '"plant/θ" => "θ_ctl/y"', '"plant/γ" => "θ_ctl/y"', 'function pitch_hold('),
    ("pitch_hold discrete tier dropped", 'discrete ? DiscretePID(; gains...) : PID(; gains...)', 'PID(; gains...)', 'function pitch_hold('),
    ("Longitudinal Iyy 2000", 'Iyy::Float64 = 1800.0', 'Iyy::Float64 = 2000.0', '@kwdef struct Longitudinal'),
]
def mutate(text, old, new, anchor):
    i = text.index(anchor); j = text.index(old, i)
    return text[:j] + new + text[j + len(old):]
out = open(os.path.join(root, "../tutorial_3a_probes/mutants3.out"), "w")
try:
    for name, old, new, anchor in mutants:
        open(src, "w", encoding="utf-8").write(mutate(original, old, new, anchor))
        r = subprocess.run(["julia", "--startup-file=no", "--project=examples", "-e", "using Pkg; Pkg.test()"],
                           cwd=root, capture_output=True, text=True)
        text = r.stdout + r.stderr
        fails = sorted(set(re.findall(r"Test Failed at .*?\n  Expression: (.*)", text)))
        heads = sorted(set(m for m in re.findall(r"^(\s+chapter [^|]*?)\s*\|", text, re.M)))
        summary = [l for l in text.splitlines() if l.startswith("Longitudinal")]
        out.write(f"=== {name}\n{summary}\nfailing testsets:\n" + "\n".join(h.strip() for h in heads) + "\n\n")
        out.flush()
finally:
    open(src, "w", encoding="utf-8").write(original)
out.close()
