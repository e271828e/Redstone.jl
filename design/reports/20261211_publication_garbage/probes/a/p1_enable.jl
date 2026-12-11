# Probe 1: GC.enable(false) on Julia 1.13.5 — scope, counting, migration, stickiness.
counter() = ccall(:jl_get_gc_disable_counter, UInt32, ())
npause() = Base.gc_num().pause
println("julia ", VERSION, " threads default=", Threads.nthreads(:default), " interactive=", Threads.nthreads(:interactive))
println("root task sticky=", current_task().sticky, " threadid=", Threads.threadid(), " counter at rest=", counter())

# run f on thread tid (1-based, default pool) as a sticky task, wait
function on(f, tid)
    t = Task(f); t.sticky = true
    ccall(:jl_set_task_tid, Cint, (Any, Cint), t, tid - 1)
    schedule(t); fetch(t)
end
ids = [i for i in 1:Threads.maxthreadid() if i > Threads.nthreads(:interactive)]
A, B = ids[1], ids[2]

# 1. process-wide: disable on A, collect from B
on(() -> GC.enable(false), A)
n0 = npause(); on(() -> GC.gc(false), B); n1 = npause()
println("1 process-wide: disabled on thread $A, GC.gc from thread $B collected ", n1 - n0, " times; counter=", counter())
on(() -> GC.enable(true), A)
n0 = npause(); GC.gc(false); println("  after enable on A: collected ", npause() - n0, " counter=", counter())

# 2. per-thread flag, idempotent per thread: disable twice on A, enable once
r1 = on(() -> GC.enable(false), A); r2 = on(() -> GC.enable(false), A)
println("2 per-thread: prev values ", r1, " ", r2, " counter=", counter())
on(() -> GC.enable(true), A); println("  one enable on A: counter=", counter())

# 3. counted across threads: disable on A and on B, enable on A only
on(() -> GC.enable(false), A); on(() -> GC.enable(false), B)
println("3 counted: disabled on A and B: counter=", counter())
on(() -> GC.enable(true), A)
n0 = npause(); GC.gc(false); println("  enabled on A only: counter=", counter(), " GC.gc collected ", npause() - n0)
on(() -> GC.enable(true), B); println("  enabled on B too: counter=", counter())

# 4. enable on the wrong thread: disable on A, enable on B
on(() -> GC.enable(false), A); on(() -> GC.enable(true), B)
n0 = npause(); GC.gc(false)
println("4 disable on A, enable on B: counter=", counter(), " GC.gc collected ", npause() - n0, "  (leak)")
on(() -> GC.enable(true), A); println("  repaired by enable on A: counter=", counter())

# 5. a real migration: a spawned (non-sticky) task disables, sleeps while a sticky spinner holds
# its thread, and wakes wherever the scheduler puts it
function migrate_once()
    started = Threads.Atomic{Int}(0); release = Threads.Atomic{Bool}(false)
    t = Threads.@spawn begin
        t0 = Threads.threadid(); GC.enable(false)
        started[] = t0
        sleep(0.005)                                  # its thread is taken meanwhile
        t1 = Threads.threadid(); GC.enable(true)
        release[] = true
        (t0, t1, current_task().sticky)
    end
    while started[] == 0; end
    spinner = Task(() -> (while !release[]; end)); spinner.sticky = true
    ccall(:jl_set_task_tid, Cint, (Any, Cint), spinner, started[] - 1); schedule(spinner)
    r = fetch(t); wait(spinner); r
end
for trial in 1:5
    (t0, t1, st) = migrate_once()
    n0 = npause(); GC.gc(false)
    println("5 spawned task sticky=$st: disabled on $t0, enabled on $t1: counter=", counter(),
            " GC.gc collected ", npause() - n0)
    t0 == t1 || (on(() -> GC.enable(true), t0); println("  repaired by enable on $t0: counter=", counter()))
end

# 6. a task made sticky while running stays on its thread through yields and sleeps
t = Threads.@spawn begin
    task = current_task(); t0 = Threads.threadid(); old = task.sticky; task.sticky = true
    moved = 0
    for _ in 1:2000
        yield(); Threads.threadid() == t0 || (moved += 1)
    end
    for _ in 1:50
        sleep(0.0005); Threads.threadid() == t0 || (moved += 1)
    end
    task.sticky = old
    (old, moved)
end
println("6 sticky set while running (was ", fetch(t)[1], "): moved off its thread ", fetch(t)[2], " times")

# 7. a deferred trigger: while disabled, allocation past the trigger defers; on enable, the next allocation collects
const SINK = Vector{UInt8}[]
function churn!(n); for _ in 1:n; push!(SINK, Vector{UInt8}(undef, 65536)); end; empty!(SINK); nothing; end
GC.gc(false)
on(() -> GC.enable(false), A)
n0 = npause()
churn!(2000)    # 131 MB
n1 = npause(); g = Base.gc_num()
println("7 disabled, 131 MB allocated: collections=", n1 - n0, " allocd=", g.allocd, " deferred=", g.deferred_alloc)
on(() -> GC.enable(true), A)
n2 = npause(); g = Base.gc_num(); println("  enabled: allocd=", g.allocd, " deferred=", g.deferred_alloc)
churn!(1); n3 = npause()
println("  collections at enable=", n2 - n1, ", after one 64 kB allocation=", n3 - n2)
GC.gc(false); g = Base.gc_num(); println("  after a collection: allocd=", g.allocd); churn!(16); println("  after 1 MB: allocd=", Base.gc_num().allocd)

# 8. cost of a close/open pair on the current thread, and of reading the counters
function costs()
    GC.enable(false); GC.enable(true)
    t0 = time_ns(); for _ in 1:100_000; GC.enable(false); GC.enable(true); end
    println("8 GC.enable(false)+GC.enable(true): ", round((time_ns() - t0) / 100_000, digits = 1), " ns per pair")
    t0 = time_ns(); s = 0; for _ in 1:100_000; s += Base.gc_num().pause; end
    println("  Base.gc_num(): ", round((time_ns() - t0) / 100_000, digits = 1), " ns per read")
    s
end
costs()
pair() = (GC.enable(false); GC.enable(true))
readn() = Base.gc_num().pause + Base.gc_num().allocd
pair(); readn()
println("  allocates: pair ", (@allocated pair()), " B, two gc_num reads ", (@allocated readn()), " B")
