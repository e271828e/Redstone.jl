# The two sources, prototyped from outside the package.
import Redstone: Executor, _lifted, _scratch, _frozen, _ports, _cell_key, cell_types, leaf_eltypes, _port_type
const D8 = ServiceDual
const P8 = ForwardDiff.Partials{8,Float64}
const SEEDS = ntuple(k -> ForwardDiff.Partials(ntuple(j -> Float64(j == k), Val(8))), Val(8))
const NOSEED = zero(P8)

"""The mode stores of one type, `dst[i][] = src[i][]`."""
struct StoreGroup{M}
    dst::Vector{Base.RefValue{M}}
    src::Vector{Base.RefValue{M}}
end
"""What brings a `ServiceDual` executor in step with a nominal one, resolved once."""
struct LiftPlan{D<:Executor,N<:Executor,B<:Tuple,G<:Tuple}
    dual::D
    nominal::N
    f_dst::Vector{Float64}; f_src::Vector{Float64}; plain::Vector{Tuple{Int,Int}}   # pinned Float64 leaves: dst, src
    d_dst::Vector{D8};                               lifted::Vector{Tuple{Int,Int}}  # walking root-input leaves
    blocks::B                                # (dst, src) of each block that is not Float64, same layout in both
    modes::G
end
function LiftPlan(dual::Executor{D8}, nominal::Executor{Float64}, structure, outputs)
    plain, lifted = Tuple{Int,Int}[], Tuple{Int,Int}[]
    function add!(key)
        a, b = dual.act.layout.addr[key], nominal.act.layout.addr[key]
        ca, cb = cell_types(_port_type(a)), cell_types(_port_type(b))
        at_a = Dict(L => o for (L, o) in zip(leaf_eltypes(_port_type(a)), a.offsets))
        at_b = Dict(L => o for (L, o) in zip(leaf_eltypes(_port_type(b)), b.offsets))
        for (La, Lb) in zip(ca, cb)
            i, j = (at_a[La] += 1), (at_b[Lb] += 1)
            Lb === Float64 ? push!(La === D8 ? lifted : plain, (i, j)) : (@assert La === Lb && i == j)
        end
    end
    foreach(face -> add!(("", face)), structure.root_inputs)
    for (ci, entry) in enumerate(structure.components)
        _frozen(entry.tier, D8) || continue
        foreach(name -> add!((entry.path, name)), _ports(outputs.components[ci]))
    end
    fkey, dkey = _cell_key(Float64), _cell_key(D8)
    blocks = Tuple((getfield(dual.table.blocks, k), getfield(nominal.table.blocks, k))
                   for k in keys(nominal.table.blocks) if k !== fkey && !isempty(getfield(nominal.table.blocks, k)))
    foreach(((a, b),) -> (@assert length(a) == length(b)), blocks)
    groups = Dict{DataType,Any}()
    for (a, b) in zip(dual.mstores, nominal.mstores)
        a === nothing && continue
        M = eltype(a)
        group = get!(() -> StoreGroup{M}(Base.RefValue{M}[], Base.RefValue{M}[]), groups, M)
        push!(group.dst, a); push!(group.src, b)
    end
    LiftPlan(dual, nominal, getfield(dual.table.blocks, fkey), getfield(nominal.table.blocks, fkey), plain,
             getfield(dual.table.blocks, dkey), lifted, blocks, Tuple(values(groups)))
end
"""A plan for a model, its scratch made with the package's own `_scratch`, nothing copied yet."""
LiftPlan(model::Model{Float64}) = (s = model.deployment.build;
    LiftPlan(_scratch(model, D8).executor, model.executor, s.structure, s.outputs))

@inline copy_group!(g::StoreGroup) = (@inbounds for i in eachindex(g.dst); g.dst[i][] = g.src[i][]; end; nothing)
@generated each_group!(gs::Tuple) = Expr(:block, (:(copy_group!(gs[$i])) for i in 1:fieldcount(gs))..., :nothing)
@generated each_block!(bs::Tuple) = Expr(:block, (:(copyto!(bs[$i][1], bs[$i][2])) for i in 1:fieldcount(bs))..., :nothing)
"""The cells and modes only an event, a tick, a drain or an overlay writes."""
function refresh_held!(p::LiftPlan)
    (; f_dst, f_src, plain, d_dst, lifted) = p
    @inbounds for (i, j) in plain; f_dst[i] = f_src[j]; end
    @inbounds for (i, j) in lifted; d_dst[i] = D8(f_src[j], NOSEED); end
    each_block!(p.blocks)
    each_group!(p.modes)
    nothing
end
"""The state, at zero partials, and the clock, which change at every step."""
function refresh_state!(p::LiftPlan)
    x, xd = p.nominal.xbuf, p.dual.xbuf
    @inbounds for i in eachindex(x); xd[i] = D8(x[i], NOSEED); end
    p.dual.clock.t = D8(p.nominal.clock.t, NOSEED)
    nothing
end
refresh!(p::LiftPlan) = (refresh_held!(p); refresh_state!(p))

"""Seed, evaluate and read back, over a scratch in step."""
function seeded_passes!(J::Matrix{Float64}, p::LiftPlan)
    ex = p.dual; x, ẋ = ex.xbuf, ex.ẋbuf; n = length(x)
    lo = 1
    while lo ≤ n
        hi = min(lo + 7, n)
        @inbounds for k in lo:hi; x[k] = D8(ForwardDiff.value(x[k]), SEEDS[k - lo + 1]); end
        evaluate!(ex)
        @inbounds for i in 1:n
            parts = ForwardDiff.partials(ẋ[i])
            for k in lo:hi; J[i, k] = parts[k - lo + 1]; end
        end
        @inbounds for k in lo:hi; x[k] = D8(ForwardDiff.value(x[k]), NOSEED); end
        lo = hi + 1
    end
    J
end
jacobian_a!(J, p::LiftPlan) = (refresh!(p); seeded_passes!(J, p))

"""Source B, forward: `n + 1` nominal evaluations. The increment is `rel·max(|x|, typ)`, exact in floats."""
function jacobian_fwd!(J, model, x₀, f₀; rel = sqrt(eps()), typ = 1.0)
    ex = model.executor; x, ẋ = ex.xbuf, ex.ẋbuf
    copyto!(x₀, x)
    evaluate!(ex); copyto!(f₀, ẋ)
    @inbounds for k in eachindex(x)
        x[k] = x₀[k] + rel * max(abs(x₀[k]), typ)
        δ = x[k] - x₀[k]
        evaluate!(ex)
        for i in eachindex(ẋ); J[i, k] = (ẋ[i] - f₀[i]) / δ; end
        x[k] = x₀[k]
    end
    copyto!(ẋ, f₀)
    J
end
"""Source B, central: `2n` nominal evaluations."""
function jacobian_ctr!(J, model, x₀, f₀; rel = cbrt(eps()), typ = 1.0)
    ex = model.executor; x, ẋ = ex.xbuf, ex.ẋbuf
    copyto!(x₀, x)
    @inbounds for k in eachindex(x)
        δ = rel * max(abs(x₀[k]), typ)
        hi, lo = x₀[k] + δ, x₀[k] - δ
        x[k] = hi; evaluate!(ex); copyto!(f₀, ẋ)
        x[k] = lo; evaluate!(ex)
        for i in eachindex(ẋ); J[i, k] = (f₀[i] - ẋ[i]) / (hi - lo); end
        x[k] = x₀[k]
    end
    J
end

@noinline keep_result(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} =
    (Base.donotdelete(@noinline f(args...; kwargs...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} = @allocated keep_result(f, args...; kwargs...)

maxabs(A, B) = isempty(A) ? 0.0 : maximum(abs.(A .- B))
"""Largest relative difference over the entries where the reference is not tiny against its row's largest."""
function maxrel(A, R; floor = 1e-12)
    m = 0.0
    for i in eachindex(R)
        abs(R[i]) > floor && (m = max(m, abs(A[i] - R[i]) / abs(R[i])))
    end
    m
end
