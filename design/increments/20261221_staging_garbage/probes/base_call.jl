# base_call.jl <repo>: on the tree before this increment, where the bytes of
# `stage!(handle, four pairs)` arise beyond `_normalize` and `stage_batch!`.
#   julia --startup-file=no --project=<repo>/test base_call.jl <repo>
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
root() = Group((; sink = Sink()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"))
cond() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0))
function cost(f::F, n = 1000) where {F}
    for _ in 1:10; f(); end
    g0 = Base.gc_num()
    for _ in 1:n; f(); end
    d = Base.GC_Diff(Base.gc_num(), g0)
    (bytes = d.allocd / n, objects = (d.poolalloc + d.malloc + d.bigalloc) / n)
end
show_cost(label, c) = println(rpad(label, 62), lpad(round(Int, c.bytes), 6), " B  ", lpad(round(c.objects, digits = 1), 5), " objects")
sim = Simulation(root(); Δt_frame = 1 // 1000)
handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
init!(sim, cond(); log_signals = false, log_status = false, trace = false)
t = 0.5
w = handle.writer
writes = ("a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
# `_normalize` reached with the writer's concrete type and a concrete tuple
norm_typed(w::W, writes::T) where {W,T} = Redstone._normalize(w, writes, handle.claimedby, handle.diag_cell; device = handle.who)
# the same through the handle's abstract field, as `stage!` reaches it
norm_field(h, writes::T) where {T} = Redstone._normalize(h.writer, writes, h.claimedby, h.diag_cell; device = h.who)
show_cost("stage!(handle, four pairs), drained each time", cost(() -> (stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); @atomicswap w.cell.pending = nothing)))
show_cost("_normalize, the writer concrete", cost(() -> norm_typed(w, writes)))
show_cost("_normalize, through handle.writer", cost(() -> norm_field(handle, writes)))
batch = norm_typed(w, writes)
show_cost("stage_batch!, the cell empty", cost(() -> (Redstone.stage_batch!(w, batch); @atomicswap w.cell.pending = nothing)))
println("stage! specializations: ", [m.specTypes for m in Base.specializations(only(methods(Redstone.stage!, (DeviceHandle, Vararg{Pair})))) if m !== nothing])
