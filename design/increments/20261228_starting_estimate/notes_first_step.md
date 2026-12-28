# The first step of an adaptive run: notes to open the increment

These notes hold what a session of 2026-12-28 concluded with the user, after a
discussion with a second session that repeated the main measurements. They were
written before `notes_starting_estimate.md`, in this folder, was read. What that file
added is marked "older notes", and "Against the older notes" says where the two differ.

## State, 2026-12-28

- The increment is open on the branch `first_step`. Its worktree is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/first_step`, and its scratch is
  `first_step_scratch` beside it. The prototype is built and passes the suite. The
  coordinator's rulings on it are below. Its mutants are all caught, and the performance comparison marks
  nothing. The cold review found nothing that makes a run wrong. The fixes are
  `37c83db3`, and the docs, with D-590, follow it. The closing check on `130a2058`
  passed, the gate under both sets of flags included, 16631 assertions each. It found one false sentence, in §10.3.
  The user then ruled the lower limit of `h_max_start`, built as
  `857a93e5` with 16671 assertions. A second closing check covers what follows
  `130a2058`. It passed on `8ee907f8`, the gate under both sets of flags included, 16671 assertions each, and no first
  step of 456,453 random ones was longer than its bound beyond the clock's rounding. "What the prototype lacks" and
  "Left to the prototype" are answered by the rulings below.
- The main decisions are settled, and no question waits for the user. On 2026-12-28
  the user cleared the merge and the push in advance, and then held both. Neither happens until the user says so.
  The session `field-reorder` waits for a message with the merge's tip hash.
- These notes take the place of `notes_starting_estimate.md` where the two differ.
- `probes/prototype.patch`, over `5df12439`, is a start and not the shape. It has the
  estimate and not `h_max_start`. "What the prototype lacks" and "The seam" say what
  changes in it.

**What the user said.** They proposed `h_max_start`, name included, as a bound on the result
of the estimate alone, so that they are free to give a much looser `h_max`. They agreed to two
separate items, to the uneven step ends once those were explained, and to drop the older notes'
step 1.

**What the opening chose without a word from the user**, for the report to name. They read the
first four without objecting: `h_max_start` on the `Deployment` and not at `init!`, its refusal
outside `[h_min, h_max]`, the cap on the carried proposal, and the probe within `h_min`. The
rest was only written here: the names `start!` and `:start`, no default method, and the answers
where a derivative is not finite.

**Traps.**

- The suite takes the gate's flags, `JULIA_LOAD_PATH="@"` and `--startup-file=no` among them. Without
  them two assertions of `precompile` fail on any tree.
- `cap_defs.jl` and `bound_defs.jl` replace the patch's `_estimate!`. They break once it is renamed.
- `run1.jl`, `floor.jl`, `air.jl`, `plant.jl` and `start_rules.jl` seed the estimate by hand and want a tree without it.

## The coordinator's rulings on the prototype, 2026-12-28

Each gives the reading taken, its reason, the alternative rejected and what a reversal touches.

1. **The probe is lifted to the clock's resolution before it is cut.** From a Unix time a default
   `h_min` under an `h_max` of 0.01 or 0.1 s is below half an ulp of the clock. The probe then rounds
   onto the start, which reads as rest. It cost 2 runs of 220, and 2 more that seemed to fail for it fail for the
   clock's rounding (`probes/start_origin.jl`, `probes/start_noise.jl`). This
   departs from "no longer than `h_min`" and keeps its reason. An instant within 4 ulps of the clock
   counts as reached (D-579), so no instant of the run cuts a probe that short. The due instant still
   does. The width is 1 ulp. Four cured
   no run that 1 did not, and broke two. Rejected: the
   probe as it was. A reversal touches one line of `_start_stepper!`, its test and its mutant.
2. **`start!(stepper, model, reach, h_limit)` sets the proposal and returns nothing.** The proposal has
   one source (D-452), and the cap must sit on the value the backend carries. Rejected: returning the
   estimate. A reversal touches `start!`, `_start_stepper!` and two stubs.
3. **A fixed-step backend states no `start!`.** The `Model` calls it only while the proposal is `Inf`, so
   one would be dead code. An adaptive backend that forgets it gets a `MethodError` at its first step, so
   nothing is silent, which is what D-452 asks. Rejected: a method that does nothing on each.
4. **The predicate that cuts a step cuts the probe**, `_crosses`. What leaves the first step whole leaves
   the probe whole. Rejected: a comparison of its own.
5. **An absent `h_max_start` is held as `h_min` is**, as `h_max` under an adaptive method and `nothing`
   under a fixed-step one. `show`, the descriptor and a mismatch name it whenever it is held. Rejected:
   `nothing` where absent, since the default would then differ from the same value given.
6. **A start whose derivative is not finite proposes zero, and one where only the probe's is not takes the
   `ode23` bound.** A rate or a quotient that overflows counts as not finite.
7. **The constants stand.** No variant saved 10% of the evaluations over the whole set of models, the rule set before
   the figures (`probes/start_constants.jl`).
8. **The refusals are two, above `h_max` and below `2·h_min`**, with both limits admitted. The lower one was `h_min` until
   the user's ruling, under the review's findings below.
9. **The descriptor's format goes to 6.1**, since §13.9 makes an added optional field a minor bump.
10. **`h_max_start` stays out of the precompile workload.** `first_session.jl` reads 93 to 95 ms, under the
    100 of `code_rules.md`. It is close, and the report says so. A reversal is one tuple in
    `src/precompile.jl`.

## The figures of the prototype, on `f96d3217`

- The suite passes under the default flags, 16623 assertions, and the examples' 350. All 45 mutants
  of `mutants_first_step.py` are caught, each by the pin meant for it.
- **Cut runs.** None of 6480 parted from the whole run, a Unix origin and cuts at 1 to 10 ulps past
  the start among them (`probes/start_cuts.jl`).
- **A large clock origin.** 6 runs of 220 still do worse from a Unix time, for 8 before ruling 1. All
  are a lag driven by `sin 300t`, and the clock's rounding is the cause in each. Four fail with
  the first proposal found from 0 too. The other two pass with it by chance. The scaled error of nearby
  steps runs from 0.58 to 0.91 from 0, and from 0.14 to 183 from the Unix time
  (`probes/start_noise.jl`). So the rule is met but for a tolerance tighter than the clock's noise.
- **Replays, restores from boundary zero and `Dual` runs** take the recorded steps to the bit.
- **The older notes' cases.** No start throws where a start at the floor runs, and none spends its
  budget (`probes/start_floor.jl`). The tank whose inflow stops at 30 s throws under both, under `DP5`
  in the first step with the estimate and at 11.1 s from the floor.
- **Allocations.** None, for the estimate and for a whole first step, under both scalars.
- **First run and step time**, `compare.py 742ad34a cb2a1c30 first_run step` on a quiet machine. No row
  is marked. The first runs of the four models read 0.99 to 1.01 of the old tree's, the steps 0.99 to 1.04,
  within the scatter, and no step allocates. Every model there runs `RK4`, so the cold
  review timed the adaptive path. No warm step under `BS3` or `DP5` is slower beyond the scatter, over
  1, 10 and 64 components. The first run under `BS3` takes 0.310 s for 0.312.

## The rulings on the review's findings, 2026-12-28

The review read `917e5054`. The gate passes there under both sets of flags, 16623 assertions each, with
the examples' 350 and the docs' build. Its own statement of the rule agrees with the code to the last bit in 480
cases. Of its 15 mutants, in `mutants_review.py`, 5 survived.

1. **An `h_max_start` below `2·h_min` is refused**, by the user's ruling of 2026-12-28. Before a due instant the count
   of equal steps is capped at `⌊r / h_min⌋` (D-460), which can lengthen a step whose proposal is under twice
   `h_min` to just under `2·h_min`. A bound down there could be exceeded. From `2·h_min` up it never is, and that value
   itself is admitted. It is the rule by which an `h_min` above half of `h_max` is refused (D-463), so the default, `h_max`,
   always passes. An `h_min` above half of `h_max` beside a given `h_max_start` reports both faults, and one cure serves.
   With the default floor the least bound is 2e-6 of `h_max`. Rejected: the lower limit `h_min`, first
   chosen here, with the case named in the docstring.
2. **Only a start that nothing drives yet is not judged.** The probe moves the clock, so it sees a drive that
   varies in time. The docstrings said that any start at rest gives the estimate nothing to go by.
3. **The test whose input lands inside a step cut by several events** no longer reached such a step. It gets
   its scenario back.
4. **The estimate's literals gain a negative state, a falling derivative and the probe's clock at a Unix origin.** The
   three mutants that survived there are to be caught.
5. **The ulp is the clock's own.** The clock is the origin at every estimate, on every way in, so ruling 1 of
   the prototype needs no comparison with the origin.
6. **The message of the lower refusal** no longer says that no step is shorter than the floor, since a cut step can be.

**A defect from before the increment.** A run that `t_end` cuts is not always a prefix of the whole one but for its last step,
as §2.4 and D-579 say. The attempt cut at `t_end` can itself be rejected, and the run then takes steps of its own
before `t_end`. In 117,778 cut runs 93 parted. `ẋ = (t < 0.5 ? 0 : 300) − x` from 1 under `DP5`, with `h_max = 1` and
`t_end = 0.62`, parts at its second step, and on the old tree at its first. The estimate does not
depend on the cut, so it plays no part. The increment does not mend it.

## The problem

The first attempt after `init!` takes all that `h_max` and the span allow. A
rejection then bounds the retry by MATLAB's `ode23` rule (D-461). Little work is
wasted, but the first attempt's stages reach `h_max` ahead. Under a long `h_max`
three failures were measured, each on a toy model:

| Model | Today | With the estimate |
|---|---|---|
| Tank, `ẋ = 0.2 − √x` from 1, `BS3`, `h_max` 10 s | `DomainError`, the run ends | first step 0.023 s |
| Lag at rest driven by `sin 3t`, `BS3`, `h_max` 10 s | 32 evaluations, a `StepFloor` on a smooth start | 6 evaluations, no warning |
| `ẋ = sin²(4πt)`, `BS3`, `h_max` 1 s | x(10) = 0, as every stage samples a zero | 5.0007, for 5 |

The `ode23` rule cannot help the last two. It gives no bound where the derivative at
the start is zero.

The reason for the item is robustness, not speed. No realistic model has been seen
to fail.

## Decisions of the user

1. **A run's first step is estimated from the model**, by the rule below. It costs two
   evaluations a run.
2. **A new keyword `h_max_start` bounds the first step alone**, and defaults to `h_max`.
   The user can then give a loose `h_max` without exposing the start to it. The
   estimate cannot judge a start at rest or in trim, and this keyword is the guard there.
3. **The steps of an easy run without ticks no longer end on multiples of `h_max`.** They
   did only because the first step was `h_max` itself. `land_at` gives regular instants,
   and the docstrings of `BS3` and `DP5` say so.
4. **The shortened step stays an item of its own**, right after this one. The two have
   different evidence and both move trajectories.
5. **`attempt!` keeps the `Model`, and `fresh` stays on it.** The step 1 of the older notes is
   dropped, from this increment and as an item. The reasons are under "Rejected".

## The rule

Hairer's estimate, with no fixed time in it. The norm is the maximum over the state,
over the values alone, so a `Dual` run takes the steps of its `Float64` twin.

```julia
k₁    = f(t, x)
rate  = max |k₁| / max(|x|, abstol/reltol)
probe = min(0.01/rate, reach)               # reach ≤ h_min
k₂    = f(t + probe, x + probe·k₁)
slope = max(|k₁|, |k₂ − k₁|/probe) / (abstol + reltol·|x|)
h     = min(1/rate, (0.01/slope)^(1/order), h_max_start)
```

- **The probe is no longer than `h_min`, the distance to the next due instant or the
  distance to `land_at`.** Its length changes the estimate. A longer probe cut at `t_end`
  makes the end time change the first step, and D-579 has a stopped run be a prefix of
  the unstopped one. A longer probe not cut evaluates the model past `t_end`, which
  D-579 rejects. No first step is shorter than `h_min` unless it is cut itself, so
  within `h_min` the cut of a probe moves nothing. With a probe of 1% of `h_max` the
  first step did move with `land_at`. Within `h_min`, 64 cut runs of 64 were
  prefixes, over two models, two methods and two bounds (`probes/final.jl`).
- **The scale of `rate` is MATLAB's, with a least value of `abstol/reltol`.** It removes
  Hairer's `d₀ < 1e-5` test and the 1e-6 s behind it, the default rate for which D-461
  rejected his estimate.
- **It replaces `_starting_bound`** and the `starting` branch of `_decide!`.

## The seam

- **The estimate is a new call of the seam, which the `Model` makes before it shapes the
  first substep, after the drain, while `propose` is `Inf`.** `propose` cannot evaluate
  the model, the other reason D-461 gave. The call comes after the drain because the
  first inputs land there. An `overlay!` before the first step is seen for the same reason.
- **It is never an early return from `attempt!`.** The `Model` commits a rejected attempt
  at the floor, and an early return has not written the trial.
- **`h_max_start` caps the proposal the backend carries, not only the step taken.** Under
  the shortened-step rule a 700 s proposal cut to 0.01 s would be too short to judge.
  The controller would keep the 700 s, and the second step would take `h_max`.
- **The `Model` passes both bounds as lengths**, so a backend still reads neither `h_min`
  nor `h_max_start`. After the call it puts back the state and the clock, as after a
  rejection.
- **The checkpoint pair does not change.** `Inf` still marks a run with no attempt behind
  it. A checkpoint of boundary zero restores to `Inf`, and the estimate runs again.
- **The cursor gets a phase of its own, which the `Model` enters**, so that a throw in the probe
  does not read as a stage of the first attempt.
- **The call is `start!` and the phase `:start`** (older notes). A throw reads "starting
  estimate, evaluation 2". The patch has `estimate!` and `:estimate`.
- **`start!` has no default method** (older notes). D-452 gives none to a call whose absence
  would go unnoticed, and a backend that forgot this one would ignore `h_max_start`. Whether
  a fixed-step backend then states one that does nothing is the prototype's to settle, since
  the `Model` never calls it there.

## `h_max_start`

- It is a keyword of the `Deployment`, beside `h_max` and `h_min`, and takes the values
  they take. It moves the trajectory, so `==`, the hash, the checkpoint's comparison, the
  descriptor and `show` carry it. The alternative is a keyword of `init!`, since the
  right value depends on the condition. It would need more plumbing.
- It is refused outside `[2·h_min, h_max]`. The lower limit was `h_min` at the opening. The default `h_min` is `h_max / 10⁶`, so under
  an `h_max` of 10⁵ s a bound of 0.01 s is refused. The message then points to `h_min`.
- It holds for the first step after `init!` alone. An event, a tick, an `overlay!` and a
  restore do not bring it back.
- A fixed-step method leaves it unused, as it does `h_min`. So does a model with no
  continuous state, which makes no estimate and takes steps of `h_max` (D-578).

**It bounds the first step, not the whole start.** The controller grows by up to ten
times a step, so a later attempt can still be too long, by at most ten times the last
accepted step. The docstring says so. From `probes/bound.jl`, `h_max` 100 s, the reach
being the largest state that any attempted stage of the run touched:

| Model at rest | No bound | Bounds of 0.1, 0.01 and 0.001 s |
|---|---|---|
| Load at 2 s, a `√` in the flow, both methods | `DomainError` | runs |
| Lag, input from 2 s, `DP5` | 1.4e9 | 9.4e2 to 9.6e2 |
| Pole at −1000, `DP5` | 6.6e8 | 1.4e6, 3.2e4, 3.2e4 |
| Pole at −10, `DP5` | 5.4e5 | 8.7e2 to 9.9e2 |

The bound's value hardly matters there, so a rough one serves. It does not save every run. A
tank at rest whose inflow stops at 30 s empties at 32 s. Under an `h_max` of 100 s and a bound of
0.1 or 0.001 s its run throws in the attempt from 11.1 s (`probes/oldprobe.jl`). The older notes
found the same of a start at the floor. Only `h_max` guards against a long step after a quiet stretch.

## Limits to state

- **A start at rest or in trim is not judged.** The probe moves no state when `k₁` is
  about zero. The example aircraft in trim has a residual of 9e-16, and its estimate
  under `BS3` is 711.6 s, or 520.7 s after one ulp of `θ`. The warning of D-589 and of
  `DP5`'s docstring stays for this start, and points to `h_max_start`.
- **A very small `h_min` defeats the probe.** Below about 1e-16 of `|x/k₁|` the probe moves
  the state by less than an ulp and the quotient reads zero (`probes/start_tiny_floor.jl`, which
  corrects the 1e-13 first written here). No user gives such a floor, so the docstring is silent. On a spring of 1e4 about
  1000, `BS3`'s estimate goes from 0.001 s to 0.215 s at an `h_min` of 1e-14. The default
  is safe.
- **`DP5` can start too long on a stiff model.** With a pole at −1000 on its slow manifold the
  estimate is 0.025 s where 0.0027 s passes, at a reach of 349. Today's is 1.7e24.
- A pulse that comes later can still be stepped over. `h_max` is the guard.

## The cost

- Work over whole runs moves by a few percent either way. The worst short run went from
  4 evaluations to 42.
- With `h_max` 0.1 s, a lag from rest over 1 s takes 12 steps under `DP5` and 16 under
  `BS3`, for 10 (`probes/ends.jl`).
- A ticked model gains nothing. In the examples' closed loop the 5 ms tick caps the first
  step anyway.
- The prototype adds 34 net lines to `src/`, and an estimate allocates nothing.

## The suite on the prototype

The full suite ran once, without the gate's flags, and had 23 assertions fail. Two, in
`precompile`, come of the missing flags. They fail on the unpatched repository too, and pass
there under the gate's. The gate has not run on the prototype. The other 21 are these:

- `test_adaptive.jl` 254, 255, 259, 309, 310, 312, 332, 358, 364, 423, 424, 455, 466, 633,
  893 and 894.
- `test_trace.jl` 2601, four times, and 2679.

They were read, not updated. They seem to pin the old first steps or to check that a
scenario was reached. At 2601 the bit-for-bit assertion beside it passes, and what fails is
the count of drains that a cut step passes over. That scenario needs a new set-up, so that
the test keeps its case.

## What the prototype lacks

- `h_max_start`, whole.
- **An answer where a derivative is not finite.** The prototype leaves the proposal at `Inf`, and
  has lost the `ode23` bound. With `k₁` finite and `k₂` not, the estimate should be that
  bound, which needs `k₁` alone. With `k₁` not finite it should be zero (older notes). The
  `Model` lifts it to the floor, and the attempt there throws `NonfiniteState`.
- **The 4 ulps of `land_at`.** An instant that near ahead of the clock counts as reached
  (D-579), and the prototype shortens the probe to it.
- Tests, docstrings and the spec.

## Left to the prototype

- The arguments of `start!`. It needs the probe's reach and `h_max_start`.
- How the deployment holds an absent `h_max_start`. `h_min` is the pattern: resolved under a
  proposing method, `nothing` under a fixed-step one (D-587).
- Whether the constants 0.01 and the cap `1/rate` stand. They are Hairer's and were not tuned.

## To measure, with the rule that judges

- **The cut runs again, with `h_max_start` in place.** Every cut run is a prefix of the whole
  one but for its last step, to the bit.
- **A large clock origin**, as a Unix time, where `t + probe` can round onto `t`. The estimate
  stays finite and the run takes no `StepFloor` that it does not take from an origin of 0.
- **A replay and a restore from boundary zero.** Each takes the recorded steps to the bit.
- **A `Dual` run** takes the clocks of its `Float64` twin, with `h_max_start` given.
- **The older notes' cases**, on the loop of steps and under both methods. No start under the
  estimate throws where a start at the floor runs, and none spends its attempt budget.
- The four figures of `code_rules.md`'s "Performance". The estimate is one call a run, and the
  loop gains one comparison a substep.

## What moves with it

- **The spec:** §2.4, §9.2, §10.2, §10.3, §13.4, Appendix B, Appendix C, and the glossary. §11.5 and §12.7
  list the deployment's parameters.
- **The log:** one entry that amends D-452, D-461 and D-589. It answers D-461's two reasons
  against Hairer's estimate. The older notes name a withdrawn entry, at `67464f3a`, whose text
  is a base for it.
- **New tests:** the estimate by hand at both orders, no allocation, the state and the clock put
  back, a checkpoint before the first step, the sweep of the first stage after the probe, a start
  from rest, the frame of a throw in the probe, and `h_max_start` with its refusals.
- **Docstrings:** `BS3`, `DP5`, `Deployment`, `Simulation` and `Model`.
- **Code beside the seam:** `_walk_deployment!` in `src/checkpoint.jl` and the count "nine" that
  `CheckpointMismatch` spells, `src/show.jl`, `src/descriptor.jl` and its schema.
- **Companions:** `step_walkthrough.md` near line 639 and `time_quantities.md` near line 102.
- **The tutorial:** `docs/src/tutorial/linearize.md` flies `DP5`, so its figures may move.
- **The inspector** keeps a copy of the descriptor's schema and reads `h_min`. Whether an added
  field obliges anything there is to be checked against its rules.
- **`pending.md`:** this item's bullet, and the user guide's paragraph on offline studies, which
  should name `h_max_start`.
- **The shortened step.** After an estimate capped at `h_max_start` no run meets an infinite
  proposal, so that rule loses a case. A first step that is shortened is treated as any
  other. Its figures predate the loop of steps and are to be measured again.

## Rejected

- *The `ode23` rule before the first attempt.* One evaluation, but blind where the derivative at
  the start is zero, which leaves two of the three failures.
- *Hairer's estimate as published.* At rest it falls back to 1e-6 s, a time that the framework
  would have to choose. Under `BS3` it starts the examples' closed loop at 1e-4 s, where 5 ms
  passes.
- *CVODE's rule.* It assumes a method of order 1. Its first steps were often 1e-9 s or less.
  The version tried was written from memory, not from its source.
- *A third evaluation that caps the step by `1/L`*, `L` read from a small displacement of the
  state. It protects a start at rest beside a fast pole. It throws a `DomainError` at the edge
  of a domain where today runs, misses a pole whose row cancels along the displacement, and
  depends on the order of the states (`probes/cap3.jl`). It also starts a badly scaled spring
  at 1e-7 s for 1e-3 s. If a real trimmed model fails under a long `h_max`, Watts's iteration
  is the rule to try. It was not tried.
- *`h_max_start` alone, with no estimate.* It helps only the user who knows to give it.
- *A default for `h_max_start` below `h_max`.* It would be a fixed time of the framework's choice.
- *Steps kept on multiples of `h_max`.* It would add a rule to imitate `land_at`.
- *The estimate inside `init!`* (older notes). The first drain can change the inputs after it, and
  the probe would leave its values in the table at boundary zero.
- *The estimate in the `Model`* (older notes). It would need the method's order and tolerances.
- *The floor as the first step* (older notes). It pays a ramp of steps at every start.
- *`attempt!(stepper, exec, h)`, with `fresh` on the `Executor`* (older notes, their step 1). The flag
  is the loop's leave to skip one sweep, drawn from what the loop alone knows: that the step continues
  the last one and that the drain wrote nothing. On the executor it would read as a property of the
  table, which the guards' sweeps and `scatter_cell!` write without touching it. D-447 rejected a
  flag that every write clears. `evaluate!(exec)` always sweeps, and the arrival evaluation rests on
  it. The gain is a backend that cannot reach what it should not read, as `h_min`. It is not worth a
  mutable `Executor` while every backend is in-house. If the seam opens to others, an object with the
  buffers, the clock and `evaluate!` alone would narrow it, and the flag would stay.

## Against the older notes

They reach the same rule and the same seam call on their own, and their figures, taken on the loop
of frames, agree in kind. Three points differ.

- **The probe's length.** There it reaches the longest step allowed, `land_at` stays out of it, and
  its clock may pass `t_end`. Both rules keep a stopped run a prefix. But with a source whose data
  ends at 1 s, a run to 1 s under an `h_max` of 100 s throws in that probe, and runs with the probe
  within `h_min` (`probes/oldprobe.jl`). It is the case for which D-579 rejects an evaluation past
  `t_end`. The price is a rule that uses `h_min`, and the round-off under "Limits to state". Their
  rejected clamp at `h_min` is another thing. It lengthened a probe, and this one only shortens it.
- **A keyword for the first step.** It was out of scope there, as no user had asked. The user now
  has.
- **Their step 1**, the seam handed the executor, is dropped. See "Rejected".

Their list of the sites to edit under step 2, at `74e6a222`, still serves.

## The probes

Each runs with `julia --project=<tree>/examples probes/<name>.jl`, on a tree with or without the
patch as stated. `est.jl` holds the rules compared and the toy models.

| Script | What it shows | Tree |
|---|---|---|
| `run1.jl`, `floor.jl` | five rules on nine models, the default floor, the aliased source | unpatched |
| `air.jl`, `plant.jl` | the rules on the examples' closed loop and on the aircraft alone | unpatched |
| `final.jl` | whole runs and cut runs, to compare one tree with the other | both |
| `ends.jl` | where the steps end, with and without `land_at` | both |
| `cap.jl`, `cap2.jl`, `cap3.jl` | the starts at rest, the round-off, the rejected cap | patched |
| `bound.jl` | `h_max_start`, emulated | patched |
| `oldprobe.jl` | the older notes' probe past the end of the data, and a load after a quiet stretch | patched |
| `start_rules.jl`, its output in `start_rules.out` | today's start, the `ode23` rule first and Hairer's rule as published, on seven models and the aircraft, with today's reach on the stiff start | unpatched |
| `start_cuts.jl`, `start_origin.jl`, `start_noise.jl`, `start_floor.jl`, `start_constants.jl`, `start_tiny_floor.jl`, `start_ulps.jl` | the prototype's figures | the increment's |
| `review/bound.jl` | a first step longer than `h_max_start`, before the user's ruling | the increment's at `130a2058`, since the tip refuses its bounds |
| `review/values.jl` | the rule stated again and compared | the increment's |
| `review/cuts.jl`, `review/cutreject.jl` | the cut runs that part. The variable `SEED` sets the seed of `cuts.jl`, and `TREE` names another tree | both |

The scripts under `review/` run with `julia --project=<tree>/test`.

In `run1.jl` and `floor.jl` the rule named `adapted` probes over 1% of `h_max`, the version
before the bound of `h_min`. `cap.jl` cuts the start at rest at 1 s, so its reach is read
from `cap2.jl`.
