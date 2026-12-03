# Runs each mutant of step 1's source against the library tests, in the
# worktree named_ports_mutants, and prints the testsets each one turns red.
import re, subprocess
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_mutants"
path = root + "/src/library.jl"
base = open(path, encoding="utf-8").read()
mutants = [
    ("M1 a count of zero admitted", "n ≥ 1 ||", "n ≥ 0 ||"),
    ("M2 a repeated name admitted", "= allunique(port_names) ||", "= true ||"),
    ("M3 the junction's check dropped", 'check_ports("Junction", "input", P)', "nothing"),
    ("M4 the unpack's check dropped", 'check_ports("Unpack", "output", P)', "nothing"),
    ("M5 names resolved as a count", "QuoteNode(P isa Int ? ntuple(i -> Symbol(prefix, i), P) : P)",
     "QuoteNode(ntuple(i -> Symbol(prefix, i), P isa Int ? P : length(P)))"),
    ("M6 the pack's names reversed", "Pack{V, length(port_names), port_names}(pack)",
     "Pack{V, length(port_names), reverse(port_names)}(pack)"),
    ("M7 the unpack's names reversed", "Unpack{V, port_names}()", "Unpack{V, reverse(port_names)}()"),
    ("M8 the fallback refusal as a count's", "check_ports(owner, kind, ports) = throw(ArgumentError(\n    \"$owner takes a count or at least one $kind name; got $(repr(ports)).\"))",
     "check_ports(owner, kind, ports) = throw(ArgumentError(\"$owner takes at least one $kind; got the count 0.\"))"),
]
flags = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes", "--depwarn=yes",
         "--project=test", "test/runtests.jl", "library"]
try:
    for label, old, new in mutants:
        assert base.count(old) == 1, (label, base.count(old))
        open(path, "w", encoding="utf-8").write(base.replace(old, new))
        run = subprocess.run(flags, cwd=root, capture_output=True, text=True, env={**__import__("os").environ, "JULIA_LOAD_PATH": "@"})
        out = run.stdout + run.stderr
        total = [l for l in out.splitlines() if re.match(r"^library +\|", l)]
        red = sorted({l.split(":")[0][:70] for l in out.splitlines() if ": Test Failed at" in l or ": Error During Test at" in l})
        print(label, "| exit", run.returncode, "|", re.sub(r" +", " ", total[0]) if total else "no summary", flush=True)
        for name in red:
            print("    red:", name, flush=True)
finally:
    open(path, "w", encoding="utf-8").write(base)
