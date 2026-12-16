# A refusal from every door, the old run intact and readable, with another
# simulation running on another thread. Then a refusal under a held lock.
include("defs.jl")
using Redstone: overlay!, restore!, checkpoint, replay!, trace, series, reads, get_output, lifecycle, termination, stop!, status_series
rs = reads(v = get_output("w1", :v))
sim = Simulation(small(); Δt_frame = 1//10)
init!(sim); cp0 = checkpoint(sim); step!(sim; frames = 40); cp = checkpoint(sim); run!(sim; t_end = 10.0)
other = Simulation(small(); Δt_frame = 1//1000); init!(other; log_max = 4096)
bg = Threads.@spawn run!(other; t_end = 1.0e9)
while lifecycle(other) !== :running; yield(); end
trc = trace(sim)
L = 2^40
doors = ["init!" => () -> init!(sim; log_max = L), "overlay!" => () -> overlay!(sim; log_max = L),
         "restore!(cp)" => () -> restore!(sim, cp; log_max = L), "restore!(state)" => () -> restore!(sim, cp.state; log_max = L),
         "replay!" => () -> replay!(sim, trc; log_max = L)]
ok = true
for round in 1:20, (name, door) in doors
    run0, t0, life0, term0 = sim.run, sim.model.exec.clock.t, lifecycle(sim), termination(sim)
    before, st0 = series(sim, rs), status_series(sim).boundary
    mapped, kept = Redstone.LOG_MAPPED[], Redstone.LOG_KEPT[]
    err = try door(); nothing catch e; e end
    d = err isa Redstone.DiagnosticError ? sprint(showerror, err) : string(typeof(err))
    after = series(sim, rs)
    good = occursin("reserve its log", d) && sim.run === run0 && sim.model.exec.clock.t == t0 && lifecycle(sim) === life0 &&
           termination(sim) === term0 && after.v == before.v && after.t == before.t && status_series(sim).boundary == st0 &&
           Redstone.LOG_MAPPED[] ≤ mapped && Redstone.LOG_KEPT[] ≤ Redstone.LOG_MAPPED[]
    good || println("BAD ", name, " ", first(d, 90), " mapped ", Redstone.LOG_MAPPED[], " was ", mapped, " kept ", Redstone.LOG_KEPT[])
    global ok &= good
    round == 1 && println(name, ": ", first(d, 60), " ok=", good)
end
println("100 refusals ok=", ok, "; the other still ", lifecycle(other), " at frame ", other.run.frame)
stop!(other); wait(bg); println("other stopped: ", lifecycle(other), ", readable ", length(series(other, rs).t))
l = ReentrantLock()
m = Redstone.LOG_MAPPED[]
lock(l) do
    try init!(sim; log_max = L) catch end
    println("refused under a lock: mapped TB ", round(Redstone.LOG_MAPPED[]/2^40; digits = 1))
end
println("after unlock: back to start ", Redstone.LOG_MAPPED[] ≤ m)
init!(sim); step!(sim; frames = 3); println("the refused simulation opens again: ", lifecycle(sim))
