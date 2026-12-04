# Reviewer's mutant runner: builders' sixteen plus own (R*). Restores with git checkout.
import subprocess, sys
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review"
M = [
 ("M0", None, None, None, "leaves build linearize diagnostics"),
 ("R22", "src/assembly.jl", "declared = written, reason = :scalar_bound", "declared = P, reason = :scalar_bound", "build"),
 ("N1", "src/build.jl", "_walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])", "input_type", "build"),
 ("N2", "src/build.jl", "_walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])", "_walked_type(T, declared_at(u_types, entry.instance, entry.tier, T)[face])", "buildall show descriptor linearize"),
 ("N3", "src/build.jl", "elseif !_accepts_wire(marker_types[k], P_F, Marker)", "elseif !_accepts_wire(consumer_types[k], P_F, Marker)", "build"),
 ("N4", "src/build.jl", "elseif !_accepts_wire(marker_types[k], P_F, Marker)", "elseif !_accepts_wire(marker_types[k], P_F, Float64)", "buildall"),
 ("N5", "src/build.jl", "leaf = nothing, declared = marker_types[k],", "leaf = nothing, declared = consumer_types[k],", "build"),
 ("N6", "src/build.jl", "producer_path = \"\", producer_port = face,\n                                                      leaf = nothing,", "producer_path = \"\", producer_port = face,\n                                                      leaf = \"\",", "build"),
 ("N8", "src/build.jl", "push!(marker_types, ins_M[ci][consumer_face])", "push!(marker_types, ins_F[ci][consumer_face])", "build"),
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
