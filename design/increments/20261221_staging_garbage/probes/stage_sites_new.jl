# stage_sites_new.jl <repo>: what one `stage!` of four inputs allocates, site by
# site, on the ruled cell. The model and the counting are stage_sites.jl's.
#   julia --startup-file=no --project=<repo>/test stage_sites_new.jl <repo>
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

function cost(f::F, n = 1000) where {F}
    for _ in 1:10; f(); end
    g0 = Base.gc_num()
    for _ in 1:n; f(); end
    d = Base.GC_Diff(Base.gc_num(), g0)
    (bytes = d.allocd / n, objects = (d.poolalloc + d.malloc + d.bigalloc) / n)
end
show_cost(label, c) = println(rpad(label, 62), lpad(round(Int, c.bytes), 6), " B  ", lpad(round(c.objects, digits = 1), 5), " objects")
stage4(h, f) = stage!(h, f...)
shim(w, f, h) = Redstone.stage_writes!(w, f, h.claimedby, h.diag_cell, h.who, nothing)
emptied(w) = (Redstone._wait_pending!(w.cell) && Redstone._leave!(w.cell, Redstone.CELL_EMPTY); nothing)

for trace in (true, false)
    sim = Simulation(root(); Δt_frame = 1 // 1000)
    handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
    init!(sim, cond(); log_signals = false, log_status = false, trace = trace)
    step!(sim)
    t = 0.5
    w = handle.writer
    four = ("a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
    println("trace = ", trace)
    show_cost("  step!(sim), nothing staged", cost(() -> step!(sim)))
    show_cost("  stage!(handle, four pairs), the cell empty", cost(() -> (stage4(handle, four); emptied(w))))
    show_cost("    stage_writes! alone, the cell empty", cost(() -> (shim(w, four, handle); emptied(w))))
    show_cost("    emptying the cell alone", cost(() -> emptied(w)))
    show_cost("  stage!(handle, four pairs), the cell pending (a merge)", cost(() -> stage4(handle, four)))
    emptied(w)
    show_cost("  stage!(handle, four pairs) and step!(sim)", cost(() -> (stage4(handle, four); step!(sim))))
    show_cost("  stage!(handle, one pair) and step!(sim)", cost(() -> (stage!(handle, "a" => t); step!(sim))))
    show_cost("  stage!(handle, an Int to a Float64 face) and step!(sim)", cost(() -> (stage!(handle, "a" => 1); step!(sim))))
    show_cost("  stage!(handle, a face off the claim)", cost(() -> stage!(handle, "zz" => t)))
    step!(sim)
    bare = Simulation(root(); Δt_frame = 1 // 1000)
    init!(bare, cond(); log_signals = false, log_status = false, trace = trace)
    step!(bare)
    show_cost("  stage!(sim, four pairs) and step!(sim), the harness", cost(() -> (stage4(bare, four); step!(bare))))
    show_cost("  stage!(sim, one pair) and step!(sim), the harness", cost(() -> (stage!(bare, "a" => t); step!(bare))))
end
