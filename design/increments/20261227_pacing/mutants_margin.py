# The default margin, which `run!` and `Control` each hold: the faults that its pins should turn red.

MUTANTS = [
    dict(name="run_default_margin_3ms", tests=["devices"],
         edits=[("src/sim.jl", "function run!(sim::Simulation; pace = Inf, margin = 0.004,",
                               "function run!(sim::Simulation; pace = Inf, margin = 0.003,")]),
    dict(name="control_default_margin_3ms", tests=["devices"],
         edits=[("src/control.jl", "Control(nothing, true, false, Inf, 0.004,",
                                   "Control(nothing, true, false, Inf, 0.003,")]),
]
