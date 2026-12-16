include("defs.jl")
sim = Simulation(small(); Δt_frame = 1//10)
init!(sim); step!(sim; frames = 2)
GC.gc()
L = parse(Int, get(ENV, "L", string(2^40)))
println("slot_bytes=", sim.run.log.slot_bytes)
for i in 1:parse(Int, get(ENV, "N", "3"))
    r = try init!(sim; log_max = L); "opened" catch err; sprint(showerror, err)[1:min(end,50)] end
    println(i, ": ", r, " mapped TB=", round(Redstone.LOG_MAPPED[] / 2^40; digits = 2), " lifecycle=", Redstone.lifecycle(sim), " fp=", footprint())
end
for bound in (2^35, 65536, 2^35)
ok = try
    s2 = Simulation(small(); Δt_frame = 1//10); init!(s2; log_max = bound); "ok, mapped TB now " * string(round(Redstone.LOG_MAPPED[] / 2^40; digits = 2))
catch err
    "REFUSED: " * sprint(showerror, err)[1:min(end,120)]
end
println("a fresh simulation's door at log_max=$bound: ", ok)
end
