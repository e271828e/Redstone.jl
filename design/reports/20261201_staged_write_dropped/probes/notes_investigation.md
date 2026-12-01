# Notes: the staged write that is dropped without a word

Worktree `tutorial_4_inv2` at `9b33047a` plus the chapter 9 patch. Julia 1.13.3, `--startup-file=no`.

## Milestone 1: the mechanism, read and run (p01_trace_foreign.jl)

- `stage!(sim, writes...)` (`src/sim.jl:2652`) calls `_normalize` (`src/dataplane.jl:421`), then `stage_batch!` only
  when a batch survives.
- `_normalize` runs `convert(writer.types[i], value)` in a `try`. On a throw it calls
  `report_cell!(cell, EntryTypeMismatch(face, value, declared))` and `continue`s. With no surviving entry it returns
  `nothing`, so nothing reaches the staging cell.
- `convert(RedstoneExamples.FlightMode, CASCADE::Main.FlightMode)` is a `MethodError`: two `@enum`s are unrelated types.
- The occurrence sits in `sim.plane.harness_diag` until the next frame top. `drain!` folds it (`_fold!`) into
  `plane.harness_account`; the first publication after carries it in `recent`, and every later one in `totals`.
- The user's reading is `latest(sim).status` (a `FrameworkStatus`), whose REPL form prints
  `harness: EntryTypeMismatch: 1 occurrence` and the message.
- `show(sim)` prints `warnings: none` because `warnings(sim)` is the build's and the deployment's lists only (§9.2,
  D-250). Runtime warnings live in the status, by rule.
- Spec position: prescribed. §11.4 "Diagnostic sites", §11.8, §13.2 "Where warnings live"; D-044, D-105, D-200, D-250.
  D-200 rejected "a synchronous warning at staging, outside the channel". The docstring of `stage!` says the findings
  go "to the harness writer's diagnostic cell, not to the caller".
- Side finding: `_run_body!` calls `_reset_accounts!` (`src/sim.jl:1657`), so `run!` after `step!` zeroes `totals`
  inside one `Run`. p01 shows 1 occurrence after `step!(sim)` and "no occurrences" after the `run!` that follows.
  §11.8 says "since the run began" and "monotone across logged snapshots". To check further.

## Milestone 2: the reach and the visibility (p02_reach.jl, p03_device_and_visibility.jl)

- Both write paths run the same `convert` inside a `try` (`conditions.jl:598` `_convert`, `dataplane.jl:440`). What
  converts is accepted on both, lossy or not (`0.1` → `0.1f0`, `1e40` → `Inf32`, `2^53+1` → `9.007199254740992e15`,
  `1.0` → `true`). What throws is REFUSED by the condition and DROPPED by `stage!`. The rule is one; the fate differs.
- Unknown face: condition refuses (`ConditionResolution`, lists the faces); `stage!` records `OutOfClaimEntry`.
- A device's `stage!(handle, …)` behaves the same, record under the device's writer (p03 A).
- A batch with one bad entry: the rest stands (p02, last block).
- Visibility: `latest(sim).status` is the only reading. Nothing is logged (p03 G: log output `""`).
- `run!` after `step!` zeroes the totals (p03 D): frames 11..30 read total 1, frames 31..50 read 0, terminal status
  "no occurrences". The tutorial's script shape (`step!`, `stage!`, …, `run!`) is exactly this. `recent` holds the
  value in one snapshot (frame 11). Under `log_every = 4` no logged snapshot holds the value, three hold the count.
- Staged after the run ended, no advance after: the cell holds it, no reader sees it; the next door's run shows it.
- Spec: "From `stopped`, nothing advances until a door" (§12.6), so every `run!` follows a door (already reset) or
  `step!`s of the same `Run`. The reset in `_run_body!` is redundant or a loss. §11.8 says "since the run began" and
  "monotone across logged snapshots". code_map.md:301 records the code's rule. Introduced with increment 14.

## Milestone 3: the spec's position, the options, the prototype

- Prescribed, not a code fault: §11.4 "Diagnostic sites", §11.8 "Writers and readers", §13.2 "Where warnings live",
  §9.2 "Warnings" (`warnings(sim)` is the artifacts' lists), Appendix C rows. Log: D-044, D-104, D-105, D-136, D-200,
  D-250, D-476. D-200 rejected a synchronous *warning* at staging. No entry weighs a *throw* at the harness caller.
  D-192 calls a `ClaimedFaceEntry` in a GUI session "informative, not broken".
- `severity` is a property of the kind (`diagnostics.jl:59`), and a warning never throws. So a throwing harness
  `stage!` cannot throw `EntryTypeMismatch`; `ArgumentInvalid` is the existing kind for a refused argument.
  Precedent in its own text: `live!`'s `:not_replaying`, "a silent no-op would let a caller believe…" (D-219).
- Prototype (both applied in the worktree, never committed):
  - `cure_harness_refusal.patch`: `_refuse_writes` in dataplane.jl, called by `stage!(sim, …)`; two `ArgumentInvalid`
    arms (`:no_root_input`, `:unconvertible`, call `:stage!`); `_normalize`'s harness arm for a face nobody claims
    removed as unreachable; docstring. Claimed faces and devices unchanged.
  - `cure_account_reset.patch`: the `_reset_accounts!` call in `_run_body!` removed; the doors keep theirs.
  - `tests_red_today.patch`: test_dataplane (refusal testset replaces the cell one), test_roster (a device's
    `EntryTypeMismatch` through the real shim, green today and after), test_diagnostics (totals across `step!` →
    `run!`).
- Red today: `red_tests.log` (dataplane 1 fail 1 error, diagnostics 2 fails). After cure 1 alone:
  `green_cure1_subset.log` (dataplane 48 pass, the reset test still red).
- `p04_after_cure.jl`: the page's mistake now throws both findings at the `stage!` line.
- Gate with both cures: `gate_both_cures.log` (launched in background).
- Downstream: no `stage!(` in RedstoneInspector.jl `src/` or `test/` (read-only grep). Examples stage valid values.

## Milestone 4: the runners, and the state left

- Gate with both cures and the three test edits: `gate_both_cures.log`, 11300 pass of 11300, 10m44s, exit 0.
- Examples runner: `examples_both_cures.log`, Longitudinal 315 pass of 315, exit 0.
- `p05_cost_and_tasks.jl` (patched tree, run while the gate loaded the machine): a two-entry harness `stage!` 689 ns
  before, 977 ns with the refusal pass; a refusal on a spawned task stays in the task until it is waited; a claimed
  face still records `ClaimedFaceEntry`; a valid write staged before `init!` is dropped with no record (§12.6).
- The worktree holds both cures and the test edits, uncommitted. `p01`–`p03` outputs are the unpatched tree's;
  rerun there they would differ. `p04_after_cure` and `p05` are the patched tree's.
- Not run: each cure alone under the gate (cure 1 alone ran `dataplane roster diagnostics` only); the docs build; the
  spec, log, code_map and code_rules edits the cures oblige; the display and logging options (not prototyped).
