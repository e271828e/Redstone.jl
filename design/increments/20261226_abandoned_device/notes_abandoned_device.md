# An abandoned device's hold on later runs: the notes

The rulings come from a design discussion with the user on 2026-12-26. They cover
two changes, in this order. The first renames `should_abort` and turns it on by
default. The second deals with a device task that outlives the `join_timeout`.

## State, 2026-12-26

- Every ruling below is the user's. Nothing is left open in the design.
- Change 1 is built, as D-569 and D-570. Its mutants are `mutants_required.py`.
- Change 2 follows it. Not started.
- The code was read at `1a6526fb`.

## What the code does today

An abandoned task keeps the handle, the writer and the device object that the next
run's task uses. The audit's F-03 found that it can stage into a later run and stop
it. Two more consequences were found here, with `probes/revived_task.jl`.

- `running` reads a flag of the whole simulation, which the next `run!` turns back.
  The old task's loop therefore goes on in the new run, beside the new task. In the
  probe it made 3 passes there. Two tasks then share one handle, whose reads rewrite
  its one snapshot. That race is read from the code and was not reproduced.
- The old task's `shutdown!` works on the device object, never through the handle. In
  the probe it closed the connection that run 2 had opened. Run 2 went on and ended
  with `EndTimeReached`.

A third defect needs no abandoned task. The wrapper of a `should_abort` device
requests its stop on every exit, an ordinary one at the run's end included. A door
or a `run!` clears the stop word, but a replay's halt leaves the simulation
`initialized` and `step!` clears nothing. In `probes/departure_after_replay.jl` a
device that never calls `stop!` leaves at the halt. The `step!(frames = 3)` that
follows then advances 0 frames and ends the run with
`ControlRequestedStop("device 1 (Watcher)")`.

## Change 1: `required`

- **`should_abort` becomes `required`, `true` by default.** The flag inside
  `DeviceCrash` takes the name too. `should_abort` named a mechanism, and nothing
  aborts. A clear flag may only mean that nobody thought about it. A device wrongly
  required costs a visible stop and one keyword. One wrongly optional can cost a
  batch of useless runs. This overturns a rejection of D-138, which held that a dead
  peripheral kills a session. The run ends `stopped`, with its log and trace, and
  `checkpoint` then `restore!` continues it.
- **All three departures stop the run**: a crash, a failed `init!` and the loop's
  return. Counting failures alone would leave a loop that returns early by mistake
  as a quiet loss. A one-shot device says `required = false`.
- **Replay has no exception.** A required device that is missing stops a replay too.
- **A departure is a termination source of its own**, `DeviceDeparted(device, how)`,
  with `how` one of `:returned`, `:crashed` and `:init_failed`. `stop!(handle)` stays
  a `ControlRequestedStop`, and the first of the two wins. D-203 refused a fifth
  source for Ctrl-C, which is still a requested stop. Nobody requests a departure.
  The cause of a crash stays in `DeviceCrash` alone.
- **The stop word holds the source itself** in place of the issuer.
- **The run's end, after the joins, clears a `DeviceDeparted` from the stop word.**
  That is the cure of the third defect. A `stop!` from the calling code stays, since
  it is documented to end the next `step!`.

A test beside a device whose `loop` returns or throws mid-run attaches it with
`required = false`. Without it the run may still pass, since the departure races the
run's end. Such a site shows on one thread, or by what the device's loop does.

## Change 2: the abandoned device

- **`run!` leaves out a device whose old task is alive.** It calls no `init!` and
  spawns no task for it, and reports it by name. A required device then stops the run
  before its first frame, as a failed `init!` does. The other devices are still
  initialized and shut down.
- **The handle is revoked while the old task lives.** The handle refers to the
  abandoned task, and each call asks whether that task is done. Nothing has to be
  reset. While revoked:
  - `running` returns `false`;
  - `wait_next_snapshot` returns at once;
  - `stage!`, `report!` and `stop!` throw `DeviceContractMismatch`;
  - `latest` and `gather` work as before.
- **A revoked task's exit records no departure.** Its run is over. A Ctrl-C that
  lands in it still stops the current run, since it is the operator's.
- **`detach!` follows the same rule, for good.** It takes `stop!` from the handle
  and turns `running` to `false`, which amends D-244 and the docstring's promise. A
  handle can affect a run only if its device is part of the simulation and has no old
  task alive.
- **The old task is remembered by device instance**, past a `detach!`. A handle that
  `attach!` makes for the same instance starts revoked until that task ends.
- **A kind of its own reports the absence, `DeviceUnavailable`**, logged before the
  first frame. It says that the old task is alive and may hold its hardware, and
  either that the inputs keep their starting values or that the run stops. The
  termination source of a required device is `DeviceDeparted` with
  `how = :unavailable`.

It owes the corrections of §11.1, §11.6 and §12.4 where they say that no task
outlives a run and that `shutdown!` has released every resource.

### Rejected

- *Refuse the run while the old task lives:* a device hung for good blocks the
  simulation, and a replay's halt leaves it `initialized`, where `detach!` is
  refused. It also ignores the answer that `required` already gives. The user weighed
  it closely, since a clear flag read as consent was risky. The new default settles
  that.
- *Refuse only for a required device:* the flag would then mean another thing than
  for a failed `init!`, and the `detach!` trap returns.
- *A handle for each run:* it separates the two tasks' authority and leaves them the
  same device object. `attach!` would no longer return the handle `loop` receives.
- *A flag set at the timeout and cleared by a later `run!`:* it needs a reset that
  the task's own state makes unnecessary.
- *`stop!` as a silent no-op on a revoked handle:* the calling code may hold the
  handle as its stop button.
- *`attach!` refuses the instance:* the old task may end before `run!`.
- *Report the absence as `DeviceCrash`:* nothing threw, so its cause would be made
  up, and the status would count a crash of a device never started.

### Limits, to document

- The framework knows only the task it spawned. A task that a device's own `loop`
  leaves running can still reach a later run, after a clean join too.
- The same instance attached to a second simulation is not caught.
- Two immutable devices with equal fields are one device, so a new one counts as the
  old one.
- A fresh instance may find the port still held. Its `init!` then fails as any other.
