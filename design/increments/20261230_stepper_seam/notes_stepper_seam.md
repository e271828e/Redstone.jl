# What the stepper seam hands a backend: the notes

## Handover, 2026-12-31

From `stepper-seam-opus` to `stepper-seam-opus-2`. The increment was built, reviewed and gated, and the user
then ruled that its plumbing is to be reworked before any merge. `stepper-seam-opus-2` took it over the same day, and master is merged.

Read in this order: this section, "Decisions" and "The rulings on the prototype" with the marks on them, then
`design/rules/increment_rules.md`, `code_rules.md`, `spec_rules.md` and `log_rules.md`.

### What the user said

- On 2026-12-30 they approved the shape, the name `open_substep!`, the increment and the retry of decision 8.
  They were told later, twice, that decision 8 reverses an annotation of D-461, and did not object.
- On 2026-12-31, after the report: "I didn't plan on the seam to go public, and I don't like the mutable
  Executor hack." They then asked which version is the more elegant. The answer was that the new order of a
  step is better, the old plumbing is better, and that a third version beats both.
- To "Shall I rework the `stepper-seam` branch into this version, and hold the merge until it's reviewed and
  timed?" they answered "Yes, but do a /handover first".
- **They were asked for the merge and the push of the old tip and never granted either.** Neither is approved for
  the rework. It gets its own report and its own clearance.

### The approved version

    open_substep!(stepper, model)          # keeps the start; Rodas5P takes its Jacobian and files its warnings
    start!(stepper, model, reach, h_limit)
    attempt!(stepper, model, h, attempt)

- **Goes:** `Executor` as a mutable struct, back to the immutable one of master, with its pin in
  `test_executor.jl`. The vector that `open_substep!` returns, `RosenbrockStepper`'s field `zeroed`, and
  `_report_partials!`. `Rodas5P` files `NonfinitePartial` itself in `open_substep!`, as it did on master in its
  attempt, so the order is again that of the columns.
- **Stays:** `open_substep!` once a substep with no default, `fresh` as a local of the step loop, one Jacobian a
  substep, no evaluation of the start by a backend or a retry, the ordinal as an argument, what the `Model` puts
  back, the frames, the contract of `start_point`, and the tests of all these. The warnings are still filed before
  any attempt can throw.
- **The contract** says in one sentence that a backend uses the `Model` for its executor, its evaluation and its
  diagnostics alone. Its words are the successor's.
- **The seam stays internal**, by the user's word. The question of a public seam in
  `design/increments/roadmap_api_audit.md` is closed with that answer.

### What is left, in order

1. Merge master into the branch. Master is past `20ad10b3` by docs of another session, and its `pending.md`
   holds this increment's bullet, which the branch deletes. Keep the deletion only when the work lands.
2. The rework, by a fresh high-tier agent, with the routed tests. The two agents of the first round answer only
   the old session, and are near their context limits.
3. The bits, by `probes/` here against master, and the timing by `design/tools/bench` on the second Mac, both
   parts, two runs on fresh folders. The slowdown came from passing `Executor` by copy, so master's plumbing
   should not have it. That is argued and not measured. The inlining of `2992562e` was ruled for the other plumbing: keep it
   only if a figure asks for it.
4. The mutants on the partials' report and on `zeroed` need new text or go. Both sets run again.
5. The docs. D-604 is not on origin, so it is rewritten in place, its title, bullets and Rejected list
   included, with the annotations on D-447, D-452, D-534, D-590, D-595, D-596 and D-597 checked one by one. In
   §10.2 three passages change, the call list, the return of the partials and "A backend is handed the executor
   and never the `Model`". Then `step_walkthrough.md`, section 5, and the two lines of
   `roadmap_api_audit.md`. Check that no newer entry took the number.
6. A cold review of the changes by a fresh agent, the gate on the tip, the report, and the user's clearance.

### Not tested, and open

- The version above exists nowhere, not even as a sketch.
- The gate last passed on `c0855f41`. Only `design/` moved after it, up to `ea6f1501`.
- Paced runs were never timed, since the rules do not ask it of these files.

### Traps

- `on-m4-2` refuses a tree with uncommitted changes. From the main checkout it can still time commits of this
  branch, since it sends every branch along.
- `compare.py` reuses its results. Delete its folder on the second Mac before a repeat, inside the
  same command: `on-m4-2 bash -c 'rm -rf "$HOME"/.cache/redstone-bench/<old>*-<new>*; python3 design/tools/bench/compare.py <old> <new> first_run step'`,
  with the first eight characters of each hash in the folder's name.
- `probe2.jl` prints a log hash that is worthless, the same for `RK4` and `Heun`. Its sweeps and flows are sound.
  `probe3.jl` hashes the values, and reads the first half of `probe2.jl`.
- `Rodas5P`'s Jacobian phase is written to the cursor by hand, since `_phase!` clears the attempt.

### Other sessions, and the scratch

- `stepper-seam-fable` shaped the first version with this session. Nothing was promised to it, and it is told of
  this handover. The commits `e4dbb064` and `e97dac35` on master are another session's, and neither is on origin,
  as `20ad10b3` of this work is not.
- To clear after the push: `../Redstone.jl-worktrees/stepper_seam` and `stepper_seam_work` (69 MB, which holds
  `master_tree`, the old tree to compare with), the branch, `/private/tmp/claude-501/s/408001470065/scratchpad`, and
  on the second Mac the three folders `~/.cache/redstone-bench/20ad10b303-*`.
- Of others, not to touch: `manifests-backup-20261229`, `streamline-handover`, and everything named
  `tutorial_*` in `../Redstone.jl-worktrees`, and the other folders of that cache.

## The second round: the plumbing

What the user ruled on 2026-12-31, as decisions. Where one contradicts the first round below, this holds.

1. **The three calls take the `Model`**: `open_substep!(stepper, model)`, `start!(stepper, model, reach, h_limit)`
   and `attempt!(stepper, model, h, attempt)`. The seam stays internal, so there is no outside backend to keep
   away from its owner. The contract says that a backend uses the `Model` for its executor, its evaluation and its
   diagnostics alone. It replaces decisions 2 and 9.
2. **`open_substep!` returns `nothing`.** `Rodas5P` files `NonfinitePartial` itself there, by `_report_partial!` as
   on master, in the order of the columns. The warnings still come before any attempt can throw. It replaces
   decision 5, ruling 2 and the third accepted effect.
3. **`Executor` is the immutable struct of master**, and its pin goes. It replaces ruling 7. The three functions no
   longer take it as an argument, so nothing is copied at their calls.
4. **`_evaluate_start!` is not inlined by a mark**, until a figure asks for it. It suspends ruling 8.
5. The rest of the first round stands.

The rule that judges the timing is the one below, set before the numbers. A row counts when the tool marks it and
a repeat on a fresh folder marks it again. The bits must equal master's in every probe.

## The first round

Everything below describes the version built and reviewed up to `ea6f1501`. Decisions 2, 5 and 9 and rulings 2
and 7 fall with the rework, and so does the third accepted effect. The figures and the mutants' verdicts are of
that version. The rest stands.

## Decisions

1. **The framework evaluates a substep's start and hands it to the backend once, by
   `open_substep!(stepper, executor)`.** The backend keeps `(xₙ, ẋₙ)` from the executor's buffers, and
   `Rodas5P` takes its Jacobian there. A substep has one start and several attempts, and the seam had a
   call for the attempt alone, so each attempt found out for itself whether it was the first. The call
   has no default.
2. **`start!(stepper, executor, reach, h_limit)` and `attempt!(stepper, executor, h, attempt)` go from
   the start that the stepper kept.** Neither evaluates the model there. No backend receives the `Model`.
3. **Whether the table is fresh is a local of the step loop.** `Model.fresh` goes, and with it the trap
   of a permission that the first evaluation used up wherever it stood.
4. **The attempt's ordinal is an argument.** It sizes a retry's shrink alone, since the Jacobian no
   longer asks for it. The cursor keeps its own for the frames.
5. **`open_substep!` returns the partials that it read as zero, one `Float64` to a scalar of the state
   and finite where there is none, or `nothing`.** The `Model` files the warnings before the first
   attempt, so a throw in a later stage cannot lose them. A wrapper that forwards the call forwards the
   report.
6. **The `Model` puts back the state buffer and the clock after a rejection and after the starting
   estimate**, as it did. Each attempt begins with both at the substep's start.
7. **The frames of a run's first step stay** as D-590 has them, "starting estimate, evaluation 1" for
   the start and 2 for the probe. The cursor's attempt is 0 during the first and 1 before
   `open_substep!`, so the Jacobian's frame names the first attempt.
8. **A retry does not evaluate the start again, nor does the first attempt after an estimate.** The
   stepper holds the derivative, equal to the bit since a stage is a pure function of its bundle. A
   throw in a retry's first stage can no longer occur. The user approved this apart from the shape.
9. **That the executor is the one the stepper was bound to is a sentence of the contract**, with no
   check. `_materialize` binds both to `const` fields, so a hand call alone can mix them.

Rejected:

- *`attempt!(stepper, executor, h)` alone, the start evaluated by the framework:* the ordinal still
  decides when the Jacobian is taken, and a partial reported after the attempt is lost with a throw
  in a later stage.
- *The `Model` takes the Jacobian:* it ties the seam to `FlowJacobian`, and takes one at a start whose
  derivative is not finite.
- *A second seam function that answers the bad partials:* a wrapper that forgets it loses the warning
  in silence.
- *The flag on the executor:* it would read as a standing property of the table.
- *A stepper that keeps its executor:* it would hold what it does not own.

## The rulings on the prototype

1. **`_evaluate_start!` takes the phase it evaluates in**, `:start` or `:integrate`. A second `Bool`
   beside `fresh` would read badly at the call. A reversal touches its signature and its calls.
2. **`Rodas5P` returns `nothing` at a start whose derivative is not finite.** Nothing was read as zero
   there. The last substep's Jacobian stays in the stepper, and the attempt rejects before it factors.
3. **A row reports its first bad value in column order, the time last**, as before.
4. **The sweeps are pinned by a component that counts its own calls**, `SweepCounter`. It reads the
   model's cursor to leave out the sweeps of a boundary, of the arrival and of a trial, which bare
   totals mix in.
5. **Tests make one attempt by hand through `first_attempt!`**, not through extra methods of the seam.
6. **`evaluate!(model)` stays as a forward to the executor's**, since `trim!` and `linearize` host it.

7. **`Executor` is a `mutable struct` whose fields are all `const`**, as `Buffers` is. The seam now takes
   it as an argument, and an immutable struct of 272 bytes was copied into the caller's frame at each
   call that is not inlined. Nothing relied on its being immutable. Rejected: inlining the attempts,
   which costs compile time.
8. **`_evaluate_start!` is inlined into the step loop**, as `integrate_substep!` is. It took the last marked
   row away, and the first run did not move. A reversal drops `2992562e`.

Three effects follow from the decisions and are accepted:

- On a run's first step the Jacobian comes before the probe. Where both would throw, the user sees the
  Jacobian's error.
- A proposal that is not a number is refused after the start's evaluation. Only a backend's bug makes one.
- The warnings of partials read as zero are filed in the order of the states, no longer of the columns.
  Past 16 bad states in one step this can change which ones the ring keeps.

## The cold review

It read `6ce0ec42`, found no defect in the numerics, and ran the gate: 17195 assertions in each of its
three runs, and 358 in the examples. All its findings are accepted. What they ruled:

- **`start_point` answers the substep's start from `open_substep!` on**, in vectors that may be others after
  each later call. The `Model` reads it after `start!` too, which the comments had lost, and a backend
  returning its last attempt's vectors would have spoiled the state buffer in silence.
- **The `Model`'s function is `_evaluate_start!`**, since a prefixed twin of `open_substep!` breaks the naming
  rule.
- **A backend that evaluates the model in `open_substep!` enters a phase of its own**, as `Rodas5P` does.
- **Decision 8 reverses an annotation of D-461**, which had weighed the kept first stage and rejected it. The
  opening did not know it. Its grounds no longer hold, and D-604 says why.
- Two gaps got a pin: the partials of a run at a `Dual` under the explicit methods, a gap older than this
  work, and an empty state that must not enter the seam.

`mutants_review.py` has 13. One survivor is accepted, `time_partials_unreported`. An infinite slope by the time
makes `NaN` of the state's columns too, so the row is reported anyway, but for `nansafe_mode`.

## The closing check

On `c0855f41`: 17208 assertions in each of the gate's three runs, 358 in the examples, the docs build and the
battery. It found no defect in the fixes and two false sentences in the docs. After it only `design/` moved.

## The figures

`design/tools/bench` on the second Mac against master at `20ad10b3`, two runs each on fresh folders. The
medians of the step in ns, old to new, `*` where the tool marks the row slower:

| row | `826ff452`, as built | `910b01e2`, the executor by reference | `2992562e`, the opening inlined |
|---|---|---|---|
| `small` | 842 to 866, 852 to 876 | 863 to 861, 857 to 867 | 857 to 870, 863 to 867 |
| `aircraft` | 564 to 588, 575 to 596 * | 578 to 585, 575 to 591 * | 578 to 588, 579 to 581 |
| `types_1` | 117 to 129 *, 118 to 133 * | 116 to 115, 114 to 117 | 118 to 120, 116 to 115 |
| `types_16` | 208 to 231 *, 200 to 223 * | 204 to 212 *, 204 to 215 * | 200 to 209, 208 to 210 |
| `events_20` | 702 to 734 *, 748 to 729 | 707 to 731, 726 to 746 | 714 to 745, 718 to 735 |

- At `2992562e` no row is marked slower in either run. `types_16`, `types_64` and `events_20` read 1 to 4%
  slower in both without a mark, so a loss of a few ns there is not excluded.
- The first run is equal in all four models, at each of the three commits. `826ff452` had one run of it.
- No step allocates.

## The mutants

`mutants_prototype.py`, 25, ran on `826ff452`. All are caught. `t_star_keeps_the_step_start` survived
first. No test had a `t*` inside a step whose own start was swept, and `73c2b3fa` adds one.
`partials_reported_after_the_attempt` reads `died`, since `run.py` does not know the line that a failed
`@test_logs` prints. Its log shows the pin meant for it fail. The whole set ran again
on `c0855f41`, with the same verdicts and that survivor caught.

## What was left to experiment, and the rule that judged it

- **The sweeps.** A component that counts its calls becomes a pin of the suite. Under a fixed-step
  method a substep of S stages sweeps S − 1 times where the table is fresh and S where it is not. It
  covers a call's start, a drain that wrote, a `land_at` cut, a `t*` and a replay. The test steppers
  that read `Model.fresh` go over to it.
- **The bits.** States, clocks, logged values and diagnostic totals equal master's for the five methods.
- **The step time and the first run**, by `design/tools/bench` against master, on both parts. A
  difference counts when the tool marks it and a repeat on a fresh folder marks it again. A worse
  figure goes to the user.
- **Allocations.** The existing checks pass at `Float64` and `ServiceDual`, rejections included.

## Read on the scratch prototype

Before the increment, on a copy of master at `3d215630`, not on this branch:

- 48 runs, six models under eight settings of method and tolerance, equal to master to the bit in the
  final state, the clocks and the diagnostic totals. The evaluations of the adaptive methods fall by 0
  to 3.7%, one to a rejection and one at a run's first step.
- On a rig with writes at a step's start, a `land_at` cut, ticks and two localized events, the sweeps
  equal master's under `RK4` and `Heun`, and fall by the saved evaluations alone under the other three.
- `adaptive`, `rosenbrock`, `stepper` and `lattices` passed 2001 of 2009 assertions. Six of the rest
  read `Model.fresh`, and two count evaluations across a rejection.

## Found on the way, out of scope

- `design/tools/mutants/run.py` reads a mutant that only a failed `@test_logs` catches as `died`. Its
  line 76 looks for `: Test Failed`, and that macro prints `: Log Test Failed`.
