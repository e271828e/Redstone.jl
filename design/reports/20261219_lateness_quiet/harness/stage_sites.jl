# stage_sites.jl <repo>: what one `stage!` of four inputs allocates, site by site.
#   julia --startup-file=no --project=<repo>/test stage_sites.jl <repo>
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
root() = Group((; w = Wide{64}(), sink = Sink());
               input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"))
cond() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0))

# bytes and objects of `n` calls of `f`, per call, after a warm-up
function cost(f::F, n = 1000) where {F}
    for _ in 1:10; f(); end
    g0 = Base.gc_num()
    for _ in 1:n; f(); end
    d = Base.GC_Diff(Base.gc_num(), g0)
    (bytes = d.allocd / n, objects = (d.poolalloc + d.malloc + d.bigalloc) / n)
end
show_cost(label, c) = println(rpad(label, 62), lpad(round(Int, c.bytes), 6), " B  ", lpad(round(c.objects, digits = 1), 5), " objects")

for trace in (true, false)
    sim = Simulation(root(); Δt_frame = 1 // 1000)
    handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
    init!(sim, cond(); log_signals = false, log_status = false, trace = trace)
    step!(sim)
    t = 0.5
    writes = ("a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
    w = handle.writer
    batch = Redstone._normalize(w, writes, handle.claimedby, handle.diag_cell; device = handle.who)
    println("trace = ", trace)
    show_cost("  step!(sim), nothing staged", cost(() -> step!(sim)))
    show_cost("  stage!(handle, four pairs)", cost(() -> stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)))
    show_cost("    _normalize alone", cost(() -> Redstone._normalize(w, writes, handle.claimedby, handle.diag_cell; device = handle.who)))
    show_cost("    stage_batch!, the cell empty (drained each time)", cost(() -> (Redstone.stage_batch!(w, batch); @atomicswap w.cell.pending = nothing)))
    show_cost("    stage_batch!, the cell full (a merge)", cost(() -> Redstone.stage_batch!(w, batch)))
    @atomicswap w.cell.pending = nothing
    show_cost("  stage!(handle, four pairs) and step!(sim)", cost(() -> (stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); step!(sim))))
    show_cost("  stage!(handle, one pair) and step!(sim)", cost(() -> (stage!(handle, "a" => t); step!(sim))))
end
