# Probe 5: two paced runs in one process, each on its own spawned task, plus a churn task
# allocating 20 MB/s, and an unpaced bystander calling GC.gc() 200 times. Reported per run:
# the pacer's collection fields and overruns; for the process, collections, the heap, and
# how many of the bystander's explicit collections ran.
#   REDSTONE_GC_PACING=gate julia -t auto --startup-file=no --project=<tree>/test p5_two_runs.jl <tree> [seconds] [busy]
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
const SECONDS = length(ARGS) ≥ 2 ? parse(Float64, ARGS[2]) : 5.0
const BUSY = length(ARGS) ≥ 3 ? parse(Float64, ARGS[3]) : 0.6
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
const ITERS = Ref(0); const ON = Ref(false); const SINK = Ref(UInt64(0))
@noinline function spin(n)
    acc = UInt64(0)
    for _ in 1:n; acc += time_ns() & 0x1; GC.safepoint(); end
    acc
end
struct Burn <: AbstractComponent end
x_init(::Burn) = (q = 0.0,)
y_types(::Burn) = (q = Float64,)
y_state(::Burn, (; x)) = (q = x.q,)
x_deriv(::Burn, (; x)) = (ON[] && (SINK[] += spin(ITERS[])); (q = 0.0,))
model() = Group(NamedTuple{(ntuple(i -> Symbol(:w, i), 80)..., :burn)}((ntuple(_ -> Wide{64}(), 80)..., Burn())))
function calibrate(target_ns)
    spin(1000); best = Inf
    for _ in 1:20; t0 = time_ns(); spin(100_000); best = min(best, (time_ns() - t0) / 100_000); end
    round(Int, target_ns / best)
end
mutable struct Churn <: AbstractDevice; mb_per_s::Float64; end
function Redstone.loop(dev::Churn, handle)
    per_ms = max(1, round(Int, dev.mb_per_s * 1e6 / 65536 / 1000)); sink = Vector{UInt8}[]
    while running(handle)
        sleep(0.001); for _ in 1:per_ms; push!(sink, Vector{UInt8}(undef, 65536)); end; empty!(sink)
    end
end
function main()
    ITERS[] = calibrate(BUSY * 1e6 / 4)                 # 1 kHz frames, busy fraction over 4 stages
    sims = [Simulation(model(); Δt_frame = 1 // 1000) for _ in 1:2]
    attach!(sims[1], Churn(20.0), NoClaim())
    attach!(sims[2], TailProbe(), NoClaim())
    for sim in sims; init!(sim; log = false); run!(sim; pace = 1, t_end = 0.2); init!(sim; log = false); end
    GC.gc()
    g0 = Base.gc_num(); ON[] = true
    tasks = [Threads.@spawn run!(sim; pace = 1, t_end = SECONDS) for sim in sims]
    asked = 0; ran = 0
    bystander = Threads.@spawn begin
        asked_here = 0; ran_here = 0
        for _ in 1:200
            sleep(SECONDS / 220)
            before = Base.gc_num().pause; GC.gc(false)
            asked_here += 1; ran_here += Base.gc_num().pause > before
        end
        (asked_here, ran_here)
    end
    foreach(wait, tasks); (asked, ran) = fetch(bystander); ON[] = false
    g1 = Base.gc_num()
    for (i, sim) in enumerate(sims)
        p = latest(sim).status.pacer
        println("run $i: frames ", sim.run.frame, " overruns ", p.overruns, " reanchors ", p.reanchors,
                " peak_debt_us ", round(p.peak_debt * 1e6, digits = 1), " sched ", p.collections,
                " sched_max_ms ", round(p.longest_pause * 1e3, digits = 3), " forced ", p.forced,
                " in_frame ", p.frame_collections, " wait_avg_us ", round(p.waited / max(1, p.waits) * 1e6, digits = 1))
    end
    println("process: policy ", get(ENV, "REDSTONE_GC_PACING", "gate"), " collections ", g1.pause - g0.pause,
            " full ", g1.full_sweep - g0.full_sweep, " heap_mb ", round(Int, Base.gc_live_bytes() / 2^20),
            " maxrss_mb ", round(Int, Sys.maxrss() / 2^20), " bystander GC.gc ran ", ran, " of ", asked,
            " disable count at end ", ccall(:jl_get_gc_disable_counter, UInt32, ()))
end
main()
