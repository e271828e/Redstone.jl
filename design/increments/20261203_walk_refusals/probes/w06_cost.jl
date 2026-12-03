# The three checks as built, timed over what a real build handles, at
# `(Float64, ProbeDual)`: the aircraft's `flight_modes` and a fleet of ten under
# one root. Mirrors `p04_buildtime.jl`, with the prototype's own functions.
using Redstone, RedstoneExamples
import Redstone: Simulation, trim!, linearize, set, Group, input_passthrough, build, activation,
    ProbeDual, Marker, mutable_position, _walked_type, _is_marker, _unmarked,
    CONTINUOUS, invoke_declaration, u_types, y_types, _keyed, default_name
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

function report(label, model)
    println("\n=== ", label)
    acts = (Float64, ProbeDual)
    build(model; activations = acts)
    times = [(@elapsed build(model; activations = acts)) for _ in 1:5]
    b = build(model; activations = acts)
    println("  warm build, best of 5: ", round(minimum(times) * 1e3; digits = 1), " ms",
            "   (components: ", length(b.structure.components), ")")
    placed = Any[typeof(a).parameters[1] for T in acts for a in values(activation(b, T).layout.addr)]
    append!(placed, Any[typeof(v) for T in acts for (_, v) in activation(b, T).layout.root_inputs])
    println("  placed cells: ", length(placed), ", distinct types: ", length(unique(placed)))
    for (name, check) in (
("change 2, mutable_position as built", mutable_position),)
        foreach(check, placed)
        t = minimum((@elapsed foreach(check, placed)) for _ in 1:20)
        println("  ", rpad(name, 38), round(t * 1e6; digits = 1), " μs over all placed cells")
    end
    # Change 3: the walk's test, once per continuous entry as written.
    entries = Any[]
    for entry in b.structure.components, fn in (u_types, y_types)
        entry.tier === CONTINUOUS || continue
        declared = invoke_declaration(fn, entry.instance)
        declared === nothing && continue
        for written in values(_keyed(declared, default_name(fn)))
            P = _unmarked(written)
            P isa Type && !_is_marker(P) && push!(entries, P)
        end
    end
    walk_test(P) = _walked_type(Marker, P) === nothing
    foreach(walk_test, entries)
    t = minimum((@elapsed foreach(walk_test, entries)) for _ in 1:20)
    println("  ", rpad("change 3, the walk's entry test", 38), round(t * 1e6; digits = 1),
            " μs over ", length(entries), " continuous entries")
end

report("one aircraft, flight_modes", one())
report("fleet of ten", fleet(10))
