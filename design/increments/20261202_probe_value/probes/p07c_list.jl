const B = (:build_port_type_refusals,)
const D = (:diagnostics_kind_set,)
const PATHS = (:dataplane_exchange, :conditions_specialized_apply, :test_trim)

run_mutant("M00 control, no edit", "src/declare.jl", "first(instances(E))", "first(instances(E))", (B..., D..., PATHS...))
run_mutant("M21 msg real clause as struct", "src/diagnostics.jl",
    "    clause = d.inner <: Real ?", "    clause = false ?", D)
run_mutant("M22 msg static clause as struct", "src/diagnostics.jl",
    "        d.inner <: StaticArray ?", "        false ?", D)
run_mutant("M23 msg no cause", "src/diagnostics.jl",
    "    head * clause * \" (§9.3)\\n  cause: \" * sprint(showerror, d.cause)", "    head * clause * \" (§9.3)\"", D)
run_mutant("M24 msg faceless head", "src/diagnostics.jl",
    "    head = d.face === nothing ? \"no probe value for `\$(d.inner)`: \" :",
    "    head = false ? \"no probe value for `\$(d.inner)`: \" :", D)
run_mutant("M25 msg wrong_type as refused", "src/diagnostics.jl",
    "    d.reason === :wrong_type &&\n", "    false &&\n", D)
run_mutant("M26 framing msg P() as probe_value", "src/diagnostics.jl",
    "(d.fn == \"probe_value\" ? \"probe_value(::Type{\$(d.inner)})\" : \"\$(d.inner)()\")",
    "\"probe_value(::Type{\$(d.inner)})\"", D)
run_mutant("M27 framing msg no face", "src/diagnostics.jl",
    "(d.face === nothing ? \"\" : \"root input `\$(d.face)`: \")", "\"\"", D)
run_mutant("M28 paths: HEAD struct arm", "src/declare.jl",
    "    hasmethod(P, Tuple{}) ||\n", "    false ||\n", PATHS)
run_mutant("M29 paths: no lift", "src/build.jl",
    "push!(root_inputs, (face, _embed(cell_type, value, T)))", "push!(root_inputs, (face, value))", PATHS)
