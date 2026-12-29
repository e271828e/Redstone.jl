# Notes: an implicit method for stiff models

The record of the unit that takes up the `pending.md` item "An implicit method
for stiff models". The branch is `implicit-fable`. The unit does not follow the
pipeline of `design/rules/increment_rules.md`. The user gave the session the
open design decisions and the use of agents. This file holds each decision with
its reason and the alternatives it rejected.

The report `design/reports/20261216_implicit_methods/report.md` was not read.
The user asked for a study that starts from nothing. The `pending.md` bullet
states three of that report's conclusions, and this unit treats them as claims
to test.

## 1. The opening

The user settled these on 2026-12-28.

- O1. The unit ends with code, tests, spec and log on the branch, ready to merge.
  Nothing is merged or pushed before the user clears the final report.
- O2. The method is built in-house. The `OrdinaryDiffEq` extension of §10.2 is
  not a candidate. `OrdinaryDiffEq` may serve as a laboratory and as a reference
  in probes, outside the package.
- O3. The goal is the user with a stiff model, in offline simulation first. A
  paced run is served only where it costs the design nothing.
- O4. No driving model exists. The unit builds a set of stiff models from the
  home domain, with classic references beside them.
- O5. A caveat or a limitation for a model with pinned signals is acceptable.
- O6. Settled text may be reopened: that the stepper need not be generic
  (§10.2), the one-step clause (D-017), and the route of claim 3 of "The case
  for low order" (§10.2). Each one overturned gets a log entry.
- O7. The code rules, the gate, the docs battery, the allocation invariant, the
  commit conventions and a cold review stay. "Propose before editing" is waived
  on the branch and returns at the merge.
- O8. A second session, `implicit-sandbox-opus`, works on the same item alone.
  The two exchange nothing on the problem until the user asks them to confer.
  They share a lock for timed runs and full gates,
  `../Redstone.jl-worktrees/machine.lock`.

## 2. The rules that judge the measurements

Each rule was written before its numbers arrived.

- J1, the family. A family of methods wins where its cost at equal achieved
  error is the lowest in most scenarios of the stiff set, at the default
  tolerance and at a tight one. The cost is counted in evaluations of the
  model, with a Jacobian and a factorization priced from the framework's own
  measurements. A margin under 1.5 times is a tie, and the mechanism with
  fewer rules of its own takes a tie. A family that fails on a scenario from
  the home domain is out, unless a documented setting cures it. A failure is a
  crash, a divergence, or an error past 100 times the tolerance.
- J2, the source of the Jacobian. The seeded `Dual` pass is preferred, since
  linearization already rests on it. It loses to finite differences where
  keeping the seeded scratch in step with the model allocates, or costs more
  per Jacobian than the differences do.
- J3, a Jacobian with holes. With entries of the Jacobian zeroed, as a
  stop-gradient leaves them, the method must still keep its error within 10
  times the error it reaches with the exact Jacobian. A method that returns a
  wrong trajectory without a sign fails.
- J4, reuse of the Jacobian between steps. Each step computes its own, unless
  reuse cuts the whole cost by more than half on the scenarios that ticks
  dominate, at 30 states or more. Reuse adds carried state and a refresh rule.
- J5, the order. One method ships first. Its order is the cheapest at the
  default tolerance, with the tight tolerance as the tie-break. A second
  method joins only where it wins by more than 2 times at the tight tolerance
  on most scenarios.
- J7, the partial that is not finite. Reading it as zero stands unless, on a
  coupled model, its error passes 10 tolerances where the run with the bad row
  taken by finite differences stays within them.
- J8, the second pass beside the point. J7 judged the error alone, and zero
  passed it. Its cost came out far past what R7 assumed: a parked body with an
  airspeed lag of `1e-4` s takes 173,759 attempts at `1e-6`, against 3,808 with
  the bad row by finite differences and 22,566 for `BS3`. The candidate takes
  the seeded pass again for a group that holds a `NaN`, with each state that is
  exactly zero moved by a tiny amount, and replaces the `NaN` entries alone. An
  entry still not finite, or past the inverse root of the displacement, is read
  as zero with R7's warning. An entry of `Inf` is read as zero at once. It
  replaces plain zero if it does all of this: it throws in none of the 18
  natural cases; its error stays under 10 tolerances or within twice that of
  zero on the 18 cases and the coupled models; it cuts the attempts of the two
  parked models at least 5 times; and it allocates nothing. Else zero stands,
  and the docstring states its cost.
- J6, the crossover. The report states where the method starts to beat the
  best explicit one, as the product of the fastest rate and the tick period.
  It is a figure for the user guide, and no rule judges it.

## 3. What the three studies found

Three agents ran in parallel, none told what the coordinator expected. Their
reports, scripts and outputs are in `studies/` beside this file: `survey/`,
`roslab/` and `jacobian/`. Each figure below names its report.

### The families (survey)

The survey ran 34 methods of `OrdinaryDiffEq` on a set of stiff models, with
ticks emulated so that every tick ends a step and restarts the method. The
home-domain set is H1 to H5: an electro-hydraulic actuator on a short-period
airframe under a digital controller, a DC motor on a flexible shaft, a
landing-gear drop, a rigid body with actuators and structural modes at 20, 50
and 100 states, and an engine with a kinked table. The classics are Van der
Pol, Robertson and HIRES.

- Rosenbrock methods of order 4 and 5 are the cheapest one-step family at the
  default tolerance. Against the best method of each group, with a Jacobian
  priced at 5 evaluations, `Rodas5P` costs 1.53 and `Rodas4P` 1.66 at an
  achieved error of `1e-3`, and 1.72 and 2.00 at `1e-6`. Radau IIA of order 5
  ties at 1.64 and 1.37.
- The order matters at the default tolerance. The best method of order 2
  costs 4.96, of order 3 2.49, of order 4 1.66 and of order 5 1.53.
- An L-stable method of low order damps a lightly damped mode while it passes
  its error test. On H4 at 20 states the 350 rad/s mode keeps 0.95 of its
  amplitude under `Rosenbrock23` at 41 times the tolerance, and 1.000 under
  `Rodas5P` at 0.06 times.
- Newton methods that reuse their Jacobian win only where a Jacobian is dear
  or the ticks are dense, and by less than 2 times. With the right-hand side
  made 20 times dearer, `Rodas5P` against `KenCarp4` is 31 against 35 ms at 20
  states, 137 against 106 at 50, and 568 against 366 at 100.
- A stiff method starts to beat the best explicit one where the fast rate
  times the tick period is about 20 to 30, with a Jacobian at 5 evaluations.
- At 50 to 100 states a dense factorization dominates. With a cheap
  right-hand side `BS3` beats every stiff method there at a fast pole of
  `1e4` rad/s: 7.6 ms against 90 for `Rodas5P` on H4 at 100 states.
- `OrdinaryDiffEqSDIRK` 2.11.4 scales its smoothed error estimate wrongly, so
  its step counts depend on the unit of time. The survey patched a private
  copy. A comparison that used those methods unpatched is suspect.

### Linearly implicit methods under the framework's control (roslab)

The laboratory wrote one generic Rosenbrock integrator with the framework's
error test and step control, checked 17 tableaus by their observed order, and
ran them on 20 models.

- A method without the W property goes wrong without a sign when its Jacobian
  has a hole. With one torque coupling zeroed on H2 at `1e-6`, the error goes
  from 0.008 tolerances to 138 for `Rodas5P`, and from 0.18 to 1338 for
  `Rodas4P`. The W-methods hold: `ROS34PW2` goes from 7.4 to 17.5.
- A hole on a stiff path ruins every method. The steps fall to explicit size,
  and Robertson and HIRES go wrong without a sign even under a W-method.
- A finite-difference Jacobian showed no measurable loss. The median ratio of
  attempts and of error to the exact Jacobian is 1.00 for every method at
  both tolerances, with the increment's floor at `1e-6` or `1e-3`. A floor of
  1 costs up to 3.3 times the attempts at `1e-6`.
- With the time derivative taken as zero, `Rodas5P` and `Rodas4P2` keep their
  error at 1.06 to 1.84 times the cost. `Rodas4` and `Rodas4P` go wrong
  without a sign.
- A Jacobian reused between steps pays only under a W-method. `ROS34PW2` with
  one Jacobian per tick keeps its attempts and its error and computes 6% of
  the Jacobians. That cuts the evaluations to 0.13 to 0.25 at 40 to 100
  states. The factorization is not reused, since the step length repeats to
  the bit in 3 to 5% of attempts. `Rodas5P` gains nothing from reuse.
- The cubic Hermite overshoots after a tick by about `(4/27)·λh` times the
  kick, up to 16,000 tolerances, and it faked a guard crossing once. Each
  method's own dense output stays within 0.3 times the kick.
- `Rodas5P` and the `Rodas4` family step over the transient of a kick below
  about 100 tolerances in one step. The step's end is right and its interior
  is not resolved.
- The framework's proportional-integral rule serves these methods. It rejects
  13% of `ROS34PW2`'s attempts on ticked models, against 25% for the
  elementary rule and 21% for Gustafsson's.
- At exact Jacobians and equal achieved error, the cost against the best
  method is 1.22 for `Rodas5P`, 1.35 for `Rodas4P2`, 2.09 for `Rodas4PW` and
  2.34 for `ROS34PW2` at 1 tolerance, and 1.08, 1.24, 1.79 and 2.71 at 0.01.

### The Jacobian inside the loop (jacobian)

- An evaluation at `ServiceDual` costs 2.5 to 5.7 evaluations at `Float64`, on
  nine models of 5 to 100 states.
- A compiled copy plan keeps a `ServiceDual` scratch in step with the model
  for 3 to 12 ns and allocates nothing. Its Jacobian equals `linearize`'s `A`
  to the bit on all nine models in mid-run.
- One Jacobian costs 3.6 to 94 evaluations by the seeded pass and 7.3 to 104
  by forward differences. The seeded pass is 1.1 to 2.4 times cheaper.
- The seeded pass returns 0 through `Freeze` and through a `Pinned` output
  that follows the state, where the entry was −1000. It returns `NaN` for
  `x' = −norm(v)·v − v` at `v = 0`. `Source` carries no partial of the clock.
  Three fixtures of the suite refuse a `Dual` outright.
- Forward differences agree with the seeded pass to 1.5e-9 to 8.6e-7,
  relative. The floor of the increment matters: a floor of 1 gives 2.2e-4 on
  Robertson, and a floor of `1e-3` gives 2.2e-7.
- `bind_stepper` receives no deployment, so a backend cannot build a scratch
  through the seam as it stands. A throw inside the scratch loses its
  component in the report.
- A plain LU in Julia beats `LAPACK.getrf!` up to 50 states and loses from
  100: 2.0 against 4.4 µs at 32, and 46 against 35 µs at 100. A plain solve
  wins at every size and takes a right-hand side of `Dual`s. Only `lu!`
  allocates.
- A second executor adds 0.3 to 2.2 s to a first run, by the count of
  distinct component types.

The raw tables over 300 kB (`results.csv` of the survey and of the laboratory,
`control.csv`, `followup.csv`) were left out of `studies/`. The scripts beside
the reports make them again.

### The review of the draft, and the follow-up

The coordinator's first draft was `Rodas5P` over a finite-difference Jacobian.
A fourth agent attacked it (`studies/redteam/report.txt`), and the laboratory
then ran a follow-up (`studies/roslab/followup_report.txt`). What they added:

- The draft's reason for leaving J2 was overstated. With a hole on a coupling
  that is not stiff, `Rodas5P` had no silent run in 19 models at the default
  tolerance, and 5 at `1e-6`. No method passes J3 to the letter: the worst
  error ratios at `1e-3` and `1e-6` are 39 and 240 for `Rodas4PW`, 17 and 48
  for `ROS34PW2`, and 26 and 2e4 for `Rodas5P`.
- Finite differences go wrong without a sign in natural cases, where the
  seeded pass is right. A body at rest under `sign(v)` friction loses a whole
  step of motion, 1.8e4 tolerances off. A `floor` or `round` table with the
  state on a knot is 990 to 1100 tolerances off. A state far below the
  increment is 15 to 1000 off. A `Float32` map on a stiff path costs 17 to 25
  times the attempts.
- A guard that takes a doubtful column again over a longer increment cures the
  jumps, at 1% more evaluations at `1e-3` and 20% at `1e-6`. No increment rule
  is best everywhere. Hairer's breaks on small states, a floor of `1e-3` on a
  large offset, and one tied to the tolerances at `reltol = abstol`.
- At `1e-10` a finite-difference Jacobian costs `Rodas5P` up to 1.96 times
  the attempts. The W-methods lose nothing.
- The time derivative by one difference of length
  `min(h, sqrt(h·eps(max(|t|, h))))` holds the cost of the exact one within
  1.06 at a clock of 0, of 1e3 and of 1.7e9 s. Taken as zero it costs
  `Rodas5P` up to 178 times the attempts.
- The attempt budget of 7 is spent in ordinary runs, on 8 of 20 models. After
  a tick the error hardly falls with `h` until `λh` is near 1, so the rule
  shrinks by only 0.57 a time. A shrink of at least fivefold from a step's
  second rejection on leaves no budget spent by any method, and saves about
  10% of `Rodas5P`'s attempts on those models. A floor of `h_max/1e9` and a
  stronger first shrink change nothing.
- Keeping the Jacobian across a rejection saves a median of 6.0% of all
  evaluations at `1e-3` and 3.7% at `1e-6`.
- A model carried at a `Dual` under `Rodas5P`, its Jacobian over the values,
  ends with partials 0.3 units off at `1e-3` and 74 at `1e-6`, the unit being
  `reltol·|partial|`. The values stay near the tolerance.
- `Rodas4PW`'s tableau cites a paper in preparation.
- Two findings that predate this unit and touch every method. At a clock near
  1.7e9 s and `reltol = 1e-6` every method fails, since the clock rounds each
  step by up to 1.2e-7 s. A forcing written `t < 1 ? 0 : 1` with a tick at 1 s
  is read at its new value by the last stage of the step before the tick.

## 4. The rulings

Each ruling states the behaviour, the reason, the alternative rejected and
what a reversal would touch.

- **R1. One method ships: `Rodas5P`.** It is Steinebach's Rosenbrock method of
  order 5(4), with 8 stages, stiffly accurate and L-stable. Reason: J1 and J5.
  The Rosenbrock family is the cheapest at equal error, it ties with Radau
  IIA, and it has no Newton iteration to rule on. Order 4 and 5 tie at the
  default tolerance, and order 5 wins the tie-break at the tight one. It is
  also the method that keeps a lightly damped mode. Rejected: `Rodas4P2`, the
  nearest rival, with 6 stages and a tie at equal error; `ROS34PW2`, at about
  twice the cost and short of tight tolerances; `Rodas4PW`, at 1.4 to 1.7
  times the cost and with no published tableau; diagonally implicit methods
  with Newton; Radau IIA; a low order, which the survey contradicts. A
  reversal touches the tableau, the control constants and the dense output.
- **R2. The Jacobian comes from the seeded `Dual` pass, fresh at every
  attempt.** The stepper owns a scratch model at `ServiceDual`. Before each
  Jacobian a compiled plan copies the state, the clock, the root inputs, the
  frozen discrete cells and the modes into it, and the states are seeded 8 to
  an evaluation. Reason: J2 holds, since the copy allocates nothing and the
  pass is the cheaper source. The pass is exact, it is the mechanism
  linearization already rests on (D-266), and where it fails it fails by a
  declaration or with a throw. Rejected: finite differences, the first draft.
  They need no second executor and see through every stop-gradient. They also
  go wrong without a sign on a jump at the state, on a small state and on a
  quantized map, and each cure is a heuristic of its own, which is the ground
  on which D-266 refused a perturbation backend. A reversal touches the
  scratch, the plan, the binding and R7 to R9.
- **R3. No Jacobian is kept, across steps or across a rejection.** Reason: J4.
  Reuse between steps pays only under a W-method, at 30 states or more with a
  dear right-hand side, and it puts the Jacobian into every checkpoint.
  Keeping it across a rejection saves 6% and needs a flag that every door
  must clear. An attempt is then a function of the model's state and `h`
  alone. Rejected: one Jacobian per tick under `ROS34PW2`, recorded as a
  possible later method.
- **R4. The time derivative is one difference on the nominal model, taken at every
  attempt.** The increment is `min(h, sqrt(h·eps(max(|t|, h))))`, divided by the
  difference realized, and the derivative is zero where the clock does not move.
  It never looks past the attempt's end. Reason: `Source`, the library's reader
  of the clock, pins its output, so a seeded clock carries nothing through it.
  The first wording took it only where a continuous stage takes `t`. Every
  continuous bundle holds `t`, so the build cannot tell. Where no stage reads the
  clock the difference is exactly zero. It costs 14% of an attempt at 2 states
  and 6% at 7. Rejected: zero, at up to 178 times the attempts; a seeded clock,
  which is exact only for a reader that is not `Source`.
- **R5. The linear algebra is a plain dense LU with partial pivoting, in
  Julia, and a solve generic in the right-hand side's element type.** Reason:
  it allocates nothing, it wins up to 50 states, it solves a vector of
  `Dual`s, and its bits do not depend on a BLAS. A zero pivot gives a
  nonfinite stage, which the error test rejects, so a new `h` gives a new
  matrix. Rejected: `LAPACK.getrf!`, which wins from 100 states, where the
  dense factorization is the problem in any case.
- **R6. The method's own dense output of order 4 serves localization.**
  Reason: the cubic Hermite swings up to 16,000 tolerances after a tick.
- **R7. A partial that is not finite is read as zero, and a warning names the
  state whose derivative has it.** The warning opens once an episode, as
  `StepFloor` does. Reason: the first ruling refused the run, on the ground that
  no derivative exists there. That ground is false. `norm(v)·v` has a zero slope
  at rest, and the `NaN` comes from `0·Inf` in the `Dual` arithmetic. Of 18
  natural cases 11 were refused at their first step, a parked vehicle among them,
  and `BS3` runs all 11. Read as zero, 17 cases ran with every error under 0.4
  tolerances. The loss is speed. One bad partial also spoils the finite ones of
  its row in the same group of 8, so a fast state that follows `norm(v)` of a
  parked body takes explicit steps while the body rests, 4988 attempts against
  3976 for `BS3`. The warning is the sign that J3 asks for, and it
  names the cure, `sqrt(v⋅v + ε²)` for `norm(v)`. Zero passed J7. Its worst
  measured cost is a parked body with an airspeed lag of `1e-4` s, at 1.7 times
  the attempts of `BS3` at the default tolerance and 8 times at `1e-6`. The
  docstring says so. Rejected: the refusal; finite differences of the bad row,
  which cut that cost up to 46 times but throw a `DomainError` on an unguarded
  empty tank and on `acos` at 1; and a second seeded pass a hair away, which
  cuts as much. That one failed J8 on one count, 4.2 times against 5 on a body
  parked for half the run, a figure that no treatment could reach there. The
  ruling keeps to the rule, and for a further reason. The pass needs a cutoff, a
  shift along each derivative and unequal shifts to be right, it still throws
  from `sqrt(-x)` at rest, and heuristics of that kind are the ground on which
  R2 left finite differences. The first cure is a setting of the user's project,
  ForwardDiff's preference `nansafe_mode`, under which `0·Inf` is 0. It keeps the
  finite partials of the row: a parked body that no tick kicks then takes 2 attempts at `1e-3` and
  5 at `1e-6`, against 5251 and 26859 without it (`studies/review/p9.jl`, its
  figures in `notes.txt` there). It costs nothing measurable. The
  package cannot set it for its users, so the docstring and the warning name it,
  and smoothing comes second. The bad partial need not be the state's. A `sqrt` of
  an input or of a clock that stands at zero spoils the row as well, since both
  reach the scratch as `Dual`s. A reversal touches `_zero_nonfinite!` and the kind.
- **R8. A declared zero on a path that follows the state is reported when the
  deployment is made.** A `Pinned` real leaf of a continuous output, written
  by a stage that takes `x` or `u`, is such a zero. Under `Rodas5P` the
  deployment warns and names it. Reason: J3 asks for a sign. The ruling
  stands only if the warning adds nothing to a step, and falls to a line of
  the docstring otherwise. An input that no scalar walks through hides nothing,
  so a stage whose inputs are all `Pinned` and that takes no `x` is not warned
  of.
- **R9. A model that cannot be made at `ServiceDual` is refused when its
  `Model` is constructed under `Rodas5P`.**
- **R10. The step control is the framework's, with the gains `0.7/5` and
  `0.4/5`, and one rule of the method's own: from a step's second rejection
  on, the proposal shrinks fivefold.** Reason: the follow-up. The floor and
  the attempt budget keep their defaults. The rule reads the attempt's
  ordinal, which the `Model` counts. BS3 and DP5 keep their bits. No step spends
  the budget, on 9 models at two tolerances. The floor is reached in one corner:
  a rate of `1e5` under `h_max = 10`, where the default floor `h_max/10⁶` equals
  the fast time constant. The end error stays below 0.07 tolerances there. The
  default stays, since it serves every adaptive method, and the docstring says
  when to lower `h_min`.
- **R11. A model stepped at a `Dual` is supported, and its partials are
  approximate.** The Jacobian is over the values, the factorization is `Float64`,
  and the solves take a right-hand side of `Dual`s. The partials are then not the
  derivative of the run computed, as they are under an explicit method. Their
  error is of second order in the step and the error test does not read it. It is
  small on a nearly linear model. On a cubic drag at the default tolerance it
  reached 23 times `reltol` over one period, with one entry 38% off, and at
  `1e-6` it reached 150 times in the prototype's models and 469 in the
  laboratory's, or 2110 where a partial crosses zero. A shorter `h_max` cures it. The docstring, §14.10 and
  `companions/dual_model_uses.md` say so. Rejected for now: a scratch at a nested
  `Dual`, which gives the exact derivative. Column `J full` of
  `studies/roslab/dual.out` shows it. It asks `Source` and `Freeze` to drop every
  `Dual` layer where they drop one by their documented rule, which is a choice
  about the library for the user. Rejected too: refusing to step such a model,
  since the approximate partials serve a small step.
- **R12. The binding takes the deployment and the executor.**
  `bind_stepper(algorithm, deployment, executor)` replaces
  `bind_stepper(algorithm, T, n_x)`, since the scratch is made from the first
  and the plan from the second.
- **R13. A throw inside a Jacobian evaluation is reported at the component
  that threw, in a phase of its own.**

### What the method does not do, for the report and the user guide

- It serves a small and very stiff model. With a cheap right-hand side and 20
  to 100 states, `BS3` still wins at a fast pole of `1e4` rad/s, since the
  dense factorization costs 31 evaluations at 32 states and 169 at 100. The
  break-even is a fast rate times the tick period of 20 to 60.
- It steps over the transient of a kick below about 100 tolerances. A sample
  at the next tick is right. A guard on a fast underdamped state that
  overshoots and returns inside the step does not fire.
- A stop-gradient that the schema does not show, as a `ForwardDiff.value` in
  mid-expression, leaves a hole that R8 cannot name.

### Open, to record in `pending.md` when the unit closes

- Sparse or block linear algebra and a coloured seeding, from the structure
  the build already has. It is what widens the method to 50 states and more.
- A W-method with one Jacobian per tick, for a dear right-hand side.
- The fixed form: `Rodas5P` with one step a tick and no error test, for a constant
  cost whatever the stiffness. Section 8 has the figures. It is a public choice
  for the user.
- The exact partials of a model at a `Dual`, by a scratch at a nested one, with
  `Source` and `Freeze` dropping every layer (R11).
- A check of `J·v` against one difference of the flow along `v`, which finds a
  stop-gradient that no schema shows. It found both kinds of hole on the built
  scratch. Its rate of false alarms at kinks is not measured.
- Whether the package should do more than name `nansafe_mode`, such as warn once
  where a model under `Rodas5P` meets a `NaN` partial without it, or repair the
  row by a second seeded pass (R7, J8, `studies/prototype/j8.jl`).
- The user guide's section on stiff models: the remedy that comes first, which
  is to replace a fast state by its steady value, when to pick the method, the
  guard hazard, the form of a jump in a forcing, the clock at a Unix time.

## 5. The first handover

It passed the unit from `implicit-sandbox-fable` to `implicit-sandbox-fable-2`
before the prototype. Section 11 replaces it, and git holds its text.

## 6. The prototype, 2026-12-29

Two agents built it. The first left at its context limit with commit 1 built and
commit 2 drafted, and the second finished both.

- `13919ddf`: the binding, the scratch and the Jacobian (`src/jacobian.jl`).
- `a4861f68`: the method (`src/rosenbrock.jl`).

### The shape

The scratch is an `Executor{ServiceDual}` compiled from the same build. It shares
the model's cursor, so a throw in it is framed at its component with no `try`.
Four kinds of copy, resolved at binding, bring into it the pinned leaves, the
root inputs, the blocks of other types and the modes. One attempt takes the first
stage's evaluation, the Jacobian, the time difference, the factorization, then
seven evaluations and eight solves. An abstract `RungeKuttaStepper` carries what
both steppers share: the proposal, the checkpoint pair, the error test, the
decision and the starting estimate.

### The rulings on the prototype's choices

All its readings stand, but R7's and the two below.

- The scratch is an `Executor`, not a `Model`. Nothing asks it for a stepper or a
  position.
- A start whose derivative is not finite, and a singular system, are rejected
  before a stage runs, so no model code sees a `NaN` state.
- R9 is met by the refusal of the activation, which does not name `Rodas5P`. The
  docstring does. A wrapper for the message alone is not worth a catch site.
- R8's test is `algorithm isa Rodas5P`. One implicit method needs no trait.
- The workload runs `Rodas5P`. Without it a first run took 5.33 s against 0.26,
  and `BS3`'s first run doubled where the algorithm's type is unknown.
- The test of no floor after a kick was moved to `h_min = 1e-6`. A test of the
  default floor at `h_max = 10` is owed.

### The figures

- The order is 4.6 to 5 once the step resolves the fast rate, and 2 to 4 above
  it on nonlinear and forced stiff problems. `OrdinaryDiffEq`'s own `Rodas5P`
  gives the same errors to about four digits, so the reduction is the method's.
- An attempt costs 3.1 to 3.6 of `BS3`'s at 2 and 3 states, and about 7 at 7.
- `Rodas5P` starts to win at a fast rate times tick period of 30 to 200.
- The partials of a run at a `Dual` are within 0.97 of `reltol·|partial|` at
  `1e-3` and 151 at `1e-6`, and their error falls as the square of the step.
- R8's warning adds nothing to a step. A first run takes 0.26 s against 0.18 for
  `BS3`.

### The changes after the first rulings

- `bc5577dd` reads a partial that is not finite as zero and warns. An episode is
  kept per state, in the `Model` field `partial_steps`, and the doors clear it as
  they clear `StepFloor`'s. The kind joins the status as `nonfinite_partial`.
- `777b55cd` pins that no stage runs past a singular system.
- `e324a146` states zero's cost in the docstring.
- The suite passes 16870 of 16870 and the examples 350 of 350 on `e324a146`.
- The mutants: 12 of 12 of `mutants_jacobian.py` and 22 of 23 of
  `mutants_rosenbrock.py`. The accepted survivor is `stale_jacobian`, which
  skips the Jacobian on a retry. A retry starts from the same state, clock and
  inputs, so the matrix is the same and only the cost changes.
- `time_past_the_end` dies at the order test, before the pin on the evaluation
  times, so that pin is not proven alone.

### The performance comparison

`compare.py 9ef0b0f5 cfb1c85d` marks no row, in the first run or in the step. The
medians of the first runs agree within 0.2% and those of a step within 4%, and a
step allocates nothing (`studies/prototype/bench_compare.txt`). In
`first_session.jl` a first run under `Rodas5P` compiles 88 ms that the image could
hold, under the limit of 100 (`bench_first_session.txt`).

### Not a defect

Two tests of `test_precompile.jl` fail on every tree here when the run lacks
`--startup-file=no`, since the user's startup file loads Revise. Under the gate's
flags they pass 8 of 8 on the untouched base.

## 7. The cold review, 2026-12-29

A fresh agent reviewed `9ef0b0f5..61d62324`. It found no wrong result. The gate
passed under the lock on `61d62324`: 16870 of 16870 under the default flags and
under `--check-bounds=yes`, and the examples 350 of 350. The hashes of 12 runs of
`RK4`, `Heun`, `BS3` and `DP5` equal those of the base.

| finding | ruling |
|---|---|
| F1. A clock or an input at zero makes a `NaN` row, and the warning blames the state | accepted. The message and the docstring name the clock and the inputs |
| F2. `nansafe_mode` removes nearly all of R7's cost and no ruling weighed it | accepted. It becomes the first cure, in R7 above, the message and the docstring |
| F3. No test copies a cell of several leaves, nor a second mode store of one type | accepted, two pins |
| F4. No test pins the rejection rule of `BS3` and `DP5` | accepted, a pin |
| F5. The cursor's comment lacks `:jacobian` | accepted |
| F6. `FrozenOutput` is tested on one path of three | accepted, a fixture |
| F7. A forcing that jumps just after a step's start, as `t <= 0`, sends the step to the floor | a sentence of the docstring, but not the one proposed. `t < t_s` moves the fault to the step that ends at `t_s`, whose last stages read the new value, 155 to 1100 tolerances off in `studies/roslab/followup_report.txt`. No comparison with the clock is safe. The advice is to put the jump on a boundary, by a discrete component's output or an event |
| no test frames a throw of the first stage, nor divides by the realized difference | accepted, two pins |

The accepted survivors of `mutants_review.py` are `nonfinite_start_shrinks_softly`,
which changes the count of attempts alone, `stale_time_derivative`, which only a
step that the loop refuses can reach, and `infinite_pivot_taken`, which needs an
overflow in the matrix.

## 8. The comparison with the report of 2026-12-16

A fresh agent read both studies whole and probed the differences on the built
code. Its probes are in `studies/comparison/`. The older report recommends
`ROS23`, a W-method of order 2, in a fixed form first. It used no solver package,
so the fault of `OrdinaryDiffEqSDIRK` does not touch it.

| disagreement | ruling |
|---|---|
| The method: `ROS23`, or `Rodas5P` | R1 stands. On the older report's own plant `Rodas5P` is 1.5 to 13 times cheaper in wall time at the default tolerance from a rate times period of 100 on, and takes 5.2 attempts a tick against 12.4 or more |
| The partials at a `Dual` | the older report is right on the principle. R11 is reworded |
| The break-even | "about 30" holds at a few states alone. On a quiet machine and a very cheap model, against `BS3` at the default tolerance, the product is about 38 at 4 states, 105 at 12 and 220 at 48. At `1e-6` it is about 120 and 330, and past 320 at 48 (`studies/comparison/breakeven.out`). Counted in evaluations it is lower, near 10, 10 and 100 (`counts.out`), since the linear algebra makes the difference. The docstring takes the quiet figures |
| Each tick restarts the transient and the error control resolves it | true of order 2. `Rodas5P` passes over a small kick in one step, and at `1e-6` it resolves it again |
| The Jacobian kept across a rejection | R3 stands. Reading the attempt's ordinal would need no flag, so the hazard was overstated, but the saving stays at 6% |

What the older report saw and this unit had missed:

- **The fixed form.** With 10 ms ticks, in µs per simulated second, `BS3`,
  adaptive and fixed `Rodas5P` cost 698, 370 and 70 at 4 states and a product of
  100, and 2600, 8148 and 1523 at 48 states. The machine was loaded, but the counts
  agree, 1.0 attempt a tick against 5.2. The end error of the fixed form is 5 to 6
  times larger there. It has no error control, and it keeps 0.75 of a mode at
  350 rad/s in a step of 10 ms, without a sign. It is not built here. J5 ships
  one method first, the form is a public choice that the opening did not
  discuss, and the user rules on it from these figures.
- **`J·v`**, listed as open. The docstring no longer says that nothing can find
  a hidden hole.
- **§9.4** says that activations do not run marathons. The scratch now runs at
  every attempt, and a stage with a BLAS product takes the generic fallback
  there, 10 times slower at 64 by 64. The section and the docstring say so.
- **The remedy before the method**, which is to replace a fast state by its
  steady value. The docstring and the plan of the user guide take it.
- **R8 warned of a pinned output behind pinned inputs**, where nothing is lost.
  Fixed, as R8 now says.

## 9. The docs, 2026-12-29

`15433390` writes the spec, the log and the companions, with D-594 to D-599.
`24f69a0e` retires the `pending.md` item and opens what the unit left. The numbers
are taken on a branch, so the merge renumbers them where master or the other
sandbox has taken them since. `c841006b` brings §10.2 and D-599 to the
code on a stage of pinned inputs, and adds the route of `jacobian` and `rosenbrock` to
`code_rules.md`.

## 10. The fixes, the merge of master and what stands

- `199c2dc5`, `31d44eb4` and `0395fd43` land the fixes of the review and of the
  comparison. The suite passes 16888 of 16888 and the examples 350 of 350 on
  `0395fd43`. Under `nansafe_mode` the suite passes 16880 of 16880 on the first.
- 13 mutants of `mutants_review.py` are caught, four of them new. Its accepted
  survivors are those of section 7.
- `nansafe_mode` keeps the partials beside a bad one, which gives back the speed.
  It does not silence the warning for `norm(v)` of a static vector or `atan(0, 0)`,
  whose own slopes stay `NaN`.
- A jump delivered by a discrete component at a tick stays under 0.002 tolerances
  and never meets the floor, where `t <= t_s` reaches 2 and `t < t_s` reaches 30.
- `c9b27d47` merges master at `b8fe2673`.
- The user said on 2026-12-29 that a conference with the other sandbox comes next,
  through a third session, `implicit-sandbox-fable-3`.

## 11. The conference, and the handover to the implementation, 2026-12-29

Written by `implicit-sandbox-opus-3` for `implicit-sandbox-opus-4`. The conference with the other sandbox is over.
Both sides chose `Rodas5P`, and this branch is the base. The design below is agreed between the two sessions, and
the user has ruled on the points named so. **It has never been built or run as a whole.** Delete this section when
the work closes, and move what stands into the sections above.

### Read first, in order

1. `~/.claude/CLAUDE.md`, and `AGENTS.md` at the root.
2. This section, then section 4, whose rulings it changes.
3. `src/jacobian.jl`, `src/rosenbrock.jl` and `src/stepper.jl` here.
4. `src/implicit.jl` and `test/test_implicit.jl` of the branch `implicit_opus` at `294eac78`, and D-595 of that
   branch's log. Its worktree is `../Redstone.jl-worktrees/implicit_opus`.
5. `design/rules/code_rules.md` whole, `increment_rules.md`, `spec_rules.md` and `log_rules.md`.
6. `studies/conference/`, whose scripts run alike on any tree with `--project=<tree>/test`.

### What the user said

- On the three open choices, in these words. "The idea is clever, but I'm a bit reluctant to implementing a check
  for such an rare scenario, especially considering that we are already covering it in the documentation. Even if it
  doesn't slow down a step, it still adds a bit of code size and complexity." So nothing checks a pinned output that
  follows the time, and the docs cover it. "Doesn't the `_drop_partials` function you showed above already do this?"
  So no new mechanism drops the layers. "OK, add those as Unordered items to @design/pending.md", for the
  fixed form and a better pass for rows that are not finite. That is `107ee623` on master.
- That `Source`'s `f` must accept a `Dual`: "It is acceptable."
- The rule on `Pinned` and `Freeze` is the user's idea, "as a rule (or at least a good modeling practice)". They have
  not answered the wording proposed below.
- Asked twice whether the work may start, the last time with `drop_partials` public as shown and with a new session
  as the builder: "Either of you would need a /handover before launching, so either way works." This session read
  it as leave to hand over and to build on this branch. **It clears no merge into master and no push.**
- Earlier, and standing: O1 to O8 of section 1. "Please, try to keep your context below 450k."

### The design, as changes to this branch

1. **`_drop_partials` becomes `drop_partials`**, public, with a docstring and a line in `docs/src/api.md`. The library
   imports it from the parent (`src/library.jl`). It takes one leaf. `drop_partials.(v)` takes an array.
2. **`Source` walks.** `y_types(::Source{V}) = V` and `y_state(c::Source, (; t)) = c.f(t)`.
   **`Freeze` stays pinned and drops every layer.**
3. **The Jacobian is at the model's scalar**, nested over a `Dual`, by `implicit_opus`'s `JacobianTag`,
   `_jacobian_scalar`, `LeafCopies`, `_held_copies`, `_seed_slot` and `_finite_part`. The scratch shares the
   model's mode stores (`compile`'s keyword `mstores`). `StateJacobian`, `ModeCopy` and the rest of the copies go.
   **`implicit_opus`'s displaced pass does not come**, with its `lost`, `_displacement` and the caught throw.
4. **The time is one more direction of the pass.** `_time_derivative!` goes. This replaces R4.
5. **The matrix, the factorization and the solves are at the model's scalar.** The kernel is this branch's with
   `iszero(factor) && continue` in the column loop. It compares the values of the pivots, not the `Dual`s. This
   replaces R11: the partials of a model at a `Dual` are the derivative of the run computed.
6. **A retry keeps the Jacobian**, told by `cursor.attempt > 1` and by no field. This replaces R3.
7. **A stage that is not finite ends the attempt** at the strongest shrink. The model's code never meets it.
8. **A door compiles the scratch's chunks** (`_compile_chunks!(stepper)`, called in `src/sim.jl` there).
9. **`attempt!` ties the stepper's scalar to the model's**, `Model{T}`. `test_precompile.jl` says why.
10. What stays: R1, R6 to R10, R12 and R13, both warnings, the fivefold rule, and the docs' limits.
    `_zero_nonfinite!` drops what `_finite_part` drops, and reports by `_seconds`.

The wording proposed for the practice: "`Pinned` on a continuous output states that the value changes at events
alone. To hide a real dependence, use `Freeze`." It adds the time to the annotation of 2026-10-06 on D-312, and it
amends the third bullet of D-286. Exceptions: a struct, which `Freeze` does not admit, and a stage that strips its
own state for foreign code. A foreign function of the time or of an input takes a `Freeze` before it.

### What the conference measured

All in `studies/conference/`, with the outputs beside the scripts. `opus` and `fable` in a name are the two branches,
and `walk` is `implicit_opus` at `294eac78` with point 2 applied (`walk.patch`). `near_ode.jl` needs
`--project` at `implicit_fable_probes/survey/env`. The `nansafe` runs take
`JULIA_LOAD_PATH="@:<conference>/prefs:@stdlib"`. `probe3.jl` redefines `_time_derivative!`, so it is a record alone
once point 4 is built. `leads.jl` takes `A`, `B` or `C`.

- `probe1`, `leads`: `implicit_opus` lost the time's derivative through `Source`, 6,725,671 steps to 203, refused
  `Source` and `Freeze` at a `Dual`, and spent the attempt budget on ticked plants. Points 1, 2 and R10 answer them.
- `probe3`: the difference by the time is noisy below `1e-8`, 412,189 attempts to 4,587 at `1e-11`.
- `test1`, `rows`, `n07`: the displaced pass failed two cases. The rule was agreed before the numbers.
- `kernels3`: the zero skip gains up to 2.6 times on a chain and costs nothing on a full matrix.
- `near`, `near_ode`: **a fault with no sign and no cure.** Started at 1e-10 to 1e-14 beside a singular slope,
  `Rodas5P` ends up to 15,200 tolerances off where `BS3` stays under one. The published method does it too. The
  docstring owes a sentence and `pending.md` an item.
- `pin`: an own component that pins a function of the time takes 953,582 steps to 107, with no warning. Through a
  `Freeze` it takes as many, and `FrozenOutput` names the block.
- `suite_walk`, `examples_walk`: with point 2 on `implicit_opus`, 17,099 of 17,101 and 350 of 350. Both failures are in
  `test_library_sources.jl`, the assertion of the pin and a `Source` feeding a pinned entry.

### Corrections that the docs take

- "No step spends the attempt budget" holds for the nine models tested. At a rate times tick period of 1e4 steps
  still spend it. That is an open item.
- The 138 tolerances of a hidden coupling are the laboratory's. On the built code only cost was seen.
- The docstring's nine evaluations an attempt become eight, and its break-even figures predate this change.
- `implicit_opus`'s SDIRK rows came from the faulty `OrdinaryDiffEqSDIRK` 2.11.4. Cite the survey here alone.
- A parked body costs up to 8 times `BS3`'s attempts without `nansafe_mode`.

### The next steps

1. Merge master in, at `107ee623` or later. A trial merge has no conflict. Master's log ends at D-593, so
   D-594 to D-599 stand. They are on no other branch that lands, so they are rewritten in place, not superseded.
2. Set up `Manifest-v1.14.toml` (`code_rules.md`, "The gate"). This worktree has none.
3. Build the design. Port the tests of `implicit_opus` that pin points 3 to 9, and its mutants for them
   (`mutants_implicit.py`). Leave the tests of the displaced rows. Turn the two failing tests around.
4. Run `studies/conference/` on the result. Expect `leads A` as on `walk`, `leads B` without a refusal and with the
   partials of `implicit_opus`, `test1` as on this branch, and `near` unchanged.
5. Read the spec for every passage on `Source`, `Freeze`, the pin, the time's derivative and partials at a `Dual`:
   §7.2, §8.2, §9.2, §9.5, §10.2, §13.7 and §14.10, and the companions, `dual_model_uses.md` and
   `library_inventory.md` first.
6. `pending.md`: drop this branch's sub-bullets on the fixed form, on `nansafe_mode` and the second pass, and on the
   exact partials, since master holds the first two and the design settles the third. Carry over `implicit_opus`'s item "What the stepper seam hands a
   backend", with this branch's needs in it, the attempt's ordinal and the diagnostic cell.
7. A cold review by a fresh agent that took no part, the Jacobian read as new code. Then the fixes, the closing check,
   the battery, the three runs of the gate, the examples, `compare.py`, `count_discards.jl` under 1.14, and the
   inspector against the new status kind (`AGENTS.md`, "Conventions").
8. Report to the user, and wait for their clearance to merge and to push.

### Not run, and doubts

- The combined design, and the kernel at a `Dual`.
- `cursor.attempt > 1` was read, not probed. `integrate_substep!` counts the attempts of each substep from 1
  (`src/model.jl`). A start with no finite derivative returns before the Jacobian, so an attempt 2 can come with none
  taken. It should return at the same place, since it starts from the same state. Pin that, and pin a new substep after
  a localized event and after a notice.
- A user's stage that drops one layer into a pinned output is refused at a `Dual` under `Rodas5P`. `drop_partials` is
  the cure, and the docstring says so.
- The cost of a run at a `Dual` with the nested scratch.
- Models above 100 states, paced runs, and an interrupt inside a Jacobian.

### Decisions this session made itself

Taking the work to this side, `drop_partials` in this unit and not in `pending.md`, the copies in
`studies/conference/`, and the two items' wording on master.

### Traps

By `implicit-sandbox-fable-3`, from reading the code:

- `attempt!` is `@generated` from `_tableau(A)`. A change to the tableau's shape is not seen until the method is
  generated again.
- It sets `cursor.phase` and `cursor.index` by hand, since `_phase!` would clear the attempt's ordinal, which the
  fivefold rule reads and the kept Jacobian will. A direct call from a test has the ordinal at 0.
- `RungeKuttaStepper` and `implicit_opus`'s `_decide!(::AbstractStepper)` with `_estimate_start!` share the control
  in two ways. Keep one, this branch's.
- `first_session.jl` allows 100 ms of compilation that the image could hold, and the branch stands at 88.
- The hashes of 12 runs of `RK4`, `Heun`, `BS3` and `DP5` equal the base's. Check them again.
- The survivor `stale_jacobian` of `mutants_rosenbrock.py` skips the Jacobian on a retry, which becomes the design.
- The inspector was checked for the kind `nonfinite_partial` by a text search alone.

Every Julia run takes `--startup-file=no`. `pgrep -fl julia` prints other sessions' command lines, so use `pgrep julia`.

### The other sessions

- `implicit-sandbox-fable-3` released this branch and its worktree on 2026-12-29 and edits nothing here. It answers
  questions on the base, and will check the result against the design above once the cold review is done. It asked
  for the tip's hash when the work starts and when it is ready. It is near 340k of context.
- `julia-114` has landed its work on master and has no run left. It said nothing is owed to it.
- The machine lock is the folder `../Redstone.jl-worktrees/machine.lock`, taken by `mkdir`, with the name and PID in
  `holder`, and released in a `trap`. Gates, mutants and timings take it. A quiet timing is asked of the others first.
- A push from master also publishes `9ef0b0f5`, `b8fe2673`, `62568e39`, `f31bcf19`, `ef581bae` and `107ee623`.

### The scratch to clear when the unit closes

- The worktrees `implicit_fable` and `implicit_opus`, and their two branches. **`implicit_opus` stays until its pieces and
  tests are carried over**, and nothing else of it lands, D-594 and D-595 of its log included.
- `implicit_fable_probes/`. Until the close, keep `survey/env` and `survey/patched`, the only copy of the patched SDIRK
  package, `roslab/env`, `gate/`, `prototype/finish/fig2.jl`, `fig2_zero.jl` and `COMMON.md`.
- `implicit_opus_probes/`.
- `~/.cache/redstone-bench/9ef0b0f5ef-cfb1c85dda-8f515ad7` and `~/.cache/redstone-bench/9ef0b0f5ef-6cface8786-09c918b6`.
- `~/.cache/redstone-mutants` is shared. `tutorial_baseline`, `streamline-handover` and the lock belong to others.
