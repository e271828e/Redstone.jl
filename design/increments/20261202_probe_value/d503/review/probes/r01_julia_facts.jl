# Pure-Julia facts behind _states_default.
struct Amb{T}; v::T; end
Amb(xs::Int...) = Amb(sum(xs))
Amb(xs::String...) = Amb(length(xs))
println("Amb hasmethod: ", hasmethod(Amb, Tuple{}))
try; println("Amb which: ", which(Amb, Tuple{})); catch err; println("Amb which threw: ", typeof(err), " ", sprint(showerror, err)[1:min(end,120)]); end

struct AmbOwn; v::Float64; end
AmbOwn(xs::Int...) = AmbOwn(Float64(sum(xs)))
AmbOwn(xs::String...) = AmbOwn(1.0)
println("AmbOwn hasmethod: ", hasmethod(AmbOwn, Tuple{}))
try; println("AmbOwn which: ", which(AmbOwn, Tuple{})); catch err; println("AmbOwn which threw: ", typeof(err)); end

# Two non-vararg zero-arg methods: one on the supertype generic, one on the type
abstract type AbsQ end
(::Type{T})() where {T<:AbsQ} = T(1.0)
struct QP{T} <: AbsQ; v::T; end
println("QP{Float64} hasmethod: ", hasmethod(QP{Float64}, Tuple{}), " which: ", which(QP{Float64}, Tuple{}))
println("QP hasmethod: ", hasmethod(QP, Tuple{}), " QP() = ", QP())

# Partial UnionAll default
struct Gain{N,T}; v::NTuple{N,T}; end
Gain{N}() where {N} = Gain{N,Float64}(ntuple(_ -> 1.0, N))
println("Gain{2,Float64} hasmethod: ", hasmethod(Gain{2,Float64}, Tuple{}), "; Gain hasmethod: ", hasmethod(Gain, Tuple{}), "; Gain{2}(): ", Gain{2}())
println("Gain{2,Float64}.name.wrapper = ", Gain{2,Float64}.name.wrapper)

# Alias of a partial
struct Band{T,L}; v::T; end
const Band1{T} = Band{T,1}
Band1() = Band1{Float64}(0.5)
println("Band{Float64,1}: own ", hasmethod(Band{Float64,1}, Tuple{}), " name ", hasmethod(Band, Tuple{}), " alias ", hasmethod(Band1, Tuple{}))

# keyword-vararg recursion
struct KV; a::Float64; end
KV(; kw...) = KV(values(kw)...)
println("KV which isva: ", which(KV, Tuple{}).isva)

# optional before vararg
struct OV; a::Float64; end
OV(a = 1, rest...) = OV(Float64(a + sum(rest; init=0)))
println("OV which: ", which(OV, Tuple{}), " isva ", which(OV, Tuple{}).isva, " OV()=", OV())

# Base names with zero-arg methods
for T in (Complex{Float64}, Pair{Float64,Float64}, Some{Float64}, Tuple{Float64}, NamedTuple{(:a,),Tuple{Float64}}, Rational{Int}, UnitRange{Int}, Base.OneTo{Int})
    W = T.name.wrapper
    hm = hasmethod(W, Tuple{})
    println(T, " wrapper ", W, " hasmethod(W)=", hm, hm ? " isva=$(which(W, Tuple{}).isva)" : "")
end
