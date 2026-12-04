# The primitive refusal (record §21): Char, a Ptr and a user's primitive type at
# a port, a root input and each nesting; Bool, UInt8 and an enum pass; a Char
# behind an opaque leaf, and in a discrete store or a mode, which the leaf walk
# does not lay out.
module R05
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: message, probe_value

primitive type B24 24 end
@enum Lamp off on
struct WithChar
    x::Float64
    c::Char
end
probe_value(::Type{WithChar}) = WithChar(0.0, 'a')
struct Hidden          # not isbits: an opaque leaf holding a Char
    v::Vector{Float64}
    c::Char
end

struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
const VALUES = Dict{Any,Any}(Char => 'a', B24 => reinterpret(B24, (0x01, 0x02, 0x03)), Ptr{Float64} => Ptr{Float64}(0),
    WithChar => WithChar(1.0, 'a'), Tuple{Float64,B24} => (1.0, reinterpret(B24, (0x01, 0x02, 0x03))),
    @NamedTuple{p::Ptr{Int}, x::Float64} => (p = Ptr{Int}(0), x = 1.0), SVector{2,Char} => SVector('a', 'b'),
    SVector{2,WithChar} => SVector(WithChar(1.0, 'a'), WithChar(2.0, 'b')),
    Tuple{Float64,Tuple{Int,Char}} => (1.0, (2, 'c')), Pinned{WithChar} => WithChar(1.0, 'a'),
    Bool => true, UInt8 => 0x01, Lamp => on, Tuple{Bool,UInt8,Lamp} => (true, 0x01, on), Hidden => Hidden([1.0], 'a'))
y_types(::Src{P}) where {P} = (p = P,)
y_state(::Src{P}, (; t)) where {P} = (p = VALUES[P],)
struct Eat{P} <: AbstractComponent end
x_init(::Eat) = nothing
u_types(::Eat{P}) where {P} = (q = P,)
y_types(::Eat) = (s = Float64,)
y_feedthrough(::Eat, _) = (s = 1.0,)

show_err(err) = begin
    ds = err isa DiagnosticError ? (err.carried isa Vector ? diagnostics(err) : [err.carried]) : nothing
    ds === nothing && return println("RAW ", typeof(err), ": ", first(sprint(showerror, err), 200))
    for d in ds
        println(nameof(typeof(d)), " ", d isa IllegalPortType ? (d.site, d.reason, repr(d.position)) : "")
        println("    msg: ", message(d))
    end
end

for P in (Char, B24, Ptr{Float64}, WithChar, Tuple{Float64,B24}, @NamedTuple{p::Ptr{Int}, x::Float64},
          SVector{2,Char}, SVector{2,WithChar}, Tuple{Float64,Tuple{Int,Char}}, Pinned{WithChar},
          Bool, UInt8, Lamp, Tuple{Bool,UInt8,Lamp}, Hidden)
    Q = P <: Pinned ? P : Pinned{P}
    VALUES[Q] = VALUES[P]
    for (label, model) in (("port", Group((; a = Src{P}(), b = Eat{P}()); local_wires = ("a/p" => "b/q",))),
                           ("pinned", Group((; a = Src{Q}(), b = Eat{Q}()); local_wires = ("a/p" => "b/q",))),
                           ("root", fed(Eat{P}(), :q)))
        print(rpad(string(P), 44), rpad(label, 7))
        try
            build(model; activations = (Float64, ProbeDual))
            println("built")
        catch err
            show_err(err)
        end
    end
end

# A Char in a discrete store and in a mode: no leaf walk lays these out.
struct CharStore <: AbstractComponent end
s_init(::CharStore) = (c = 'a', n = 0)
y_types(::CharStore) = (n = Float64,)
y_state(::CharStore, (; s)) = (n = Float64(s.n),)
s_update(::CharStore, (; s)) = (c = s.c + 1, n = s.n + 1)
sample_times(::CharStore) = Absolute(1//10)
import Redstone: s_update
try
    sim = Simulation(single(CharStore()); Δt_frame = 1//10)
    init!(sim); step!(sim; t_plus = 3//10)
    println("CharStore: s = ", state(sim, "c"), "; checkpoint ", typeof(checkpoint(sim)))
catch err
    print("CharStore: "); show_err(err)
end
end
