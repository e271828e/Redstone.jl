# The open point: test_devices.jl's "a wait never returns a publication the device
# received from an earlier one", with the device detached before the door so the
# pool is sized for the empty roster the hand publication passes. Run on a tree
# whose `_status!` has no `resize!`. Also checks that `parked_in` on the lock's
# condition does what `parked_on` does.
module DeltaOpenPoint
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0)); input_wires = ("a" => "s/a", "b" => "s/b"))
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"), input_wires = ("u" => "p/u",))
parked_in(task, waited_on) =
    (lock(waited_on); try task.queue === waited_on.waitq finally unlock(waited_on) end)
function main()
    @testset "open point" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev = Pad("c")
        handle = attach!(sim, dev, Enumerated())
        detach!(sim, dev)                         # the door sizes the pool for the empty roster
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test all(length(s.status.writers) == 2 for s in sim.data_plane.pool)
        control = sim.control
        @atomic control.stopped = false
        before = latest(sim)
        lock(control.wake)
        publisher = Threads.@spawn publish!(sim, Redstone.RosterEntry[])
        local received
        stored = false
        try
            stored = timedwait(() -> latest(sim) !== before, 10.0) === :ok
            received = wait_next_snapshot(handle)
        finally
            unlock(control.wake)
        end
        published = timedwait(() -> istaskdone(publisher), 10.0) === :ok
        @test stored && published
        @test received.counter == latest(sim).counter && received.boundary == before.boundary + 1
        waiter = Threads.@spawn wait_next_snapshot(handle)
        settled = timedwait(() -> istaskdone(waiter) || parked_in(waiter, control.wake), 10.0) === :ok
        @test settled && !istaskdone(waiter)
        publish!(sim, Redstone.RosterEntry[])
        woken = timedwait(() -> istaskdone(waiter), 10.0) === :ok
        @atomic control.stopped = true
        lock(() -> notify(control.wake), control.wake)
        @test woken && fetch(waiter).counter == latest(sim).counter &&
              fetch(waiter).boundary == before.boundary + 2

        # parked_in on the lock's condition, the form `parked_on` reads
        sim = Simulation(chain3(); Δt_frame = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        inspection = sim.data_plane.inspection
        lock(inspection)
        local second
        try
            second = Threads.@spawn latest(sim)
            settled = timedwait(() -> istaskdone(second) || parked_in(second, inspection.cond_wait), 10.0) === :ok
            @test settled && !istaskdone(second)
            step!(sim; frames = 1)
        finally
            unlock(inspection)
        end
        @test fetch(second).boundary == 1
    end
end
end
DeltaOpenPoint.main()
