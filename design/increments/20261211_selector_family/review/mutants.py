#!/usr/bin/env python3
"""Reviewer's mutant harness: each mutant edits one file of the review worktree
(the needle must occur exactly once), runs the routed test files in a fresh
process under the gate's flags, saves the log, and restores the file with
`git checkout` before the next. Usage: mutants.py [ids...]"""
import subprocess, sys, os, re
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_review"
OUT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_review_probes/mutants"
R = "src/readers.jl"; D = "src/diagnostics.jl"; L = "src/linearize.jl"; C = "src/conditions.jl"
M = {
 # --- the builder's eighteen, same needles and replacements
 "M1": (R, "wrong_side = head in other_names", "wrong_side = false", ["readers", "bindings"]),
 "M2": (D, '"get_input" * chopprefix(d.selector, "get_output")', "d.selector", ["diagnostics"]),
 "M3": (R, "names, other_names = reads_input ? (inputs, outputs) : (outputs, inputs)",
        "names, other_names = reads_input ? (inputs, outputs) : (outputs, inputs); (head !== nothing && head in other_names) && (names = Symbol[])", ["readers"]),
 "M4": (R, "    ci = findfirst(component -> component.path == path, structure.components)\n    inputs",
        "    ci = findfirst(component -> component.path == path, structure.components)\n    ci === nothing && !isempty(authored.path) && return (push!(diags, _reader_violation(label, authored, mount, :assembly_path)); nothing)\n    inputs", ["readers", "linearize"]),
 "M5": (R, "inputs = _input_faces_at(structure, decls, path)", "inputs = _input_faces_at(structure, decls, mount)", ["readers"]),
 "M6": (R, "(_mounted_path(mount, authored.path), parsed...)", "(authored isa ReadSelector && !(authored isa StoreSelector) ? authored.path : _mounted_path(mount, authored.path), parsed...)", ["readers"]),
 "M7": (R, "contract = ci === nothing ? nothing : reads_input ? decls[ci].ins : decls[ci].outs",
        "contract = ci === nothing || !isempty(authored.path) ? nothing : reads_input ? decls[ci].ins : decls[ci].outs", ["readers"]),
 "M8": (R, "head = contract === nothing ? nothing :\n               _supplied_head(contract, default_name(reads_input ? u_types : y_types))",
        "head = contract === nothing ? default_name(reads_input ? u_types : y_types) :\n               _supplied_head(contract, default_name(reads_input ? u_types : y_types))", ["readers"]),
 "M9": (R, "               _supplied_head(contract, default_name(reads_input ? u_types : y_types))",
        "               default_name(reads_input ? u_types : y_types)", ["readers"]),
 "M10": (R, "    push!(diags, _reader_violation(read, :assembly_path))", "    nothing", ["readers"]),
 "M11": (R, "selector = reads_input && isempty(first(producer)) ? GetInput(producer...) : GetOutput(producer...)",
         "selector = GetOutput(producer...)", ["linearize"]),
 "M12": (R, "selector = reads_input && isempty(first(producer)) ? GetInput(producer...) : GetOutput(producer...)",
         'selector = reads_input ? GetInput("", last(producer)) : GetOutput(producer...)', ["linearize"]),
 "M13": (R, 'get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =\n    GetInput(String(path), _authored_leaf(leaf))',
         'get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =\n    GetInput(String(path), _authored_leaf(leaf))\nget_input(leaf::Symbol) = GetInput("", leaf)', ["readers"]),
 "M14": (R, "    side = ci === nothing ? (reads_input ? :input_face : :output_face) :\n                            (reads_input ? :input_port : :output_port)",
         "    side = reads_input ? :input_port : :output_port", ["readers", "bindings"]),
 "M15": (R, "reason = wrong_side ? (reads_input ? :output_not_input : :input_not_output) : :undeclared",
         "reason = wrong_side ? (reads_input ? :output_not_input : :input_not_output) : reads_input && isempty(path) ? :unknown_root_input : :undeclared", ["readers", "bindings", "linearize"]),
 "M16": (L, "_tap_kind(::Val{:u}) = GetInput", "_tap_kind(::Val{:u}) = Union{GetInput,GetOutput}", ["linearize"]),
 "M17": (C, "haskey(declared_at(u_types, comp, tier), entry.field) ? :input_port :",
         "haskey(declared_at(u_types, comp, tier), entry.field) ? :input_face :", ["conditions"]),
 "M18": (D, 'declares === :input_port ? "input port" :', 'declares === :input_port ? "input face" :', ["diagnostics"]),
 # --- the reviewer's own
 # X1: a primitive's output follows terminal_producer too (D-210's shared key).
 "X1": (R, "producer = !reads_input && ci !== nothing ? (path, head) : terminal_producer(structure, (path, head))",
        "producer = terminal_producer(structure, (path, head))", ["readers"]),
 # X2: the output_not_input refusal names the refused selector.
 "X2": (D, '"get_output" * chopprefix(d.selector, "get_input")', "d.selector", ["diagnostics"]),
 # X3: a wrong-side refusal carries the side searched.
 "X3": (R, "declares = wrong_side ? nothing : side,", "declares = side,", ["readers", "bindings", "diagnostics"]),
 # X4: the y list admits get_input.
 "X4": (L, "_tap_kind(::Val{:y}) = GetOutput", "_tap_kind(::Val{:y}) = Union{GetInput,GetOutput}", ["linearize"]),
 # X5: an output face is worded as a port.
 "X5": (D, 'declares === :output_face ? "output face" :', 'declares === :output_face ? "output port" :', ["diagnostics"]),
 # X6: the assembly's port_shape message covers output faces alone.
 "X6": (D, "d.reason === :port_shape && d.declares in (:input_face, :output_face) &&",
        "d.reason === :port_shape && d.declares === :output_face &&", ["diagnostics", "readers"]),
 # X7: the headless contract read on the other side.
 "X7": (R, "contract = ci === nothing ? nothing : reads_input ? decls[ci].ins : decls[ci].outs",
        "contract = ci === nothing ? nothing : reads_input ? decls[ci].outs : decls[ci].ins", ["readers"]),
 # X8: a table read's `face` is the name it lands on, not the one asked.
 "X8": (R, "MountedRead(label, authored, mount, selector, head, last(producer), steps)",
        "MountedRead(label, authored, mount, selector, last(producer), last(producer), steps)", ["readers", "linearize"]),
 # X9: the port_shape candidates are the other side's names.
 "X9": (R, "declares = side, candidates = names)); nothing)", "declares = side, candidates = other_names)); nothing)", ["readers"]),
 # X10: the miss's candidates are both sides' names.
 "X10": (R, "candidates = wrong_side ? Symbol[] : names))", "candidates = wrong_side ? Symbol[] : vcat(names, other_names)))", ["readers", "bindings", "linearize"]),
}
def run(mid):
    path, needle, repl, files = M[mid]
    full = os.path.join(WT, path)
    text = open(full).read()
    n = text.count(needle)
    if n != 1:
        return f"{mid}: needle count {n} in {path}  SKIPPED"
    open(full, "w").write(text.replace(needle, repl, 1))
    log = os.path.join(OUT, f"{mid}.log")
    env = dict(os.environ, JULIA_LOAD_PATH="@")
    try:
        with open(log, "w") as f:
            subprocess.run(["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
                            "--depwarn=yes", "--project=test", "test/runtests.jl", *files],
                           cwd=WT, stdout=f, stderr=subprocess.STDOUT, timeout=1500)
    finally:
        subprocess.run(["git", "checkout", "--", path], cwd=WT)
    tail = open(log).read()
    m = re.search(r"Redstone: (\d+) assertions, (\d+) passed, (\d+) failed, (\d+) errored", tail)
    if not m:
        return f"{mid}: no summary line  CHECK"
    fail, err = int(m.group(3)), int(m.group(4))
    return f"{mid}: {path} -> {' '.join(files)}: failed={fail} errored={err}  " + ("RED" if fail + err else "SURVIVED")
ids = sys.argv[1:] or list(M)
for mid in ids:
    line = run(mid)
    print(line, flush=True)
    with open(os.path.join(OUT, "summary.txt"), "a") as f:
        f.write(line + "\n")
assert subprocess.run(["git", "status", "--porcelain", "src"], cwd=WT, capture_output=True, text=True).stdout == ""
print("worktree src clean")
