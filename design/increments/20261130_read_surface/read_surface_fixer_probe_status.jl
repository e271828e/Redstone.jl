# Fixer probe: what the reads return by model status (ruling 7 / D). A fresh model, a settled one,
# and one whose init! threw at boundary zero.
# From the worktree: JULIA_LOAD_PATH="@" julia --startup-file=no --project=test -L test/repl.jl ../read_surface_fixer_probe_status.jl
using Test; include(joinpath(pwd(), "test", "utils.jl"))
root() = Group((; plant = Plant(q₀ = SVector(1.0, 2.0)), ctl = DiscreteAccumulator(3.0), mine = Mine());
               input_wires = ("u" => "plant/u", "e" => "ctl/e", "sig" => "mine/sig"))
fresh = Model(root(); Δt_frame = 1//10, Δt_base = 1//10)
println("fresh: status=", fresh.status, " plant=", state(fresh, "plant"), " ctl=", state(fresh, "ctl"),
        " mine modes=", modes(fresh, "mine"), " y=", signal(fresh, "plant", :y), " power=", signal(fresh, "plant", :power),
        " root u=", signal(fresh, "", :u), " sig=", signal(fresh, "", :sig), " xbuf=", fresh.exec.xbuf)
ok = Model(root(); Δt_frame = 1//10, Δt_base = 1//10)
init!(ok, combine(at("plant", set(x = (q = SVector(5.0, 6.0),))), set(u = (u = 2.0, e = 0.0, sig = false))))
println("consistent: status=", ok.status, " plant=", state(ok, "plant"), " y=", signal(ok, "plant", :y), " power=", signal(ok, "plant", :power))
boom = Model(root(); Δt_frame = 1//10, Δt_base = 1//10)
try
    init!(boom, combine(at("plant", set(x = (q = SVector(5.0, 6.0),))), set(u = (u = 2.0, e = 0.0, sig = true))))
catch err
    println("init! threw ", typeof(err), " cause ", typeof(err.cause))
end
println("failed init!: status=", boom.status, " plant=", state(boom, "plant"), " y=", signal(boom, "plant", :y),
        " power=", signal(boom, "plant", :power), " root u=", signal(boom, "", :u), " sig=", signal(boom, "", :sig),
        " mine modes=", modes(boom, "mine"))
sim = Simulation(root(); Δt_frame = 1//10, Δt_base = 1//10)
println("fresh sim lifecycle=", lifecycle(sim), " plant=", state(sim, "plant"), " y=", signal(sim, "plant", :y))
