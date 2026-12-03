# Every type of the notes' section 1 table and the seams' extra cases, at each
# site, built at `(Float64, ProbeDual)`: what the build reports. Run at the tip
# (`w04_cases.tip.out`) and on the prototype (`w04_cases.out`).
module W04
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: ProbeDual, message, pinning_consumers, descriptor

struct Q4
    w::Float64; x::Float64; y::Float64; z::Float64
    Q4() = new(1.0, 0.0, 0.0, 0.0)
end
struct WR{T}
    v::T
    function WR(v::T) where {T}
        0 <= v <= 1 || throw(ArgumentError("WR out of range: $v"))
        new{T}(v)
    end
end
struct WithChar
    a::Float64
    c::Char
end
const SZ = SizedVector{2,Float64,Vector{Float64}}
abstract type AbstractTable{T} end
struct Table{T,A<:AbstractVector{T}} <: AbstractTable{T}
    data::A
end
const TB = Table{Float64,Vector{Float64}}
# A bound that refuses every scalar but a float, on an isbits struct.
struct Angle{T<:AbstractFloat}
    v::T
end
# A positional constructor at `Float64` alone: the walk's call has a method at
# the nominal activation and none at the `Dual`.
struct FloatCtor{T}
    v::T
    FloatCtor{Float64}(v::Float64) = new{Float64}(v)
end
FloatCtor(v::Float64) = FloatCtor{Float64}(v)

value_of(::Type{Q4}) = Q4()
value_of(::Type{WR{Float64}}) = WR(0.5)
value_of(::Type{WithChar}) = WithChar(1.0, 'a')
value_of(::Type{SZ}) = SZ([1.0, 2.0])
value_of(::Type{TB}) = Table{Float64,Vector{Float64}}([1.0, 2.0])
value_of(::Type{Angle{Float64}}) = Angle(0.5)
value_of(::Type{FloatCtor{Float64}}) = FloatCtor(0.5)
value_of(::Type{Tuple{Q4,Float64}}) = (Q4(), 1.0)

_strip(::Type{Pinned{P}}) where {P} = P
_strip(::Type{P}) where {P} = P

# A stage-2 producer, a stage-1 producer, a continuous consumer and a discrete one.
struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (o = P,)
y_feedthrough(::Src{P}, _) where {P} = (o = value_of(_strip(P)),)
struct Src1{P} <: AbstractComponent end
x_init(::Src1) = nothing
y_types(::Src1{P}) where {P} = (o = P,)
y_state(::Src1{P}, _) where {P} = (o = value_of(_strip(P)),)
struct Snk{P} <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk{P}) where {P} = (q = P,)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, _) = (s = 1.0,)
struct DSnk{P} <: AbstractComponent end
s_init(::DSnk) = nothing
u_types(::DSnk{P}) where {P} = (q = P,)
y_types(::DSnk) = (s = Float64,)
y_feedthrough(::DSnk, _) = (s = 1.0,)
wired(P, C = P; src = Src) = Group((; a = src{P}(), b = Snk{C}()); local_wires = ("a/o" => "b/q",))

function outcome(model; acts = (Float64, ProbeDual))
    try
        b = build(model; activations = acts)
        pins = [(c.path, c.port, c.tier) for cs in pinning_consumers(b.structure) for c in cs]
        "builds" * (isempty(pins) ? "" : ", pinning $(pins)")
    catch err
        err isa DiagnosticError || return "raw " * string(typeof(err)) * ": " *
                                          first(sprint(showerror, err), 140)
        join(("$(nameof(typeof(d)))" *
              (hasproperty(d, :reason) ? " $(d.reason)" : "") *
              (hasproperty(d, :position) && d.position !== nothing ? " at $(repr(d.position))" : "") *
              (hasproperty(d, :declared) ? " declared $(d.declared)" : "")
              for d in (err.carried isa Vector ? err.carried : [err.carried])), "; ")
    end
end

const CASES = [
    "Q4, wired port" => () -> wired(Q4),
    "Q4, root input" => () -> fed(Snk{Q4}(), :q),
    "Tuple{Q4,Float64}, wired port" => () -> wired(Tuple{Q4,Float64}),
    "WR{Float64}, wired port" => () -> wired(WR{Float64}),
    "WR{Float64}, root input" => () -> fed(Snk{WR{Float64}}(), :q),
    "WithChar, wired port" => () -> wired(WithChar),
    "WithChar, root input" => () -> fed(Snk{WithChar}(), :q),
    "SZ, wired port" => () -> wired(SZ),
    "SZ, root input" => () -> fed(Snk{SZ}(), :q),
    "SZ, root input, Float64 alone" => () -> fed(Snk{SZ}(), :q),
    "Pinned{SZ}, root input" => () -> fed(Snk{Pinned{SZ}}(), :q),
    "SVector{2,SZ}, wired port" => () -> wired(SVector{2,SZ}),
    "TB, wired port" => () -> wired(TB),
    "TB, wired port, Float64 alone" => () -> wired(TB),
    "Pinned{TB}, wired port" => () -> wired(Pinned{TB}),
    "Pinned{TB} into an abstract walking entry" => () -> wired(Pinned{TB}, AbstractTable{Float64}),
    "Pinned{TB}, root input" => () -> fed(Snk{Pinned{TB}}(), :q),
    "Angle{Float64}, wired port" => () -> wired(Angle{Float64}),
    "Angle{Float64}, root input" => () -> fed(Snk{Angle{Float64}}(), :q),
    "Pinned{Angle{Float64}}, wired port" => () -> wired(Pinned{Angle{Float64}}),
    "Pinned{Angle{Float64}}, root input" => () -> fed(Snk{Pinned{Angle{Float64}}}(), :q),
    "Angle{Float64}, discrete root input" => () -> fed(DSnk{Angle{Float64}}(), :q),
    "FloatCtor{Float64}, stage-2 wired port" => () -> wired(FloatCtor{Float64}),
    "FloatCtor{Float64}, stage-1 wired port" => () -> wired(FloatCtor{Float64}; src = Src1),
    "FloatCtor{Float64}, root input" => () -> fed(Snk{FloatCtor{Float64}}(), :q),
]

for (label, model) in CASES
    acts = endswith(label, "Float64 alone") ? (Float64,) : (Float64, ProbeDual)
    println(rpad(label, 46), outcome(model(); acts))
end

# A failed build's carried structure, read as show and the descriptor read it.
println()
for (label, model) in ("Pinned{TB}, root input" => fed(Snk{Pinned{TB}}(), :q),
                       "SZ, root input" => fed(Snk{SZ}(), :q))
    err = try build(model) catch e; e end
    structure = err isa DiagnosticError ? err.structure : nothing
    print(rpad("carried structure of $label: ", 52))
    try
        println("pinning_consumers ", [length(c) for c in pinning_consumers(structure)])
    catch e
        println("raw ", typeof(e))
    end
end
end
