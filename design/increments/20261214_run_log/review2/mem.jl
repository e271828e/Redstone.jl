include("defs.jl")
mode = get(ENV, "MODE", "sweep")
logmax = get(ENV, "LOGMAX", "12000") == "Inf" ? Inf : parse(Int, get(ENV, "LOGMAX", "12000"))
N = parse(Int, get(ENV, "N", "8")); frames = parse(Int, get(ENV, "FRAMES", "12000"))
ncomp = parse(Int, get(ENV, "NCOMP", "160"))
limit_mb = 5000
gcs0 = Base.gc_num().full_sweep
peak = 0.0
function one!(sim)
    t = @elapsed init!(sim; log_max = logmax)
    step!(sim; frames)
    t
end
sim = Simulation(model(ncomp); Δt_frame = 1//1000)
for i in 1:N
    global sim, peak
    if mode == "sweep"
        sim = Simulation(model(ncomp); Δt_frame = 1//1000)
    end
    t = one!(sim)
    fp = footprint(); peak = max(peak, fp)
    println(i, ": door ", round(1000t; digits = 1), " ms, reserved ", mb(Redstone._reservation_bytes(sim.run.log)),
            " MB, mapped ", mb(Redstone.LOG_MAPPED[]), " MB, mark ", mb(Redstone.LOG_KEPT[]), " MB, footprint ", fp, " MB, full gcs ",
            Base.gc_num().full_sweep - gcs0)
    fp > limit_mb && (println("ABORT over $limit_mb MB"); break)
end
println("mode=$mode log_max=$logmax N=$N frames=$frames peak footprint $peak MB")
