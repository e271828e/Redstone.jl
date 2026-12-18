# Does `publish!`'s re-read still need its `::Snapshot` assertion once the
# holder is typed? Redefines `publish!` without it.
#
#   julia --startup-file=no --project=<tree>/test probes/publish_assert.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const R = Redstone
reread_type(sim) = typeof(@atomic :monotonic sim.data_plane.published.latest)
sim = Simulation(feedback_model(); Δt_frame = 1//100)
println("inferred re-read without the assertion: ",
        only(Base.return_types(s -> (@atomic :monotonic s.data_plane.published.latest), (typeof(sim),))))
println("inferred re-read with it: ",
        only(Base.return_types(s -> (@atomic :monotonic s.data_plane.published.latest)::Snapshot, (typeof(sim),))))
authored = set(u = (ref = 0.0,))
measure(label) = (init!(sim, authored); run!(sim; t_end = 10.0); init!(sim, authored);
                  println(label, ": run! 1000 frames ", allocated_bytes(run!, sim; t_end = 10.0),
                          " B, publish! ", allocated_bytes(R.publish!, sim, sim.data_plane.roster), " B"))
measure("asserted")
@eval R function publish!(sim::Simulation, roster::Vector{RosterEntry},
                          pacer::Union{Nothing,Pacer} = nothing)
    control = sim.control
    run = sim.run
    snapshot = Snapshot(sim.model.exec.clock.t, run.frame, run.boundary, control.counter + 1,
                        capture_table(sim.model.exec.table),
                        sim.model.deployment.build, _status(sim, roster, pacer))
    run.boundary += 1
    @atomic :release sim.data_plane.published.latest = snapshot
    log!(run.log, @atomic :monotonic sim.data_plane.published.latest)
    lock(control.wake)
    try
        control.counter += 1
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end
measure("bare")
