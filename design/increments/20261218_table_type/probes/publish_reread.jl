# Does the loop's publication still need to re-read the box it stored, once
# the holder is typed? Redefines `publish!` to pass the local instead.
#
#   julia --startup-file=no --project=<tree>/test probes/publish_reread.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const R = Redstone
sim = Simulation(feedback_model(); Δt_frame = 1//100)
authored = set(u = (ref = 0.0,))
init!(sim, authored); run!(sim; t_end = 10.0)
init!(sim, authored)
println("run! 1000 frames, re-read: ", allocated_bytes(run!, sim; t_end = 10.0))
roster = sim.data_plane.roster
println("publish!, re-read: ", allocated_bytes(R.publish!, sim, roster))
@eval R function publish!(sim::Simulation, roster::Vector{RosterEntry},
                          pacer::Union{Nothing,Pacer} = nothing)
    control = sim.control
    run = sim.run
    snapshot = Snapshot(sim.model.exec.clock.t, run.frame, run.boundary, control.counter + 1,
                        capture_table(sim.model.exec.table),
                        sim.model.deployment.build, _status(sim, roster, pacer))
    run.boundary += 1
    @atomic :release sim.data_plane.published.latest = snapshot
    log!(run.log, snapshot)
    lock(control.wake)
    try
        control.counter += 1
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end
init!(sim, authored); run!(sim; t_end = 10.0)
init!(sim, authored)
println("run! 1000 frames, local: ", allocated_bytes(run!, sim; t_end = 10.0))
println("publish!, local: ", allocated_bytes(R.publish!, sim, roster))
