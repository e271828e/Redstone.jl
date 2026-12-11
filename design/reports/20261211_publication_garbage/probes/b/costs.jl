# costs.jl <repo> : publication's cost per boundary with and without the log, and
# series/logged after a 20 000-frame run, at 10240 cells. Runs unchanged on the
# baseline tree and on wt_flat_log: it calls `Redstone.publish!(sim, roster, nothing)`
# and the public API alone.
#   julia -t auto --startup-file=no --project=<repo>/test costs.jl <repo>
using Redstone, StaticArrays, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl"))

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
struct Stamp <: AbstractComponent end
x_init(::Stamp) = (q = 0.0,)
y_types(::Stamp) = (q = Float64,)
y_state(::Stamp, (; x)) = (q = x.q,)
x_deriv(::Stamp, (; x)) = (q = 1.0,)
function model(cells)
    n = cells ÷ 64
    names = (ntuple(i -> Symbol(:w, i), n)..., :stamp)
    Group(NamedTuple{names}((ntuple(_ -> Wide{64}(), n)..., Stamp())))
end

pct(v, q) = sort(v)[clamp(ceil(Int, q * length(v)), 1, length(v))]
r1(x) = round(x, digits = 2)

# publish! timed call by call on a stopped simulation: n boundaries
function publish_times(sim, n)
    roster = sim.plane.roster
    times = Vector{Float64}(undef, n)
    for i in 1:n
        t0 = time_ns()
        Redstone.publish!(sim, roster, nothing)
        times[i] = (time_ns() - t0) / 1e3
    end
    times
end

const MODE = get(ARGS, 2, "all")
sim = Simulation(model(10240); Δt_frame = 1 // 1000)
selection = reads(q = get_output("stamp", :q))
configs = [("off", (; log = false)), ("on", (;)), ("small", (; log_max = 64))]
isdefined(Redstone, :TableRows) && push!(configs, ("selection", (; log = selection)))
for (label, kw) in configs              # warm up every path
    init!(sim; kw...); publish_times(sim, 200)
end
for (label, kw) in [configs; configs]
    init!(sim; kw...)
    GC.gc()
    fresh = publish_times(sim, 5000)       # the first 5000 rows: first touch under `on`
    steady = publish_times(sim, 5000)
    println("PUBLISH log=", label, " fresh_p50_us=", r1(pct(fresh, 0.5)), " fresh_p99_us=", r1(pct(fresh, 0.99)),
            " fresh_max_us=", r1(maximum(fresh)),
            " steady_p50_us=", r1(pct(steady, 0.5)), " steady_p99_us=", r1(pct(steady, 0.99)),
            " steady_max_us=", r1(maximum(steady)))
end

# series and logged after a 20 000-frame unpaced run
for (label, kw) in configs
    label == "off" && continue
    init!(sim; kw...)
    run!(sim; t_end = 20.0)
    series(sim, selection); label == "selection" || logged(sim)       # compile
    GC.gc()
    s = @timed series(sim, selection)
    line = "READ log=$label rows=$(length(s.value.t)) series_ms=$(r1(s.time * 1e3)) series_mb=$(r1(s.bytes / 2^20))"
    if label != "selection"
        l = @timed logged(sim)
        line *= " logged_ms=$(r1(l.time * 1e3)) logged_mb=$(r1(l.bytes / 2^20))"
    end
    println(line, " live_mb=", round(Int, Base.gc_live_bytes() / 2^20), " maxrss_mb=", round(Int, Sys.maxrss() / 2^20))
end
