# Runs each mutant of the tracker by label against the examples' tests, in the
# worktree named_ports_tracker, and prints the testsets each one turns red.
import re, subprocess
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_tracker"
path = root + "/examples/src/longitudinal.jl"
base = open(path, encoding="utf-8").read()
mutants = [
    ("T1 the limits by position", "u_min = SVector(values(u_min[u_labels])), u_max = SVector(values(u_max[u_labels])),",
     "u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 1.0),"),
    ("T2 the state's pack in a fixed order", "x_pack = Pack{Float64, x_labels}()", "x_pack = Pack{Float64, (:V, :γ, :θ, :q, :h)}()"),
    ("T3 the unpack in a fixed order", "u_unpack = Unpack{Float64, u_labels}()", "u_unpack = Unpack{Float64, (:δe, :δt)}()"),
    ("T4 the two output packs in a fixed order", "z_pack = Pack{Float64, y_labels}(),\n             z_ref_pack = Pack{Float64, y_labels}()",
     "z_pack = Pack{Float64, (:h, :V)}(),\n             z_ref_pack = Pack{Float64, (:h, :V)}()"),
    ("T5 the tracking pack in a fixed order", "track_pack = Pack{Float64, u_labels}()", "track_pack = Pack{Float64, (:δe, :δt)}()"),
]
try:
    for label, old, new in mutants:
        assert base.count(old) == 1, (label, base.count(old))
        open(path, "w", encoding="utf-8").write(base.replace(old, new))
        run = subprocess.run(["julia", "--startup-file=no", "--project=examples", "-e", "using Pkg; Pkg.test()"],
                             cwd=root, capture_output=True, text=True)
        out = run.stdout + run.stderr
        total = [l for l in out.splitlines() if re.match(r"^Longitudinal +\|", l)]
        red = sorted({l.split(":")[0][:90] for l in out.splitlines() if ": Test Failed at" in l or ": Error During Test at" in l})
        print(label, "| exit", run.returncode, "|", re.sub(r" +", " ", total[0]) if total else "no summary", flush=True)
        for name in red:
            print("    red:", name, flush=True)
finally:
    open(path, "w", encoding="utf-8").write(base)
