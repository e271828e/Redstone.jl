# Outside Redstone: a ring of 16 links, each `load cell; multiply; store cell`,
# with K `nop` instructions after each link's store. K = 0 is the landed walk's
# shape on a chunk of one-multiply stages. `S` adds a pair store to an unrelated
# object after each link, the per-entry cursor's shape.
#     julia --startup-file=no -t 1 nop_micro.jl [native]
using InteractiveUtils
mutable struct Mark
    a::Int
    b::Int
end
struct Links
    e::NTuple{16,Int}
    o::NTuple{16,Int}
    k::NTuple{16,Float64}
end
@inline nop() = Base.llvmcall("call void asm sideeffect \"nop\", \"\"()\nret void", Cvoid, Tuple{})
@generated function links!(p::Ptr{Float64}, l::Links, mark::Mark, ::Val{K}, ::Val{S}) where {K,S}
    body = Expr(:block, Expr(:meta, :noinline))
    for i in 1:16
        push!(body.args, :($(Symbol(:e, i)) = l.e[$i]; $(Symbol(:o, i)) = l.o[$i]; $(Symbol(:k, i)) = l.k[$i]))
    end
    for i in 1:16
        push!(body.args, :(unsafe_store!(p + ($(Symbol(:o, i)) << 3), $(Symbol(:k, i)) * unsafe_load(p + ($(Symbol(:e, i)) << 3)))))
        S && push!(body.args, :(mark.a = $(Symbol(:o, i)); mark.b = 2))
        for _ in 1:K
            push!(body.args, :(nop()))
        end
    end
    push!(body.args, :nothing)
    body
end
function run!(p, l, mark, v, s, n)
    for _ in 1:n
        links!(p, l, mark, v, s)
    end
end
function least(p, l, mark, v, s, n)
    best = typemax(UInt64)
    for _ in 1:400
        t0 = time_ns(); run!(p, l, mark, v, s, n); best = min(best, time_ns() - t0)
    end
    best / (16n)
end
const buf = fill(1.0, 64)
const ring = Links(ntuple(i -> i, 16), ntuple(i -> i == 16 ? 1 : i + 1, 16), ntuple(_ -> 1.0, 16))
const fan = Links(ntuple(_ -> 33, 16), ntuple(i -> i + 1, 16), ntuple(_ -> 1.0, 16))
const mark = Mark(0, 0)
if "native" in ARGS
    code_native(stdout, links!, Tuple{Ptr{Float64},Links,Mark,Val{parse(Int, ARGS[2])},Val{ARGS[3] == "true"}};
                debuginfo = :none)
    exit()
end
const n = 20_000
GC.@preserve buf begin
    p = pointer(buf)
    cases = [(K, S) for S in (false, true) for K in (0, 1, 2, 3, 4, 6, 8, 12, 16, 24)]
    for (K, S) in cases
        run!(p, ring, mark, Val(K), Val(S), 10); run!(p, fan, mark, Val(K), Val(S), 10)
    end
    for r in 1:3, (K, S) in cases
        println("ROUND ", r, " nops ", lpad(K, 2), S ? " pair-store" : " bare      ",
                "  ring ", round(least(p, ring, mark, Val(K), Val(S), n); digits = 3),
                "  fan ", round(least(p, fan, mark, Val(K), Val(S), n); digits = 3), "  ns/link")
    end
end
