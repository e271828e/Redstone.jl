```@meta
CurrentModule = Redstone
```

# The flight, again

This chapter adds nothing to the model. It works on the flight of
[chapter 7](approach.md) with two records of a run, its trace and a
checkpoint. The trace replays the whole flight on a fresh simulation, bit for
bit, touchdown included. A checkpoint taken at the top of the descent starts a
second, steeper approach, which touches down at 559.97 s where the first did
at 726.65 s.

## Where the chapter starts

The chapter starts from the trim and from the shipped model of chapter 7.

```@example replay
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight, approach, hand_flown

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
```

## The flight

A trace and a checkpoint come from a run, so the page flies chapter 7's flight
again. It types the scenario again, the flight by hand of
[chapter 6](engage.md) and the descent of chapter 7. The descent gains a
keyword for its sink rate, which the second approach changes.

```@example replay
import Redstone: step!, stage!, lifecycle

function fly_by_hand!(sim, solution)
    step!(sim; t_plus = 5)
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_plus = 2)
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_plus = 23)
    stage!(sim, "engage" => true)
end

function descend!(sim; sink_rate = 1.5)
    h_ref = 1000.0
    while lifecycle(sim) !== :stopped
        h_ref -= sink_rate / 10
        stage!(sim, "h_ref" => h_ref)
        step!(sim; t_plus = 1//10)
    end
end
```

The flight is chapter 7's with one line more. At 60 s, the top of the descent,
[`checkpoint`](@ref) saves the simulation's state for later. It takes a
simulation at the top of a [frame](@ref g-frame) with its run open, which is
where `step!` leaves it.

```@example replay
import Redstone: init!, at, checkpoint

flight = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(flight, at("vehicle", hand_flown(solution)))
fly_by_hand!(flight, solution)
step!(flight; t_plus = 30)
descent_top = checkpoint(flight)
descend!(flight)
flight
```

The flight ends at the instant chapter 7 found.

## The trace

A simulation records what it is given. The [trace](@ref g-trace) holds the
state the run opened from and every write to a
[root input](@ref g-root-input) that followed, each with the frame at which it
took effect. Nothing more is needed to fly the run again, since the model
computes the rest. The [log](@ref g-log) is the other kind of record. It holds
what the model produced, and a replay produces it again.

[`trace`](@ref) returns a run's trace. A trace prints at great length, so the
block reads four of its fields.

```@example replay
import Redstone: trace

recording = trace(flight)
(opened_at = recording.header.frame, records = length(recording.batches), last_frame = recording.frames,
 writers = recording.schemas)
```

The trace opens at frame 0 and ends at frame 290 659, the frame of the
touchdown. It holds 6670 records, the three writes of the flight by hand and
the 6667 of the descent. All of them came from one writer, the one behind
`stage!`, which may write any of the five root inputs.

## The replay

[`replay!`](@ref) takes a trace and a fresh simulation of the same model under
the same deployment. It restores the opening state and runs the ordinary loop,
with each frame's inputs taken from the trace. The sensors' noise repeats as
well. Each noise is computed from its seed and its count of ticks, and the
count is part of the state.

```@example replay
import Redstone: replay!

replayed = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
replay!(replayed, recording)
replayed
```

The replay stopped where the flight stopped, on the same request. Compare the
two runs with `==`, which asks for exact equality, with no tolerance.

```@example replay
import Redstone: termination, series, reads, get_output

plant_outputs(sim) = series(sim, reads(h = get_output("vehicle/plant", :h), θ = get_output("vehicle/plant", :θ),
                                       V = get_output("vehicle/plant", :V), q = get_output("vehicle/plant", :q)))
original, again = plant_outputs(flight), plant_outputs(replayed)

(stop = termination(replayed).t == termination(flight).t,
 times = again.t == original.t, outputs = again.columns == original.columns)
```

The instant of the stop, the times of the log and four logged outputs of the
aircraft are identical over the whole flight.

## A second approach

A [checkpoint](@ref g-checkpoint) is the whole state of a simulation at the
top of a frame, every state, store and mode of the tree, with the run's
counters. [`restore!`](@ref) puts it back into a simulation of the same model
under the same deployment and opens a run from it, as `init!` opens one from a
condition. A checkpoint also prints at length, so the block reads two of its
fields.

```@example replay
(t = descent_top.state.t, frame = descent_top.frame)
```

The checkpoint stands at 60 s, the top of frame 24 000. Restore it into a
fresh simulation and descend at 2 m/s.

```@example replay
import Redstone: restore!

second = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
restore!(second, descent_top)
descend!(second; sink_rate = 2.0)
second
```

The second approach touches down at 559.97 s, on the same request. The log of
the restored run begins at the checkpoint.

```@example replay
using CairoMakie

steeper = plant_outputs(second)
fig = Figure()
ax = Axis(fig[1, 1]; ylabel = "h (m)", xlabel = "t (s)")
lines!(ax, original.t, original.h; color = :darkorange)
lines!(ax, steeper.t, steeper.h; color = :black, linestyle = :dash)
fig
```

The second approach, dashed in black, leaves the first at the top of the
descent and reaches the ground about 167 s earlier.

```@example replay
restore!(second, descent_top)
descend!(second)
termination(second).t == termination(flight).t
```

A checkpoint can be restored any number of times. Restored again and flown at
the first sink rate, the approach ends at the first flight's instant, to the
bit. A checkpoint fits only the model and the deployment it was taken on, and
`restore!` refuses any other.

## Where the flight ends

The tutorial's flight ends here, on the ground. The two records of this
chapter belong to every simulation and not to this model. The trace serves a
run that must be reproduced, and a checkpoint a run that must branch.
