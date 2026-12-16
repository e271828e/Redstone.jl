include("defs.jl")
const STOP = Threads.Atomic{Bool}(false)
lk = ReentrantLock()
stealer = Threads.@spawn (while !STOP[]; lock(lk); unlock(lk); end)
iters = parse(Int, get(ENV, "ITERS", "150"))
nt = parse(Int, get(ENV, "NT", "4"))
gc0 = Base.gc_num().full_sweep
tasks = [Threads.@spawn begin
    peak = 0
    for i in 1:iters
        sim = Simulation(model(160); Δt_frame = 1//1000)
        init!(sim; log_max = 3000)
        step!(sim; frames = 20)
        i % 3 == 0 && init!(sim; log_max = 3000)   # a reopen too
    end
    nothing
end for _ in 1:nt]
foreach(wait, tasks)
STOP[] = true; wait(stealer)
println("full gcs: ", Base.gc_num().full_sweep - gc0)
println("before settle: mapped ", mb(Redstone.LOG_MAPPED[]), " MB, mark ", mb(Redstone.LOG_KEPT[]), " MB")
GC.gc(); GC.gc(); sleep(0.5); GC.gc()
println("after settle: mapped ", Redstone.LOG_MAPPED[], " B, mark ", Redstone.LOG_KEPT[], " B, footprint ", footprint())
