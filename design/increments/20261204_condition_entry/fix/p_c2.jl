# C2: `_carries` on many kinds of value must never throw; what a `Union` and an
# abstract-`Dual` parameter give through both paths. From the worktree root:
#   julia --startup-file=no --project=test ../condition_entry_fix_probes/p_c2.jl
module PC2
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix_probes/common.jl")
d = ForwardDiff.Dual{Nothing}(1.0, ntuple(i -> 0.0, 8)...)
struct ForeignTagP end
fd = ForwardDiff.Dual{ForeignTagP}(1.0, ntuple(i -> 0.0, 8)...)
mutable struct MBox{T}; v::T; end
mutable struct MBoxPlain; v::Any; end
struct HideAbs; v::Real; end
struct Ph{T} end
struct BitsHolder; a::D8; b::Float64; end
cases = Any[
  ("Dual", d), ("Tuple{Dual,Float64}", (d, 1.0)), ("NamedTuple", (a = d, b = 1.0)),
  ("Matrix{Dual}", [d d; d d]), ("Dict{Symbol,Dual}", Dict(:a => d)), ("Ref(Dual)", Ref(d)),
  ("mutable MBox{Dual}", MBox(d)), ("mutable plain Any", MBoxPlain(d)), ("HideAbs(Dual)", HideAbs(d)),
  ("Vector{Union{Nothing,Dual}}", Union{Nothing,typeof(d)}[d, nothing]),
  ("Some{Union{Nothing,Dual}}", Some{Union{Nothing,typeof(d)}}(d)),
  ("Vector{Union{Missing,Nothing,Dual}}", Union{Missing,Nothing,typeof(d)}[d]),
  ("Vector{Union{Nothing,SVector{2,Dual}}}", Union{Nothing,SVector{2,typeof(d)}}[nothing]),
  ("Vector{Union{Int,Nothing}}", Union{Int,Nothing}[1]),
  ("Vector{Union{Nothing,ForeignDual}}", Union{Nothing,typeof(fd)}[fd]),
  ("Vector{ForwardDiff.Dual}", ForwardDiff.Dual[d]), ("Vector{Dual{Nothing}}", ForwardDiff.Dual{Nothing}[d]),
  ("Vector{Dual{Nothing,Float64}}", ForwardDiff.Dual{Nothing,Float64}[d]),
  ("Vector{Union{Nothing,ForwardDiff.Dual}}", Union{Nothing,ForwardDiff.Dual}[d]),
  ("Vector{Real}", Real[d]), ("Vector{Number}", Number[1.0]), ("Vector{Union{}}", Union{}[]),
  ("Vector{Vector}", Vector[[1.0]]), ("Vector{SVector{N,Float64} where N}", (SVector{N,Float64} where N)[SVector(1.0)]),
  ("Val{Tuple{Vararg{Int}}}", Val{Tuple{Vararg{Int}}}()), ("Val{Union{}}", Val{Union{}}()),
  ("Val{(1,:a)}", Val((1, :a))),
  ("BitsHolder", BitsHolder(d, 1.0)),
  ("type Float64", Float64), ("type Dual", typeof(d)), ("type Vector", Vector), ("function sin", sin),
  ("closure capturing Dual", (() -> d)), ("nothing", nothing), ("missing", missing), ("String", "abc"),
  ("Symbol", :a), ("Val{DualType}", Val(typeof(d))), ("Ph{DualType}", Ph{typeof(d)}()),
  ("Ph{ForwardDiff.Dual}", Ph{ForwardDiff.Dual}()), ("Ph{Union{Int,Dual}}", Ph{Union{Int,typeof(d)}}()),
  ("Vector{Any}[Dual]", Any[d]), ("Complex{Dual}", Complex(d, d)), ("1:3", 1:3), ("Char", 'a'),
  ("Ptr", Ptr{Nothing}(0)), ("Module", Base), ("Task", Task(() -> 1)), ("Union type", Union{Int,Nothing}),
  ("UnionAll Dual", ForwardDiff.Dual), ("Pair Dual", :a => d), ("BigFloat", big(1.0)),
  ("Rational", 1//2), ("Atomic", Base.Threads.Atomic{Int}(1)), ("Enum", Base.CoreLogging.Info),
  ("Type{Union{}}", Union{}), ("TypeVar", TypeVar(:T)), ("Tuple{Vararg{Int}} type", Tuple{Vararg{Int}}),
]
nthrow = 0
for (label, v) in cases
    V = typeof(v)
    r = try
        (_carries(V, ForwardDiff.Dual), _carries(V, D8))
    catch err
        global nthrow += 1
        "THROWS $(typeof(err)): " * first(sprint(showerror, err), 150)
    end
    println(rpad(label, 44), " ", r)
end
println("cases: ", length(cases), ", throws: ", nthrow)

println("== the Union value and the abstract-Dual value through both paths, at D8")
seed = ForwardDiff.Dual{Nothing}(2.0, ntuple(i -> Float64(i == 1), 8)...)
world = rworld(RStrict{Float64}(0.0, 0.0))
for (label, v) in (("Union{Nothing,D8}[seed, 0.5]", Union{Nothing,D8}[seed, D8(0.5)]),
                   ("Union{Nothing,D8}[seed, nothing]", Union{Nothing,D8}[seed, nothing]),
                   ("Union{Nothing,D8}[nothing, nothing]", Union{Nothing,D8}[nothing, nothing]),
                   ("ForwardDiff.Dual[seed, 0.5]", ForwardDiff.Dual[seed, D8(0.5)]),
                   ("ForwardDiff.Dual[seed, foreign]", ForwardDiff.Dual[seed, fd]))
    for home in (:u, :x, :m, :s)
        report("$label [$home]", rboth(world, rhomes(v)[home], D8, home))
    end
end
println("== the same at Float64")
for (label, v) in (("Union{Nothing,Float64}[1, nothing]", Union{Nothing,Float64}[1.0, nothing]),
                   ("Union{Nothing,Float64}[1, 0.5]", Union{Nothing,Float64}[1.0, 0.5]))
    for home in (:u, :x, :m, :s)
        report("$label [$home]", rboth(world, rhomes(v)[home], Float64, home))
    end
end
println("== messages")
for v in (Union{Nothing,D8}[seed, nothing], ForwardDiff.Dual[seed, D8(0.5)])
    for home in (:u, :x, :m)
        err = try resolve_condition(rhomes(v)[home], build(world; activations = (Float64, D8)), D8); nothing catch e; e end
        println("[$home] ", err === nothing ? "no throw" : first(sprint(showerror, err), 700))
        println()
    end
end
end
