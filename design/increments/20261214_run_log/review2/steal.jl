# Does GC.gc() return before every finalizer of what it freed has run, when
# another thread releases a ReentrantLock meanwhile?
include("defs.jl")
const HOLD = Ref{Any}(nothing)
@noinline function drop_one()
    HOLD[] = Simulation(small(); Δt_frame = 1//10)
    init!(HOLD[]); step!(HOLD[]; frames = 2)
    bytes = Redstone._reservation_bytes(HOLD[].run.log)
    GC.gc(); GC.gc()
    HOLD[] = nothing
    bytes
end
const STOP = Threads.Atomic{Bool}(false)
lk = ReentrantLock()
busy = get(ENV, "BUSY", "1") == "1"
helpers = busy ? [Threads.@spawn begin
    n = 0
    while !STOP[]
        lock(lk); unlock(lk); n += 1
    end
    n
end for _ in 1:2] : []
bad = 0; marks_off = 0
N = parse(Int, get(ENV, "N", "300"))
for i in 1:N
    dropped = drop_one()
    mapped = Redstone.LOG_MAPPED[]
    Redstone.LOG_KEPT[] = mapped - Int(Sys.total_memory()) ÷ 16
    collected = Redstone._collect_dropped_logs(Sys.total_memory())
    after = Redstone.LOG_MAPPED[]
    global bad += !(after ≤ mapped - dropped)
    sleep(0.002)
    global marks_off += Redstone.LOG_KEPT[] != Redstone.LOG_MAPPED[]
end
STOP[] = true
println("threads=", Threads.nthreads(), " busy=", busy, " N=", N, " count not lowered when GC.gc returned: ", bad, " ; mark off after settle: ", marks_off)
