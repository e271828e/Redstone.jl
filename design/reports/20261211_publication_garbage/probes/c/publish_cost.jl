# publish!'s cost per call at `cells` Float64 cells, on a stopped deviceless sim.
#   julia -t auto --startup-file=no --project=<tree>/test publish_cost.jl <tree> [cells] [n]
# Times n back-to-back calls one by one (time_ns around each) and reports the
# median, p99, max and the mean, which carries the collections the calls trigger,
# plus the bytes per call and the collections over the whole batch.
using Redstone, StaticArrays
const TREE = ARGS[1]
const CELLS = length(ARGS) ≥ 2 ? parse(Int, ARGS[2]) : 10240
const N = length(ARGS) ≥ 3 ? parse(Int, ARGS[3]) : 20000
include(joinpath(TREE, "test", "imports.jl"))

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)

model(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))

function batch!(sim, times)
    roster = sim.plane.roster
    for i in eachindex(times)
        t0 = time_ns()
        Redstone.publish!(sim, roster, nothing)
        times[i] = time_ns() - t0
    end
end

function main()
    sim = Simulation(model(CELLS); Δt_frame = 1 // 1000)
    init!(sim; log = false)
    step!(sim; frames = 3)
    times = zeros(UInt64, N)
    batch!(sim, zeros(UInt64, 100))                       # compile
    GC.gc(); GC.gc()
    g0 = Base.gc_num(); b0 = Base.gc_bytes()
    batch!(sim, times)
    g1 = Base.gc_num(); b1 = Base.gc_bytes()
    d = Base.GC_Diff(g1, g0)
    sorted = sort(times)
    q(p) = sorted[clamp(ceil(Int, p * N), 1, N)] / 1e3
    println("PUBLISH tree=", basename(TREE), " cells=", CELLS, " n=", N,
            " p50_us=", round(q(0.5), digits = 2), " p99_us=", round(q(0.99), digits = 2),
            " max_us=", round(sorted[end] / 1e3, digits = 1),
            " mean_us=", round(sum(times) / N / 1e3, digits = 2),
            " B_per_call=", round(Int, (b1 - b0) / N), " gcs=", d.pause,
            " gc_ms=", round(d.total_time / 1e6, digits = 2))
end
main()
