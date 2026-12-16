# t* of the localization test's nonlinear rig and of rv_bitid's oscillator, per backend.
#   julia --startup-file=no --project=<tree>/test rv_tstar.jl <tree> <tag>
tree, tag = ARGS[1], ARGS[2]
include(joinpath(tree, "test", "repl.jl"))
for (name, algorithm) in (("RK4", RK4()), ("Heun", Heun()), ("BS3", BS3()))
    model = Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)), s = Stamper(-0.5));
                  local_wires = ("src/c" => "s/sig",))
    sim = Simulation(model; Δt_frame = 1//10, h_min = 1//2^20, algorithm)
    init!(sim)
    run!(sim; t_end = 1.5)
    err = modes(sim, "s").t_fired - π / 3
    println(tag, " ", rpad(name, 5), " rotor t*-π/3 = ", err)
end
