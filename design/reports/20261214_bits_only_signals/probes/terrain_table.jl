# The signal table of the suite's terrain fixture, a field handle wired from an
# emitter to a consumer: its blocks, an element's size, and what a snapshot and
# a series share with the component's grid. Read-only, from the repository root:
#   julia --project=test --startup-file=no design/reports/20261214_bits_only_signals/probes/terrain_table.jl
module Probe
using Test
include(joinpath(@__DIR__, "..", "..", "..", "..", "test", "repl.jl"))
terrain = Terrain(zeros(400, 400), 1.0)
model = Group((; src = terrain, q = Query()); local_wires = ("src/terrain" => "q/terrain",))
sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
init!(sim); run!(sim; t_end = 1.0)
snapshot = latest(sim)
table = snapshot.table
println(typeof(table))
for block in table.blocks
    println(typeof(block), " length=", length(block), " elsize=", Base.elsize(typeof(block)),
            " isbits=", isbitstype(eltype(block)))
end
println("the snapshot's handle shares the grid: ", signal(snapshot, "src", :terrain).z === terrain.z)
flight = series(sim, reads(terrain = get_output("src", :terrain), h = get_output("q", :h)))
println(typeof(flight.terrain), " length=", length(flight.terrain), " all share the grid: ",
        all(handle -> handle.z === terrain.z, flight.terrain), " h=", flight.h[end])
println("summarysize of the blocks: ", Base.summarysize(table.blocks), ", of the grid: ",
        Base.summarysize(terrain.z))
end
