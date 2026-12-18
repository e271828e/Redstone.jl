# Where a 1 kHz loop loses time: in its own compute/spin, or in a segment of publication.
# none: stores only, devices parked. lock: lock, stores, notify, unlock. try: the same behind trylock.
# poll: stores and an atomic count alone; the devices look at the count on a 1 ms sleep.
using Printf
mutable struct Rec; x::Int; end
mutable struct Slot; @atomic held::Union{Nothing,Rec}; end
mutable struct Plane
    @atomic latest::Rec
    @atomic stop::Bool
    @atomic counter::Int
    wake::Threads.Condition
end
@noinline function crit!(p, slots, pool, r)
    @atomic p.latest = r
    @atomic p.counter += 1
    for q in pool
        q === r && continue
        any(s -> (@atomic s.held) === q, slots) || return q
    end
    r
end
function waiter(p, slot, poll, lat)
    seen = 0
    while !(@atomic p.stop)
        if poll
            while (@atomic p.counter) <= seen && !(@atomic p.stop); sleep(0.001); end
            seen = @atomic p.counter
            @atomic slot.held = @atomic p.latest
        else
            lock(p.wake)
            try
                while (@atomic p.counter) <= seen && !(@atomic p.stop); wait(p.wake); end
                seen = @atomic p.counter
                @atomic slot.held = @atomic p.latest
            finally unlock(p.wake) end
        end
    end
end
function poller(p, slot, locked)
    while !(@atomic p.stop)
        if locked
            lock(p.wake)
            try; @atomic slot.held = @atomic p.latest
            finally unlock(p.wake) end
        else
            @atomic slot.held = @atomic p.latest
        end
        for _ in 1:500; ccall(:jl_cpu_pause, Cvoid, ()); end
        GC.safepoint()
    end
end
const TOL = 100_000
function loop!(p, slots, pool, mode, n, dt)
    spare = pool[2]; missed = 0
    own = 0; seg = zeros(Int, 4); worst = zeros(Int, 5)      # lock, stores, notify, unlock; own last
    late = 0
    next = time_ns() + 50_000_000; prev = time_ns()
    for i in 1:n
        hit = false
        while true
            t = time_ns(); g = t - prev; prev = t
            g > TOL && (own += 1; hit = true); worst[5] = max(worst[5], g)
            t >= next && break
            ccall(:jl_cpu_pause, Cvoid, ())
        end
        next = max(next + dt, prev)
        t0 = time_ns(); t1 = t2 = t3 = t4 = t0
        if mode == :none || mode == :poll
            spare = crit!(p, slots, pool, spare); t2 = t3 = t4 = time_ns(); t1 = t0
        else
            ok = mode == :lock ? (lock(p.wake); true) : trylock(p.wake)
            t1 = t2 = t3 = t4 = time_ns()
            if ok
                try; spare = crit!(p, slots, pool, spare); t2 = time_ns(); notify(p.wake); t3 = time_ns()
                finally unlock(p.wake) end
                t4 = time_ns()
            else missed += 1 end
        end
        for (k, d) in enumerate((t1-t0, t2-t1, t3-t2, t4-t3))
            d > TOL && (seg[k] += 1; hit = true); worst[k] = max(worst[k], d)
        end
        hit && (late += 1); prev = time_ns()
    end
    own, seg, worst, missed, late
end
function run(mode, nw, nh, n)
    pool = [Rec(i) for i in 1:(nw+nh+2)]
    p = Plane(pool[1], false, 0, Threads.Condition())
    slots = [Slot(nothing) for _ in 1:nw+nh]; ts = Task[]
    for i in 1:nw; let s = slots[i]; push!(ts, Threads.@spawn waiter(p, s, mode == :poll, nothing)); end; end
    for i in 1:nh; let s = slots[nw+i]; push!(ts, Threads.@spawn poller(p, s, mode in (:lock, :try))); end; end
    r = fetch(Threads.@spawn loop!(p, slots, pool, mode, n, 1_000_000))
    @atomic p.stop = true
    @lock p.wake notify(p.wake)
    foreach(wait, ts); r
end
load = ARGS[1]; n = parse(Int, ARGS[2])
for mode in (:none, :lock, :try, :poll); run(mode, 1, 1, 300); end
for mode in (:none, :lock, :try, :poll)
    own, seg, worst, missed, late = run(mode, 2, 1, n)
    @printf("load %-3s %-5s hit frames %4d | stalls >100us: own %4d  lock %4d stores %3d notify %4d unlock %4d | worst ms: own %6.2f lock %6.2f stores %6.2f notify %6.2f unlock %6.2f | missed %d\n",
            load, mode, late, own, seg..., (worst[[5,1,2,3,4]] ./ 1e6)..., missed)
end
