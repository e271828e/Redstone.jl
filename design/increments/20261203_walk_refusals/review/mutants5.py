# Reviewer's mutant runner: builders' sixteen plus own (R*). Restores with git checkout.
import subprocess, sys
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review"
M = [
 ("M0", None, None, None, "leaves build diagnostics"),
 ("E1", "src/diagnostics.jl", " ||\n                  P isa Core.TypeofVararg && isdefined(P, :T) && _entry_walks(P.T)", "", "diagnostics build"),
 ("E2", "src/diagnostics.jl", "_entry_walks(P) = P === Marker || P isa DataType", "_entry_walks(P) = P isa DataType", "diagnostics build"),
 ("E3", "src/diagnostics.jl", "d.leaf === nothing && _entry_walks(d.declared) &&", "d.leaf === nothing &&", "diagnostics build"),
 ("E4", "src/diagnostics.jl", "P isa DataType && any(_entry_walks, P.parameters)", "P isa DataType && any(p -> p === Marker, P.parameters)", "diagnostics build"),
 ("E5", "src/diagnostics.jl", "d.leaf === nothing && _entry_walks(d.declared) &&", "_entry_walks(d.declared) &&", "diagnostics build"),
]
FN = {"leaves": "test_leaves", "build": "build_port_type_refusals", "linearize": "test_linearize",
      "diagnostics": "diagnostics_kind_set", "buildall": "test_build", "show": "test_show", "descriptor": "test_descriptor"}
only = sys.argv[1:]
for mid, f, old, new, groups in M:
    if only and mid not in only: continue
    if f:
        path = f"{WT}/{f}"
        s = open(path).read()
        assert s.count(old) == 1, (mid, old)
        open(path, "w").write(s.replace(old, new))
    calls = "; ".join(f"RedstoneTests.{FN[g]}()" for g in groups.split())
    code = ('include("test/RedstoneTests.jl"); using Test; '
            'try; @testset "' + mid + '" begin ' + calls + ' end; println("RESULT ' + mid + ' GREEN"); '
            'catch e; println("RESULT ' + mid + ' RED ", first(sprint(showerror, e), 200)); end')
    try:
        out = subprocess.run(["julia", "--project=test", "--startup-file=no", "-e", code], cwd=WT,
                             capture_output=True, text=True).stdout
    finally:
        if f: subprocess.run(["git", "checkout", "--", f], cwd=WT, check=True)
    line = [l for l in out.splitlines() if l.startswith("RESULT")]
    print(mid, groups, "|", line[0] if line else "NO RESULT: " + out[-300:].replace("\n", " "), flush=True)
st = subprocess.run(["git", "status", "--short"], cwd=WT, capture_output=True, text=True).stdout
print("worktree status after:", repr(st))
