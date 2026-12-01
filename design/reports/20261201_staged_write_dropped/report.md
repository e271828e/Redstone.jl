# The staged write that is dropped without a word, 2026-12-01

While it wrote the code of the tutorial's chapter 9, an agent staged an enum
instance of another module on a run, and the write was dropped with nothing
shown, section 3 of
`../../increments/20261201_tutorial_tracker/notes_tutorial_tracker.md`. The
user asked for an investigation, and a top-tier agent ran it for the
coordinating session. This is its report, as it handed it back, with the
paths turned to this folder. The coordinator verified none of its figures.

The agent worked on a scratch worktree at `9b33047a` plus the increment's
model patch, on Julia 1.13.3 with every run under `--startup-file=no`. It
committed nothing. Its probes, their outputs, the patches and its notes are
in `probes/` beside this file. The logs the report cites were not kept.

## 1. Verdict

The code does what the spec prescribes, so the dropped write is no fault of the code. It is a gap in the design: the rule was reasoned for device tasks and leaves a script's author with no signal at the call, in the log or on the display. One fault of the code sits beside it: `run!` zeroes the diagnostic account of the run it continues, which erases the only record in the tutorial's own script shape.

## 2. The mechanism

The path of `stage!(sim, "mode" => CASCADE)` with a foreign enum instance, step by step:

1. `stage!(sim::Simulation, writes::Pair...)` (`src/sim.jl:2652`) hands the pairs to the staging shim `_normalize` (`src/dataplane.jl:421`) with the harness writer and the harness writer's diagnostic cell.
2. `_normalize` finds the position of `:mode` in the writer's faces. It then runs `convert(writer.types[i], value)` inside a `try`.
3. `convert(RedstoneExamples.FlightMode, CASCADE::Main.FlightMode)` throws a `MethodError`. Two `@enum`s with the same names are unrelated types.
4. The `catch` arm calls `report_cell!(cell, EntryTypeMismatch(:mode, CASCADE, RedstoneExamples.FlightMode))` and goes on to the next entry. The mask position stays clear.
5. No entry survived, so `_normalize` returns `nothing`, and `stage!` skips `stage_batch!`. The staging cell stays empty. `stage!` returns `nothing`. **The write stops here.** No tick ever had anything to read.
6. The occurrence waits in `sim.plane.harness_diag`. At the next frame top `drain!` folds it into the loop's account for the harness writer (`_fold!`, `src/sim.jl:2708`).
7. The first snapshot published after that drain carries the value in its status, under the writer `harness`, in `recent`. Every later snapshot carries the count in `totals`.

The record exists. A user reads it at `latest(sim).status`, whose REPL form prints:

```
harness:
  EntryTypeMismatch: 1 occurrence
    EntryTypeMismatch: `mode` is declared RedstoneExamples.FlightMode, and CASCADE does not convert — the entry is discarded at staging (§11.4)
```

The simulation's display says `warnings: none` because that line prints `warnings(sim)`, and `warnings(sim)` is the build's list followed by the deployment's (`src/model.jl:1021`, `src/show.jl:573`). Runtime warnings never join that list, by rule. Nothing is sent to the logger either: a `SimpleLogger` at `Debug` over the whole script captured the empty string.

The condition path runs the same conversion. `_resolve_entries` calls `_convert`, which is `convert` in a `try` (`src/conditions.jl:598`). What differs is the fate of a failure: the condition collects a `ConditionResolution` and throws it; the shim records and continues.

### The second finding: `run!` zeroes the account

`_run_body!` calls `_reset_accounts!` as every `run!` starts (`src/sim.jl:1657`). Every door (`init!`, `overlay!`, `restore!`, `replay!`) already resets the accounts through `_reset_periphery!`. From `stopped` nothing advances until a door (§12.6). So a `run!` follows either a door, where the reset is redundant, or one or more `step!` calls of the same run, where it destroys the totals.

The tutorial's scripts have exactly that shape: `step!`, `stage!`, `step!`, `stage!`, …, `run!`. A rejection folded during a `step!` reads 1 in `totals` until `run!` starts and 0 from then on. The terminal status says `no occurrences`. One logged snapshot holds the value, the ones up to the `run!` hold the count, and under `log_every = 4` no logged snapshot holds the value.

The other agent's probe did not show this because it staged right before `run!`, so the fold fell after the reset.

## 3. The spec's position

**The drop and the record are prescribed.**

- §11.4, "Diagnostic sites": every check runs in `stage!`'s normalization on the writer's own task, and "a value that cannot convert to its root input's declared type is discarded with `EntryTypeMismatch`".
- §11.8, "Writers and readers": whichever task stages writes the three staging kinds, on a device's task or through the harness writer. "The harness writer's diagnostic cell is written from whichever task stages".
- §13.2, "Where warnings live": a warning raised while mutating state lives in that state's status. `EntryTypeMismatch` is "rejected at staging for every writer".
- §9.2, "Warnings": `warnings(x)` on a `Simulation` is the concatenation of its artifacts' lists, and "warnings raised while mutating state stay in that state's status record, never here". So `warnings: none` is the prescribed line. §12.6 lists the display's lines, and the status is not among them.
- Appendix C: `EntryTypeMismatch`, `OutOfClaimEntry` and `ClaimedFaceEntry` are "Warning · runtime · rate-limited".
- The docstring of `stage!` says the findings go "to the harness writer's diagnostic cell, not to the caller".
- `code_rules.md` already lists the trap under tests: "`stage!` reports a misspelled face to the harness writer's diagnostic cell, never to the caller". Its section says each trap was hit more than once while building.

**The log entries.**

- D-044 and D-104 put every check at staging, "else discard + warn".
- D-105 splits a device's failures into bad datum, tolerated and reported, and bug, which propagates. It adds `EntryTypeMismatch` "checked at staging for every writer". Its rejected "tolerate-everything" reads: "hides bugs as 'device attached, nothing happens'".
- D-200 gives the harness writer its own cell. It rejects "a synchronous warning at staging, outside the channel" as unbounded under a flooding stager, invisible to status readers, and a second presentation path.
- D-250 places warnings by the artifact criterion and defines `warnings(sim)`.
- D-192 calls a `ClaimedFaceEntry` in a GUI session "informative, not broken".
- D-476 fixes the display's lines.

**What the log does not weigh.** No entry considers a refusal thrown at the harness writer's caller. D-200 rejected a warning beside the channel, not a throw. The harness writer's callers today are scripts, tests and the REPL: D-174 made the GUI an ordinary device. So the reasoning that fits a device task, which has no caller and dies for the run if it throws, was carried over to a caller who is the author and stands at the faulty line.

**The account reset is not prescribed.** §11.8 says `totals` counts "since the run began" and is "monotone across logged snapshots". §12.6 says a `run!` after `step!` continues the same run. `code_map.md` line 301 records the code's rule ("at each door and as `run!` or `replay!` starts"), so the deviation is written down, but as if it conformed. The call dates from increment 14.

**The glossary terms.** "Bad datum" is §11.6's device-side class and does not cover a script's write. "Diagnostic cell" is where the record goes. "Harness cell" is the harness writer's staging cell, which this write never reaches.

## 4. The reach

One rule covers every row: both paths call `convert` and catch. What converts is accepted on both paths, lossy or not. What throws is refused by the condition and dropped by `stage!`. The model is one root primitive `Sink` with a face per type (`p02_reach.jl`). "Recorded" means in the writer's diagnostic cell, then the status. The last column is the prototype of section 7.

| Mismatch | Condition in `init!` | Staged today | Staged, prototype |
|---|---|---|---|
| foreign enum for an enum | refused, `ConditionResolution` | dropped, `EntryTypeMismatch` recorded | refused at the call |
| `Int` or `Symbol` for an enum | refused | dropped, recorded | refused |
| `Float64` `1.0` for a `Bool` | accepted, `true` | applied, `true` | same |
| `Float64` `0.5` for a `Bool` | refused | dropped, recorded | refused |
| `Int` `1` for a `Bool` | accepted | applied | same |
| `Int` `2` for a `Bool` | refused | dropped, recorded | refused |
| `Int` `2` for a `Float64` | accepted, `2.0` | applied, `2.0` | same |
| `Bool` for a `Float64` | accepted, `1.0` | applied, `1.0` | same |
| `String` or `nothing` for a `Float64` | refused | dropped, recorded | refused |
| `NaN` for a `Float64` | accepted | applied | same |
| loss, `2^53+1` for a `Float64` | accepted, `9.007199254740992e15` | applied, same value | same |
| loss, `2.5` for an `Int` | refused | dropped, recorded | refused |
| `2.0` for an `Int` | accepted, `2` | applied, `2` | same |
| loss, `0.1` for a `Float32` | accepted, `0.1f0` | applied, `0.1f0` | same |
| overflow, `1e40` for a `Float32` | accepted, `Inf32` | applied, `Inf32` | same |
| `Vector` of length 2 for an `SVector{3}` | refused | dropped, recorded | refused |
| `Vector` or `Tuple` of length 3 for an `SVector{3}` | accepted | applied | same |
| scalar for an `SVector{3}` | refused | dropped, recorded | refused |
| `NamedTuple` in another field order | refused | dropped, recorded | refused |
| `NamedTuple` of `Int`s for `Float64` fields | accepted | applied | same |
| `NamedTuple` with a field missing | refused | dropped, recorded | refused |
| unknown face | refused, the faces listed | dropped, `OutOfClaimEntry` recorded | refused, the faces listed |
| key `1` in place of a name | no such form | dropped, `OutOfClaimEntry` | refused |
| not a `Pair` (`stage!(sim, "gain", 3.0)`) | no such form | `MethodError` at the call | same |
| one bad entry in a batch of three | the whole condition refused | the bad one dropped, the two others applied | the whole call refused |
| face a rostered device claims | not applicable | dropped, `ClaimedFaceEntry` recorded | same as today |
| staged from a device's task: foreign enum | not applicable | dropped, `EntryTypeMismatch` in the device's record | same as today |
| staged from a device's task: face outside its claim | not applicable | dropped, `OutOfClaimEntry` in the device's record | same as today |
| valid write staged before a door | not applicable | dropped, no record anywhere (§12.6, prescribed) | same as today |
| bad write staged after the run ended, no advance after | not applicable | recorded in the cell, read by nobody; the next run's status shows it | refused |

Three notes on the table.

- The silent lossy conversions are Julia's `convert`, the same on both paths. They are outside this finding.
- An unknown face is the likelier slip in practice. It has the same fate as the foreign enum.
- A valid write staged before `init!` vanishes with no record at all. The spec prescribes it and a test pins it. It is a neighbour of this finding, and the investigation proposes nothing for it.

## 5. The evidence

Outputs of `p01`, `p02` and `p03` come from the unpatched source. The worktree now holds the prototype, so a rerun there differs.

- `p01_trace_foreign.jl`, on the chapter 9 model. `convert` throws the `MethodError`. `stage!` returns `nothing`. The staging cell reads `nothing`. The harness diagnostic cell holds `EntryTypeMismatch(:mode, CASCADE, RedstoneExamples.FlightMode)`. The status reads "no occurrences" before the next frame top and "1 occurrence" one frame on. After `run!` to 2 s the root input reads `MANUAL`, the latch reads `MANUAL`, `warnings(sim)` is empty, the termination record's residue is empty, and the status reads "no occurrences" again.
- `p02_reach.jl`, the table's rows, 26 cases through both paths, plus the key forms and the mixed batch (`gain 4.0, count 7, mode OFF`, one `EntryTypeMismatch`).
- `p03_device_and_visibility.jl`, seven blocks on the minimal model.
  - A. A device stages from its task: `mode` reads `OFF`, `gain` reads `5.0`, the device's record holds `type_mismatch 1 out_of_claim 1`, the harness record nothing. The display ends on `warnings: none` while the status holds 3 occurrences, one of them the loop's `DebtReanchor`.
  - B. `init!`, bad `stage!`, `run!`: terminal total 1, `recent` in frame 1.
  - C. `step!`, bad `stage!`, `run!`: terminal total 1, `recent` in frame 11.
  - D. `step!`, bad `stage!`, `step!`, good `stage!`, `step!`, `run!`: total 1 after each `step!`, 0 after `run!`. Per logged frame: `10:0 11:1 20:1 30:1 31:0 50:0`. `recent` in frame 11 alone.
  - E. D under `log_every = 4`: logged frames with a nonzero total are 12, 16 and 20; none holds `recent`.
  - F. Bad `stage!` after the run ended: the cell holds 1 occurrence and the status none; after `init!` and `run!` the new run's total is 1.
  - G. Logger output over the whole of D: `""`.
- `red_tests.log`: the three test edits against the unpatched source. `dataplane` 1 failure and 1 error, `diagnostics` 2 failures, the second evaluating `issorted([0, 1, 1, 0, 0, 0])`. `roster` green, 75 of 75.
- `green_cure1_subset.log`: the harness refusal alone. `dataplane` 48 of 48, `roster` 75 of 75, the two account failures still red.
- `gate_both_cures.log`: the gate under the sandbox flags with both cures and the test edits. 11300 of 11300, 10 min 44 s, exit 0.
- `examples_both_cures.log`: the examples runner. Longitudinal 315 of 315, exit 0.
- `p04_after_cure.jl`, patched tree, chapter 9 model. `stage!(sim, "mode" => CASCADE, "h_reff" => 1050.0)` throws:

```
DiagnosticError: 2 diagnostics
  ArgumentInvalid: `stage!` writes root input `mode`, which takes RedstoneExamples.FlightMode, and the value is CASCADE::FlightMode, which does not convert — nothing of the call is staged (§11.4)
  ArgumentInvalid: `stage!` writes root inputs, and `h_reff` is none — the root's inputs are `h_ref`, `V_ref`, `δe_pilot`, `δt_pilot`, `mode`; nothing of the call is staged (§11.4)
```

  The model's own `CASCADE` then latches, and the status reads "no occurrences".
- `p05_cost_and_tasks.jl`, patched tree.
  - A two-entry harness `stage!` took 689 ns on the old path and 977 ns with the refusal pass. The gate was loading the machine, so the figures are rough.
  - A refusal on a spawned task stays in the task until someone waits on it.
  - A claimed face beside a misspelled one: the call throws and the cell holds nothing. A claimed face alone: the call returns and the cell holds `ClaimedFaceEntry`.
  - A valid write staged before `init!` reads back `0.0`, with an all-zero harness record.

## 6. The severity

**What a user loses.** The scenario they scripted. The run completes, the lifecycle reads `stopped`, the display reads `warnings: none`, and the data is plausible. On the chapter 9 page a dropped `mode` write leaves the whole flight in `MANUAL`. A dropped `h_ref` write, from a misspelled face, leaves the reference where it was, and the aircraft flies level through what the author believes is a climb.

**How long before they notice.** Nothing ever tells them. They notice only if they do one of two things.

- Read the affected input back from the log, for instance `series(sim, reads(m = get_input_face(:mode)))`. A reader checking the outcome, not the input, sees a controller that "does not respond" and looks for the cause in the model.
- Read `latest(sim).status`. Neither a tutorial page nor the display points there. In the tutorial's script shape the account reset has already cleared it, so the terminal status reads `no occurrences`. The value then survives in one logged snapshot and the count in the snapshots up to the `run!`.

**How likely.** The mistakes are ordinary: a misspelled face, an enum redeclared in a script, a `Symbol` or an `Int` for an enum, a vector of the wrong length, a non-integer for an `Int`. The project's own rules record the misspelled face as a trap hit more than once. Chapter 9's page invites the foreign enum by declaring its own.

**Bounds.** No state is corrupted, no trajectory is wrong for the inputs actually applied, and replay stays exact, since the trace records what was drained. The loss is the author's intent, silently. A device's write has the same fate, but a device's record sits beside a live heartbeat in a front end's status panel, which is the reader the design had in mind.

## 7. The options

**A. Leave the framework, teach the reading.** The page and the docstring say to read `latest(sim).status` after a staged scenario. Cost: prose alone. Today's models and scripts are untouched. The trap stays, and the reading fails in the tutorial's script shape unless option S lands.

**S. Stop `run!` from zeroing the account of the run it continues.** One line removed from `_run_body!`, and a comment. It brings the code to §11.8 as written, so it needs no ruling. It obliges an edit to `code_map.md` line 301. It changes no model and no script. A status read after `step!` then `run!` gains the occurrences it lost. This is a fix on its own merits, whatever is decided on the rest.

**B. Print the status on the simulation's display.** One line under the devices, the latest status's one-line counts, as the deployment prints in its one-line form. It serves every runtime kind: block A of `p03` shows a `DebtReanchor` under `warnings: none`. Cost: `show.jl`, a sentence in §12.6, an annotation on D-476, `test_show.jl`, and the regenerated output of every tutorial page that displays a simulation. Behaviour is untouched. It helps only a user who displays the simulation, after the run, and it needs S to be true. Not prototyped.

**C. Log a summary as each advance returns.** `run!` and `step!` would log one line per writer and kind for what the account gained, as the tail residue is logged today. D-200's objections to a warning at staging do not reach it: it is bounded per call, and the record stays in the status. Cost: `sim.jl`, a sentence in §11.8 and §13.2, a log entry, tests. A script that steps in a loop and stages a bad value on every pass would print on every pass. Scripts keep running, with the warning in their output. Not prototyped.

**D. The harness writer refuses, at its caller, a write no run of the build could apply.** A face that names no root input, and a value that does not convert to its root input's type, are facts of the build. They are the two checks §14.3 runs on a condition's `u` entry. `stage!(sim, …)` collects them and throws, and stages nothing of the call. Everything else stays: a claimed face is a fact of the roster and stays a recorded `ClaimedFaceEntry`, and a device's findings stay in its cell, since a device task has no caller and a throw there is a `DeviceCrash` for the run.

- The kind. A warning never throws (`severity` is a property of the kind), so the refusal cannot carry `EntryTypeMismatch`. The prototype uses `ArgumentInvalid`, the existing kind for a refused argument, with `call = :stage!` and the reasons `:no_root_input` and `:unconvertible`. That kind already holds the precedent: `live!`'s `:not_replaying` says "a silent no-op would let a caller believe one was attached".
- Cost in code. A helper `_refuse_writes` in `dataplane.jl`, one call in `stage!`, two message arms, the docstring, and `_normalize`'s harness arm for an unclaimed unknown face removed as unreachable. The harness path converts each value twice.
- Cost in records. §11.4 "Diagnostic sites", §11.8 "Writers and readers", §13.2's bullet, Appendix B's synopsis, Appendix C's rows for `ArgumentInvalid`, `OutOfClaimEntry` and `EntryTypeMismatch`; a log entry that amends D-200 and D-105; `code_map.md`'s `dataplane.jl` entry; the test caveat in `code_rules.md`, which then states the opposite; two rendering rows in `test_diagnostics.jl`, which the prototype does not add.
- Cost in tests. One testset of `test_dataplane.jl` asserted the old record and is rewritten. `test_roster.jl` gains the device's `EntryTypeMismatch` through the real shim, which nothing tested. No other test of the gate moved.
- Effect on what runs today. Models: none. A script whose writes are valid: none. A script that stages a misspelled face or an unconvertible value runs to its end today with that write missing; it would stop at that line with the message. A batch with one such entry would no longer apply its other entries. A script that counts on the discard, staging a face only some models have, would need a guard. The repository holds none outside the rewritten testset, and RedstoneInspector.jl's `src/` and `test/` hold no `stage!(` call (read-only search).
- Limit. A refusal on a spawned task stays in that task until it is waited on. That is Julia's rule for any exception, and the calling-task case, which is every script in the tutorial, is cured.

**E. D extended to a claimed face.** One rule for the harness writer, all three kinds thrown. It contradicts D-192, which holds that a `stage!` in a GUI session is "informative, not broken", and a script written for a headless session would stop when a greedy front end is attached. The attach's renormalization of a pending batch has no caller to throw to, so `ClaimedFaceEntry` would keep its cell anyway.

**F. A `strict` keyword on `stage!`.** Rejected here: it is an option nobody asked for, and the default would decide the matter anyway.

### Recommendation

**D, with S beside it as a separate fix, and B as a later companion worth a look.**

- D puts the same mistake by the same author on the same task under the same fate on both write paths. It reuses the refusal kind and the collect-then-throw carrier the services already use, and it leaves the device doctrine of D-105 and the channel of D-200 whole for the writers they were reasoned for.
- S is owed regardless. Without it the status under-reports in the script shape the tutorial teaches, for every kind and every writer.
- B answers the wider form of the finding, that `warnings: none` stands above a status with occurrences in it. It is presentation and can wait for a ruling of its own.

D changes a settled ruling, so it needs the owner's decision before it lands. S is a conformance fix.

### The red tests and the hunks

All in the probes folder. The worktree holds the three patches applied, uncommitted.

- `tests_red_today.patch`: the test edits. Red today per `red_tests.log`.
  - `test_dataplane.jl`: "the harness writer refuses at its caller a write no run of the build could apply (§11.4)" replaces the testset that pinned the record.
  - `test_diagnostics.jl`: "totals count since the run began: `run!` after `step!` keeps the account (§11.8)".
  - `test_roster.jl`: the device's `EntryTypeMismatch`, green before and after.
- `cure_harness_refusal.patch`: option D, over `src/dataplane.jl`, `src/diagnostics.jl` and `src/sim.jl`.
- `cure_account_reset.patch`: option S, over `src/sim.jl` and a comment in `src/dataplane.jl`.
- `both_cures_src.patch`: the two together, as the gate ran them.

The runners `code_rules.md` routes for these files are the full gate, since `sim.jl` is in the table's last row, and the examples runner, since the examples import `stage!`. Both are green with both cures: 11300 of 11300 and 315 of 315.

## 8. What was not verified

- Each cure alone under the gate. The gate ran both together. D alone ran `dataplane roster diagnostics`. S alone never ran.
- The gate's baseline assertion total on the unpatched tree, so the report gives no count of assertions lost or gained beyond the three edited files.
- The docs build, and the tutorial pages' outputs under either cure. The pages stage valid values only, by reading.
- Options B and C. Neither is prototyped; their costs are estimates from reading `show.jl`, `sim.jl` and the spec.
- The spec, log, `code_map.md` and `code_rules.md` edits that D and S oblige. None is drafted, and the battery was not run, since no docs file changed.
- The two rendering rows `test_diagnostics.jl` would want for the new `ArgumentInvalid` arms. The prototype's messages are shown by `p04_after_cure.jl` alone.
- The vocabulary order of the `:no_root_input` message with devices rostered, and the refusal pass under a concurrent `attach!`. The prototype reads the plane's claim index twice per call.
- The cost figures of `p05`, taken while the gate loaded the machine. They show the order of magnitude and no more.
- Staging under `:replay` (`ReplayDiscardedStaging`) and a harness write that lands after a run's last frame top (the tail residue, logged). Both are read from the spec and the suite and were not probed.
- RedstoneInspector.jl beyond a search of its `src/` and `test/` for `stage!(` and the staging kinds.
- The foreign-enum refusal in a condition was rerun on the minimal model only. On the chapter 9 model it rests on the other agent's `p03_refusals.out`.
- Julia 1.14 and other platforms.

