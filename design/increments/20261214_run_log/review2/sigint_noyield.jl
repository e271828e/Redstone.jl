# As sigint_once.jl, with nothing that yields after the interrupt, then a yield.
include("defs.jl")
Base.exit_on_sigint(false)
sim = Simulation(small(); Δt_frame = 1//1000)
door() = (Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16; init!(sim))  # every door collects
const NOTES = String[]
note(label) = push!(NOTES, label * ": logs mapped " * string(Redstone.LOG_MAPPED[] ÷ Redstone._reservation_bytes(sim.run.log)))
flags() = string(" in_finalizer/inhibited state, finalizers enabled: ", ccall(:jl_gc_get_enable_finalizers_dummy, Cint, ()))
door(); door(); GC.gc(); note("before")
pid = getpid(); K = parse(Int, get(ENV, "HITS", "1")); hits = 0
killer = run(pipeline(`sh -c "for i in \$(seq 1 $K); do sleep 0.3; kill -INT $pid; done"`); wait = false)
t0 = time()
while hits < K && time() - t0 < 0.3K + 8
    try
        while time() - t0 < 0.3K + 8; door(); end
    catch err
        global hits += 1
        fs = stacktrace(catch_backtrace())
        hits ≤ 4 && push!(NOTES, "interrupt $hits thrown from $(fs[1].func):$(fs[1].line)")
        note(" at the interrupt")
        for i in 1:5; door(); end
        note(" five doors later")
        GC.gc(); note(" GC.gc()")
    end
end
yield(); note("after a yield"); GC.gc(); note(" GC.gc()")
for i in 1:5; door(); end; note(" five doors later")
sleep(0.3); GC.gc(); note("after a sleep and GC.gc()")
lock(() -> nothing, ReentrantLock()); GC.gc(); note("after a lock's release and GC.gc()")
fetch(Threads.@spawn GC.gc()); sleep(0.2); note("after GC.gc() on another task")
foreach(println, length(NOTES) > 40 ? [NOTES[1:20]; "..."; NOTES[end-12:end]] : NOTES)
