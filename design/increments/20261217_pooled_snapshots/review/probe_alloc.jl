# Where a quiet publication might allocate that the tests do not look, and
# whether the loop's fallback (a snapshot added when none is free) is reachable
# on one task. Run from a tree's root:
#   julia --startup-file=no --project=test review/probe_alloc.jl
module ProbeAlloc
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))

pub_bytes(sim) = allocated_bytes(publish!, sim, sim.data_plane.roster)
step_bytes(sim, n) = (@allocated step!(sim; frames = n))

function main()
    # 1. the first publications after a door that changed the roster
    sim = Simulation(chain3(); Δt_frame = 1//100)
    devs = [Pad("p$i") for i in 1:3]
    handles = [attach!(sim, devs[i], Readout(y = get_output("p", :y))) for i in 1:2]
    init!(sim, set(u = (u = 1.0,)))
    foreach(latest, handles)
    step!(sim; frames = 5); pub_bytes(sim)
    stop!(sim); step!(sim)
    push!(handles, attach!(sim, devs[3], Readout(y = get_output("p", :y))))
    init!(sim, set(u = (u = 1.0,)))
    first_after_door = pub_bytes(sim)
    println("publish! right after a roster-changing door: ", first_after_door, " B")
    foreach(latest, handles)
    println("publish! after the handles took once: ", pub_bytes(sim), " B")
    step_bytes(sim, 10)
    println("step! 1000 frames minus step! 10 frames, after door: ",
            step_bytes(sim, 1000) - step_bytes(sim, 10), " B")

    # 2. after a restore
    cp = checkpoint(sim)
    step!(sim; frames = 3)
    restore!(sim, cp)
    println("publish! right after restore!: ", pub_bytes(sim), " B")
    step_bytes(sim, 10)
    println("step! 1000 minus 10 frames, after restore: ", step_bytes(sim, 1000) - step_bytes(sim, 10), " B")

    # 3. under replay
    rec = Simulation(chain3(); Δt_frame = 1//100)
    init!(rec, set(u = (u = 1.0,)))
    for k in 1:50
        stage!(rec, "u" => Float64(k)); step!(rec; frames = 50)
    end
    trc = trace(rec)
    rep = Simulation(chain3(); Δt_frame = 1//100)
    attach!(rep, Pad("q"), Readout(y = get_output("p", :y)))
    replay!(rep, trc; to_boundary = 100)
    short = @allocated replay!(rep, trc; to_boundary = 200)
    long = @allocated replay!(rep, trc; to_boundary = 1200)
    println("replay! 1200 boundaries minus 200: ", long - short, " B over 1000 frames")

    # 4. the fallback: two slots name two old snapshots on one task
    sim = Simulation(chain3(); Δt_frame = 1//100)
    dev = Pad("d")
    attach!(sim, dev, NoClaim())
    detach!(sim, dev)                        # roster 0, slots: the simulation's and the handle's
    init!(sim, set(u = (u = 1.0,)))
    plane = sim.data_plane
    println("pool after the door: ", length(plane.pool), ", slots: ", length(plane.hazards))
    step!(sim; frames = 2)
    a = Redstone._hold!(plane.hazards[1], plane.published)
    step!(sim; frames = 1)
    b = Redstone._hold!(plane.hazards[2], plane.published)
    before = length(plane.pool)
    bytes = step_bytes(sim, 1)
    println("pool before/after a publication with both slots named: ", before, " / ",
            length(plane.pool), ", step! allocated ", bytes, " B")
    @atomic plane.hazards[1].held = nothing
    @atomic plane.hazards[2].held = nothing
end
end
ProbeAlloc.main()
