include("defs.jl")
sim = Simulation(small(); Δt_frame = 1//10)
init!(sim); step!(sim; frames = 2)
GC.gc()
println("start mapped=", mb(Redstone.LOG_MAPPED[]), " MB kept=", mb(Redstone.LOG_KEPT[]), " fp=", footprint())
for i in 1:parse(Int, get(ENV, "N", "40"))
    r = try init!(sim; log_max = 2^40); "opened" catch err; sprint(showerror, err)[1:min(end,60)] end
    ok = try
        s2 = Simulation(small(); Δt_frame = 1//10); init!(s2); "ok"
    catch err
        "REFUSED: " * sprint(showerror, err)[1:min(end,100)]
    end
    println(i, ": ", r, " | plain door: ", ok, " | mapped TB=", round(Redstone.LOG_MAPPED[] / 2^40; digits = 2), " fp=", footprint())
    startswith(ok, "REFUSED") && break
end
GC.gc()
println("after gc mapped TB=", round(Redstone.LOG_MAPPED[] / 2^40; digits = 2))
s3 = Simulation(small(); Δt_frame = 1//10); init!(s3); println("after gc a door opens")
