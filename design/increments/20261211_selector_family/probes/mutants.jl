# Mutant harness for the selector-family increment: one session, the suite loaded
# once; each mutant re-evaluates one top-level definition of a src file inside
# `Redstone` with a snippet replaced, runs the named test files through
# `RedstoneTests.run_file`, and restores the original definition.
#
#   cd <worktree>; JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --project=test \
#       ../selector_family_probes/mutants.jl [mutant ids...]
using Test
const WT = pwd()
include(joinpath(WT, "test", "RedstoneTests.jl"))
using .RedstoneTests
import Redstone

# The top-level definition of `file` holding `needle`, as its source text.
function definition_holding(file, needle)
    text = read(joinpath(WT, file), String)
    count(needle, text) >= 1 || error("needle not in $file: $needle")
    lines = split(text, '\n'; keepempty = true)
    exprs = Meta.parseall(text; filename = file).args
    starts = Int[]
    for (i, a) in enumerate(exprs)
        a isa LineNumberNode && i < length(exprs) && !(exprs[i+1] isa LineNumberNode) && push!(starts, a.line)
    end
    pos = findfirst(needle, text)
    needle_line = count(==('\n'), text[1:first(pos)]) + 1
    k = findlast(<=(needle_line), starts)
    stop = k == length(starts) ? length(lines) : starts[k+1] - 1
    # a docstring's or a comment's lines above the next definition stay out
    first_line = starts[k]
    join(lines[first_line:stop], '\n')
end

function with_mutant(f, file, needle, replacement)
    original = definition_holding(file, needle)
    occursin(needle, original) || error("needle crosses a definition: $needle")
    mutated = replace(original, needle => replacement; count = 1)
    include_string(Redstone, mutated, file)
    try
        f()
    finally
        include_string(Redstone, original, file)
    end
end

const MUTANTS = Dict(
    # M1: a wrong-side name is a plain miss.
    "M1" => ("src/readers.jl", "wrong_side = head in other_names", "wrong_side = false", ["readers", "bindings"]),
    # M2: the refusal names the selector refused, not the other one.
    "M2" => ("src/diagnostics.jl", "\"get_input\" * chopprefix(d.selector, \"get_output\")", "d.selector", ["diagnostics"]),
    # M3: the other side's names take precedence, so a shared key reads the input under `get_output`.
    "M3" => ("src/readers.jl", "names, other_names = reads_input ? (inputs, outputs) : (outputs, inputs)",
             "names, other_names = reads_input ? (inputs, outputs) : (outputs, inputs); (head !== nothing && head in other_names) && (names = Symbol[])",
             ["readers"]),
    # M4: `get_output` refuses an assembly's path again (D-406).
    "M4" => ("src/readers.jl", "    structure, decls = build.structure, activation(build, Float64).decls\n    ci = findfirst(component -> component.path == path, structure.components)\n    inputs",
             "    structure, decls = build.structure, activation(build, Float64).decls\n    ci = findfirst(component -> component.path == path, structure.components)\n    ci === nothing && !isempty(authored.path) && return (push!(diags, _reader_violation(label, authored, mount, :assembly_path)); nothing)\n    inputs",
             ["readers", "linearize"]),
    # M5: the inputs are the mount level's whatever the path names.
    "M5" => ("src/readers.jl", "inputs = _input_faces_at(structure, decls, path)", "inputs = _input_faces_at(structure, decls, mount)", ["readers"]),
    # M6: the path is not joined to the mount.
    "M6" => ("src/readers.jl", "(_mounted_path(mount, authored.path), parsed...)", "(authored isa ReadSelector && !(authored isa StoreSelector) ? authored.path : _mounted_path(mount, authored.path), parsed...)", ["readers"]),
    # M7: a headless table address by a non-empty path takes no default face.
    "M7" => ("src/readers.jl", "contract = ci === nothing ? nothing : reads_input ? decls[ci].ins : decls[ci].outs",
             "contract = ci === nothing || !isempty(authored.path) ? nothing : reads_input ? decls[ci].ins : decls[ci].outs", ["readers"]),
    # M8: a headless address at an assembly takes the default face too.
    "M8" => ("src/readers.jl", "head = contract === nothing ? nothing :\n               _supplied_head(contract, default_name(reads_input ? u_types : y_types))",
             "head = contract === nothing ? default_name(reads_input ? u_types : y_types) :\n               _supplied_head(contract, default_name(reads_input ? u_types : y_types))", ["readers"]),
    # M9: a headless address at a named contract takes the default face.
    "M9" => ("src/readers.jl", "               _supplied_head(contract, default_name(reads_input ? u_types : y_types))",
             "               default_name(reads_input ? u_types : y_types)", ["readers"]),
    # M10: a store selector at an assembly is let through unrefused.
    "M10" => ("src/readers.jl", "    push!(diags, _reader_violation(read, :assembly_path))", "    nothing", ["readers"]),
    # M11: every table read lands as a `get_output`, a root input's included.
    "M11" => ("src/readers.jl", "selector = reads_input && isempty(first(producer)) ? GetInput(producer...) : GetOutput(producer...)",
              "selector = GetOutput(producer...)", ["linearize"]),
    # M12: an input lands as a `get_input` wherever its chain ends.
    "M12" => ("src/readers.jl", "selector = reads_input && isempty(first(producer)) ? GetInput(producer...) : GetOutput(producer...)",
              "selector = reads_input ? GetInput(\"\", last(producer)) : GetOutput(producer...)", ["linearize"]),
    # M13: the one-argument spelling returns as a method (run alone: the added
    # method outlives the restore).
    "M13" => ("src/readers.jl", "get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = \"\") =\n    GetInput(String(path), _authored_leaf(leaf))",
              "get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = \"\") =\n    GetInput(String(path), _authored_leaf(leaf))\nget_input(leaf::Symbol) = GetInput(\"\", leaf)", ["readers"]),
    # M14: the side ignores the kind of level, ports everywhere.
    "M14" => ("src/readers.jl", "    side = ci === nothing ? (reads_input ? :input_face : :output_face) :\n                            (reads_input ? :input_port : :output_port)",
              "    side = reads_input ? :input_port : :output_port", ["readers", "bindings"]),
    # M15: a missed root input keeps its old reason.
    "M15" => ("src/readers.jl", "reason = wrong_side ? (reads_input ? :output_not_input : :input_not_output) : :undeclared",
              "reason = wrong_side ? (reads_input ? :output_not_input : :input_not_output) : reads_input && isempty(path) ? :unknown_root_input : :undeclared",
              ["readers", "bindings", "linearize"]),
    # M17: a condition's input names its old role.
    "M17" => ("src/conditions.jl", "haskey(declared_at(u_types, comp, tier), entry.field) ? :input_port :",
              "haskey(declared_at(u_types, comp, tier), entry.field) ? :input_face :", ["conditions"]),
    # M18: an input port is worded as a face.
    "M18" => ("src/diagnostics.jl", "declares === :input_port ? \"input port\" :", "declares === :input_port ? \"input face\" :", ["diagnostics"]),
    # M16: the u list admits `get_output`.
    "M16" => ("src/linearize.jl", "_tap_kind(::Val{:u}) = GetInput", "_tap_kind(::Val{:u}) = Union{GetInput,GetOutput}", ["linearize"]),
)

ids = isempty(ARGS) ? sort(collect(keys(MUTANTS)); by = id -> parse(Int, id[2:end])) : ARGS
results = []
for id in ids
    file, needle, replacement, files = MUTANTS[id]
    counts = with_mutant(file, needle, replacement) do
        # The loop's world is fixed when it starts, so the redefinition is reached
        # through the latest world.
        [Base.invokelatest(RedstoneTests.run_file, name,
                           joinpath(WT, "..", "selector_family_probes", "mutant_$(id)_$(name).log")) for name in files]
    end
    red = sum(c.fail + c.error for c in counts)
    line = "$id: " * join(["$(c.name) fail=$(c.fail) error=$(c.error)" for c in counts], ", ") * (red > 0 ? "  RED" : "  SURVIVED")
    println(line); flush(stdout)
    push!(results, line)
end
open(joinpath(WT, "..", "selector_family_probes", "mutants_summary.txt"), "a") do io
    foreach(l -> println(io, l), results)
end
