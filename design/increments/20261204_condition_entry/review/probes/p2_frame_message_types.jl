# The conversion frame's message on s/m field types the leaf walk cannot read.
# Does rendering the UserCodeFraming throw?
module P2
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
struct Opt
    name::AbstractString
    k::Int
end
Base.convert(::Type{Opt}, x::Tuple) = Opt(x[1], x[2])   # x[2] = 1.5 -> InexactError in new? no: Opt(…) converts
d = ForwardDiff.Dual{Nothing}(1.0, ntuple(i -> 0.0, 8)...)
cases = Any[
    ("m Pair{Symbol,Any} <- 1=>2", Pair{Symbol,Any}(:a, 1.0), 1 => 2),
    ("m Vector{Int} <- [1.5]", [1], [1.5]),
    ("m Opt <- (\"a\", 1.5)", Opt("a", 1), ("a", 1.5)),
    ("m Some{Any} <- Some(1) ", Some{Any}(1), 1),
    ("m Vector{Union{Nothing,Float64}} <- Union[Dual]", Union{Nothing,Float64}[1.0], Union{Nothing,typeof(d)}[d]),
]
for (label, v0, v) in cases, store in (:m, :s)
    world = Group((; c = RMOnly(v0)))
    tree = at("c", store === :m ? set(m = (q = v,)) : set(s = (p = v,)))
    for T in (Float64,)
        r = try
            Model(world, T; Δt_frame = 1//10, Δt_base = 1//10)
            b = build(world)
            resolve_condition(tree, b, T)
            "no throw"
        catch err
            msg = try
                first(sprint(showerror, err), 400)
            catch err2
                "SHOWERROR THROWS $(typeof(err2)): " * first(sprint(showerror, err2), 200)
            end
            describe(err) * "\n    msg: " * msg
        end
        println(rpad("$label [$store]", 50), " ", r)
    end
end
end
