# Q4: what `SizedVector{2,Float64,Vector{Float64}}` meets at each site, at
# `(Float64, ProbeDual)`. Run once on the prototype as it stands and once with
# `_stored_mutable(P) = ismutabletype(P)` alone, from the worktree root with
# `julia --project=test s13_sized.jl <tree>`.
module S13
const TREE = ARGS[1]
include(joinpath(TREE, "test", "repl.jl"))
using Test, BenchmarkTools
include(joinpath(TREE, "test", "utils.jl"))
import Redstone: retype, _walked_type, _stored_mutable, _opaque, unstorable_position, Marker,
                 gather_cell, activation
all_diags(err) = err isa DiagnosticError ? (err.carried isa Vector ? err.carried : [err.carried]) : [err]
describe(err) = join((d isa Diagnostic ?
                      string(nameof(typeof(d)),
                             hasproperty(d, :reason) ? " :$(d.reason)" : "",
                             hasproperty(d, :site) ? " site $(d.site)" : "",
                             hasproperty(d, :path) ? " at `$(d.path)`" : "",
                             hasproperty(d, :name) ? " $(d.name)" : "") :
                      first(sprint(showerror, d), 300) for d in all_diags(err)), "; ")

const SP = SizedVector{2,Float64,Vector{Float64}}
println("tree: ", TREE)
println("predicate: `_stored_mutable(SP)` = ", _stored_mutable(SP), ", `_opaque(SP)` = ", _opaque(SP),
        ", unstorable_position(SP) = ", repr(unstorable_position(SP)))
println("isbits ", isbitstype(SP), ", immutable ", !ismutabletype(SP), ", concrete ", isconcretetype(SP))

println("\n--- retype")
for T in (Marker, ProbeDual)
    r = try
        retype(T, SP)
    catch err
        "throws $(typeof(err)): $(first(sprint(showerror, err), 200))"
    end
    println("  retype(", T === Marker ? "Marker" : "ProbeDual", ", SP) = ", r)
    println("  _walked_type = ", repr(_walked_type(T, SP)))
end
r = try retype(Marker, SVector{2,SP}) catch err "throws $(typeof(err))" end
println("  retype(Marker, SVector{2,SP}) = ", r)

const SHARED = [1.0, 2.0]
const SEEN = Ref{Any}(nothing)
probe_value(::Type{SP}) = SP([1.0, 2.0])

# Producers: from literals, and at the activation's scalar off a state; one
# that wraps a vector the probe holds, for the aliasing check.
struct LitProd <: AbstractComponent end
x_init(::LitProd) = nothing
y_types(::LitProd) = (o = SP,)
y_state(::LitProd, (; t)) = (o = SP([1.0, 2.0]),)
struct ActProd <: AbstractComponent end
x_init(::ActProd) = (x = SVector(1.0, 2.0),)
y_types(::ActProd) = (o = SP,)
y_state(::ActProd, (; x)) = (o = SizedVector{2}(Vector(x.x)),)
x_deriv(::ActProd, (; x)) = (x = -x.x,)
struct SharedProd <: AbstractComponent end
x_init(::SharedProd) = nothing
y_types(::SharedProd) = (o = SP,)
y_state(::SharedProd, (; t)) = (o = SP(SHARED),)
# Consumers: continuous, unpinned and pinned; and the discrete pair.
struct PinProd <: AbstractComponent end
x_init(::PinProd) = nothing
y_types(::PinProd) = (o = Pinned{SP},)
y_state(::PinProd, (; t)) = (o = SP(SHARED),)
struct ConsU <: AbstractComponent end
x_init(::ConsU) = nothing
u_types(::ConsU) = (v = SP,)
y_types(::ConsU) = (y = Float64,)
y_feedthrough(::ConsU, (; u)) = (SEEN[] = u.v; (y = u.v[1] + 2 * u.v[2],))
struct ConsP <: AbstractComponent end
x_init(::ConsP) = nothing
u_types(::ConsP) = (v = Pinned{SP},)
y_types(::ConsP) = (y = Float64,)
y_feedthrough(::ConsP, (; u)) = (SEEN[] = u.v; (y = u.v[1] + 2 * u.v[2],))
struct DProd <: AbstractComponent end
s_init(::DProd) = (k = 0,)
y_types(::DProd) = (o = SP,)
y_state(::DProd, (; s)) = (o = SP(SHARED),)
s_update(::DProd, (; s)) = (k = s.k + 1,)
struct DCons <: AbstractComponent end
s_init(::DCons) = (n = 0.0,)
u_types(::DCons) = (v = SP,)
y_types(::DCons) = (y = Float64,)
y_state(::DCons, (; s)) = (y = s.n,)
s_update(::DCons, (; s, u)) = (SEEN[] = u.v; (n = s.n + u.v[1],))

wired(p, c) = Group((; a = p, b = c); local_wires = ("a/o" => "b/v",))
cases = (("continuous wire, literal producer, unpinned entry", wired(LitProd(), ConsU())),
         ("continuous wire, scalar producer, unpinned entry", wired(ActProd(), ConsU())),
         ("continuous wire, literal producer, Pinned entry", wired(LitProd(), ConsP())),
         ("continuous wire, scalar producer, Pinned entry", wired(ActProd(), ConsP())),
         ("root input, unpinned entry", fed(ConsU(), :v)),
         ("root input, Pinned entry", fed(ConsP(), :v)),
         ("continuous producer port declared Pinned, Pinned entry", wired(PinProd(), ConsP())),
         ("discrete producer, continuous Pinned entry", wired(DProd(), ConsP())),
         ("discrete producer, continuous unpinned entry", wired(DProd(), ConsU())),
         ("discrete wire", wired(DProd(), DCons())))
println("\n--- build at (Float64, ProbeDual), then 3 frames at Float64")
for (label, model) in cases
    print("  ", rpad(label, 52), " ")
    built = try
        build(model; activations = (Float64, ProbeDual)); true
    catch err
        println("build: ", describe(err)); false
    end
    built || continue
    try
        sim = Simulation(model; Δt_frame = 1 // 10, Δt_base = 1 // 10)
        init!(sim)
        step!(sim; frames = 3)
        println("builds and runs, y = ", signal(sim, "b", :y))
    catch err
        println("builds; run: ", describe(err))
    end
end

println("\n--- aliasing and allocation, where a wire builds")
for (label, model) in (("discrete -> continuous Pinned", wired(DProd(), ConsP())),
                       ("continuous, Pinned entry", wired(SharedProd(), ConsP())),
                       ("continuous, unpinned entry", wired(SharedProd(), ConsU())),
                       ("discrete", wired(DProd(), DCons())))
    try
        sim = Simulation(model; Δt_frame = 1 // 10, Δt_base = 1 // 10)
        init!(sim)
        SEEN[] = nothing
        step!(sim; frames = 2)
        store = sim.model.exec.store
        addr = activation(sim.model.deployment.build, Float64).layout.addr[("a", :o)]
        cell = gather_cell(store, addr)
        println("  ", rpad(label, 28), " consumer's u.v.data === producer's Vector: ",
                SEEN[] !== nothing && SEEN[].data === SHARED,
                "; gathered cell's data === it: ", cell.data === SHARED,
                "; gather_cell ", @ballocated(gather_cell($store, $addr)), " B")
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            print("    ", name, " ", @ballocated($body()), "/", @ballocated($body(1)), " B")
        end
        println()
    catch err
        println("  ", rpad(label, 28), " ", describe(err))
    end
end

# The comparator: an immutable struct holding one `Vector{Float64}`, at the same
# sites, and both types' allocation with consumers that keep no reference.
struct VecBox
    data::Vector{Float64}
end
probe_value(::Type{VecBox}) = VecBox([1.0, 2.0])
struct GProd{P} <: AbstractComponent end
x_init(::GProd) = nothing
y_types(::GProd{P}) where {P} = (o = P,)
y_state(::GProd{P}, (; t)) where {P} = (o = P(SHARED),)
struct GDProd{P} <: AbstractComponent end
s_init(::GDProd) = (k = 0,)
y_types(::GDProd{P}) where {P} = (o = P,)
y_state(::GDProd{P}, (; s)) where {P} = (o = P(SHARED),)
s_update(::GDProd, (; s)) = (k = s.k + 1,)
struct GCons{E} <: AbstractComponent end
x_init(::GCons) = nothing
u_types(::GCons{E}) where {E} = (v = E,)
y_types(::GCons) = (y = Float64,)
y_feedthrough(::GCons, (; u)) = (y = u.v.data[1] + 2 * u.v.data[2],)
struct GDCons{E} <: AbstractComponent end
s_init(::GDCons) = (n = 0.0,)
u_types(::GDCons{E}) where {E} = (v = E,)
y_types(::GDCons) = (y = Float64,)
y_state(::GDCons, (; s)) = (y = s.n,)
s_update(::GDCons, (; s, u)) = (n = s.n + u.v.data[1],)

for P in (SP, VecBox)
    println("\n--- ", P === SP ? "SP" : "VecBox", " at each site, (Float64, ProbeDual), and the phase bodies at Float64")
    for (label, model) in (("continuous wire, unpinned", wired(GProd{P}(), GCons{P}())),
                           ("continuous wire, Pinned entry", wired(GProd{P}(), GCons{Pinned{P}}())),
                           ("root input, unpinned", fed(GCons{P}(), :v)),
                           ("root input, Pinned", fed(GCons{Pinned{P}}(), :v)),
                           ("discrete producer -> continuous Pinned", wired(GDProd{P}(), GCons{Pinned{P}}())),
                           ("discrete wire", wired(GDProd{P}(), GDCons{P}())))
        print("  ", rpad(label, 40), " ")
        try
            build(model; activations = (Float64, ProbeDual))
        catch err
            println("build: ", describe(err)); continue
        end
        sim = Simulation(model; Δt_frame = 1 // 10, Δt_base = 1 // 10)
        init!(sim)
        step!(sim; frames = 2)
        bodies = phase_bodies(sim)
        allocs = String[]
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            push!(allocs, "$name $(@ballocated($body()))/$(@ballocated($body(1)))")
        end
        println("runs; ", join(allocs, ", "), " B")
    end
end
end
