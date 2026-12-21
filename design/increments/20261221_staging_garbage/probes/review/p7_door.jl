# p7_door.jl: whether the stager test's pattern (`@async`, then `yield()`) can
# replace the door test's 0.2 s window. Runs the pattern on the real code and on
# the `door_tries` mutant, defined in-process, many times. From review_wt's root:
#   JULIA_LOAD_PATH="@" julia -t auto --project=test --startup-file=no ../review/p7_door.jl
module P7
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0)); input_wires = ("a" => "s/a", "b" => "s/b"))
zero2() = set(u = (a = 0.0, b = 0.0))

# The candidate test body: returns the three verdicts the testset would assert.
function door_pattern()
    sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
    handle = attach!(sim, Pad("d"), Enumerated("a"))
    init!(sim, zero2())
    stage!(sim, "b" => 2.0)
    cell = handle.writer.cell
    Redstone._wait_busy!(cell)                  # a stage in flight into the empty device cell
    # Sticky to this thread and queued ahead of this task, so the door has met
    # the busy word once the yield returns, and has yielded back.
    door = @async init!(sim, zero2())
    yield()
    parked = !istaskdone(door)
    Redstone._leave!(cell, Redstone.CELL_PENDING)
    done = timedwait(() -> istaskdone(door), 60.0; pollint = 0.01) === :ok
    wait(door)
    empty = staged_batch(handle.writer) === nothing && staged_batch(sim.data_plane.harness) === nothing
    (parked, done, empty)
end

function tally(label, n)
    results = [door_pattern() for _ in 1:n]
    println(label, " (", Threads.nthreads(), " threads, ", n, " runs): parked ", count(r -> r[1], results),
            ", done ", count(r -> r[2], results), ", empty ", count(r -> r[3], results),
            ", all green ", count(all, results))
end
door_pattern()
tally("real code", 50)
@eval Redstone _empty_cell!(@nospecialize(cell::StagingCell)) =
    (_try_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)
door_pattern()
tally("door_tries", 50)
end
