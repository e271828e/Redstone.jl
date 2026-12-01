# Apply each mutant to the worktree, run the examples' tests, record the failing lines, restore.
import pathlib, re, shutil, subprocess, filecmp, sys
root = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3b")
src = root / "examples/src/longitudinal.jl"
tst = root / "examples/test/test_longitudinal.jl"
mutants = [
    ("M1 elevator lag 0.05 -> 0.1", src, "δe_lag = FirstOrderLag(τ = 0.05, x0 = solution.δe)", "δe_lag = FirstOrderLag(τ = 0.1, x0 = solution.δe)"),
    ("M2 guard non-localized (Bool)", src, "contact_guard(gear::GroundContact, (; u)) = gear.h_ground - u.h", "contact_guard(gear::GroundContact, (; u)) = u.h <= gear.h_ground"),
    ("M3 q_ctl Kp -0.2 -> -0.4", src, "\n             q_ctl = pid(Kp = -0.2,", "\n             q_ctl = pid(Kp = -0.4,"),
    ("M4 approach passthrough with the default prefix", src, 'input_passthrough(g, "vehicle"; prefix = "")', 'input_passthrough(g, "vehicle")'),
    ("M5 V_ctl Ki 0.05 -> 0.0", src, "\n             V_ctl = pid(Kp = 0.2, Ki = 0.05,", "\n             V_ctl = pid(Kp = 0.2, Ki = 0.0,"),
    ("M6 test descent at 1.6 m/s", tst, "function descend!(sim; sink_rate = 1.5)", "function descend!(sim; sink_rate = 1.6)"),
    ("M7 piloted's first two root inputs swapped", src, '''input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",
                         "δe_pilot"''', '''input_wires = ("V_ref" => "cascade/V_ref", "h_ref" => "cascade/h_ref",
                         "δe_pilot"'''),
    ("M8 Cmq -12 -> -11", src, "Cmq::Float64 = -12.0", "Cmq::Float64 = -11.0"),
    ("M9 elevator rate limit 1.0 -> 0.05", src, "δe_limiter = RateLimiter(rising = 1.0, s0 = solution.δe)", "δe_limiter = RateLimiter(rising = 0.05, s0 = solution.δe)"),
]
only = sys.argv[1:]
for name, path, old, new in mutants:
    if only and name.split()[0] not in only:
        continue
    text = path.read_text(encoding="utf-8")
    assert text.count(old) == 1, name
    backup = path.with_suffix(".jl.orig")
    shutil.copy(path, backup)
    path.write_text(text.replace(old, new), encoding="utf-8")
    try:
        run = subprocess.run(["julia", "--startup-file=no", "--project=examples", "-e", "using Pkg; Pkg.test()"],
                             cwd=root, capture_output=True, text=True, timeout=1200)
        out = run.stdout + run.stderr
    finally:
        shutil.copy(backup, path)
        backup.unlink()
    assert filecmp.cmp(path, path, shallow=False)
    fails = sorted(set(re.findall(r"(?:Test Failed|Error During Test) at [^\n]*test_longitudinal\.jl:(\d+)", out)), key=int)
    (pathlib.Path(__file__).parent / (name.split()[0] + ".log")).write_text(out)
    summary = [l for l in out.splitlines() if l.startswith("Longitudinal")]
    print(f"== {name}\n  failing lines: {fails}\n  {summary}", flush=True)
subprocess.run(["git", "status", "--short"], cwd=root)
subprocess.run(["git", "diff", "--stat"], cwd=root)
