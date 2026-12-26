# An abandoned device's hold on later runs: the notes

The rulings come from a design discussion with the user on 2026-12-26. They cover
two changes, in this order. The first renames `should_abort` and turns it on by
default. The second deals with a device task that outlives the `join_timeout`.

## State, 2026-12-26, at the handover

- Every ruling under "Change 1" and "Change 2" is the user's. Nothing is left open
  in the design.
- **Change 1 is on master as `01cc6345`, not pushed.** It is D-569 and D-570. The cold
  review is in, and none of its findings is fixed. They are the next step, below.
- **Change 2 is not started.** The user has settled its design and has not been asked
  for the go-ahead since. Their last word is "Before change 2, I think a handover would
  be a good idea."
- No push is approved. Master is ahead of origin by more than this work, since the
  frame removal's notes commit there too.
- The code was read at `1a6526fb`, before change 1.

## Next: the review's findings on change 1

The reviewer read `01cc6345` cold. The line numbers are that commit's. The views are the
coordinator's, taken from the report and not tested. The fixes land as one commit, "Fix
the required device's review findings", with the full suite before it, and a fresh agent
gives the closing check.

1. **A `stop!` issued in a replay's tail is lost if a required device left first**
   (`src/devices.jl:636`, `src/control.jl:188`, `src/sim.jl:1296`). The departure holds
   the stop word, the `stop!` loses the compare-and-swap, and the run's end then clears
   the word. `probes/lost_stop.jl` shows it. It breaks D-570's own "a requested stop
   stays", so it is a defect and needs no ruling.
   - The reviewer's fix is to write no departure once `stopped` is set, with
     `_drop_departure!` kept. A small window stays. The reviewer tried it in a copy,
     and `devices trace lifecycle roster` passed.
   - A view that closes the window: the wrapper checks `stopped` and writes under the
     lock on `wake`, as `_report_failure!` does, and `_finish!` sets `stopped` and
     clears a departure under the same lock. The run's source is read before the tail,
     so the record loses nothing. The init bracket writes ahead of `stopped = false`
     and must not check it. `_drop_departure!` at the run's end then goes. Not built.
   - §12.1's "a required one writes the word then too" and D-570's third bullet and
     Rationale change with it. The test needs two devices.
2. **Three `Pad`s are still required beside runs they can stop**: `test_roster.jl:146`,
   `test_devices.jl:2026` and `test_devices.jl:1326`. The first two missed 1 run in 5000
   (`probes/test_site_races.jl`, which takes a checkout's path). They need
   `required = false`. "Such a site shows on one thread", under "Change 1" below, is
   wrong for them and is to be corrected.
3. **Sentences the change made false.** All accepted.
   - `flight_case_studies.md:346` and `:362`, a joystick attached with no keyword whose
     run goes on; `inbound_periphery_walkthrough.md:107`.
   - `src/diagnostics.jl:1859`, the `UnboundedRun` message, which leaves out a required
     device. `test_diagnostics.jl` pins the text.
   - The spec: `:10707` and `:10725`, the stop and "its issuer"; `:11019` and `:11037`,
     what starts a shutdown; `:12087`, what ends a replaying run early; `:13234`, "a
     pending control stop"; `:9221` and the glossary at `:18881`, orphaned claims, which
     need "where the device is not required".
4. **Four behaviours have no test**, and `mutants_review.py` holds the mutants that
   survive: a required device's departure and its failed `init!` in a replay, a
   departure that ends a paused run, and `run!` clearing an earlier `stop!`. The code is
   right in the first three (`probes/departure_paths.jl`). A fifth survivor,
   `interrupt_names_itself`, is older and worth a test if one is cheap.
5. **Wording.** `src/devices.jl:87` and `:173`, "goes on without any other", is
   ambiguous; `src/sim.jl:1883` is a double negative; the header at `src/control.jl:3`
   wants wrapping; `# Design:` tags lack D-569 or D-570 on `TerminationSource`, `run!`,
   `init!`, `loop` and `_wrap`; D-567 wants an annotation.
6. **An abandoned required device that leaves late still ends a later `step!`.** Change 2
   covers it. The fix of 1 already does for `step!`, not for a later `run!`.

The reviewer found the rest sound: the masked clearing, `how` on each path, the init
bracket, and 0 bytes a frame.

## What was run, and what was not

- The gate passed on `01cc6345`, 14576 assertions under each of its two sets of flags, on
  Julia 1.13.5. The floor is 1.13, and juliaup holds no older patch.
- So did the examples, the docs build and the battery. `mutants_required.py` caught all
  of its ten, and `mutants_review.py` 7 of 12.
- The comparison of `design/tools/bench` was not run.
- The gate has to pass again on the tip to be pushed, once the findings are fixed.

## Decisions the user has not seen

- Change 1 was built in a worktree, against the light path's rule, because two other
  sessions share the checkout. It landed by a fast-forward.
- The termination sources moved from `sim.jl` to `control.jl`, since the stop word holds
  one.
- Change 2 was called a light path to the user. It adds a read to `stage!`, so whoever
  builds it checks that against the light path's last rule and "Performance" in
  `code_rules.md`.

## Traps and neighbours

- The sessions `frame-removal-opus-2` and `first-step-estimation-opus` commit to master
  in the same checkout. Stage explicit paths, and never touch the frame removal's files.
  Nothing was promised to either.
- At the handover the first of them had `design/pending.md` uncommitted, moving the
  abandoned device's bullet below the first-step estimate. This session did not ask for
  that move. Read the order there, and ask the user if it is in doubt. The bullet does
  not say yet that the review's findings are open.
- A commit that touches the spec or the log runs a hook that builds PDFs for about a
  minute, in a worktree too.
- D-569 and D-570 are the last log entries. The frame removal will take numbers too.

## Scratch

- The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/required_devices`, branch
  `required-devices`, stands clean at `01cc6345`. It can take the fixes, after a
  fast-forward to master, and goes when change 1 closes.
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
