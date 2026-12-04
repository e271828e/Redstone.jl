# A `Ptr{Float64}` port from an unpinned producer into a `Pinned` consumer: the
# wire pass runs before placement's `:primitive` refusal. And a Char in a
# discrete store, which no leaf walk lays out.
module R06
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: s_update
struct Src <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src) = (p = Ptr{Float64},)
y_state(::Src, (; t)) = (p = Ptr{Float64}(0),)
struct Eat <: AbstractComponent end
x_init(::Eat) = nothing
u_types(::Eat) = (q = Pinned{Ptr{Float64}},)
y_types(::Eat) = (s = Float64,)
y_feedthrough(::Eat, _) = (s = 1.0,)
try
    build(Group((; a = Src(), b = Eat()); local_wires = ("a/p" => "b/q",)))
    println("built")
catch err
    println(typeof(err), ": ", first(sprint(showerror, err), 300))
end
struct CharStore <: AbstractComponent end
s_init(::CharStore) = (c = 'a', n = 0)
y_types(::CharStore) = (n = Float64,)
y_state(::CharStore, (; s)) = (n = Float64(s.n),)
s_update(::CharStore, (; s)) = (c = s.c + 1, n = s.n + 1)
sample_times(::CharStore) = Absolute(1//10)
try
    sim = Simulation(single(CharStore()); Δt_frame = 1//10, Δt_base = 1//10)
    init!(sim); step!(sim; t_plus = 3//10)
    println("CharStore: s = ", state(sim, "c"), "; checkpoint ", typeof(checkpoint(sim)))
catch err
    println("CharStore: ", typeof(err), ": ", first(sprint(showerror, err), 300))
end
end
