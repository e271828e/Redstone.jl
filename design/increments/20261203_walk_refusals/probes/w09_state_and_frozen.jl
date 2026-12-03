# (1) `x_init` stores holding a stored-mutable `SizedVector`, a `FloatBound` and
# a `BoundTable`, built at (Float64, ProbeDual). (2) The `WalkingFaceAtFrozenEntry`
# raised where a pinned producer with no walked type feeds an abstract walking entry.
module W09
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: ProbeDual, message
const SZ = SizedVector{2,Float64,Vector{Float64}}
abstract type AbstractBT{T} end
struct BT{T,A<:AbstractVector{T}} <: AbstractBT{T}
    data::A
end
struct FB{T<:AbstractFloat}
    v::T
end
struct Holds{P} <: AbstractComponent end
const VALUES = Dict{Any,Any}(SZ => () -> SZ([1.0, 2.0]), FB{Float64} => () -> FB(0.5),
                             BT{Float64,Vector{Float64}} => () -> BT{Float64,Vector{Float64}}([1.0]))
x_init(::Holds{P}) where {P} = (x = VALUES[P](),)
x_deriv(::Holds, (; x)) = (x = x.x,)
y_types(::Holds) = (s = Float64,)
y_state(::Holds, _) = (s = 1.0,)
function where_thrown(err, bt)
    frames = stacktrace(bt)
    i = findfirst(f -> f.func in (:retype, :retype_value, :reconstruct, :_mutable_position,
                                 :flatten!, :declarations), frames)
    i === nothing ? string(first(frames).func) : string(frames[i].func, " <- ",
        join((f.func for f in frames[i+1:min(i+3, end)]), " <- "))
end
println("(1) x_init stores")
for P in keys(VALUES)
    print(rpad(string(P), 60))
    try
        build(Group((; c = Holds{P}())); activations = (Float64, ProbeDual))
        println("builds")
    catch err
        if err isa DiagnosticError
            ds = err.carried isa Vector ? err.carried : [err.carried]
            println(join(("$(nameof(typeof(d))) $(hasproperty(d, :reason) ? d.reason : "")" for d in ds), "; "))
        else
            println("raw ", typeof(err), " from ", where_thrown(err, catch_backtrace()))
        end
    end
end
println("\n(2) WalkingFaceAtFrozenEntry at the abstract arm")
struct Src <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src) = (o = Pinned{BT{Float64,Vector{Float64}}},)
y_feedthrough(::Src, _) = (o = BT{Float64,Vector{Float64}}([1.0]),)
struct Snk <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk) = (q = AbstractBT{Float64},)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, _) = (s = 1.0,)
try
    build(Group((; a = Src(), b = Snk()); local_wires = ("a/o" => "b/q",)))
    println("builds")
catch err
    err isa DiagnosticError ? println(message(only(diagnostics(err)))) :
                              println("raw ", typeof(err))
end
end
