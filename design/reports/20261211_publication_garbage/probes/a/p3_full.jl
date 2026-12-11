# Probe 3: what turns a collection full when the log is on, and whether scheduling changes it.
#   julia -t auto --startup-file=no --project=<tree>/test p3_full.jl <tree>
# 8000 frames by `step!` per configuration; full sweeps and their reasons are the collector's.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(cells) = Group(NamedTuple{ntuple(i -> Symbol(:w, i), cells ÷ 64)}(ntuple(_ -> Wide{64}(), cells ÷ 64)))
auto_full!(on) = ccall(:jl_gc_enable_auto_full_collection, Cint, (Cint,), on)
short(d) = join(("$(replace(string(k), "FULL_SWEEP_REASON_" => ""))=$v" for (k, v) in d if v > 0), ",")

function run_one(sim, label, logkw, every, frames; autofull = true)
    init!(sim; log = false); GC.gc(true); GC.gc(true)
    init!(sim; logkw...)
    r0 = Base.full_sweep_reasons(); g0 = Base.gc_num()
    auto_full!(autofull)
    pauses = Float64[]
    for k in 1:frames
        step!(sim)
        if every > 0 && k % every == 0
            t0 = time_ns(); GC.gc(false); push!(pauses, (time_ns() - t0) / 1e6)
        end
    end
    auto_full!(true)
    g1 = Base.gc_num(); r1 = Base.full_sweep_reasons()
    reasons = Dict(k => r1[k] - r0[k] for k in keys(r1))
    println(rpad(label, 46), " collections ", lpad(g1.pause - g0.pause, 4), "  full ", lpad(g1.full_sweep - g0.full_sweep, 3),
            "  gc ms total ", lpad(round((g1.total_time - g0.total_time) / 1e6, digits = 1), 6),
            "  max pause ms ", lpad(round(g1.max_pause / 1e6, digits = 1), 5),
            "  heap MB ", lpad(round(Int, Base.gc_live_bytes() / 2^20), 5),
            "  retained ", length(logged(sim)), "  reasons ", short(reasons))
end

function main()
    sim = Simulation(model(10240); Δt_frame = 1 // 1000)
    init!(sim; log = false); step!(sim; frames = 200); init!(sim; log_max = 4096); step!(sim; frames = 200)
    frames = 8000
    for (lname, logkw) in (("log on (65536)", (;)), ("log small (4096)", (; log_max = 4096)))
        for every in (0, 1, 10, 100)
            run_one(sim, "$lname, schedule $(every == 0 ? "none" : "every $every")", logkw, every, frames)
        end
        run_one(sim, "$lname, none, auto full off", logkw, 0, frames; autofull = false)
        run_one(sim, "$lname, every 10, auto full off", logkw, 10, frames; autofull = false)
    end
end
main()
