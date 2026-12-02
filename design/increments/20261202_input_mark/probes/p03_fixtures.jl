# Successor probe: the tracker siblings and the marks-stripped wrapper.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
const R = RedstoneTests
using .R: build, failure, diagnostics, LinearizeDual, Simulation, init!, set, step!, signal, state
gains = R.tracker_loop_gains()
for T in (R.LQRTracker, R.DiscreteLQRTracker)
    c = T(; gains..., hold = true, tracking = true)
    b = build(R.tracker_siblings(c); activations = (Float64, LinearizeDual))
    s = sprint(show, MIME"text/plain"(), b)
    println(T, ": ", filter(l -> occursin("feedthrough", l), split(s, '\n')))
    sim = Simulation(R.tracker_siblings(c); Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set(u = (mode = false,)))
    for t in (2, 5, 10, 20)
        step!(sim; frames = (t == 2 ? 200 : t == 5 ? 300 : t == 10 ? 500 : 1000))
        println("  t=$t a/u=", signal(sim, "a", :u), " sel=", signal(sim, "sel"), " diff=", maximum(abs.(signal(sim, "a", :u) - signal(sim, "sel"))))
    end
end
gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
for (pair, plant) in ((R.DiscretePID(; gains..., Tt = 0.1, hold = true, tracking = true), R.DiscreteIntegrator()),
                      (R.PID(; gains..., Tt = 0.1, hold = true, tracking = true), R.Integrator()))
    w = R.MarksStripped(pair)
    println(typeof(pair).name.name, " stripped u_types: ", R.u_types(w))
    err = failure(() -> build(R.standby_siblings(w, w, plant; delay = false)))
    for d in diagnostics(err); println("   ", typeof(d), " ", d isa R.AlgebraicCycle ? d.wires : ""); end
    ok = build(R.standby_siblings(w, w, plant; delay = true); activations = (Float64, LinearizeDual))
    println("   delayed builds: ", ok isa R.Build)
end
