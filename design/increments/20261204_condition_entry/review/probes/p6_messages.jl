# Every branch of the conversion frame's message, at resolution and at apply!,
# for a root input and fields of x, s, m; :unconvertible at its two causes;
# a frame thrown alone at resolution.
module P6
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
struct FTag end
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)
fd(v) = ForwardDiff.Dual{FTag}(v, ntuple(i -> Float64(i == 1), 8)...)
w4(v) = ForwardDiff.Dual{Nothing}(v, 1.0, 0.0, 0.0, 0.0)          # the activation's tag, width 4
struct GPair{T} <: FieldVector{2,T}
    a::T
    b::T
    function GPair{T}(a, b) where {T}
        a < 0 && throw(DomainError(a, "no negative a"))
        new{T}(a, b)
    end
end
probe_value(::Type{GPair{Float64}}) = GPair{Float64}(1.0, 0.0)
struct BareS{V} <: AbstractComponent
    v::V
end
s_init(c::BareS) = c.v
y_types(::BareS) = (y = Float64,)
y_state(::BareS, _) = (y = 1.0,)
s_update(::BareS, (; s)) = s

head(err) = err isa DiagnosticError ? first(split(sprint(showerror, err), "\n  cause:")) :
            "RAW " * first(sprint(showerror, err), 200)
function show_both(label, world, tree, later, ::Type{T}) where {T}
    r = try
        resolve_condition(tree, build(world; activations = (Float64, T)), T); "resolution: no throw"
    catch err
        "resolution: " * head(err)
    end
    println(label, "\n    ", r)
    later === nothing && return
    a = try
        model = Model(world, T; Δt_frame = 1//10, Δt_base = 1//10)
        plan = compile_plan(tree, model.deployment.build, T)
        apply!(model.exec, plan, later); "apply!: no throw"
    catch err
        "apply!: " * head(err)
    end
    println("    ", a)
end

g = rworld(GPair{Float64}(1.0, 0.0))
println("== no clause (validating constructor), each home")
for home in (:u, :x, :m, :s)
    ok = rhomes(SVector(1.0, 0.0), [1.0, 0.0])[home]
    bad = rhomes(SVector(-1.0, 0.0), [1.0, 0.0, 2.0])[home]
    show_both("guarded [$home @ F64]", g, bad, nothing, Float64)
    show_both("guarded later [$home @ F64]", g, ok, bad, Float64)
end
show_both("guarded bare s", Group((; d = BareS(GPair{Float64}(1.0, 0.0)))), at("d", set(s = SVector(-1.0, 0.0))), nothing, Float64)
println("== clause A: a foreign Dual into a type holding a Dual")
f0 = rworld(0.0)
for home in (:u, :x)
    show_both("foreign [$home @ D8]", f0, rhomes(fd(1.0))[home], nothing, D8)
    show_both("foreign later [$home @ D8]", f0, rhomes(dd(1.0))[home], rhomes(dd(1.0))[home], D8)
end
show_both("width-4 Dual, same tag [u @ D8]", f0, rhomes(w4(1.0)).u, nothing, D8)
s0 = rworld(GPair{Float64}(1.0, 0.0))
show_both("foreign SVector into GPair{D8} [u @ D8]", s0, rhomes(SVector(fd(1.0), fd(0.0))).u, nothing, D8)
println("== clause B: a Dual into a type holding none")
for home in (:m, :s)
    show_both("foreign [$home @ D8]", f0, rhomes(fd(1.0))[home], nothing, D8)
end
for home in (:u, :x, :m, :s)
    show_both("activation's Dual at Float64 [$home @ F64]", f0, rhomes(dd(1.0))[home], nothing, Float64)
end
show_both("Tuple (d,1.0) at Float64 [u @ F64]", rworld((0.0, 0.0)), rhomes((dd(1.0), 1.0)).u, nothing, Float64)
for home in (:u, :x)
    show_both("Vector{Any} of D8 [$home @ D8]", s0, rhomes(Any[dd(1.0), dd(0.0)])[home], nothing, D8)
    show_both("Vector{Union{Nothing,D8}} [$home @ D8]", s0,
              rhomes(Union{Nothing,D8}[dd(1.0), dd(0.0)])[home], nothing, D8)
end
println("== :unconvertible, its two causes")
show_both("missing convert SVector -> RPose [u @ D8]", rworld(RPose(zero(SVector{3,Float64}), zero(SMatrix{2,2,Float64,4}))),
          rhomes(SVector(1.0, 2.0)).u, nothing, D8)
show_both("missing convert :nope -> state [x @ D8]", f0, rhomes(1.0, :nope).x, nothing, D8)
show_both("pinned refusal D8 -> m [m @ D8]", f0, rhomes(dd(1.0)).m, nothing, D8)
show_both("pinned refusal D8 -> Bool root [u @ D8]", rworld(false), rhomes(dd(1.0)).u, nothing, D8)
println("== a frame thrown alone at resolution")
tree = combine(at("c", set(m = (nope = 1.0,))), rhomes(SVector(-1.0, 0.0)).u, at("d", set(s = (p = :bad,))))
show_both("undeclared + framed + unconvertible", g, tree, nothing, Float64)
end
