const B = (:build_port_type_refusals,)
const D = (:diagnostics_kind_set,)
const PATHS = (:dataplane_exchange, :conditions_specialized_apply)

run_mutant("M01 real arm one", "src/declare.jl",
    "_refusing(() -> zero(P), P)", "_refusing(() -> one(P), P)", B)
run_mutant("M02 enum arm last instance", "src/declare.jl",
    "first(instances(E))", "last(instances(E))", B)
run_mutant("M03 static arm zero(P)", "src/declare.jl",
    "_construct(P, Any[synthesize_probe_value(eltype(P)) for _ in 1:length(P)])",
    "_refusing(() -> zero(P), P)", B)
run_mutant("M04 static arm bypasses override", "src/declare.jl",
    "_construct(P, Any[synthesize_probe_value(eltype(P)) for _ in 1:length(P)])",
    "_construct(P, Any[invoke(probe_value, Tuple{Type}, eltype(P)) for _ in 1:length(P)])", B)
run_mutant("M05 struct arm ignores P()", "src/declare.jl",
    "    hasmethod(P, Tuple{}) ||\n", "    true ||\n", B)
run_mutant("M06 struct arm P() alone (HEAD)", "src/declare.jl",
    "    hasmethod(P, Tuple{}) ||\n", "    false ||\n", B)
run_mutant("M07 P() unframed", "src/declare.jl",
    "throw(DiagnosticError(UserCodeFraming(fn = String(nameof(P)), inner = P, cause = err)))",
    "rethrow()", B)
run_mutant("M08 override unframed", "src/declare.jl",
    "throw(DiagnosticError(UserCodeFraming(fn = \"probe_value\", inner = P, cause = err)))",
    "rethrow()", B)
run_mutant("M09 no type check", "src/declare.jl",
    "    value isa P ||\n", "    true ||\n", B)
run_mutant("M10 interrupt framed", "src/declare.jl",
    "        probe_value(P)\n    catch err\n        _passes_frame(err) && rethrow()",
    "        probe_value(P)\n    catch err\n        err isa DiagnosticError && rethrow()", B)
run_mutant("M11 refusal raw", "src/declare.jl",
    "throw(DiagnosticError(MissingProbeValue(reason = :refused, inner = P, cause = err)))",
    "rethrow()", B)
run_mutant("M12 construct P(parts...)", "src/declare.jl",
    "reconstruct(P, Any[l for part in parts for l in _leaf_values(part)], 0)",
    "P(parts...)", B)
run_mutant("M13 synthesize at cell type", "src/build.jl",
    "synthesize_probe_value(declared)", "synthesize_probe_value(cell_type)", B)
run_mutant("M14 no lift", "src/build.jl",
    "push!(root_inputs, (face, _embed(cell_type, value, T)))", "push!(root_inputs, (face, value))", B)
run_mutant("M15 inner not carried", "src/build.jl",
    "reason = miss.reason, inner = miss.inner,", "reason = miss.reason, inner = declared,", B)
run_mutant("M16 cause not carried", "src/build.jl",
    "cause = miss.cause, observed = miss.observed))", "observed = miss.observed))", B)
run_mutant("M17 observed not carried", "src/build.jl",
    "cause = miss.cause, observed = miss.observed))", "cause = miss.cause))", B)
run_mutant("M18 framing face not filled", "src/build.jl",
    "            elseif err isa DiagnosticError{UserCodeFraming} && err.carried.inner !== nothing\n",
    "            elseif false\n", B)
run_mutant("M19 framing fn not carried", "src/build.jl",
    "UserCodeFraming(fn = framing.fn, face = face,", "UserCodeFraming(fn = \"probe_value\", face = face,", B)
run_mutant("M20 framing inner not carried", "src/build.jl",
    "                                                      inner = framing.inner,\n",
    "                                                      inner = declared,\n", B)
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
