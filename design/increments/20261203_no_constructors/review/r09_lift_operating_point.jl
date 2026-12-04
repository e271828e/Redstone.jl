# The lift at linearize's default operating point (record §21): struct root
# inputs of each kind, under `linearize` with no `about`: a struct with an owner
# method (plain parametric), a FieldVector, an SArray of structs, a tuple holding
# a struct, a pinned one, and one with a discrete consumer. The constructor of
# each counts its calls at a Dual.
module R09
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: probe_value, message, s_update

const CALLS = Ref(0)
struct Plain{T}
    a::T
    b::T
    Plain{T}(a, b) where {T} = (T <: ForwardDiff.Dual && (CALLS[] += 1); new{T}(a, b))
end
Plain(a::T, b::T) where {T} = Plain{T}(a, b)
probe_value(::Type{Plain{Float64}}) = Plain(1.0, 0.0)
struct FVc{T} <: FieldVector{2,T}
    a::T
    b::T
    FVc{T}(a, b) where {T} = (T <: ForwardDiff.Dual && (CALLS[] += 1); new{T}(a, b))
end
FVc(a::T, b::T) where {T} = FVc{T}(a, b)
probe_value(::Type{FVc{Float64}}) = FVc(1.0, 0.0)

ka(k::Plain) = k.a; kb(k::Plain) = k.b
ka(k::FVc) = k.a; kb(k::FVc) = k.b
ka(k::SVector{2,<:Plain}) = k[1].a; kb(k::SVector{2,<:Plain}) = k[2].b
ka(k::Tuple) = k[1].a; kb(k::Tuple) = k[2]

struct Drift{P} <: AbstractComponent end
x_init(::Drift) = (x = 1.0,)
u_types(::Drift{P}) where {P} = (k = P,)
y_types(::Drift) = (y = Float64,)
y_state(::Drift, (; x)) = (y = x.x,)
x_deriv(::Drift, (; x, u)) = (x = kb(u.k) - ka(u.k) * x.x,)
struct Tick{P} <: AbstractComponent end
s_init(::Tick) = (n = 0.0,)
u_types(::Tick{P}) where {P} = (k = P,)
y_types(::Tick) = (n = Float64,)
y_state(::Tick, (; s)) = (n = s.n,)
s_update(::Tick, (; s, u)) = (n = s.n + kb(u.k),)
sample_times(::Tick) = Absolute(1//10)

errline(err) = err isa DiagnosticError ?
    join([string(nameof(typeof(d)), hasproperty(d, :reason) ? (d.reason,) : "", ": ", first(message(d), 300))
          for d in (err.carried isa Vector ? diagnostics(err) : [err.carried])], " | ") :
    string("RAW ", typeof(err), ": ", first(sprint(showerror, err), 300))

cases = Any[("plain", Plain{Float64}, Plain(2.0, 0.5)),
            ("FieldVector", FVc{Float64}, FVc(2.0, 0.5)),
            ("SArray of structs", SVector{2,Plain{Float64}}, SVector(Plain(2.0, 9.0), Plain(7.0, 0.5))),
            ("tuple with struct", Tuple{Plain{Float64},Float64}, (Plain(2.0, 9.0), 0.5)),
            ("pinned plain", Pinned{Plain{Float64}}, Plain(2.0, 0.5))]
for (label, P, value) in cases
    print(rpad(label, 20))
    try
        sim = Simulation(fed(Drift{P}(), :k); Δt_frame = 1//10)
        init!(sim, set(u = (in = value,)))
        step!(sim; t_plus = 2//10)
        CALLS[] = 0
        x = signal(sim, "c", :y)
        lin = linearize(sim, taps(x = (x = get_state("c", :x),)))
        println("ẋ₀ = ", lin.ẋ₀, " (expect ", 0.5 - 2.0 * x, "), A = ", lin.A, ", Dual constructions ", CALLS[])
    catch err
        println(errline(err))
    end
end
# A discrete consumer beside a continuous one, both on one root input.
for (label, P, value) in cases[1:2]
    print(rpad("discrete+" * label, 20))
    try
        model = Group((; c = Drift{P}(), d = Tick{P}()); input_wires = ("in" => ("c/k", "d/k"),))
        sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (in = value,)))
        step!(sim; t_plus = 2//10)
        CALLS[] = 0
        x = signal(sim, "c", :y)
        lin = linearize(sim, taps(x = (x = get_state("c", :x),), y = (n = get_output("d", :n),)))
        println("ẋ₀ = ", lin.ẋ₀, " (expect ", 0.5 - 2.0 * x, "), A = ", lin.A, ", y₀ = ", lin.y₀, ", Dual constructions ", CALLS[])
    catch err
        println(errline(err))
    end
end
end
