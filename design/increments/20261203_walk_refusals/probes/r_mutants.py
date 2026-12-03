# Applies one mutant to the worktree, runs the named test functions in a fresh
# process, restores the file. Usage: python3 mutants.py  (runs them all)
import subprocess, shutil, sys
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_rebased"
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
FN = {"leaves": "test_leaves", "build": "build_port_type_refusals", "linearize": "test_linearize",
      "diagnostics": "diagnostics_kind_set"}
only = sys.argv[1:]
for mid, f, old, new, groups in M:
    if only and mid not in only: continue
    path = f"{WT}/{f}" if f else None
    if path:
        src = open(path).read()
        assert src.count(old) == 1, (mid, old)
        shutil.copy(path, path + ".orig")
        open(path, "w").write(src.replace(old, new))
    calls = "; ".join(f"RedstoneTests.{FN[g]}()" for g in groups.split())
    code = ('include("test/RedstoneTests.jl"); using Test; '
            'try; @testset "' + mid + '" begin ' + calls + ' end; println("RESULT ' + mid + ' GREEN"); '
            'catch e; println("RESULT ' + mid + ' RED ", first(sprint(showerror, e), 200)); end')
    try:
        out = subprocess.run(["julia", "--project=test", "--startup-file=no", "-e", code], cwd=WT,
                             capture_output=True, text=True).stdout
    finally:
        if path: shutil.move(path + ".orig", path)
    line = [l for l in out.splitlines() if l.startswith("RESULT")]
    print(mid, groups, "|", line[0] if line else "NO RESULT: " + out[-300:].replace("\n", " "), flush=True)
