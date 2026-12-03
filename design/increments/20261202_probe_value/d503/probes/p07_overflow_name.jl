# Y1: the filter removed on the name's branch alone. Run in its own process.
run_mutant("Y1 name's branch calls a vararg method", "src/declare.jl",
    "    if unparameterized !== P && _states_default(unparameterized)",
    "    if unparameterized !== P && hasmethod(unparameterized, Tuple{})",
    (:test_build, :test_diagnostics))
