const B = (:build_port_type_refusals,)
const D = (:diagnostics_kind_set,)
const PATHS = (:dataplane_exchange, :conditions_specialized_apply, :test_trim)

run_mutant("M28 paths: struct arm P() alone (HEAD)", "src/declare.jl",
    "    hasmethod(P, Tuple{}) ||\n", "    true ||\n", PATHS)
