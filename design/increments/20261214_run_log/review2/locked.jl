include("defs.jl")
const H = Ref{Any}(nothing)
@noinline function drop()
    H[] = Simulation(model(160); Δt_frame = 1//1000); init!(H[]; log_max = 3000); step!(H[]; frames = 5)
    GC.gc(); GC.gc(); H[] = nothing
end
s = Simulation(model(160); Δt_frame = 1//1000); init!(s; log_max = 3000)
l = ReentrantLock()
for i in 1:3
    drop()
    Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
    m0 = Redstone.LOG_MAPPED[]
    lock(l) do
        init!(s; log_max = 3000)
        println("inside lock: mapped ", mb(Redstone.LOG_MAPPED[]), " (before ", mb(m0), ") mark ", mb(Redstone.LOG_KEPT[]))
    end
    println("after unlock: mapped ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
end
