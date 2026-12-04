module P09
include(joinpath(@__DIR__, "common.jl"))
const EW = Redstone._entry_walks
M = Marker
println("== _entry_walks on entries at the marker")
for (label, P) in Pair{String,Any}[
    "AbstractVector{T}" => AbstractVector{M}, "AbstractVector{Float64}" => AbstractVector{Float64},
    "Union{AbstractVector{T},Nothing} (retype never makes it)" => Union{AbstractVector{M},Nothing},
    "Union{AbstractVector{Float64},Nothing}" => Union{AbstractVector{Float64},Nothing},
    "AbstractVector{<:Real} (UnionAll)" => AbstractVector{<:Real},
    "Tuple{Vararg{T}}" => Tuple{Vararg{M}}, "Tuple{Vararg{T,2}}" => Tuple{Vararg{M,2}},
    "Tuple{Vararg}" => Tuple{Vararg}, "Tuple{Int,Vararg{Float64}}" => Tuple{Int,Vararg{Float64}},
    "AbstractVector{SVector{2,T}}" => AbstractVector{SVector{2,M}},
    "Type{T}" => Type{M}, "Val{2}" => Val{2}, "T" => M]
    println(rpad(label, 58), EW(P))
end
struct Pt <: FieldVector{2,Float64}
    x::Float64
    y::Float64
end
struct BP{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
struct Q{T} <: AbstractVector{Float64}    # walks, but its supertype is fixed
    a::T
end
Base.size(::Q) = (1,); Base.getindex(q::Q, i::Int) = 1.0
val(::Type{Pt}) = Pt(1.0, 2.0)
val(::Type{BP{Float64}}) = BP(1.0, 2.0)
val(::Type{Q{Float64}}) = Q(1.0)
val(::Type{SVector{2,Float64}}) = SVector(1.0, 2.0)
function msgs(label, f)
    err = failure(f)
    if err === nothing
        println(rpad(label, 56), " built")
    elseif !(err isa Redstone.DiagnosticError)
        println(rpad(label, 56), " RAW ", typeof(err), ": ", first(sprint(showerror, err), 200))
    else
        for d in (err.carried isa AbstractVector ? err.carried : [err.carried])
            println(rpad(label, 56), " [", typeof(d).name.name, "] ", message(d))
        end
    end
end
println("== renderings at their raisers")
msgs("1 wire Pinned{BP} -> AbstractVector{Float64}", () -> build(pair(PE{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}())))
msgs("2 root Pinned{BP} + AbstractVector{Float64}", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}())))
msgs("3 root PC{Pt} + AbstractVector{Float64}", () -> build(two(PC{Pt}(), PC{AbstractVector{Float64}}())))
msgs("4 wire PE{Pt} -> AbstractVector{Float64}", () -> build(pair(PE{Pt}(), PC{AbstractVector{Float64}}())))
msgs("5 old arm: SVector -> Pinned{SVector}", () -> build(pair(PE{SVector{2,Float64}}(), PC{Pinned{SVector{2,Float64}}}())))
msgs("6 old arm: SVector -> Pinned{AbstractVector{Float64}}", () -> build(pair(PE{SVector{2,Float64}}(), PC{Pinned{AbstractVector{Float64}}}())))
msgs("7 Union entry fed a walking SVector", () -> build(pair(PE{SVector{2,Float64}}(), PC{Union{SVector{2,Float64},Nothing}}())))
msgs("8 UnionAll <:AbstractFloat fed a walking SVector", () -> build(pair(PE{SVector{2,Float64}}(), PC{AbstractVector{<:AbstractFloat}}())))
msgs("9 wire Q{Float64} (walks) -> AbstractVector{Float64}", () -> build(pair(PE{Q{Float64}}(), PC{AbstractVector{Float64}}())))
msgs("10 root PC{Q} + AbstractVector{Float64}", () -> build(two(PC{Q{Float64}}(), PC{AbstractVector{Float64}}())))
msgs("11 root Pt + NoFeedthrough{AbstractVector{Float64}}", () -> build(two(PC{Pt}(), PC{NoFeedthrough{AbstractVector{Float64}}}())))
println("Q walks: ", Redstone._walked_type(M, Q{Float64}))
end
