# Apply one mutant edit to the scratch copy, run a probe there, restore.
import sys, subprocess, pathlib
root = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review_probes/mut")
path, old, new, probe = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
f = root / path
orig = f.read_text()
assert orig.count(old) == 1, (path, old)
try:
    f.write_text(orig.replace(old, new))
    r = subprocess.run(["julia", f"--project={root}/test", "--startup-file=no", probe, str(root)],
                       cwd=root, capture_output=True, text=True)
    out = [l for l in (r.stdout + r.stderr).splitlines() if not l.lstrip().startswith(("[", "@"))]
    print("\n".join(out[-8:]))
finally:
    f.write_text(orig)
