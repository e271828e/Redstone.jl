# The fix's mutants: each applied alone, its routed file run under the sandbox
# flags, the file's text restored from memory (the tree holds uncommitted fixes,
# so no git checkout). Output: mutants.out beside this script.
import subprocess, sys, os
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mutants6.out")
MUTANTS = [
    ("E1 Vararg arm dropped", "src/diagnostics.jl", " ||\n                  P isa Core.TypeofVararg && isdefined(P, :T) && _entry_walks(P.T)", "", ["diagnostics", "build"]),
    ("E4 no recursion into parameters", "src/diagnostics.jl", "P isa DataType && any(_entry_walks, P.parameters)", "P isa DataType && any(p -> p === Marker, P.parameters)", ["diagnostics", "build"]),
]
cmd = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
       "--depwarn=yes", "--project=test", "test/runtests.jl"]
env = dict(os.environ, JULIA_LOAD_PATH="@")
with open(OUT, "a") as out:
    for name, rel, old, new, files in MUTANTS:
        path = os.path.join(WT, rel)
        text = open(path).read()
        assert text.count(old) == 1, (name, old)
        open(path, "w").write(text.replace(old, new))
        try:
            r = subprocess.run(cmd + files, cwd=WT, env=env, capture_output=True, text=True)
        finally:
            open(path, "w").write(text)
        tail = [l for l in (r.stdout + r.stderr).splitlines() if "Test Summary" in l or "Pass" in l or "Fail" in l or "Error" in l][-6:]
        verdict = "GREEN (survives)" if r.returncode == 0 else "RED"
        out.write(f"{name}: {verdict} (exit {r.returncode})\n" + "\n".join("    " + l for l in tail) + "\n")
        out.flush()
