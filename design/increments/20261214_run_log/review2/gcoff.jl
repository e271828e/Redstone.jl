include("defs.jl")
s = Simulation(model(160); Δt_frame = 1//1000); init!(s; log_max = 3000)
GC.gc()
println("start: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
GC.enable(false)
for i in 1:5
    r = Redstone._collect_dropped_logs  # doors with the collector off
    init!(s; log_max = 3000)
    println("GC off, door $i: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
end
GC.enable(true)
for i in 1:6
    init!(s; log_max = 3000)
    println("GC on, door $i: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
end
