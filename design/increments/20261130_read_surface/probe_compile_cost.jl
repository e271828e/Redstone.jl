# A session probe of 2026-11-29, read-only, against the tip 48833670.
# Run from the repository root: julia --project=docs design/increments/20261130_read_surface/probe_compile_cost.jl
# First-call timings: today's value reads, the compiled reader, and resolution with a dynamic walk.

using Redstone
import Redstone: Simulation, init!, set, at, combine, port, state, reads, get_output, get_state, get_deriv
import RedstoneExamples: aircraft

sim = Simulation(aircraft(); Δt_frame = 1//100)
init!(sim, combine(at("plant", set(x = (V = 55.0,))), set(u = (δe = 0.0, δt = 0.5))))
build, exec = sim.model.deployment.build, sim.model.exec
ms(f) = round(1000 * @elapsed(f()); digits = 2)
compiled(rs) = Redstone.gather_reads(Redstone._compile_reads(rs, build), exec)

println("-- today's value reads (dictionary path)")
println("port V, first call:            ", ms(() -> port(sim, "plant", :V)), " ms")
println("port h, another name:          ", ms(() -> port(sim, "plant", :h)), " ms")
println("port V again:                  ", ms(() -> port(sim, "plant", :V)), " ms")
println("state, first call:             ", ms(() -> state(sim, "plant")), " ms")
println("state again:                   ", ms(() -> state(sim, "plant")), " ms")

println("-- the compiled reader, one read set per call")
println("get_output V, first:           ", ms(() -> compiled(reads(a = get_output("plant", :V)))), " ms")
println("get_output h, same label:      ", ms(() -> compiled(reads(a = get_output("plant", :h)))), " ms")
println("get_output γ, new label:       ", ms(() -> compiled(reads(b = get_output("plant", :γ)))), " ms")
println("get_output V, repeated:        ", ms(() -> compiled(reads(a = get_output("plant", :V)))), " ms")
println("get_state V, first:            ", ms(() -> compiled(reads(a = get_state("plant", :V)))), " ms")
println("get_state γ, same label:       ", ms(() -> compiled(reads(a = get_state("plant", :γ)))), " ms")
println("get_state θ, same label:       ", ms(() -> compiled(reads(a = get_state("plant", :θ)))), " ms")
println("get_state θ, repeated:         ", ms(() -> compiled(reads(a = get_state("plant", :θ)))), " ms")
println("two leaves, new label pair:    ", ms(() -> compiled(reads(p = get_state("plant", :q), r = get_output("plant", :α)))), " ms")

println("-- resolution alone, then a dynamic walk in place of the baked one")
function interpreted(rs)
    reader = Redstone._compile_reads(rs, build)     # resolution, and the reader's construction
    entry = only(reader.entries)
    entry                                            # the entry holds the offset and the chain
end
println("resolve get_state h, first:    ", ms(() -> interpreted(reads(a = get_state("plant", :h)))), " ms")
println("resolve get_state q, another:  ", ms(() -> interpreted(reads(a = get_state("plant", :q)))), " ms")
walk(value, chain) = (for step in chain; value = step isa Symbol ? getfield(value, step) : getindex(value, step...); end; value)
x = state(sim, "plant")
println("dynamic walk (:V,), first:     ", ms(() -> walk(x, (:V,))), " ms")
println("dynamic walk (:γ,), another:   ", ms(() -> walk(x, (:γ,))), " ms")
