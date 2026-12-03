# Runs each mutant of src/library.jl at 33cb9800 against the routed runner
# (`library build`, code_rules.md's table), in the scratch copy
# named_ports_review_mutant, one at a time, and prints the summary rows and the
# failing locations. The copy is an rsync of the review worktree without .git.
import os, re, subprocess, sys, time
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review_mutant"
path = root + "/src/library.jl"
base = open(path, encoding="utf-8").read()
mutants = [
    ("MA Pack's length under names fixed at 2",
     "Pack{V, P, P isa Tuple ? length(P) : P}(pack)", "Pack{V, P, P isa Tuple ? 2 : P}(pack)"),
    ("MB Pack's length under a count fixed at 2",
     "Pack{V, P, P isa Tuple ? length(P) : P}(pack)", "Pack{V, P, P isa Tuple ? length(P) : 2}(pack)"),
    ("MC an empty tuple admitted as names",
     "port_names::Tuple{Symbol, Vararg{Symbol}}", "port_names::Tuple{Vararg{Symbol}}"),
    ("MD names resolved in reverse",
     "QuoteNode(P isa Int ? ntuple(i -> Symbol(prefix, i), P) : P)",
     "QuoteNode(P isa Int ? ntuple(i -> Symbol(prefix, i), P) : reverse(P))"),
    ("ME the unpack's stage takes its names reversed",
     "y_feedthrough(::Unpack{V, P}, (; u)) where {V, P} = NamedTuple{resolve_names(Val(:out), Val(P))}(Tuple(u))",
     "y_feedthrough(::Unpack{V, P}, (; u)) where {V, P} = NamedTuple{reverse(resolve_names(Val(:out), Val(P)))}(Tuple(u))"),
    ("MF a count of any Integer type admitted",
     "check_ports(owner, kind, n::Int) = n ≥ 1 ||", "check_ports(owner, kind, n::Integer) = n ≥ 1 ||"),
    ("MG a named unpack's vector length fixed at 2",
     "u_types(::Unpack{V, P}) where {V, P} = SVector{length(resolve_names(Val(:out), Val(P))), V}",
     "u_types(::Unpack{V, P}) where {V, P} = SVector{P isa Int ? P : 2, V}"),
    ("MH Pack's declared output read off its names, not its Out",
     "y_types(::Junction{In, Out}) where {In, Out} = Out",
     "y_types(::Junction{In, Out}) where {In, Out} = Out\ny_types(::Junction{V, SVector{N, V}, P, typeof(pack)}) where {V, N, P} = SVector{length(resolve_names(Val(:in), Val(P))), V}"),
]
only = sys.argv[1:]
flags = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes", "--depwarn=yes",
         "--project=test", "test/runtests.jl", "library", "build"]
try:
    for label, old, new in mutants:
        if only and label.split()[0] not in only:
            continue
        assert base.count(old) == 1, (label, base.count(old))
        open(path, "w", encoding="utf-8").write(base.replace(old, new))
        start = time.time()
        run = subprocess.run(flags, cwd=root, capture_output=True, text=True, env={**os.environ, "JULIA_LOAD_PATH": "@"})
        out = run.stdout + run.stderr
        open(f"/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review_probes/mutant_{label.split()[0]}{os.environ.get('MUTANT_TAG', '')}.log", "w").write(out)
        totals = [re.sub(r" +", " ", l) for l in out.splitlines() if re.match(r"^(library|build|Test Summary) +\|", l)]
        red = sorted({m.group(1) for m in re.finditer(r"(?:Test Failed|Error During Test) at (\S+)", out)})
        print(f"{label} | exit {run.returncode} | {int(time.time() - start)}s", flush=True)
        for t in totals:
            print("    ", t, flush=True)
        for loc in red:
            print("    red at", loc.replace(root + "/", ""), flush=True)
        if run.returncode != 0 and not red:
            print("    tail:", "\n".join(out.splitlines()[-15:]), flush=True)
finally:
    open(path, "w", encoding="utf-8").write(base)
