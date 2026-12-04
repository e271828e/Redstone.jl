# Reviewer's mutant runner: builders' sixteen plus own (R*). Restores with git checkout.
import subprocess, sys
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review"
M = [
 ("M0", None, None, None, "leaves build linearize diagnostics"),
 ("M1", "src/leaves.jl", "ismutabletype(P) || P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))", "ismutabletype(P)", "leaves build"),
 ("M2", "src/leaves.jl", "    _stored_mutable(P) && return (prefix, P)", "    ismutabletype(P) && return (prefix, P)", "leaves build"),
 ("M3", "src/leaves.jl", "!isempty(P.parameters) && !_stored_mutable(P) || return P", "!isempty(P.parameters) && !ismutabletype(P) || return P", "leaves build"),
 ("M4", "src/leaves.jl", "P <: StaticArray && isconcretetype(P) && any(", "P <: StaticArray && any(", "leaves"),
 ("M5", "src/leaves.jl", "        err isa TypeError || rethrow()\n        nothing", "        rethrow()", "leaves build"),
 ("M6", "src/leaves.jl", "walked_type !== nothing && walked_type <: P", "walked_type === nothing || walked_type <: P", "leaves build"),
 ("M7", "src/assembly.jl", "elseif tier === CONTINUOUS && !_is_marker(P) && _walked_type(Marker, P) === nothing", "elseif false", "build"),
 ("M8", "src/assembly.jl", "elseif tier === CONTINUOUS && !_is_marker(P) && _walked_type", "elseif tier === CONTINUOUS && _walked_type", "build"),
 ("M9", "src/assembly.jl", "elseif tier === CONTINUOUS && !_is_marker(P) && _walked_type", "elseif !_is_marker(P) && _walked_type", "build"),
 ("M10", "src/build.jl", "    walked_type = _walked_type(T, P_F)", "    walked_type = retype(T, P_F)", "build"),
 ("M11", "src/build.jl", "walked_types[k] === nothing ? isconcretetype(input_type) :", "walked_types[k] === nothing ? false :", "build linearize"),
 ("M12", "src/build.jl", "walked_types = [_walked_type(T, root_type)", "walked_types = [retype(T, root_type)", "build linearize"),
 ("M13", "src/linearize.jl", "walked_type = _walked_type(T, root_type)", "walked_type = retype(T, root_type)", "linearize"),
 ("M15", "src/diagnostics.jl", "    d.leaf === nothing && _walked_type(Marker, d.observed) === nothing &&\n", "    false &&\n", "diagnostics"),
 ("M16", "src/diagnostics.jl", "\"bound only narrows that parameter, widen it to admit any `Real` and the entry \" *\n               \"walks, which keeps the derivative through the port; otherwise ", "\"", "diagnostics"),
 ("M14", "src/diagnostics.jl", "    d.reason === :scalar_bound &&\n", "    false &&\n", "diagnostics"),
]
M += [
 ("R17", "src/build.jl", "    walked_type === nothing && return P_F\n", "", "build"),
 ("R19", "src/build.jl", "walked_types[k] === nothing ? isconcretetype(input_type) :", "walked_types[k] === nothing ? true :", "buildall show descriptor linearize"),
 ("R21", "src/leaves.jl", "        err isa TypeError || rethrow()\n", "", "leaves build"),
 ("R22", "src/assembly.jl", "declared = written, reason = :scalar_bound", "declared = P, reason = :scalar_bound", "buildall diagnostics"),
 ("R23", "src/diagnostics.jl", "    d.leaf === nothing && _walked_type(Marker, d.observed) === nothing &&\n", "    _walked_type(Marker, d.observed) === nothing &&\n", "diagnostics buildall"),
 ("R24", "src/diagnostics.jl", "    d.leaf === nothing && _walked_type(Marker, d.observed) === nothing &&\n", "    d.leaf === nothing &&\n", "diagnostics"),
 ("R26", "src/assembly.jl", "!_is_marker(P) && _walked_type(Marker, P) === nothing", "!_is_marker(P) && _walked_type(ProbeDual, P) === nothing", "build"),
 ("R32", "src/leaves.jl", "any(ismutabletype, fieldtypes(P))", "all(ismutabletype, fieldtypes(P))", "leaves build"),
 ("R33", "src/leaves.jl", "    V <: P && return true\n    walked_type", "    walked_type", "leaves build"),
 ("R34", "src/build.jl", "    walked_type === nothing && return P_F\n", "    walked_type === nothing && return Any\n", "build"),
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
