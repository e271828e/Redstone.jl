# The conformance hint after the fix (F5): where it must name a handle's cures
# (an opaque leaf built at Float64 at a walking entry) and where it must keep
# "remove its Pinned" (a Dual reaching a pinned leaf). And the :primitive
# message at the top of an entry (F9).
module R11
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: message
const CL = let k = 2.0; x -> k * x end
struct Field{T}            # a handle: not isbits, a Float64 parameter
    v::Vector{T}
end
struct Emit{P} <: AbstractComponent end
x_init(::Emit) = nothing
u_types(::Emit) = (u = Float64,)
y_types(::Emit{P}) where {P} = (y = P,)
y_feedthrough(::Emit{typeof(CL)}, (; u)) = (y = CL,)
y_feedthrough(::Emit{Field{Float64}}, (; u)) = (y = Field([1.0]),)
y_feedthrough(::Emit{Pinned{Float64}}, (; u)) = (y = u.u,)
y_feedthrough(::Emit{Pinned{@NamedTuple{a::Float64, b::Float64}}}, (; u)) = (y = (a = u.u, b = 1.0),)
y_feedthrough(::Emit{Char}, (; u)) = (y = 'a',)
for P in (typeof(CL), Field{Float64}, Pinned{Float64}, Pinned{@NamedTuple{a::Float64, b::Float64}}, Char)
    print(P, ": ")
    try
        build(fed(Emit{P}(), :u); activations = (Float64, ProbeDual)); println("built")
    catch err
        d = err isa DiagnosticError ? (err.carried isa Vector ? first(diagnostics(err)) : err.carried) : err
        println(d isa Redstone.Diagnostic ? message(d) : sprint(showerror, err))
    end
end
end
