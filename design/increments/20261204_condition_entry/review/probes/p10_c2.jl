# C2 on bdcdfc1a: Union members and an abstract-Dual parameter; a nothing element;
# the abstract-Dual limit at a frozen field, with a lossy convert on AbstractVector.
module P10
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)
struct C2Strict{T} <: FieldVector{2,T}
    a::T
    b::T
    C2Strict{T}(a::T, b::T) where {T} = new{T}(a, b)
end
probe_value(::Type{C2Strict{Float64}}) = C2Strict{Float64}(1.0, 0.0)
struct LossyV
    a::Float64
    b::Float64
end
Base.convert(::Type{LossyV}, v::AbstractVector{<:ForwardDiff.Dual}) =
    LossyV(ForwardDiff.value(v[1]), ForwardDiff.value(v[2]))
probe_value(::Type{LossyV}) = LossyV(0.0, 0.0)
w = rworld(C2Strict{Float64}(0.0, 0.0))
s1 = dd(2.0); s2 = dd(0.5, 2)
for (label, k) in (("Vector{Union{Nothing,D8}} full", Union{Nothing,D8}[s1, s2]),
                   ("Vector{Union{Nothing,D8}} with nothing", Union{Nothing,D8}[s1, nothing]),
                   ("Vector{Dual} abstract", ForwardDiff.Dual[s1, s2]),
                   ("Vector{Real} of D8", Real[s1, s2]),
                   ("Some{Union{Nothing,D8}}", Some{Union{Nothing,D8}}(s1)))
    for home in (:u, :x, :m, :s)
        report("$label [$home @ D8]", rboth(w, rhomes(k)[home], D8, home))
    end
end
lw = rworld(LossyV(0.0, 0.0))
for (label, k) in (("lossy <- Vector{Dual} abstract", ForwardDiff.Dual[s1, s2]),
                   ("lossy <- Vector{D8} concrete", D8[s1, s2]),
                   ("lossy <- Vector{Union{Nothing,D8}}", Union{Nothing,D8}[s1, s2]))
    for home in (:m, :s)
        report("$label [$home @ D8]", rboth(lw, rhomes(k)[home], D8, home))
    end
end
# _carries on hostile parameters
for (label, V) in (("Union{} param", Vector{Union{}}), ("Union of UnionAlls", Vector{Union{Vector,ForwardDiff.Dual}}),
                   ("Type{Dual} param", Vector{Type{ForwardDiff.Dual}}), ("Val{1}", Val{1}),
                   ("Vararg-ish NTuple", NTuple{3,Union{Nothing,D8}}), ("UnionAll Vector", Vector{Vector}),
                   ("Ref{Union{Missing,D8}}", Base.RefValue{Union{Missing,D8}}))
    r = try (_carries(V, ForwardDiff.Dual), _carries(V, D8)) catch err "THROWS $(typeof(err))" end
    println(rpad(label, 40), " ", r)
end
end
