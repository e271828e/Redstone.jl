# S5: what `hasmethod(P, Tuple{})` answers for the walked kinds, and what `P()` does.
using StaticArrays, Dates
@enum Gear up down
struct Plain; a::Float64; g::Gear; end
Base.@kwdef struct PartialKw; a::Float64 = 0.0; g::Gear; end
Base.@kwdef struct KwPar{T}; v::T = 0.5; end
struct Clamped{T}; v::T; end
Clamped{Float64}() = Clamped(0.5)
for P in (Tuple{Float64,Float64}, Tuple{}, @NamedTuple{a::Float64, g::Gear}, NamedTuple{(),Tuple{}},
          ComplexF64, Rational{Int}, SVector{2,Float64}, Plain, PartialKw, KwPar{Float64}, KwPar,
          Clamped{Float64}, Pair{Float64,Float64}, DateTime, Millisecond, Some{Float64},
          UnitRange{Int}, CartesianIndex{2}, Base.TwicePrecision{Float64})
    h = hasmethod(P, Tuple{})
    r = try
        v = P(); "P() = $(repr(v))"
    catch err
        "P() throws $(typeof(err))"
    end
    println(rpad(string(P), 46), " hasmethod=", rpad(h, 6), r)
end
println("fieldtypes(ComplexF64) = ", fieldtypes(ComplexF64), "  ComplexF64(0.0,0.0) = ", ComplexF64(0.0, 0.0))
println("DateTime fields: ", fieldtypes(DateTime), " ", fieldtypes(fieldtypes(DateTime)[1]))
