#!/usr/bin/env python3
# Each mutant is applied to the worktree alone, the routed files run, and the
# file put back. A mutant is red when the run reports a failure or an error.
import subprocess, sys, pathlib
WT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors")
OUT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/mutants.out")
MUTANTS = [
    ("M1 the store's struct arm calls the constructor", "src/leaves.jl",
     "    Expr(:new, P, args...)\n", "    Expr(:call, P, args...)\n"),
    ("M2 a function type is not opaque", "src/leaves.jl",
     "(P <: Function || !isbitstype(P))", "!isbitstype(P)"),
    ("M3 the position walk skips a primitive type", "src/leaves.jl",
     "    _unstored_primitive(P) && return (prefix, P)\n", ""),
    ("M4 placement calls every refusal mutable", "src/build.jl",
     "reason = _stored_mutable(refused_type) ? :mutable : :primitive,", "reason = :mutable,"),
    ("M5 a number's zero is not framed by name", "src/declare.jl",
     'throw(DiagnosticError(UserCodeFraming(fn = "zero", inner = P, cause = err)))', "rethrow()"),
    ("M6 the fields' fallback restored", "src/declare.jl",
     "probe_value(::Type{P}) where {P} = throw(ProbeValueMiss(:no_method, P, nothing))",
     "probe_value(::Type{P}) where {P} = reconstruct(P, Any[l for F in fieldtypes(P) for l in _leaf_values(synthesize_probe_value(F))], 0)"),
    ("M7 the names lose the SArray index spelling", "src/leaves.jl",
     "    P <: SArray ?\n        ((string", "    false ?\n        ((string"),
    ("M8 the chain's array method widened to any static array", "src/declare.jl",
     "probe_value(::Type{P}) where {P<:SArray} =", "probe_value(::Type{P}) where {P<:StaticArray} ="),
    ("M9 the miss message drops the wrapper", "src/diagnostics.jl",
     "if the type is yours, or wrap it in a struct of \" *\n    \"your own and define the method on that (§9.3)\"",
     "if the type is yours (§9.3)\""),
]
only = sys.argv[1:]
with OUT.open("a") as log:
    for label, rel, old, new in MUTANTS:
        if only and label.split()[0] not in only:
            continue
        path = WT / rel
        original = path.read_text()
        assert original.count(old) == 1, (label, original.count(old))
        path.write_text(original.replace(old, new))
        try:
            run = subprocess.run(
                ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--project=test",
                 "test/runtests.jl", "leaves", "build", "diagnostics"],
                cwd=WT, capture_output=True, text=True, env={**__import__("os").environ, "JULIA_LOAD_PATH": "@"})
            text = run.stdout + run.stderr
            red = run.returncode != 0 or " Fail " in text or "Error During Test" in text
            failing = sorted({l.split(":")[0].strip() for l in text.splitlines()
                              if "Test Failed at" in l or "Error During Test at" in l})
            log.write(f"{label}: {'RED' if red else 'SURVIVED'}; exit {run.returncode}; "
                      f"testsets: {'; '.join(failing)[:600]}\n")
            log.flush()
        finally:
            path.write_text(original)
