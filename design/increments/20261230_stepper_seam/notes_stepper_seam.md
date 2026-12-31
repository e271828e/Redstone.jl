# What the stepper seam hands a backend: the notes

The increment was built, reviewed and gated in a first round, up to `ea6f1501`. The user then ruled that its
plumbing be reworked before any merge, and the second round did that. Read the second round first.

## Handover, 2026-12-31

From `stepper-seam-opus-2` to `stepper-seam-opus-3`. The second round is built, reviewed, timed and gated, and
**nothing is merged or pushed**. The user questioned its contract after the report. They will decide on one more small
change in the new session. Nothing of that change is started.

Read in this order: this section, "The user's words", "The second round", then `design/rules/increment_rules.md` and
`code_rules.md`, and `spec_rules.md` and `log_rules.md` before the docs.

### The state

- The gate passed on `61e7f431`, 17208 assertions in each of three runs and 358 in the examples, with the docs build
  and the battery. After it only this file moved. No agent and no job is running, and both trees are clean.
- Master is at `873578ae`, an ancestor of the branch. Its bullet in `pending.md` still says that the rework is owed.
  The branch retires it. Editing it on master would cost another merge, so it was left.
- A push would publish the branch's commits and four of master's, of which `e4dbb064` and `e97dac35` are another
  session's.

### What the user said

- **Asked, and not answered:** the merge into master, the push, and the clearing of the scratch. Then, whether to make
  the small move below and to give the split below a bullet in `pending.md`. Their last words are "I'll make the
  final decision in the fresh session". Neither is approved.
- They noticed that the calls take both the stepper, a field of the `Model`, and the `Model`, and that the contract
  is loose. Asked which mattered: "It was mainly the loose contract." They added that the tests that pass a stepper
  other than the model's own "somewhat" justify having both arguments.
- They asked what one is to do about the Jacobian's warning, as a way to tell who should own it.

### The small move, recommended

The backends use the executor's two buffers, the clock and `evaluate!`. One place goes further, `Rodas5P`'s
`open_substep!`, which writes the cursor, reads the step count and files a warning. All of it serves the Jacobian. A
new function takes it over, in `jacobian.jl`, which loads after `model.jl`:

    function evaluate_jacobian!(jacobian::FlowJacobian, model::Model)
        (; executor) = model
        executor.cursor.phase, executor.cursor.index = :jacobian, 0     # not `_phase!`, which clears the attempt
        flow_jacobian!(jacobian, executor)
        _zero_nonfinite!(model, jacobian.by_state)
        _zero_nonfinite!(model, jacobian.by_time)
        nothing
    end

- `_zero_nonfinite!`, `_finite_part` and `_report_partial!` move with it from `rosenbrock.jl`. The seam's signatures
  do not change. `open_substep!` keeps the start and calls it where the derivative is finite.
- **`flow_jacobian!` stays as it is.** It writes what it finds, `NaN` included. `linearize` has its own path, and there a
  silent zero would be a wrong answer.
- **The contract** becomes that a backend evaluates the model by `evaluate!` and `evaluate_jacobian!`, and otherwise
  touches only the two buffers and the clock. Two clauses of `open_substep!`'s go, the phase of its own and the
  warnings filed before it returns.
- **Why the framework owns the warning.** The fault is the model's, and so is every cure that the message names:
  `nansafe_mode`, or a function that is smooth there. Reading it as zero is the policy of any implicit method
  (D-597). Nothing of it is Rosenbrock's. The message does not name a fourth way, an explicit method, which suits a
  model that is not stiff. That was said to the user and not proposed as a change.
- **What it does not do:** enforce anything. The `Model` is still the argument.
- **What it reaches:** the contract in `stepper.jl`, §10.2 (the call that reports partials, and "A backend uses the
  `Model` for"), D-604's bullets and its annotation on D-597, the walkthrough's end of section 5, and the text of the
  mutants on the partials and on the Jacobian's phase in both sets.
- **Then** the routed tests, the probes, the mutants of the changed code, a review of the change, the timing by the
  rule below, the gate on the tip and a new report. That the bits and the times stay is expected and not checked.

### The two wider alternatives, analysed and not recommended now

- **The `Executor` as the argument.** It would still let a backend reach the ticks, the events, the modes, the
  discrete stores and the cursor, so it does not enforce the contract either. The warning's route and the copy of 272
  bytes come back. Three inline fields make 200 of them, the bodies 96, the activation 56 and the table 48. D-604
  records why it lost.
- **A split of the `Model`** into a system (deployment, executor, diagnostic cell, `partial_steps`, `consistent`,
  `steps`) and its integration (stepper, position, `floor_step`, `claimed`). The line holds by reading, since the
  boundary code that `trim!` and `linearize` run on scratch models uses the first part alone. Its best argument is
  those scratches, which are a `Model` with no stepper today. It costs an increment. `model.executor` stands 88 times
  in `src/` and 253 in `test/`, three documented fields move, and D-317 and D-534 are reworked. It does not enforce
  the contract. It was never prototyped. The recommendation is a bullet in `pending.md`, as an open question.

### Decisions taken without the user

"The rulings on its prototype" below, and: `_evaluate_start!` without its `@inline`, the public seam's item deleted from
`roadmap_api_audit.md`, and the bullet in `pending.md` on the state that `NonfiniteState` names under `Rodas5P`. The
report named the last three. Two remarks of the closing check were left out: that the new test on
`start_point` needs its three parts, the spoiled vectors, the check of the buffer and a rig that rejects, and that no
assertion says that this rig rejects.

### Traps

- `on-m4-2` refuses a tree with uncommitted changes. `compare.py` reuses its results, so the folder goes before each
  run, inside the same command:
  `for i in 1 2; do rm -rf "$HOME"/.cache/redstone-bench/<old>*-<new>*; python3 design/tools/bench/compare.py <old> <new> first_run step; done`,
  under `on-m4-2 bash -c`. The two runs took about half an hour.
- The machine has 16 GB. Two suites side by side take two workers each. No mutants beside a suite.
- `probe2.jl` ends in an error on both trees, after all that counts, and its log hash is worthless.
- The bench compares with `20ad10b3`, whose tree is `../stepper_seam_work/master_tree`.
- The agents of this round answer only the old session.
- The user has `src/model.jl` of this worktree open in Neovim. Ask before the worktree goes.

## The user's words

- On 2026-12-30 they approved the shape, the name `open_substep!`, the increment and the retry of decision 8.
  They were told later, twice, that decision 8 reverses an annotation of D-461, and did not object.
- On 2026-12-31, after the first report: "I didn't plan on the seam to go public, and I don't like the mutable
  Executor hack." They approved the version below in place of it, reviewed and timed before any merge.
- They were asked for the merge and the push of the first round's tip and never granted either. The second round
  gets its own clearance.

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

### The rulings on its prototype

- **A backend evaluates by `evaluate!(model)`**, as on master.
- **The contract stands once, above `AbstractStepper`**, for the three calls together.
- **That a backend files its warnings before it returns is part of `open_substep!`'s contract**, since the `Model`
  no longer files them.
- **The order of the columns has a pin of its own.** An infinite slope makes `NaN` of its whole row, so it cannot
  tell columns from rows. A slope that overflows in its own column alone can, and the new test uses one.

### Its checks

- **The suite** has 17208 assertions, as the first round's. The pin on the mutable `Executor` went, and the review
  added one.
  The examples pass, 358.
- **The bits** equal those of `20ad10b3` in the four probes, and the evaluation counts equal the first round's.
  `probe4.jl` has a new case on the order of the reports.
- **The mutants**: all 25 of `mutants_prototype.py` are caught. Of the 13 of `mutants_review.py`, two survived on
  `aaa17548`, `time_named_before_the_states` and `time_partials_unreported`. `cad938a1` pins both, so the first
  round's one accepted survivor is caught too.
- **The docs** took their second shape in `c41b2b7f`, before the review, which therefore reads code and docs together.

### The figures

`design/tools/bench` on the second Mac, `aaa17548` against `20ad10b3`, two runs, the folder deleted before each.
Everything after `aaa17548` in `src/` is a comment and a docstring.

| row | run 1, ns | run 2, ns |
|---|---|---|
| `small` | 853 to 853 | 854 to 848 |
| `aircraft` | 574 to 570 | 576 to 573 |
| `types_1` | 117 to 116 | 116 to 119 |
| `types_16` | 208 to 207 | 210 to 207 |
| `types_64` | 691 to 710 | 709 to 732 |
| `types_300` | 3310 to 3675 * | 3395 to 3436 |
| `events_20` | 718 to 727 | 712 to 730 |

- No row is marked in both runs, so by the rule none counts. `types_300` was marked in the first alone.
  `types_64` read 3% slower in both without a mark, so a small loss there is not excluded.
- The first run is equal in all four models, and no step allocates.
- `_evaluate_start!` therefore stays without its `@inline`.

### The cold review

It read `5f539dd6`, code and docs, and found no defect in the numerics, the frames or the warnings. The gate passed
there, 17207 assertions in each of its three runs and 358 in the examples. All five findings are accepted:

- **No test saw the `Model` read `start_point` across a call of the seam.** The vectors that a backend leaves behind
  still held the right start. The test now spoils them.
- The comment on the cursor's attempt, `DP5`'s docstring, the walkthrough and one bullet of §10.2 were imprecise.

The fixes are in `2e4da70f` and `9515c95c`. Its seven mutants join `mutants_review.py`, which holds 20, and all are
caught, two of them only since the fix. Its comparison with the old tree under inputs, cuts, `t*`s, a restore and
starts that are not finite was equal in all but the evaluation counts.

### The scratch, to clear after the push

`../Redstone.jl-worktrees/stepper_seam` and `stepper_seam_work`, which holds `master_tree`, the old tree to compare
with, and the logs of both rounds. The branch. The two scratchpads
`/private/tmp/claude-501/s/408001470065/scratchpad` and `/private/tmp/claude-501/s/673611400178/scratchpad`. On the
second Mac, the folders
`~/.cache/redstone-bench/20ad10b303-*`. Everything else in those places is other work's.

## The first round

Everything below describes the version built and reviewed up to `ea6f1501`. Decisions 2, 5 and 9 and rulings 2
and 7 fell with the rework, and so did the third accepted effect. The figures and the mutants' verdicts are of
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
