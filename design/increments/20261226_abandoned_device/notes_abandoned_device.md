# An abandoned device's hold on later runs: the notes

The rulings come from a design discussion with the user on 2026-12-26. They cover
two changes, in this order. The first renames `should_abort` and turns it on by
default. The second deals with a device task that outlives the `join_timeout`.

## State, 2026-12-26

- Every ruling under "Change 1" and "Change 2" is the user's. Nothing is left open
  in the design.
- **Change 1 is on master as `01cc6345`**, D-569 and D-570. The cold review's findings
  are fixed in `f1a4ff4a`. The closing check found no defect in the code, and its five
  small findings are fixed too.
- **Change 2 is on master as `65c0ae9f`**, D-571, on the light path. The cold review found
  the mechanism sound, and its findings are fixed in `ee0c1f0b`, whose closing check
  passed. One was older than the change. A join
  with under 1 ms left threw out of the tail, and the device was not held. The frame's
  removal and the first-step estimate wait for it. `frame-removal-opus-2` asks for a
  message once the last commit to `sim.jl`, `control.jl` and `devices.jl` is in.
- No push is approved. Master is ahead of origin by more than this work.
- "What the code does today" was read at `1a6526fb`, before change 1.

## The review's findings on change 1

- **A `stop!` issued at a replay's halt was lost behind a required device's departure**
  (`probes/lost_stop.jl`). A departure now enters the word only while `stopped` is false,
  under the lock on `wake`, and `_finish!` sets `stopped` and clears a departure under the
  same lock. The init bracket writes ahead of `stopped = false` and does not check it.
  Rejected: the check without the lock, with the clearing kept after the joins. It leaves
  a second gap, between the check and the write.
- **A gap remains, accepted by the user.** It runs from the loop's last read of the word
  to `_finish!`. A `stop!` is lost there only at a replay's halt, only behind a departure
  that is not a reaction to the halt, and only for a `step!` that follows. That `step!`
  then advances. `_finish!` could hand back the departure it clears, and the halting
  replay would end `stopped`. It is not worth its way out through `_tail!`.
- **An abandoned required device that leaves late no longer ends a later `step!`.** It
  still ends a later `run!`, which change 2 covers.
- The mutants of the fix are `mutants_fixes.py`. The three that edited the old clearing
  left the other sets. Every mutant of the three sets is caught.

## What was run, and what was not

- The gate passed on `01cc6345`, 14576 assertions under each of its two sets of flags, on
  Julia 1.13.5. The floor is 1.13, and juliaup holds no older patch.
- So did the examples, the docs build and the battery. `mutants_required.py` caught all
  of its ten, and `mutants_review.py` 7 of 12.
- The gate passed on `f1a4ff4a` too, 14597 assertions under each set of flags, with the
  examples, the docs build and the battery.
- For change 2 the comparison of `design/tools/bench` ran `first_run` and `frame`, the
  latter twice. The first run did not change. The `aircraft` row took 14 to 18 ns a frame
  more, about 2.5%, marked both times. Master with the new kind alone took 15 ns more, so
  the kind's counter is the cause. No other mark stood in both. A `stage!` takes
  about 1.5 ns more. The user accepted both, and the light path with them. `lateness` was
  not run.
- The gate passed on `65c0ae9f`, 14639 assertions under each set of flags.
- `mutants_abandoned.py` holds change 2's 18 mutants, all caught.
- The gate has to pass again on the tip to be pushed.

## Decisions the user has not seen

- Change 1 was built in a worktree, against the light path's rule, because two other
  sessions share the checkout. It landed by a fast-forward.
- The termination sources moved from `sim.jl` to `control.jl`, since the stop word holds
  one.
- `_request_departure!` takes the handle and lives in `devices.jl`. It asks for an old
  task inside the lock, after `stopped`, so one paused between runs cannot slip a
  departure in.
- A late throw of an old task whose device overrides `unblock!` counts as shutdown, not
  as a crash, in a later run too.

## Traps and neighbours

- The sessions `frame-removal-opus-2` and `first-step-estimation-opus` commit to master
  in the same checkout. Stage explicit paths, and never touch the frame removal's files.
  Nothing was promised to either.
- A commit that touches the spec or the log runs a hook that builds PDFs for about a
  minute, in a worktree too.
- D-571 is the last log entry. The frame removal will take numbers too.

## Scratch

- The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/required_devices`, branch
  `required-devices`, is where change 2 is built. It goes when that closes.
- `/private/tmp/claude-501/s/794583818319/scratchpad` holds logs and two copies of the
  tree. Nothing there is needed.
- `tutorial_baseline`, `streamline-handover` and the `tutorial_*` logs beside the
  worktree belong to other work.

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
- **A departure enters the stop word only while the run has not stopped, and the run
  clears it as it sets the stopped status.** That is the cure of the third defect. A `stop!` from the calling code stays, since
  it is documented to end the next `step!`.

A test beside a device whose `loop` returns or throws mid-run attaches it with
`required = false`. Without it the run may still pass, since the departure races the
run's end. One thread does not show every such site. Two missed 1 run in 5000
(`probes/test_site_races.jl`), so a site is found by what the device's loop does.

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
- A call of the old task can pass the handle's check just before the abandonment and write
  after it. The review reproduced it with a loop that never checks `running`. After a
  replay's halt a `stage!` reached the `step!` that followed in 6 of 4000 tries, and the
  `run!` in 21 of 8000. A `report!` reached the next run's account in 3 of 3000. `stop!`
  has the same shape and was not reproduced. A door empties the staging cell, so a stage
  leaks only where none comes between. The user accepted this limit.
- An old loop that stages before it checks `running` takes the refusal, and an escape is
  logged as `DeviceCrash`. The user kept that. To log nothing would hide a loop that never
  checks `running`.
