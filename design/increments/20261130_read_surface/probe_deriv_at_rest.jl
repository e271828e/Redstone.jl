# A session probe of 2026-11-30, read-only, against the tip 6cdcb878.
# Run from the repository root: julia --project=docs design/increments/20261130_read_surface/probe_deriv_at_rest.jl
# Whether a simulation at rest holds a current derivative: `get_deriv` read
# off the live executor after `init!`, after `step!` and after `run!`,
# against `x_deriv` called on the state and the inputs at that instant.

using Redstone
import Redstone: Simulation, init!, run!, step!, set, at, combine, state, port, reads, get_deriv, x_deriv
import RedstoneExamples: Longitudinal, aircraft

sim = Simulation(aircraft(); Δt_frame = 1//100)
build, exec = sim.model.deployment.build, sim.model.exec
reader = Redstone._compile_reads(reads(V = get_deriv("plant", :V), γ = get_deriv("plant", :γ),
                                       θ = get_deriv("plant", :θ), q = get_deriv("plant", :q),
                                       h = get_deriv("plant", :h)), build)
held() = Redstone.gather_reads(reader, exec)
fresh() = x_deriv(Longitudinal(), (; x = state(sim, "plant"), u = (δe = port(sim, "", :δe), δt = port(sim, "", :δt))))
function report(when)
    a, b = held(), fresh()
    println(rpad(when, 28), "held == fresh: ", a == b,
            a == b ? "" : "   held V̇ = $(a.V), fresh V̇ = $(b.V); held ḣ = $(a.h), fresh ḣ = $(b.h)")
end

println("before init!:               held = ", held())
init!(sim, combine(at("plant", set(x = (V = 55.0, θ = 0.019930))), set(u = (δe = 0.025058, δt = 0.37234))))
report("after init!")
step!(sim)
report("after one step!")
run!(sim; t_end = 1.0)
report("after run! to 1 s")
init!(sim, combine(at("plant", set(x = (V = 45.0, θ = 0.05))), set(u = (δe = 0.0, δt = 0.9))))
report("after a second init!")
