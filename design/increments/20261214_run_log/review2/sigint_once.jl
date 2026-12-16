# One SIGINT that the door's collection throws, then ordinary doors with no signal.
include("defs.jl")
Base.exit_on_sigint(false)
if get(ENV, "MASK", "0") == "1"
    @eval Redstone function _collect_dropped_logs(total::Integer)
        LOG_MAPPED[] - LOG_KEPT[] ≥ Int(total) ÷ 16 || return false
        LOG_KEPT[] = LOG_MAPPED[]
        disable_sigint(GC.gc)
        true
    end
end
const FR = parse(Int, get(ENV, "FRAMES", "10"))
big = get(ENV, "BIG", "0") == "1"
sim = Simulation(big ? model(160) : small(); Δt_frame = 1//1000)
door() = (init!(sim; log_max = big ? 3400 : 2_900_000); step!(sim; frames = FR))   # 267 MB or 1.1 GB
report(label) = println(rpad(label, 34), "count ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]), " MB, footprint ", footprint())
door(); door(); GC.gc(); report("before")
pid = getpid()
where_ = "never thrown"; tries = 0
while !startswith(where_, "gc") && tries < 200
    global tries += 1
    run(pipeline(`sh -c "sleep 0.$(rand(10:30)); kill -INT $pid"`); wait = false)
    t1 = time()
    try
        while time() - t1 < 0.6; door(); end
    catch err
        fs = stacktrace(catch_backtrace()); i = findfirst(f -> f.func === :_collect_dropped_logs || f.func === :_reserve_log, fs)
        global where_ = string(fs[1].func, i === nothing ? "" : " under $(fs[i].func)")
    end
end
println("interrupt thrown from: ", where_, " after ", tries, " tries"); report("after the interrupt")
for i in 1:6; door(); report("door $i, no signal"); end
GC.gc(); report("GC.gc() at top level")
sleep(0.2); GC.gc(); report("after sleep and GC.gc()")
wait(Threads.@spawn GC.gc()); sleep(0.2); report("GC.gc() on another task")
for i in 7:9; door(); report("door $i"); end
