# What the surviving mutants let through, run under each mutant applied alone
# (and once on the clean tree). Prints one line per case.
module P9
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
import Redstone: InternalInvariant
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)
# G1: a convert returning another type
struct Liar{T} <: FieldVector{2,T}
    a::T
    b::T
end
probe_value(::Type{Liar{Float64}}) = Liar{Float64}(1.0, 0.0)
Base.convert(::Type{Liar{T}}, v::NTuple{2,Any}) where {T} = SVector{3,T}(v[1], v[2], 7.0)
# G3a: a lossy convert that drops a Dual's partials into a frozen field
struct Lossy
    a::Float64
    b::Float64
end
Base.convert(::Type{Lossy}, v::SVector{2,<:ForwardDiff.Dual}) = Lossy(ForwardDiff.value(v[1]), ForwardDiff.value(v[2]))
probe_value(::Type{Lossy}) = Lossy(0.0, 0.0)
# R2/R3: an interrupt inside a conversion
struct Interrupting{T} <: FieldVector{2,T}
    a::T
    b::T
    function Interrupting{T}(a, b) where {T}
        a < 0 && throw(InterruptException())
        new{T}(a, b)
    end
end
probe_value(::Type{Interrupting{Float64}}) = Interrupting{Float64}(1.0, 0.0)
# R1: a MethodError of convert on other arguments (Base's NTuple convert, manual)
case(label, f) = println(rpad(label, 52), " ", try describe(f()) catch err describe(err) end)
for T in (Float64, D8)
    r = rboth(rworld(Liar{Float64}(0.0, 0.0)), rhomes((1.0, 2.0)).u, T, :u)
    case("G1 Liar <- (1,2) [u @ $T] dynamic", () -> r[1]); case("G1 Liar <- (1,2) [u @ $T] specialized", () -> r[2])
end
r = rboth(rworld(Lossy(0.0, 0.0)), rhomes(SVector(dd(1.0), dd(2.0, 2))).m, D8, :m)
case("G3a Lossy <- SVector{D8} [m @ D8] dynamic", () -> r[1])
r = rboth(rworld(Interrupting{Float64}(1.0, 0.0)), rhomes(SVector(-1.0, 0.0)).u, Float64, :u)
case("R2 Interrupting [u] dynamic", () -> r[1])
m = Model(rworld(Interrupting{Float64}(1.0, 0.0)), Float64; Δt_frame = 1//10, Δt_base = 1//10)
p = compile_plan(rhomes(SVector(1.0, 0.0)).u, m.deployment.build)
case("R3 Interrupting [u] later apply!", () -> apply!(m.exec, p, rhomes(SVector(-1.0, 0.0)).u))
r = rboth(rworld((0.0, 0.0)), rhomes((1.0, 2.0, 3.0)).u, Float64, :u)
case("R1 3-tuple into a 2-tuple port [u]", () -> r[1])
r = rboth(rworld((a = 0.0, b = 0.0)), rhomes((a = :x, b = 1.0)).u, Float64, :u)
case("R1 NT with a Symbol field [u]", () -> r[1])
end
