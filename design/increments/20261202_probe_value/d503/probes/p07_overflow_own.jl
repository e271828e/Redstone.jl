# Y2: the filter removed on the type's own branch alone. Run in its own process.
run_mutant("Y2 own branch calls a vararg method", "src/declare.jl",
    "    _states_default(P) && return _call_default(P, P)",
    "    hasmethod(P, Tuple{}) && return _call_default(P, P)",
    (:test_build, :test_diagnostics))
