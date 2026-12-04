using StaticArrays, ForwardDiff
const D = ForwardDiff.Dual{Nothing,Float64,1}
const CALLS = Ref{Any}(nothing)
struct CP{T} <: FieldVector{2,T}
    a::T; b::T
    function CP{T}(a, b) where {T}
        CALLS[] = (T, typeof(a), typeof(b)); new{T}(a, b)
    end
end
r = convert(CP{D}, SVector(2.0, 0.5))
println(typeof(r), " ", r, " constructor saw ", CALLS[])
struct Strict{T} <: FieldVector{2,T}
    a::T; b::T
    Strict{T}(a::T, b::T) where {T} = new{T}(a, b)
end
try convert(Strict{D}, SVector(2.0, 0.5)) catch e; println("Strict: ", sprint(showerror, e)[1:min(end,160)]) end
println("Strict from Dual SVector: ", typeof(convert(Strict{D}, SVector(D(2.0), D(0.5)))))
