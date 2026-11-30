# A session probe of 2026-11-29, read-only, against the tip 48833670.
# Run from the repository root: julia --project=docs design/increments/20261130_read_surface/probe_bare_root.jl
# Chapter 1 with the primitive as the root, against the grouped model.

using Redstone
import Redstone: Simulation, set, at, combine, init!, run!, series, reads, get_output, get_face, get_state, get_deriv, state, port
import RedstoneExamples: Longitudinal, aircraft

# Chapter 1 with the primitive as the root.
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
init!(sim, set(x = (V = 55.0, θ = 0.019930), u = (δe = 0.025058, δt = 0.37234)))
run!(sim; t_end = 120.0)
for (name, rs) in ("get_output(\"\", :V)" => () -> reads(V = get_output("", :V), h = get_output("", :h)),
                   "get_face(:V)" => () -> reads(V = get_face(:V), h = get_face(:h)))
    try
        f = series(sim, rs())
        println(name, " ok: ", extrema(f.V), " ", extrema(f.h))
    catch e
        println(name, " refused: ", sprint(showerror, e)[1:min(end, 400)])
    end
end
println("state: ", state(sim, ""))

# The grouped model, for the bitwise comparison.
g = Simulation(aircraft(); Δt_frame = 1//100)
init!(g, combine(at("plant", set(x = (V = 55.0, θ = 0.019930))), set(u = (δe = 0.025058, δt = 0.37234))))
run!(g; t_end = 120.0)
a = series(sim, reads(V = get_output("", :V)))
b = series(g, reads(V = get_output("plant", :V)))
println("bitwise equal: ", a.V == b.V)

# Can the root-relative artifacts be mounted under "plant" later?
try
    c = series(g, at("plant", reads(V = get_output("", :V))))
    println("mounted read set ok: ", c.V == b.V)
catch e
    println("mounted read set refused: ", sprint(showerror, e)[1:min(end, 400)])
end
