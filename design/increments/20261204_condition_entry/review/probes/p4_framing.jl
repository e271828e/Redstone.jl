# The assertion on convert's result; the three exceptions _passes_frame passes;
# a frame thrown alone at resolution; a framed iterate inside trim!.
module P4
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
import Redstone: InternalInvariant
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)

# A FieldVector whose convert from an SVector returns the wrong type.
struct Liar{T} <: FieldVector{2,T}
    a::T
    b::T
end
probe_value(::Type{Liar{Float64}}) = Liar{Float64}(1.0, 0.0)
Base.convert(::Type{Liar{T}}, v::SVector{2}) where {T} = SVector{2,T}(v[1], v[2])
Base.convert(::Type{Liar{T}}, v::Tuple) where {T} = (T(v[1]), T(v[2]))  # a Tuple, not a Liar

struct Liar2{T} <: FieldVector{2,T}
    a::T
    b::T
end
probe_value(::Type{Liar2{Float64}}) = Liar2{Float64}(1.0, 0.0)
Base.convert(::Type{Liar2{T}}, v::SVector{2}) where {T} =
    v[1] < 0 ? SVector{2,T}(v[1], v[2]) : Liar2{T}(v[1], v[2])

# A FieldVector whose conversion throws a chosen exception on a < 0.
const THROWN = Ref{Any}(nothing)
struct Thrower{T} <: FieldVector{2,T}
    a::T
    b::T
    function Thrower{T}(a, b) where {T}
        a < 0 && throw(THROWN[])
        new{T}(a, b)
    end
end
probe_value(::Type{Thrower{Float64}}) = Thrower{Float64}(1.0, 0.0)

println("== the assertion")
for (label, v, xv) in (("SVector", SVector(1.0, 2.0), SVector(1.0, 2.0)), ("Tuple", (1.0, 2.0), (1.0, 2.0)),
                       ("SVector(d)", SVector(dd(1.0), 2.0), SVector(1.0, 2.0)))
    for T in (Float64, D8), home in (:u, :m, :s)
        T === D8 && home !== :u && label == "SVector(d)" && continue
        r = rboth(rworld(Liar{Float64}(0.0, 0.0)), rhomes(v, xv)[home], T, home)
        report("Liar <- $label [$home @ $T]", r)
    end
end
# the specialized path on a later value
for T in (Float64, D8), home in (:u, :m, :s)
    T === D8 && home !== :u && continue
    m = Model(rworld(Liar2{Float64}(0.0, 0.0)), T; Δt_frame = 1//10, Δt_base = 1//10)
    p = compile_plan(rhomes(SVector(T(1.0), T(2.0)))[home], m.deployment.build, T)
    e = try
        apply!(m.exec, p, rhomes(SVector(T(-1.0), T(2.0)))[home]); rhome(m, home)
    catch err
        err
    end
    println(rpad("Liar2 later apply! [$home @ $T]", 60), " ", describe(e))
end

println("== three exceptions pass through")
diag_err = DiagnosticError(ArgumentInvalid(; call = :apply!, reason = :probe))
for (label, ex) in (("InterruptException", InterruptException()),
                    ("InternalInvariant", InternalInvariant("probe")), ("DiagnosticError", diag_err),
                    ("DomainError (framed)", DomainError(1.0, "x")))
    THROWN[] = ex
    for T in (Float64, D8), home in (:u, :m, :s)
        T === D8 && home !== :u && continue
        world = rworld(Thrower{Float64}(1.0, 0.0))
        # resolution and compile: throw on the first value
        r = rboth(world, rhomes(SVector(-1.0, 0.0))[home], T, home)
        report("$label at resolution [$home @ $T]", r)
        # specialized apply! on a later value
        m = Model(world, T; Δt_frame = 1//10, Δt_base = 1//10)
        p = compile_plan(rhomes(SVector(T(1.0), T(0.0)))[home], m.deployment.build, T)
        e = try
            apply!(m.exec, p, rhomes(SVector(T(-1.0), T(0.0)))[home]); nothing
        catch err
            err
        end
        println(rpad("$label later apply! [$home @ $T]", 60), " ", describe(e))
    end
end
end
