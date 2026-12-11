# Baseline: collection pauses and pacer debt in a paced run, as the design stands.
# julia -t N --project=<repo>/test baseline.jl <repo> <width> <hz> <seconds> <mode>
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const REPO = ARGS[1]
const T = joinpath(REPO, "test")
include(joinpath(T, "imports.jl")); include(joinpath(T, "fixtures.jl"))

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)

wide(n, N) = Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{N}(), n)))

function measure(label, sim; seconds, initkw...)
    init!(sim; initkw...); run!(sim; t_end = 0.05)     # compile
    init!(sim; initkw...)
    GC.gc(); GC.gc()
    g0 = Base.gc_num(); b0 = Base.gc_bytes()
    w0 = time_ns()
    GC.enable_logging(true)
    run!(sim; pace = 1, t_end = seconds)
    GC.enable_logging(false)
    wall = (time_ns() - w0) / 1e9
    g1 = Base.gc_num(); b1 = Base.gc_bytes()
    d = Base.GC_Diff(g1, g0)
    p = latest(sim).status.pacer
    frames = sim.run.frame
    println(rpad(label, 34),
            " frames=", frames,
            " B/frame=", round(Int, (b1 - b0) / frames),
            " gcs=", d.pause, " full=", d.full_sweep,
            " gc_total_ms=", round(d.total_time / 1e6, digits = 2),
            " max_pause_ms=", round(g1.max_pause / 1e6, digits = 3),
            " overruns=", p.overruns,
            " peak_debt_ms=", round(p.peak_debt * 1e3, digits = 3),
            " reanchors=", p.reanchors)
end

width = parse(Int, ARGS[2]); hz = parse(Int, ARGS[3]); seconds = parse(Float64, ARGS[4]); config = ARGS[5]
n = width ÷ 64
mk() = Simulation(wide(n, 64); Δt_frame = 1 // hz)
println("threads=", Threads.nthreads(), " gcthreads=", Threads.ngcthreads(), " cells=", n * 64, " hz=", hz, " config=", config)
if config == "nolog"
    measure("log=false, no device", mk(); seconds, log = false)
elseif config == "nolog_dev"
    sim = mk(); attach!(sim, TailProbe(), NoClaim())
    measure("log=false, TailProbe", sim; seconds, log = false)
elseif config == "log"
    measure("log default", mk(); seconds)
elseif config == "log_small"
    measure("log_max=4096", mk(); seconds, log_max = 4096)
end
