# What the three proposed checks would add to a build, on the examples' aircraft
# and on a fleet of ten under one root.
using Redstone, RedstoneExamples
const StaticArray = Redstone.StaticArrays.StaticArray
import Redstone: Simulation, trim!, linearize, set, Group, input_passthrough, build, activation,
    ProbeDual, mutable_position, leaf_types, _atom
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes

sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
linearization = linearize(sim, longitudinal_taps())
one() = flight_modes(solution, linearization)
function fleet(n)
    names = Tuple(Symbol(:a, i) for i in 1:n)
    Group(NamedTuple{names}(Tuple(one() for _ in 1:n));
          input_wires = g -> Tuple(Iterators.flatten(
              input_passthrough(g, string(nm); prefix = string(nm, "_")) for nm in names)))
end

# Change 1: the first struct the walk rebuilds by a call that has no method.
function constructor_gap(::Type{P}) where {P}
    _atom(P) && return nothing
    P <: StaticArray && return constructor_gap(eltype(P))
    for F in fieldtypes(P)
        gap = constructor_gap(F)
        gap === nothing || return gap
    end
    P <: Union{Tuple,NamedTuple} && return nothing
    hasmethod(P, Tuple{fieldtypes(P)...}) ? nothing : P
end
# Change 2: a static array stored in a mutable type.
mutable_storage(::Type{P}) where {P} = P <: StaticArray && any(ismutabletype, fieldtypes(P))
# Change 3: the test `retype_entry` would make before rebuilding a parametric entry.
entry_test(P) = P isa DataType && !isempty(P.parameters) && (mutable_position(P); mutable_storage(P))

const ENTRIES = Any[]
function report(label, model)
    println("\n=== ", label)
    acts = (Float64, ProbeDual)
    build(model; activations = acts)                       # warm
    times = [(@elapsed build(model; activations = acts)) for _ in 1:5]
    b = build(model; activations = acts)
    println("  warm build, best of 5: ", round(minimum(times) * 1e3; digits = 1), " ms",
            "   (components: ", length(b.structure.components), ")")
    placed = Any[typeof(a).parameters[1] for T in acts for a in values(activation(b, T).layout.addr)]
    append!(placed, Any[typeof(v) for T in acts for (_, v) in activation(b, T).layout.root_inputs])
    println("  placed cells over both activations: ", length(placed), ", distinct types: ", length(unique(placed)))
    for (name, check) in (("change 1, constructor check", constructor_gap),
                          ("change 2, storage check", mutable_storage),
                          ("mutable_position, as today", mutable_position))
        foreach(check, placed)                             # warm
        t = minimum((@elapsed foreach(check, placed)) for _ in 1:20)
        println("  ", rpad(name, 30), round(t * 1e6; digits = 1), " μs over all placed cells")
    end
    # Change 3: count the entries `retype_entry` walks in one build.
    empty!(ENTRIES)
    @eval Redstone retype_entry(::Type{T}, ::Type{P}) where {T,P} = (push!(Main.ENTRIES, P); retype(T, P))
    Base.invokelatest(build, model; activations = acts)
    n = length(ENTRIES)
    entries = copy(ENTRIES)
    @eval Redstone retype_entry(::Type{T}, ::Type{P}) where {T,P} = retype(T, P)
    foreach(entry_test, entries)
    t = minimum((@elapsed foreach(entry_test, entries)) for _ in 1:20)
    println("  retype_entry calls in one build: ", n, ", parametric: ",
            count(P -> P isa DataType && !isempty(P.parameters), entries))
    println("  ", rpad("change 3, entry test", 30), round(t * 1e6; digits = 1), " μs over all those calls")
end

report("one aircraft, flight_modes", one())
report("fleet of ten", fleet(10))
