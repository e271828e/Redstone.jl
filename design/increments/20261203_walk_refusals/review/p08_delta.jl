module P08
include(joinpath(@__DIR__, "common.jl"))
const PCs = Redstone.pinning_consumers
struct BP{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
struct BPW{T<:Real} <: FieldVector{2,T}     # the walking twin
    v::T
    w::T
end
struct Pt <: FieldVector{2,Float64}         # no parameter: walks to itself
    x::Float64
    y::Float64
end
abstract type AF{T} end
struct FB2{T<:AbstractFloat} <: AF{T}
    v::T
end
const both = (Float64, ProbeDual)
val(::Type{Pt}) = Pt(1.0, 2.0)
val(::Type{BP{Float64}}) = BP(1.0, 2.0)

println("== A. p02 shapes and messages")
function msgs(label, f)
    err = failure(f)
    if err === nothing
        println(rpad(label, 70), " built")
    elseif !(err isa Redstone.DiagnosticError)
        println(rpad(label, 70), " RAW ", typeof(err), ": ", first(sprint(showerror, err), 200))
    else
        for d in (err.carried isa AbstractVector ? err.carried : [err.carried])
            println(rpad(label, 70), " [", typeof(d).name.name, "] ", message(d))
        end
    end
end
for acts in ((), both)
    n = length(acts)
    msgs("Pinned{BP} + AbstractVector{Float64} [$n]", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
    msgs("DC{BP} + AbstractVector{Float64} [$n]", () -> build(two(DC{BP{Float64}}(), PC{AbstractVector{Float64}}()); activations = acts))
    msgs("Pinned{FB2} + AF{Float64} [$n]", () -> build(two(PC{Pinned{FB2{Float64}}}(), PC{AF{Float64}}()); activations = acts))
    msgs("Pinned{BP} + StaticVector{2,Float64} [$n]", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{StaticVector{2,Float64}}()); activations = acts))
    msgs("Pinned{BP} + NoFeedthrough{AbstractVector{Float64}} [$n]", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{NoFeedthrough{AbstractVector{Float64}}}()); activations = acts))
    msgs("NoFeedthrough{Pinned{BP}} + AbstractVector{Float64} [$n]", () -> build(two(PC{NoFeedthrough{Pinned{BP{Float64}}}}(), PC{AbstractVector{Float64}}()); activations = acts))
end
println("== B. a root input that walks to itself (no parameter), abstract co-consumer that walks")
for acts in ((), both)
    n = length(acts)
    msgs("root PC{Pt} + PC{StaticVector{2,Float64}} [$n]", () -> build(two(PC{Pt}(), PC{StaticVector{2,Float64}}()); activations = acts))
    msgs("root PC{Pt} + PC{AbstractVector{Float64}} [$n]", () -> build(two(PC{Pt}(), PC{AbstractVector{Float64}}()); activations = acts))
    msgs("wire PE{Pt} -> PC{AbstractVector{Float64}} [$n]", () -> build(pair(PE{Pt}(), PC{AbstractVector{Float64}}()); activations = acts))
end
println("== C. pinning_consumers: no-walk root BP vs walking twin BPW, consumer c = Pinned{root}")
cos(R) = Pair{String,Any}[
  "PC{Any}" => PC{Any}(), "Pinned{Any}" => PC{Pinned{Any}}(), "DC{Any}" => DC{Any}(),
  "Pinned{AbstractVector{Float64}}" => PC{Pinned{AbstractVector{Float64}}}(),
  "DC{AbstractVector{Float64}}" => DC{AbstractVector{Float64}}(),
  "NoFeedthrough{Pinned{AbstractVector{Float64}}}" => PC{NoFeedthrough{Pinned{AbstractVector{Float64}}}}(),
  "PC{AbstractVector{<:Real}}" => PC{AbstractVector{<:Real}}(),
  "PC{NoFeedthrough{AbstractVector{<:Real}}}" => PC{NoFeedthrough{AbstractVector{<:Real}}}(),
  "PC{AbstractVector{<:AbstractFloat}} (recorded limit)" => PC{AbstractVector{<:AbstractFloat}}(),
  "PC{Union{R,Nothing}}" => PC{Union{R,Nothing}}(),
  "Pinned{Union{R,Nothing}}" => PC{Pinned{Union{R,Nothing}}}(),
  "DC{Union{R,Nothing}}" => DC{Union{R,Nothing}}(),
  "PC{R.name.wrapper} (UnionAll)" => PC{R.name.wrapper}(),
  "DC{R} (second concrete, discrete)" => DC{R}(),
  "Pinned{R} (second concrete)" => PC{Pinned{R}}(),
  "PC{StaticVector{2,Float64}}" => PC{StaticVector{2,Float64}}(),
  "Pinned{StaticVector{2,Float64}}" => PC{Pinned{StaticVector{2,Float64}}}(),
  "PC{FieldVector{2,Float64}}" => PC{FieldVector{2,Float64}}(),
]
names_of(R, co) = try
    b = build(two(PC{Pinned{R}}(), co))
    [c.path for c in only(PCs(b.structure))]
catch err
    "refused: " * join(unique(string(typeof(d).name.name) for d in (err isa Redstone.DiagnosticError ? (err.carried isa AbstractVector ? err.carried : [err.carried]) : [])), ",") * (err isa Redstone.DiagnosticError ? "" : " RAW $(typeof(err))")
end
for ((label, co_nw), (_, co_w)) in zip(cos(BP{Float64}), cos(BPW{Float64}))
    a, b = names_of(BP{Float64}, co_nw), names_of(BPW{Float64}, co_w)
    println(rpad(label, 52), " no-walk=", rpad(repr(a), 40), " walking=", repr(b), a == b ? "" : "   <-- DIFFER")
end
println("== D. linearize u tap: no-walk root with a discrete consumer")
struct DK <: AbstractComponent end
s_init(::DK) = (k = 0.0,)
u_types(::DK) = (q = BP{Float64},)
y_types(::DK) = (y = Float64,)
y_feedthrough(::DK, (; s)) = (y = s.k,)
s_update(::DK, (; s, u)) = (k = u.q[1],)
struct XC <: AbstractComponent end
x_init(::XC) = (x = 1.0,)
u_types(::XC) = (q = Pinned{BP{Float64}},)
y_types(::XC) = (y = Float64,)
y_state(::XC, (; x)) = (y = x.x,)
x_deriv(::XC, (; x, u)) = (x = -u.q[1] * x.x,)
show_outcome("linearize u tap, DK + XC", () -> begin
    sim = Simulation(Group((; c = XC(), d = DK()); input_wires = ("in" => ("c/q", "d/q"),)); Δt_frame = 1//10)
    init!(sim, set(u = (in = BP(1.0, 0.0),)))
    err = failure(() -> linearize(sim, taps(x = (x = get_state("c", :x),), u = (in = get_input_face("in[1]"),))))
    d = only(diagnostics(err))
    (typeof(d).name.name, d.reason, d.pinning)
end)
end
