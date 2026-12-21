# Every one-pair and two-pair call either allocates nothing or carries a finding.
# Keys by face kind, values by type, pairs by the type that names them.
using Redstone, Redstone.Library, StaticArrays
import Redstone: stage!, Simulation, Group, AbstractComponent, init!, set, step!, attach!, AbstractDevice, AbstractBinding, loop, is_input, claims,
    x_init, u_types, y_types, y_feedthrough, diagnostics
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, k = Int, on = Bool, c = SVector{3,Float64})
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a,)
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("a", "k", "on", "c")
struct Half <: AbstractBinding end
is_input(::Half) = true
claims(::Half) = ("a",)
root() = Group((; m = Sink()); input_wires = ("a"=>"m/a","k"=>"m/k","on"=>"m/on","c"=>"m/c"))
u0 = set(u=(a=0.0,k=0,on=false,c=SVector(0.0,0.0,0.0)))
dsim = Simulation(root(); Δt_frame=1//10); handle = attach!(dsim, Dev(), Bind()); init!(dsim, u0)
hsim = Simulation(root(); Δt_frame=1//10); init!(hsim, u0)
rsim = Simulation(root(); Δt_frame=1//10); attach!(rsim, Dev(), Half()); init!(rsim, u0)
total(cell) = (b = @atomic cell.batch; length(b.ring) + b.suppressed)
found(t, cell, ws) = try
    before = length((@atomic cell.batch).ring)
    stage!(t, ws...)
    length((@atomic cell.batch).ring) != before
catch err
    err isa Redstone.DiagnosticError || rethrow(); true
end
function bytes(t, ws)
    try
        stage!(t, ws...); stage!(t, ws...)
        r = Ref{Any}()
        return @allocated(r[] = stage!(t, ws...))
    catch; return -1 end
end
values_ = (1.0, 1.0f0, 1, true, SVector(1.0,2.0,3.0), SVector(1,2,3))
keys_ = ("a", :k, "on", "c", "zz")
mk = [(k, v, V) for k in keys_ for v in values_ for V in (typeof(v), Any, Real) if v isa V]
pair(k, v, V) = Pair{typeof(k),V}(k, v)
declared = Dict(:a=>Float64, :k=>Int, :on=>Bool, :c=>SVector{3,Float64})
bad = 0; clean = 0; finding = 0
for (name, t, cell) in (("handle", handle, handle.diag_cell), ("harness", hsim, hsim.data_plane.harness_diag), ("harness beside a claim", rsim, rsim.data_plane.harness_diag))
    calls = Any[(pair(x...),) for x in mk]
    append!(calls, Any[("k" => 3, pair(x...)) for x in mk])
    for ws in calls
        @atomic cell.batch = Redstone.EMPTY_DIAG       # an empty ring, so none is suppressed
        f = Base.invokelatest(found, t, cell, ws)
        b = f ? nothing : Base.invokelatest(bytes, t, ws)
        global clean += !f; global finding += f
        exact = all(w -> haskey(declared, Symbol(w.first)) && fieldtype(typeof(w), 2) === declared[Symbol(w.first)], ws) &&
                !(name == "harness beside a claim" && any(w -> Symbol(w.first) === :a, ws))
        (f == !exact && (f || b == 0)) || (global bad += 1; println("BAD ", name, " ", ws, " finding ", f, " bytes ", b))
    end
end
println("clean ", clean, "  with a finding ", finding, "  outside the partition ", bad)
# Splats of a collection, clean ones, and the rebuilt Dict.
s(t, ws) = stage!(t, ws...)
r(t, d) = stage!(t, (k => v for (k, v) in d)...)
for (n, x) in ("pairs of a NamedTuple of one type" => pairs((a = 1.0,)), "Dict{String,Float64}" => Dict("a" => 1.0), "Vector" => ["a" => 1.0])
    println(n, ": ", Base.invokelatest(() -> (s(hsim, x); s(hsim, x); @allocated s(hsim, x))), " B")
end
d = Dict{String,Any}("a" => 1.0, "on" => true); r(hsim, d); println("rebuilt Dict{String,Any} of two: ", @allocated(r(hsim, d)), " B")
