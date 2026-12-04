#!/usr/bin/env python3
# The rebase's mutants: mutants2.py's fifteen on the rebased tree, and M16.
# Each is applied to the worktree alone, its routed files run under the gate's
# flags, and the files put back. A mutant is red when the run reports a failure
# or an error. Never run beside another run in the worktree.
import subprocess, sys, pathlib, os
WT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors")
OUT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/rb_mutants.out")
CORE = ["leaves", "build", "diagnostics"]
MUTANTS = [
    ("M1 the store's struct arm calls the constructor", CORE,
     [("src/leaves.jl", "    Expr(:new, P, args...)\n", "    Expr(:call, P, args...)\n")]),
    ("M2 a function type is not opaque", CORE,
     [("src/leaves.jl", "(P <: Function || !isbitstype(P))", "!isbitstype(P)")]),
    ("M3 the position walk skips a primitive type", CORE,
     [("src/leaves.jl", "    _unstored_primitive(P) && return (prefix, P)\n", "")]),
    ("M4 placement calls every refusal mutable", CORE,
     [("src/build.jl", "reason = ismutabletype(refused_type) ? :mutable : :primitive,", "reason = :mutable,")]),
    ("M5 a number's zero is not framed by name", CORE,
     [("src/declare.jl", 'throw(DiagnosticError(UserCodeFraming(fn = "zero", inner = P, cause = err)))', "rethrow()")]),
    ("M6 the fields' fallback restored", CORE,
     [("src/declare.jl", "probe_value(::Type{P}) where {P} = throw(ProbeValueMiss(:no_method, P, nothing))",
       "probe_value(::Type{P}) where {P} = reconstruct(P, Any[l for F in fieldtypes(P) for l in _leaf_values(synthesize_probe_value(F))], 0)")]),
    ("M7 the names lose the SArray index spelling", CORE,
     [("src/leaves.jl", "    P <: SArray ?\n        ((string", "    false ?\n        ((string")]),
    ("M8 the chain's array method widened to any static array", CORE,
     [("src/declare.jl", "probe_value(::Type{P}) where {P<:SArray} =", "probe_value(::Type{P}) where {P<:StaticArray} =")]),
    ("M9 the miss message drops the wrapper", CORE,
     [("src/diagnostics.jl",
       "if the type is yours, or wrap it in a struct of \" *\n    \"your own and define the method on that (§9.3)\"",
       "if the type is yours (§9.3)\"")]),
    ("M10 the static-array clause of the storage check restored", CORE,
     [("src/leaves.jl", "    ismutabletype(P) && return (prefix, P)       #",
       "    (ismutabletype(P) || P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))) && return (prefix, P)       #"),
      ("src/leaves.jl", "    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P",
       "    P isa DataType && !isempty(P.parameters) && !(ismutabletype(P) || P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))) || return P")]),
    ("M11 the index step widened back to any static array", ["readers", "linearize"],
     [("src/readers.jl", "            in_hand <: SArray ||\n                return LeafRefusal(:not_indexable",
       "            in_hand <: StaticArray ||\n                return LeafRefusal(:not_indexable")]),
    ("M12 the .name step refused on every static array", ["readers", "linearize"],
     [("src/readers.jl", "            if in_hand <: Union{Real,Enum,SArray} ||",
       "            if in_hand <: Union{Real,Enum,StaticArray} ||")]),
    ("M13 the descriptor reads any static array as a vector", ["descriptor"],
     [("src/descriptor.jl", "    if face_type <: SArray\n", "    if face_type <: StaticArray\n")]),
    ("M14 the operating point lifted by convert, not _embed", ["linearize"],
     [("src/linearize.jl", "scatter_cell!(seeded_exec.store, addr, _embed(_port_type(addr), value, T))",
       "scatter_cell!(seeded_exec.store, addr, convert(_port_type(addr), value))")]),
    ("M15 the zero-argument arm restored in the chain", ["build"],
     [("src/declare.jl", "probe_value(::Type{P}) where {P} = throw(ProbeValueMiss(:no_method, P, nothing))",
       "probe_value(::Type{P}) where {P} = hasmethod(P, Tuple{}) ? P() : throw(ProbeValueMiss(:no_method, P, nothing))")]),
    # Added at the rebase: the fix's stand-in branch of `pinning_consumers` reads
    # this patch's walk of a static array over mutable storage.
    ("M16 the static-array clause restored at pinning_consumers' root walk", ["build"],
     [("src/build.jl", "    walked_types = [_walked_type(T, root_type) for root_type in structure.root_types]\n",
       "    walked_types = [root_type <: StaticArray && isconcretetype(root_type) && any(ismutabletype, fieldtypes(root_type)) ? root_type : _walked_type(T, root_type) for root_type in structure.root_types]\n")]),
]
only = sys.argv[1:]
with OUT.open("a") as log:
    for label, files, edits in MUTANTS:
        if only and label.split()[0] not in only:
            continue
        originals = {}
        for rel, old, new in edits:
            path = WT / rel
            text = originals.setdefault(rel, path.read_text()) if rel not in originals else path.read_text()
            assert text.count(old) == 1, (label, rel, text.count(old))
            path.write_text(text.replace(old, new))
        try:
            run = subprocess.run(
                ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
                 "--depwarn=yes", "--project=test", "test/runtests.jl", *files],
                cwd=WT, capture_output=True, text=True, env={**os.environ, "JULIA_LOAD_PATH": "@"})
            text = run.stdout + run.stderr
            red = run.returncode != 0 or " Fail " in text or "Error During Test" in text
            failing = sorted({l.split(":")[0].strip() for l in text.splitlines()
                              if "Test Failed at" in l or "Error During Test at" in l})
            log.write(f"{label} [{' '.join(files)}]: {'RED' if red else 'SURVIVED'}; exit {run.returncode}; "
                      f"testsets: {'; '.join(failing)[:700]}\n")
            log.flush()
        finally:
            for rel, text in originals.items():
                (WT / rel).write_text(text)
