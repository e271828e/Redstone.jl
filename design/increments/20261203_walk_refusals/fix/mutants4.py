# The fix's mutants: each applied alone, its routed file run under the sandbox
# flags, the file's text restored from memory (the tree holds uncommitted fixes,
# so no git checkout). Output: mutants.out beside this script.
import subprocess, sys, os
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mutants4.out")
MUTANTS = [
    ("D1 direction chosen by the producer again", "src/diagnostics.jl",
     "d.leaf === nothing && _entry_walks(d.declared) &&", "d.leaf === nothing && _walked_type(Marker, d.observed) === nothing &&", ["diagnostics"]),
    ("R22", "src/assembly.jl",
     "declared = written, reason = :scalar_bound", "declared = P, reason = :scalar_bound", ["build"]),
    ("T1 'too' restored", "src/diagnostics.jl",
     "mark the entry `Pinned`, or declare \" *", "mark the entry `Pinned` too, or declare \" *", ["diagnostics"]),
    ("T2 D-506 dropped", "src/diagnostics.jl",
     "every activation (§6.1, §8.2, D-506)\"", "every activation (§6.1, §8.2)\"", ["diagnostics"]),
    ("C1 root-input check removed", "src/build.jl",
     "elseif !_accepts_wire(marker_types[k], P_F, Marker)", "elseif false", ["build"]),
    ("C2 root branch of the message removed", "src/diagnostics.jl",
     "(isempty(d.producer_path) ?\n                \"root input", "(false ?\n                \"root input", ["diagnostics"]),
    ("P1 (R19's successor) every consumer pins where no type walks", "src/build.jl",
     "_walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])", "nothing", ["build"]),
    ("P2 concrete-only arm restored", "src/build.jl",
     "pins = candidate === nothing || !_accepts_wire(input_type, candidate, T)",
     "pins = walked_types[k] === nothing ? isconcretetype(input_type) : !_accepts_wire(input_type, candidate, T)", ["build"]),
    ("N1", "src/build.jl", "_walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])", "input_type", ["build"]),
    ("N3", "src/build.jl", "elseif !_accepts_wire(marker_types[k], P_F, Marker)", "elseif !_accepts_wire(consumer_types[k], P_F, Marker)", ["build"]),
    ("N4", "src/build.jl", "elseif !_accepts_wire(marker_types[k], P_F, Marker)", "elseif !_accepts_wire(marker_types[k], P_F, Float64)", ["build"]),
    ("N5", "src/build.jl", "leaf = nothing, declared = marker_types[k],", "leaf = nothing, declared = consumer_types[k],", ["build"]),
    ("N6", "src/build.jl", "producer_path = \"\", producer_port = face,\n                                                      leaf = nothing,", "producer_path = \"\", producer_port = face,\n                                                      leaf = \"\",", ["build"]),
    ("N8", "src/build.jl", "push!(marker_types, ins_M[ci][consumer_face])", "push!(marker_types, ins_F[ci][consumer_face])", ["build"]),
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
