#!/usr/bin/env python3
# The fixer's mutants: each fix reverted alone, and the review's three survivors
# M17, M20 and M21. Each is applied to the worktree alone, its routed files run
# under the gate's flags, and the files put back. A mutant is red when the run
# reports a failure or an error. Never run beside another run in the worktree.
import subprocess, sys, pathlib, os
WT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix")
OUT = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_probes/fx_mutants.out")
MUTANTS = [
    ("X1 F1 reverted: the value walk opens an isbits function type", ["leaves", "build"],
     [("src/leaves.jl", "_leaf_values(value) = isbits(value) && !_opaque(typeof(value)) ?",
       "_leaf_values(value) = isbits(value) ?")]),
    ("X3a F3 reverted in resolve_leaf: the index step enters an opaque SArray", ["readers"],
     [("src/readers.jl",
       "                return LeafRefusal(:not_indexable, _step_string(step), in_hand)\n"
       "            _opaque(in_hand) && return LeafRefusal(:opaque_leaf, _step_string(step), in_hand)\n",
       "                return LeafRefusal(:not_indexable, _step_string(step), in_hand)\n")]),
    ("X3b F3 reverted in _kind_marker: an opaque SArray marked vector", ["descriptor"],
     [("src/descriptor.jl", "        _opaque(face_type) && return (kind = \"opaque\",)\n        shape", "        shape")]),
    ("X5 F5 reverted: the pin hint at an opaque leaf the entry walks", ["diagnostics"],
     [("src/leaves.jl", "    _accepts(P, V, T, true) ?\n", "    false ?\n")]),
    ("X9 F9 reverted: the primitive message names the type twice at the top", ["diagnostics"],
     [("src/diagnostics.jl", '(d.position == "" ? "is a primitive type" :',
       '(d.position == "" ? "holds `$(last(unstorable_position(d.declared)))`" :')]),
    ("M17 the tap remedy reads any static array as an SArray", ["linearize", "diagnostics"],
     [("src/diagnostics.jl", "    d.declared <: SArray ?\n        \", so write one tap per component",
       "    d.declared <: StaticArray ?\n        \", so write one tap per component")]),
    ("M20 the wrong-type source tests Real, not Number", ["diagnostics"],
     [("src/diagnostics.jl", "source = d.inner <: Number ?", "source = d.inner <: Real ?")]),
    ("M21 a mutable callable is an opaque leaf", ["leaves", "build"],
     [("src/leaves.jl", "(isconcretetype(P) && !ismutabletype(P) && (P <: Function || !isbitstype(P)))",
       "(isconcretetype(P) && (P <: Function || !ismutabletype(P) && !isbitstype(P)))")]),
]
only = sys.argv[1:]
with OUT.open("a") as log:
    for label, files, edits in MUTANTS:
        if only and label.split()[0] not in only:
            continue
        originals = {}
        for rel, old, new in edits:
            path = WT / rel
            text = path.read_text()
            originals.setdefault(rel, text)
            assert text.count(old) == 1, (label, rel, text.count(old))
            path.write_text(text.replace(old, new))
        try:
            run = subprocess.run(
                ["julia", "+1.13", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
                 "--depwarn=yes", "--project=test", "test/runtests.jl", *files],
                cwd=WT, capture_output=True, text=True, env={**os.environ, "JULIA_LOAD_PATH": "@"})
            text = run.stdout + run.stderr
            red = run.returncode != 0 or " Fail " in text or "Error During Test" in text
            failing = sorted({l.split(":")[0].strip() for l in text.splitlines()
                              if "Test Failed at" in l or "Error During Test at" in l})
            sites = sorted({l.strip().split(" at ")[-1] for l in text.splitlines()
                            if "Test Failed at" in l or "Error During Test at" in l})
            log.write(f"{label} [{' '.join(files)}]: {'RED' if red else 'SURVIVED'}; exit {run.returncode}; "
                      f"sites: {'; '.join(sites)[:700]}\n")
            log.flush()
        finally:
            for rel, text in originals.items():
                (WT / rel).write_text(text)
