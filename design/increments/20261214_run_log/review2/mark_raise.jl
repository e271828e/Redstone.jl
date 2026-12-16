include("defs.jl")
const HELD = Any[]
const SMALL = Ref{Any}(nothing)
s = Simulation(model(160); Δt_frame = 1//1000); init!(s; log_max = 3000)
Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
init!(s; log_max = 3000)                       # a door collection: the mark is the count
println("after door collection: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
for i in 1:4
    h = Simulation(model(160); Δt_frame = 1//1000); init!(h; log_max = 3000); push!(HELD, h)
end
@noinline function drop_small()
    SMALL[] = Simulation(small(); Δt_frame = 1//10); init!(SMALL[]); GC.gc(); SMALL[] = nothing
end
drop_small(); GC.gc()                          # a collection outside any door frees one small log
println("grown, small log freed: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
empty!(HELD)
before = Redstone.LOG_MAPPED[]
init!(s; log_max = 3000)
println("next door: mapped ", mb(before), " -> ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
