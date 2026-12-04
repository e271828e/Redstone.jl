# Step 2-3: the shape built, read off the walk directly. Run from the worktree
# root with `julia --project=test`.
module S02
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, unstorable_position, _named_parts

println("commit: ", readchomp(`git -C $WT rev-parse --short HEAD`),
        "  dirty src: ", !isempty(readchomp(`git -C $WT status --porcelain src`)))
show_try(label, f) = try
    println(rpad(label, 46), repr(f()))
catch err
    println(rpad(label, 46), typeof(err), ": ", first(sprint(showerror, err), 200))
end

# --- the record's corner cases, rebuilt by `reconstruct` --------------------------
struct Q4; a::Float64; b::Float64; Q4() = new(1.0, 0.0); end
struct WR{T}; v::T; WR(v::T) where {T} = (v ≥ 0 || error("neg"); new{T}(v)); end
struct RQ{T}; q::SVector{4,T}; RQ{T}(q) where {T} = new{T}(q / sqrt(sum(abs2, q))); end
struct Unit3 <: FieldVector{3,Float64}
    x::Float64; y::Float64; z::Float64
    Unit3() = new(1.0, 0.0, 0.0)
end
println("\n--- rebuild through `new`, at Float64 and at ProbeDual")
for (P, leaves) in ((Q4, [3.0, 4.0]), (WR{Float64}, [-1.0]), (RQ{Float64}, [0.0, 0.0, 0.0, 2.0]),
                    (Unit3, [1.0, 2.0, 3.0]))
    show_try("  $(nameof(P)) at Float64", () -> reconstruct(P, leaves, 0))
    PD = retype(ProbeDual, P)
    show_try("  $(nameof(P)) at ProbeDual (type)", () -> typeof(reconstruct(PD, ProbeDual.(leaves), 0)))
end

# --- the static arrays as structs ------------------------------------------------
println("\n--- static arrays: leaves, names, round trip")
const SH = SHermitianCompact{3,Float64,6}
for P in (SVector{3,Float64}, SMatrix{2,3,Float64,6}, SVector{2,SVector{2,Float64}}, SVector{3,ProbeDual},
          Unit3, SH, SVector{2,Pose3})
    n = nleaves(P)
    println("  ", rpad(string(P), 62), " nleaves=", n, " length=", length(P),
            " names=", leaf_names(P), " types agree=", length(leaf_types(P)) == n == length(leaf_names(P)))
end
v = SH(SMatrix{3,3}(1.0, 2.0, 3.0, 2.0, 4.0, 5.0, 3.0, 5.0, 6.0))
buf = zeros(nleaves(SH)); flatten!(buf, 0, v)
println("  SHermitianCompact round trip === : ", reconstruct(SH, buf, 0) === v, "  leaves ", buf)

# --- the malformed SArray -----------------------------------------------------------
println("\n--- a malformed SArray, its length and its stored tuple disagreeing")
const BAD = SArray{Tuple{3},Float64,1,4}
println("  isconcrete=", isconcretetype(BAD), " length=", length(BAD), " nleaves=", nleaves(BAD),
        " leaf_names=", leaf_names(BAD), " isbits=", isbitstype(BAD))
show_try("  reconstruct", () -> reconstruct(BAD, [1.0, 2.0, 3.0, 4.0], 0))
show_try("  probe_value", () -> probe_value(BAD))
show_try("  synthesize_probe_value", () -> Redstone.synthesize_probe_value(BAD))

# --- non-isbits elements: one opaque leaf by the outermost rule ---------------------
println("\n--- a static array of non-isbits elements")
for P in (SVector{2,Matrix{Float64}}, SVector{2,BigInt}, SVector{2,SizedVector{2,Float64,Vector{Float64}}},
          SVector{2,HeightField}, SVector{2,Symbol}, SizedVector{2,Float64,Vector{Float64}},
          SizedVector{2,Float64,SVector{2,Float64}}, MVector{2,Float64})
    println("  ", rpad(string(P), 64), " opaque=", _opaque(P), " nleaves=", nleaves(P),
            " unstorable=", repr(unstorable_position(P)))
end

# --- the primitive refusal's walk -----------------------------------------------------
primitive type Bits16 16 end
struct Tagged2; c::Char; x::Float64; end
struct InVec; v::SVector{2,Char}; end
struct Holds; p::Ptr{Float64}; b::Bits16; end
println("\n--- a primitive type that is neither a real nor an enum")
for P in (Char, Tagged2, InVec, Holds, Bits16, SVector{2,Tagged2}, @NamedTuple{a::Float64, c::Char},
          Tuple{Float64,Char}, Bool, Gear, UInt8)
    println("  ", rpad(string(P), 40), " unstorable=", repr(unstorable_position(P)))
end

# --- the chain ------------------------------------------------------------------------
struct Metres{T} <: Number; val::T; end
struct Above1 <: Real
    v::Float64
    Above1(v::Real) = v > 1 ? new(v) : throw(ArgumentError("Above1 takes a value above 1"))
end
println("\n--- the chain")
for P in (Float64, Bool, ComplexF64, Metres{Float64}, Gear, SVector{2,Float64}, SVector{2,Gear},
          Tuple{Float64,Gear}, @NamedTuple{a::Float64, z::ComplexF64}, Tuple{}, Q4, Unit3, Pair{Float64,Float64},
          SVector{2,Q4}, Tuple{Float64,Some{Float64}}, Above1, Rational{Int})
    show_try("  $(P)", () -> Redstone.synthesize_probe_value(P))
end

# --- allocation of the gather on real shapes -------------------------------------------
struct PoseS{T}; r::SVector{3,T}; q::RQ{T}; w::WR{T}; m::SMatrix{2,2,T,4}; end
f(b) = reconstruct(PoseS{Float64}, b, 0)
g(b, v) = flatten!(b, 0, v)
b = collect(1.0:12.0)
v0 = f(b); g(b, v0)
println("\n--- allocation: reconstruct ", @allocated(f(b)), " B, flatten! ", @allocated(g(b, v0)),
        " B; inferred ", Base.return_types(f, (Vector{Float64},)))
end
