# The two designs over one pool of real tables, checked for torn and moved reads, and the loop's wait timed.
# hazard: take = store slot, reload latest (SC); loop scans slots; wake under lock().
# lock:   take under the lock, reader counts on the record; the loop uses lock().
# spin:   the same, the loop retrying trylock with a safepoint and no yield.
using Printf
const N = 2048
mutable struct Rec; const cells::Vector{Float64}; boundary::Int; readers::Int; end
Rec() = Rec(zeros(N), 0, 0)
mutable struct Slot; @atomic held::Union{Nothing,Rec}; end
mutable struct Plane
    @atomic latest::Rec
    @atomic stop::Bool
    counter::Int
    wake::Threads.Condition
end
function take_hazard!(p, slot)
    s = @atomic p.latest
    while true
        @atomic slot.held = s
        c = @atomic p.latest
        c === s && return s
        s = c
    end
end
# caller holds the lock
function take_locked!(p, slot)
    old = @atomic :monotonic slot.held
    old === nothing || (old.readers -= 1)
    s = @atomic :monotonic p.latest
    s.readers += 1
    @atomic :monotonic slot.held = s
    s
end
function take!(p, slot, mode)
    mode == :hazard && return take_hazard!(p, slot)
    @lock p.wake take_locked!(p, slot)
end
function pick_hazard(pool, slots, cur)
    for r in pool
        r === cur && continue
        any(s -> (@atomic s.held) === r, slots) || return r
    end
    nothing
end
pick_lock(pool, cur) = (for r in pool; r !== cur && r.readers == 0 && return r; end; nothing)
whole(s) = (b = s.boundary; all(==(Float64(b)), s.cells) && s.boundary == b)
mutable struct Tally; takes::Int; torn::Int; moved::Int; end
function device(p, slot, mode, kind, tally, work)
    seen = 0
    while !(@atomic p.stop)
        if kind == :wait
            lock(p.wake)
            s = try
                while p.counter <= seen && !(@atomic p.stop); wait(p.wake); end
                seen = p.counter
                mode == :hazard ? nothing : take_locked!(p, slot)
            finally unlock(p.wake) end
            s === nothing && (s = take_hazard!(p, slot))
        else
            s = take!(p, slot, mode)
        end
        tally.takes += 1
        b = s.boundary
        whole(s) || (tally.torn += 1)
        for _ in 1:work; ccall(:jl_cpu_pause, Cvoid, ()); end
        (s.boundary == b && whole(s)) || (tally.moved += 1)
        GC.safepoint()
    end
end
function tight(p, slot, mode)
    while !(@atomic p.stop); take!(p, slot, mode); GC.safepoint(); end
end
function render(p)
    while !(@atomic p.stop)
        t = time_ns(); while time_ns() - t < 10_000_000; GC.safepoint(); end
        yield()
    end
end
function loop!(p, slots, pool, mode, n, dt)
    w = zeros(Int, n); none_free = 0; grew = 0
    spare = pool[2]
    next = time_ns() + 50_000_000
    for i in 1:n
        dt > 0 && while time_ns() < next; GC.safepoint(); end
        next = max(next + dt, time_ns())
        if mode == :hazard
            cur = @atomic p.latest
            r = pick_hazard(pool, slots, cur)
            r === nothing && (none_free += 1; r = Rec(); push!(pool, r))
            fill!(r.cells, i); r.boundary = i
            @atomic p.latest = r
            t0 = time_ns(); lock(p.wake); t1 = time_ns()
            try; p.counter += 1; notify(p.wake); finally unlock(p.wake) end
        else
            fill!(spare.cells, i); spare.boundary = i
            t0 = time_ns()
            if mode == :lock; lock(p.wake) else while !trylock(p.wake); GC.safepoint(); end end
            t1 = time_ns()
            try
                @atomic p.latest = spare; p.counter += 1
                r = pick_lock(pool, spare)
                r === nothing && (none_free += 1; r = Rec(); push!(pool, r))
                spare = r; notify(p.wake)
            finally unlock(p.wake) end
        end
        w[i] = t1 - t0
        dt == 0 && i % 64 == 0 && GC.safepoint()
    end
    sort!(w), none_free
end
function run(mode, n, dt; nwait = 2, nlate = 2, ntight = 0, nrender = 0)
    nh = nwait + nlate + ntight
    pool = [Rec() for _ in 1:nh+2]
    p = Plane(pool[1], false, 0, Threads.Condition())
    slots = [Slot(nothing) for _ in 1:nh]; tl = [Tally(0,0,0) for _ in 1:nwait+nlate]; ts = Task[]
    for i in 1:nwait+nlate; let i=i; push!(ts, Threads.@spawn device(p, slots[i], mode, i <= nwait ? :wait : :late, tl[i], 200*i)); end; end
    for i in nwait+nlate+1:nh; let i=i; push!(ts, Threads.@spawn tight(p, slots[i], mode)); end; end
    for _ in 1:nrender; push!(ts, Threads.@spawn render(p)); end
    w, nf = fetch(Threads.@spawn loop!(p, slots, pool, mode, n, dt))
    @atomic p.stop = true; @lock p.wake notify(p.wake); foreach(wait, ts)
    w, nf, length(pool), sum(t.takes for t in tl), sum(t.torn for t in tl), sum(t.moved for t in tl)
end
for m in (:hazard, :lock, :spin); run(m, 200, 1_000_000; ntight = 1, nrender = 1); end
for rep in 1:2, (name, n, dt, kw) in (
        ("unpaced stress", 400_000, 0, (;)),
        ("1 kHz, quiet devices", 8_000, 1_000_000, (;)),
        ("1 kHz, 4 tight pollers", 8_000, 1_000_000, (; ntight = 4)),
        ("1 kHz, 12 renders of 10 ms", 8_000, 1_000_000, (; nrender = 12))), m in (:hazard, :lock, :spin)
    w, nf, np, takes, torn, moved = run(m, n, dt; kw...)
    q(f) = w[clamp(ceil(Int, f*n), 1, n)]/1e3
    @printf("%-27s %-7s wait for the lock us: p50 %6.2f p99 %8.2f p99.9 %9.2f max %9.1f >100us %5d | takes %8d torn %d moved %d | pool %d grown %d\n",
        name, m, q(.5), q(.99), q(.999), w[end]/1e3, count(>(100_000), w), takes, torn, moved, np, nf)
end
