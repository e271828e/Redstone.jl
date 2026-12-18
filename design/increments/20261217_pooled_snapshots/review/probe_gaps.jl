# Four properties no test pins, each a check a surviving mutant breaks.
# Run from a tree's root:
#   julia -t auto --startup-file=no --project=test review/probe_gaps.jl
module ProbeGaps
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))
held_state(snapshot) = (snapshot.t, snapshot.boundary, snapshot.counter, capture_table(snapshot.table))
unchanged(snapshot, state) =
    (snapshot.t, snapshot.boundary, snapshot.counter) == state[1:3] && same_table(snapshot.table, state[4])

function main()
    @testset "probe gaps" begin
        # sim_take_by_boundary: a door publishes boundary 0 again with new values
        sim = Simulation(chain3(); Δt_frame = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        first_copy = latest(sim)
        init!(sim, set(u = (u = 2.0,)))
        second_copy = latest(sim)
        @test second_copy !== first_copy && signal(second_copy, "", :u) == 2.0

        # take_keeps_frame and take_keeps_pacer: a device's snapshot carries the
        # newest frame index and pacer record
        sim = Simulation(chain3(); Δt_frame = 1//100)
        handle = attach!(sim, Pad("p"), Readout(y = get_output("p", :y)))
        init!(sim, set(u = (u = 1.0,)))
        latest(handle)
        step!(sim; frames = 3)
        @test latest(handle).frame == latest(sim).frame == 3
        run!(sim; pace = 10, t_end = 0.2)
        taken = latest(handle)
        @test taken.status.pacer == latest(sim).status.pacer && taken.status.pacer.pace == 10

        # install_no_fallback: with every snapshot named, the loop adds one
        sim = Simulation(chain3(); Δt_frame = 1//100)
        dev = Pad("d")
        attach!(sim, dev, NoClaim())
        detach!(sim, dev)
        init!(sim, set(u = (u = 1.0,)))
        plane = sim.data_plane
        step!(sim; frames = 2)
        a = Redstone._hold!(plane.hazards[1], plane.published)
        state_a = held_state(a)
        step!(sim; frames = 1)
        b = Redstone._hold!(plane.hazards[2], plane.published)
        state_b = held_state(b)
        step!(sim; frames = 3)
        @test unchanged(a, state_a) && unchanged(b, state_b)
        @atomic plane.hazards[1].held = nothing
        @atomic plane.hazards[2].held = nothing
    end
end
end
ProbeGaps.main()
