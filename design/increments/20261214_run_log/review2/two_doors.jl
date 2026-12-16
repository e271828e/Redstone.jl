# Doors on several threads that all pass the limit, then rest: how often the mark
# stays above the count, and by how much, with no later free to lower it.
include("defs.jl")
nt = parse(Int, get(ENV, "NT", "2")); steal = get(ENV, "STEAL", "0") == "1"
const STOP = Threads.Atomic{Bool}(false)
lk = ReentrantLock()
helpers = steal ? [Threads.@spawn(while !STOP[]; lock(lk); unlock(lk); end) for _ in 1:2] : Task[]
sims = [Simulation(small(); Δt_frame = 1//10) for _ in 1:nt]
foreach(init!, sims)
above = 0; below = 0; worst = 0; N = 0; t0 = time()
secs = parse(Float64, get(ENV, "SECS", "40"))
while time() - t0 < secs
    Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
    go = Threads.Atomic{Int}(0)
    ts = [Threads.@spawn begin
        Threads.atomic_add!(go, 1); while go[] < nt; end
        init!(s)
    end for s in sims]
    foreach(wait, ts); sleep(0.002)
    d = Redstone.LOG_KEPT[] - Redstone.LOG_MAPPED[]
    global N += 1
    d > 0 && (global above += 1; global worst = max(worst, d))
    d < 0 && (global below += 1)
end
STOP[] = true; foreach(wait, helpers)
println("threads=$nt steal=$steal rounds=$N mark above count at rest: $above (worst $(mb(worst)) MB, one log ",
        mb(Redstone._reservation_bytes(sims[1].run.log)), " MB), below: $below")
kept = Redstone.LOG_KEPT[]; GC.gc(); GC.gc(); sleep(0.05)
println("after a collection: count ", mb(Redstone.LOG_MAPPED[]), " mark ", mb(Redstone.LOG_KEPT[]))
