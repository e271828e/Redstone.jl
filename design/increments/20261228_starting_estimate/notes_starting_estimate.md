# An adaptive run's first step, estimated: preliminary notes

The user was not convinced by the floor as the first step
(`design/increments/20261222_floor_start/notes_floor_start.md`) and asked whether a usual
estimate could work in the framework, and at what cost. These notes gather what the
discussions of 2026-12-22 to 2026-12-28 settled, as the repository stands now. They stand on
their own. The first version of the design is history, under "The first prototype" below.

## State, 2026-12-28

- The increment is not opened. It has no branch and no worktree, and nothing in the spec, the
  log, `src/` or `test/` has changed for it.
- The user has ruled the rule itself, the order of its two steps, and the two amendments
  marked 2026-12-28 below.
- The rule was prototyped under `BS3` on the loop of frames, at `2fb080ef`. Neither step has
  been prototyped on the present code, and order 5 has never run.
- The code was read at `74e6a222`.

## Why

`init!` leaves the first proposal infinite (§10.2, D-461), so the first attempt takes all that
`h_max` and the distance to the next due instant allow. Its stages are evaluated that far
ahead, at states the run may never visit. Three things follow.

- Model code in Julia throws where it leaves its domain, as `sqrt` does of a negative. A throw
  is no rejection, so it ends the run. The docstrings of `BS3` and `DP5` warn of it, and
  `DP5`'s stages reach much farther from the solution than `BS3`'s.
- The starting bound acts on the retry alone, after the far stages have run.
- A derivative that vanishes at the start gives no bound, and a run from rest has one.

## The shape

The increment has two steps, each its own commit, the seam's first.

**Step 1. The seam hands a backend the executor.**

- `attempt!(stepper, model, h)` becomes `attempt!(stepper, exec, h)`. D-534 put the stepper on
  the `Model` and left the signature, so the call passes an object beside its own field. A
  backend uses the `Model` only for `evaluate!`, the two buffers and the clock.
- `fresh`, the flag that lets a stage skip the sweep, moves from the `Model` to the
  `Executor`, beside the table it describes. The step loop still sets it.
- `evaluate!(model)` and `evaluate!(exec)` become one method, since only the flag tells them
  apart.
- No result changes, bit for bit.
- D-447 stands, since the executor is on the framework's side of the seam, and so does D-534.
  §10.2's protocol changes, and D-452 takes an annotation.

It comes first so that the new call of step 2 is written once, with its final signature.

**Step 2. The estimate.** The seam gains one call.

```julia
start!(stepper, exec, h_limit)      # sizes a run's first proposal, nothing under fixed steps

# `_integrate_step!`, the adaptive branch
_start!(model, t, t_limit)
(h, t_end) = _shaped(model, propose(model.stepper), t, t_limit)
```

- `BS3` and `DP5` share one method. It acts while the proposal is infinite, which marks a
  run's start today and still does, and does nothing once a proposal stands.
- `_start!` is the `Model`'s side. It passes over a model with no continuous state, enters the
  cursor phase `:start`, and hands over `h_limit`, the lesser of `h_max` and the distance to
  the next due instant. With nothing due that is `h_max`.
- The site that proposes again after a rejection does not change, since a proposal stands by
  then.

The rule is Hairer's, as OrdinaryDiffEqCore holds it (`initdt.jl`, read in the depot at
`EFb0b`), under the maximum norm and with another length for the probe:

```julia
r  = max_i |k₁ᵢ| / max(|xᵢ|, abstol/reltol)
h₀ = min(0.01 / r, h_limit)                     # h_limit when r = 0
# evaluate k₂ at x₀ + h₀·k₁ and t + h₀, then put the state and the clock back
d₁ = max_i |k₁ᵢ| / scaleᵢ                        # scaleᵢ = abstol + reltol·|xᵢ|
d₂ = max_i |k₂ᵢ − k₁ᵢ| / scaleᵢ / h₀
h  = min(100h₀, (0.01 / max(d₁, d₂))^(1/order))  # the order of `_control_constants`
```

- The probe moves no component by more than 1% of `max(|xᵢ|, abstol/reltol)`, so it stays by
  the initial state.
- It needs no default in seconds. Hairer falls back to `1e-6` s where the state or its rate is
  near zero. That was one of D-461's two reasons to reject the estimate. The other was that
  `propose` cannot evaluate, which `start!` answers.
- It never reads `h_min`, so the floor stays a guard alone.
- The result is finite, at most `100h_limit`. The checkpoint pair keeps its type and its
  starting value, and a checkpoint taken before the first step carries the infinite proposal.
- At rest the estimate exceeds the longest step allowed, and the step is then that longest one.
  The required `h_max` keeps it finite.
- A derivative that is not finite gives zero, which the `Model` lifts to the floor. The attempt
  there throws `NonfiniteState`, as today.
- It reads the values alone, so a `Dual` run takes the `Float64` run's first step.
- It needs no vector of its own. `x₀` and the first stage serve as scratch, the derivative
  buffer holds the second evaluation, and the attempt overwrites them all.
- The first evaluation clears `fresh`, so the attempt after it sweeps. The loop of steps sets
  the flag on the object, so nothing has to be handed back.

## The rulings and their reasons

- **The evaluations go in `start!`, and `propose` stays a plain read** (2026-12-28). The first
  design had `propose!` evaluate. The loop of steps also asks `propose` whether a method takes
  fixed steps, in `_open_span!` and in `_integrate_step!`, and `_open_span!` runs at the doors
  that set the clock, through `_place!`. An evaluation has no place there.
- **The shortened-step rule applies to an estimated first step as to any other** (2026-12-28).
  `design/increments/20261226_shortened_step/notes_shortened_step.md` left this to the
  estimate. The error measured is as real, whatever proposed the step. Where the step is cut to
  under a tenth of the estimate, that rule's limit leaves the estimate as it stands, which
  covers a start at rest. In a run no attempt then meets an infinite proposal. A test that
  calls `attempt!` on a stepper as bound still does.
- **The `Model` enters the phase, and no backend writes the cursor.** A throw in the probe
  then reads "starting estimate, evaluation 2" and not an integration stage. The first design
  entered it before every proposal, and `:propose` was the better name for that. With a call of
  its own the phase covers the estimate alone, so `:start` is exact. The `Model` enters it
  where it makes the call.
- **`land_at` and `t_end` stay out of the estimate**, as they stay out of the shaping (D-579).
  A run to 10 s then takes the first step of a run to 20 s. The probe's clock may pass such an
  instant, and it may not pass a due one.

## What retires

- `_starting_bound`, `STEP_START_FRACTION` and the `starting` flag of `_decide!`.
- The paragraph on the first attempt in the docstrings of `BS3` and `DP5`.
- §10.2's sentences on the unbounded first proposal and the starting bound, for both methods.
  The infinite proposal stays as the mark of a start, and for a model with no continuous state
  (D-578).
- D-461's bullets on both, and D-589's sentence on the starting bound.

`BS3`'s roots became powers with `DP5` (D-589), so nothing of that is left here.

## What it costs

Two evaluations for each `init!`: half an attempt of `BS3`, and two of the seven of `DP5`. It
adds no boundary to the log.

## The first prototype

The notes, the probes and the patch are in `design/increments/20261223_starting_estimate/` at
`f098380d^`, and the log entry is in `67464f3a`. They were withdrawn on 2026-12-23 to wait for
the loop of steps (D-577). The patch changes `BS3Stepper`, which `RKStepper` has replaced, so
it is to be rewritten. The entry's text is a base for the new one, its bullets on `propose!`
apart. Its number was withdrawn with it, so the new entry takes a new one.

The figures below come from it. They count steps and evaluations and time nothing. They were
taken under `BS3`, on frames, which are gone, so **they show how the starts compare and are not
figures of the present code**. "One evaluation" is the starting bound applied before the first
attempt, the rule of MATLAB's `ode23`.

| Case | Start of then | Floor start | One evaluation | The estimate |
|---|---|---|---|---|
| Tutorial flight, 1 s frame | 1 rejection, 418 steps | 420 steps | 418 | 418, first 2.2 ms |
| Kepler, 2 s frame, `1e-6` | 1 rejection, 644 steps | 649 | 644 | 636 |
| Autopilot, 2.5 ms frame, 0.5 s | 200 steps | 204 | 200 | 200 |
| Autopilot, 1 s frame, 1 s | 200 steps | 211 | 200 | 207 |
| Aircraft at trim, 1000 s frame | 3 rejections | none | 3 rejections | none, first 4.7 s |
| Mode at 50/s, `1e-6` off rest, 1000 s frame | 5 rejections | none | 5 rejections | none |
| Same, `1e-10` off rest | 4 rejections | none | 4 rejections | 1 rejection |
| Draining tank with a `sqrt`, 100 s frame | throws | runs | runs | runs |
| Tank at rest, sine inflow, 100 s frame | throws | runs | throws | runs |
| Tank at rest, inflow steps at 30 s | throws | throws | throws | throws |

- **The second evaluation earns its cost.** The first alone sees nothing at a start from rest.
- **The floor start is not safe either.** In the last case it takes quiet steps, each ten times
  longer, then one across the change. The same happens in mid-run after any quiet stretch, so
  only `h_max` guards against it.
- **A start from trim is less exposed than the floor start's notes say.** At a zero derivative
  the second stage's point is the initial state itself. Only a forcing in time or a fast mode
  carries the later stages away.

On that prototype the estimate allocated nothing at `Float64` and at `LinearizeDual`, gave one
length at both, and put the state and the clock back exactly. A checkpoint taken before the
first step restored to an identical run. Twelve of the suite's 37 files of then ran, and the 10
failures all pinned the start as it was, in `test/test_adaptive.jl`.

## What lost

On the estimate:

- *The floor as the first step.* It needs no evaluation and no change to the seam. It pays a
  ramp of boundaries at `t₀` and makes the floor serve two purposes.
- *One evaluation.* The tank under a sine inflow throws, and the fast mode's stages go far.
- *Hairer's thresholds, with `h_min` for his `1e-6` s.* At rest it starts at `100·h_min`, which
  couples the start to the floor again.
- *No cap at `100h₀`.* The cap keeps the first Euler move within a component's own scale. On
  Kepler the start without it was twice as long, for one step fewer.
- *The probe clamped at `h_min`.* The floor bounds steps, not a difference. On the tutorial's
  flight the clamp moved the state 3.7 times the 1%.
- *The estimate in the `Model`.* It would need the method's order and tolerances, and a flag
  for the start that the checkpoint would carry.
- *The estimate inside `init!`.* The first drain can change the inputs after it, and it would
  leave the probe's values in the table at boundary zero.
- *A third verdict of `attempt!`, declined after its first stage.* It changes the attempt loop
  and its count, and gives one evaluation alone.
- *A keyword for the first step.* No user has asked for one.

On the seam:

- *`propose!`, which evaluates.* The first ruling above says why.
- *Dropping the stepper argument, `attempt!(model, h)`.* A method would dispatch on the
  `Model`'s third type parameter. A backend that wraps another calls the inner one with the
  same model, whose `stepper` is the wrapper, so the inner one could not find its own state.
- *The executor for the new call alone.* It leaves two conventions in one protocol.

## Left to experiment

**Where the freshness flag goes.** `Executor` is an immutable struct (`src/build.jl`), so it
cannot take a field that the loop writes. The readings:

- *A mutable `Executor` with every present field `const`*, the shape `Model` has. The flag sits
  where step 1 says, and the `Model` reaches the executor through one more reference.
- *A `Ref{Bool}` field.* It works, for one more object that holds one bit.
- *A field of the execution cursor*, which is mutable and the executor's. The cursor says where
  execution stands (§13.4), and the flag is no part of that.

The recommendation is the first. The rule proposed to judge it: it stands if the suite's
allocation tests pass, results are equal bit for bit, and `design/tools/bench` marks no
difference in the first run or the step time. Otherwise the second is tried.

**The cases again.** The probes are rewritten for `h_max` in place of the frame, and run under
`BS3` and `DP5`. The rule proposed: no start under the estimate throws where the floor start
runs, and none spends its attempt budget.

**The names of `0.01` and `100`.** Both methods share them, beside the `STEP_*` constants.

## The sites, at `74e6a222`

Step 1:

- `src/model.jl`: the field `fresh`, its line in the docstring and its constructor call, both
  `evaluate!` methods, and the call of `attempt!` in `integrate_substep!`.
- `src/build.jl`: `Executor`. `src/step.jl`: the two writes of `fresh`, in `run_step!` and
  `_integrate_step!`, and the arrival's `evaluate!(exec)`, which must find the flag cleared.
- `src/stepper.jl`: the one generated `attempt!` and the seam's comments.
- `src/trim.jl`: its two calls of `evaluate!` through `_hosted`, which must sweep.
- The stubs of `test/test_stepper.jl`, `test/test_lattices.jl`, `test/test_lifecycle.jl` and
  `test/test_adaptive.jl`. `RecorderStepper` in `test/test_lattices.jl` reads `model.fresh`.

Step 2:

- `src/stepper.jl`, `src/step.jl`, the phase's text in `src/diagnostics.jl`, the list of phases
  in `src/executor.jl`, and the two docstrings in `src/deployment.jl`.
- `test/test_adaptive.jl`, which pins today's start in the testsets on a handler's reset, the
  floor and the budget, the nonfinite estimate, and the starting bound under each method. Others
  may move. The stubs state `start!`, if it takes no default.
- New tests: the estimate's value by hand at both orders, its zero allocation, the state and the
  clock put back, a checkpoint taken before the first step, the sweep of the first stage after
  the probe, a start from rest, and the frame of a throw in the probe.
- The spec: §2.4, §10.2, §10.3, §13.4 and Appendix C, the sections of the withdrawn entry, and
  Appendix B if it lists the seam's calls. The log: a new entry that amends D-452, D-461 and
  D-589.
- `design/companions/step_walkthrough.md`: its passages on `attempt!`, on `fresh`, on the
  phases and on the first attempt.
- `docs/src/tutorial/linearize.md`, if its figures move. It flies `DP5`.

## Open

- Whether `start!` has a default that does nothing. `propose`, the checkpoint pair and
  `reset_stepper!` have none, so that a backend cannot forget one in silence (§10.2, D-452).
  Forgetting `start!` would leave today's unbounded start, so the same reason holds. The
  recommendation is no default.

## Out of scope

- A first-step keyword.
- The hazard of a long step in mid-run, which `h_max` guards.
- An optional `h_max` under an adaptive method. Item 17 of
  `design/increments/20261226_frame_removal/notes_frame_removal.md` does not plan it.
