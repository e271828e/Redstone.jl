# _carries on many value types: must never throw. Run from the worktree root:
#   julia --startup-file=no --project=test p1_carries.jl
module P1
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
d = ForwardDiff.Dual{Nothing}(1.0, ntuple(i -> 0.0, 8)...)
mutable struct MBox{T}; v::T; end
mutable struct MBoxPlain; v::Any; end
struct HideAbs; v::Real; end
struct Ph{T} end
cases = Any[
  ("Dual", d), ("Tuple{Dual,Float64}", (d, 1.0)), ("NamedTuple", (a = d, b = 1.0)),
  ("Matrix{Dual}", [d d; d d]), ("Dict{Symbol,Dual}", Dict(:a => d)), ("Ref(Dual)", Ref(d)),
  ("mutable MBox{Dual}", MBox(d)), ("mutable plain Any", MBoxPlain(d)), ("HideAbs(Dual)", HideAbs(d)),
  ("Vector{Union{Nothing,Dual}}", Union{Nothing,typeof(d)}[d, nothing]),
  ("Tuple{Union{..}}-ish Some{Union}", Some{Union{Nothing,typeof(d)}}(d)),
  ("type Float64", Float64), ("type Dual", typeof(d)), ("type Vector", Vector), ("function sin", sin),
  ("closure capturing Dual", (() -> d)), ("nothing", nothing), ("missing", missing), ("String", "abc"),
  ("Symbol", :a), ("Val{DualType}", Val(typeof(d))), ("Ph{DualType}", Ph{typeof(d)}()),
  ("Vector{Any}[Dual]", Any[d]), ("Complex{Dual}", Complex(d, d)), ("1:3", 1:3), ("Char", 'a'),
  ("Ptr", Ptr{Nothing}(0)), ("Module", Base), ("Task?", nothing), ("Union type", Union{Int,Nothing}),
  ("UnionAll Dual", ForwardDiff.Dual), ("Pair Dual", :a => d), ("BigFloat", big(1.0)),
  ("Rational", 1//2), ("Enum", Base.Threads.Atomic{Int}(1)),
]
for (label, v) in cases
    V = typeof(v)
    r = try
        (_carries(V, ForwardDiff.Dual), _carries(V, D8))
    catch err
        "THROWS $(typeof(err)): " * first(sprint(showerror, err), 150)
    end
    println(rpad(label, 36), " ", r)
end
end
