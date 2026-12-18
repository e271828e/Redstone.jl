# The "two tasks in latest(sim)" test, parked on the lock's condition instead of
# a 0.2 s timed wait. Run from a tree's root:
#   julia -t auto --startup-file=no --project=test review/probe_lock_park.jl
module ProbeLockPark
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))

# Is `task` parked in `lk`'s wait? Read under the condition's own lock.
parked_on(task, lk::ReentrantLock) =
    (lock(lk.cond_wait); try task.queue === lk.cond_wait.waitq finally unlock(lk.cond_wait) end)

function main()
    @testset "two tasks in latest(sim) take one at a time, parked" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        inspection = sim.data_plane.inspection
        lock(inspection)                                     # a first take in progress
        local second
        try
            second = Threads.@spawn latest(sim)
            settled = timedwait(() -> istaskdone(second) || parked_on(second, inspection), 10.0) === :ok
            @test settled && !istaskdone(second)             # parked on the lock, not done
            step!(sim; frames = 1)
        finally
            unlock(inspection)
        end
        @test fetch(second).boundary == 1
    end
end
end
ProbeLockPark.main()
