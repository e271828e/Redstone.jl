# Probe 2: what a scheduled young collection costs on the harness model.
#   julia -t auto --startup-file=no --project=<tree>/test p2_young.jl <tree>
# Frames advance by `step!` (no pacer, no device task); `GC.gc(false)` every `every` frames is
# timed by wall clock and by the collector's own `total_time`. Reported per configuration: the
# scheduled pauses (median, p99, max), the bytes allocated since the last collection when it
# ran, automatic collections in between, and full sweeps among the scheduled ones.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(cells) = Group(NamedTuple{ntuple(i -> Symbol(:w, i), cells ÷ 64)}(ntuple(_ -> Wide{64}(), cells ÷ 64)))
pct(v, q) = isempty(v) ? NaN : sort(v)[clamp(ceil(Int, q * length(v)), 1, length(v))]

# retained old-generation ballast: `mb` of small mutable objects (scanned) or of one flat array
mutable struct Node; a::Float64; next::Any; end
const BALLAST = Any[]
function ballast!(kind, mb)
    empty!(BALLAST); GC.gc(true)
    mb == 0 && return
    if kind == :objects
        n = mb * 2^20 ÷ 32; head = nothing
        for i in 1:n; head = Node(i, head); i % 100_000 == 0 && push!(BALLAST, head); end
        push!(BALLAST, head)
    else
        push!(BALLAST, zeros(mb * 2^20 ÷ 8))
    end
    GC.gc(true); GC.gc(true)
end

const CHURN = Threads.Atomic{Bool}(false); const CHURN_MB = Ref(0.0)
function churn_task()
    Threads.@spawn begin
        sink = Vector{UInt8}[]
        per_ms = max(1, round(Int, CHURN_MB[] * 1e6 / 65536 / 1000))
        while CHURN[]
            sleep(0.001); for _ in 1:per_ms; push!(sink, Vector{UInt8}(undef, 65536)); end; empty!(sink)
        end
    end
end

function measure(sim, every, frames; logkw)
    init!(sim; logkw...); step!(sim; frames = 50)
    GC.gc(false)
    walls = Float64[]; colls = Float64[]; bytes = Int[]; autos = 0; fulls = 0; sched_full = 0
    g0 = Base.gc_num()
    for k in 1:frames
        step!(sim)
        if k % every == 0
            before = Base.gc_num()
            t0 = time_ns(); GC.gc(false); wall = (time_ns() - t0) / 1e6
            after = Base.gc_num()
            push!(walls, wall); push!(colls, (after.total_time - before.total_time) / 1e6)
            push!(bytes, before.allocd + before.deferred_alloc)
            sched_full += after.full_sweep - before.full_sweep
        end
    end
    g1 = Base.gc_num()
    autos = (g1.pause - g0.pause) - length(walls)
    fulls = g1.full_sweep - g0.full_sweep
    (; n = length(walls), wall_p50 = pct(walls, 0.5), wall_p99 = pct(walls, 0.99), wall_max = maximum(walls),
       gc_p50 = pct(colls, 0.5), gc_max = maximum(colls), kb_p50 = round(Int, pct(bytes, 0.5) / 1024),
       autos, fulls, sched_full, heap_mb = round(Int, Base.gc_live_bytes() / 2^20))
end

function main()
    sim = Simulation(model(10240); Δt_frame = 1 // 1000)
    init!(sim; log = false); step!(sim; frames = 200); init!(sim; log_max = 4096); step!(sim; frames = 200)
    println("threads=", Threads.nthreads(), " gcthreads=", Threads.ngcthreads())
    show_row(label, r) = println(rpad(label, 44), " n=", lpad(r.n, 4), "  wall p50/p99/max ms ",
        round(r.wall_p50, digits = 3), "/", round(r.wall_p99, digits = 3), "/", round(r.wall_max, digits = 3),
        "  gc-own p50/max ", round(r.gc_p50, digits = 3), "/", round(r.gc_max, digits = 3),
        "  kB since last p50 ", r.kb_p50, "  auto ", r.autos, "  full ", r.fulls, " (sched ", r.sched_full, ")",
        "  heap ", r.heap_mb, " MB")
    for (bk, bmb) in ((:none, 0), (:array, 512), (:objects, 256))
        ballast!(bk, bmb)
        for every in (1, 10, 100)
            frames = every == 1 ? 3000 : every == 10 ? 6000 : 12000
            show_row("ballast=$bk $bmb MB, log off, every $every", measure(sim, every, frames; logkw = (; log = false)))
        end
    end
    ballast!(:none, 0)
    for every in (1, 10, 100)
        frames = every == 1 ? 3000 : every == 10 ? 6000 : 12000
        show_row("log small (4096), every $every", measure(sim, every, frames; logkw = (; log_max = 4096)))
    end
    for every in (1, 10)
        show_row("log on, every $every", measure(sim, every, 6000; logkw = (;)))
    end
    CHURN_MB[] = 20.0; CHURN[] = true; t = churn_task()
    for every in (1, 10, 100)
        frames = every == 1 ? 3000 : every == 10 ? 6000 : 12000
        show_row("churn 20 MB/s, log off, every $every", measure(sim, every, frames; logkw = (; log = false)))
    end
    CHURN[] = false; wait(t)
    # no scheduled collection: the automatic ones alone, for comparison
    init!(sim; log = false); GC.gc(false); g0 = Base.gc_num()
    step!(sim; frames = 12000); g1 = Base.gc_num()
    println("no schedule, log off, 12000 frames: autos ", g1.pause - g0.pause, ", mean pause ",
            round((g1.total_time - g0.total_time) / 1e6 / max(1, g1.pause - g0.pause), digits = 3), " ms, ",
            round(Int, (g1.total_allocd + g1.allocd - g0.total_allocd - g0.allocd) / 12000), " B/frame")
end
main()
