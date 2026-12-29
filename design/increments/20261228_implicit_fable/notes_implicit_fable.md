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
  the Jacobians. That cuts the evaluations to 0.81 at 40 states, 0.20 at 50 and
  0.13 at 100. The factorization is not reused, since the step length repeats to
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
- **R2. The Jacobian comes from the seeded `Dual` pass, once a substep.** The stepper
  owns a second executor at a `Dual` over the model's scalar. Before each Jacobian a
  compiled plan copies the state, the clock, the root inputs and the frozen discrete
  cells into it, and the states are seeded 8 to an evaluation. The mode stores and the
  cursor are the model's own. Reason: J2 holds, since the copy allocates nothing and the
  pass is the cheaper source. The pass is exact, it is the mechanism
  linearization already rests on (D-266), and where it fails it fails by a
  declaration or with a throw. Rejected: finite differences, the first draft.
  They need no second executor and see through every stop-gradient. They also
  go wrong without a sign on a jump at the state, on a small state and on a
  quantized map, and each cure is a heuristic of its own, which is the ground
  on which D-266 refused a perturbation backend. A reversal touches the
  scratch, the plan, the binding and R7 to R9.
- **R3. A retry keeps the Jacobian, and no step does.** Reason: J4 for the steps. Reuse
  between steps pays only under a W-method, at 50 states or more with a
  dear right-hand side, and it puts the Jacobian into every checkpoint. A retry starts where
  the attempt before it did, and the cursor's ordinal tells one, so no flag is needed. It saves
  11% of the evaluations at `1e-3` on the ticked plant of `leads C`. Rejected: a Jacobian at every
  attempt, the first form built; a clock kept beside the matrix, which every door must clear; one
  Jacobian per tick under `ROS34PW2`, recorded as a possible later method.
- **R4. The time is one more seeded direction, after the states, and `Source` walks.** Reason:
  the partials are exact for every stage that reads the clock, at no evaluation where the
  states leave a slot free. `Source` was the one block that hid the clock. The user ruled that its
  `f` accept a `Dual`. Rejected: one difference on the nominal model, the first form built, which is
  noisy below `1e-8`, 412,189 attempts against 4,587 at `1e-11`; zero, at up to 178 times the attempts.
- **R5. The linear algebra is a plain dense LU with partial pivoting, in
  Julia, at the model's scalar, and it skips the absent couplings.** The values alone pick the
  pivots. Reason: it allocates nothing, it wins up to 50 states, and its bits do not depend on a
  BLAS. The skip gains up to 2.6 times on a chain and costs nothing on a full matrix. A zero pivot
  gives a stage that is not finite, which ends the attempt, so a new `h` gives a new
  matrix. Rejected: `LAPACK.getrf!`, which wins from 100 states, where the
  dense factorization is the problem in any case, and takes no `Dual`.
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
  the budget, on 9 models at two tolerances. At a rate times tick period of 1e4 some still do. The floor is reached in one corner:
  a rate of `1e5` under `h_max = 10`, where the default floor `h_max/10⁶` equals
  the fast time constant. The end error stays below 0.07 tolerances there. The
  default stays, since it serves every adaptive method, and the docstring says
  when to lower `h_min`.
- **R11. A model stepped at a `Dual` is supported, and its partials are the derivative of the run
  computed.** The scratch nests a second `Dual` under a tag of its own, and the matrix and the solves are
  at the model's scalar. `drop_partials`, public, drops every layer of a leaf, and `Freeze` uses it. A
  user's stage that drops one layer into a pinned output is refused there. Rejected: the Jacobian over
  the values, the first form built, whose partials were up to 23 times `reltol` off at the default
  tolerance and 2110 at `1e-6`.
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
before the prototype. Git holds its text.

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
| The break-even | "about 30" holds at a few states alone. On a quiet machine and a very cheap model, against `BS3` at the default tolerance, the product is about 38 at 4 states, 105 at 12 and 220 at 48. At `1e-6` it is about 120 and 330, and past 320 at 48 (`studies/comparison/breakeven.out`). Section 11 has the combined design's. Counted in evaluations it is lower, near 10, 10 and 100 (`counts.out`), since the linear algebra makes the difference. The docstring takes the quiet figures |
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

## 11. The conference and the combined design, 2026-12-29

Both sandboxes chose `Rodas5P`. `implicit-sandbox-fable-3` and `implicit-sandbox-opus-3` agreed on one design over this
branch, with parts of `implicit_opus`, and `implicit-sandbox-opus-4` built it. Section 4 states it as built, and git
holds the handover. Sections 6 to 10 describe the first form, and their figures are its own.

### What the user ruled

- Nothing checks a pinned output that follows the time. The docs cover it.
- `drop_partials` is public, in place of a new mechanism for the layers.
- `Source`'s `f` must accept a `Dual`: "It is acceptable."
- The fixed form and a better treatment of the rows that are not finite are items of `pending.md` (`107ee623`).
- `Pinned` against `Freeze` "as a rule (or at least a good modeling practice)" is the user's idea. They were shown the wording
  of §8.2 and D-600, with its two exceptions, and answered "Wording is fine."
- Nothing said so far clears a merge into master or a push.

### What was taken, and from where

From `implicit_opus`: the walking `Source`, the nested scratch and its tag, the copies by leaf, the shared mode stores, the
clock's direction, the end of an attempt at a stage that is not finite, the compile of the scratch's chunks at a door
and, at first, the tie of the two scalars in `attempt!`. From here: the tableau, the control with its fivefold rule, the partials that
are not finite, the warnings and the kernel. The displaced pass of `implicit_opus` stays behind, since it failed two
cases.

### Choices made while building

- `_factorize!` returns nothing. The first form returned the column with no usable pivot, for a rejection of its own. A
  singular matrix now reaches the one rejection of a stage that is not finite. An infinite pivot, which needs an
  overflow, gives its state a stage of zero, as exact arithmetic would.
- `_zero_nonfinite!` reads the derivative by the time too, so `sqrt(t)` from zero warns.
- The clock's derivative has an entry of its own, D-600, and D-594 to D-599 are rewritten in place.
- `mutants.py` replaces the three sets of the first form.

### The figures

All in `studies/conference/`, `built` in a name being this design.

- `leads A`: a forcing through `Source` takes the steps of the same forcing in the component. `leads B`: nothing is refused at a
  `Dual`, and the partials are within 6.75 `reltol` at `1e-3` and 1.92 at `1e-6`, where `DP5` has 1.13. `leads C`: the steps
  of the first form, with 11% fewer evaluations at `1e-3`.
- `test1` and `near` are as for the first form, but for the case on `sqrt(t)`, by 2%.
- `tie`: a doubt of `implicit-sandbox-fable-3`. A seeded clock that stands exactly on `t_s` is greater than it, so the pass
  takes the later side of `t > t_s`. On five models at two tolerances the attempts are those of the pass on the flow's side,
  but in one, where they are 266 evaluations against 234 and the error 0.6 tolerances against 52. No defect by its rule.
- A local rule by finite differences, as a C table's, differences its own slope at a nested `Dual`. A step of `sqrt(eps)`
  gave -2.0 for a slope of -0.96, so §14.10 asks for a longer one there.

### The cold review of the combined design

It is `studies/review/combined_review.md`, on `f8bea519`. It found no defect in the numerical code. The gate passed there in its
three runs, 16,993 of 16,993 in each.

| finding | ruling |
|---|---|
| 1. "`BS3` stayed under one" is false | accepted. Its worst is 1.65 tolerances, so "under two" in the log and `pending.md`, and "within twice it" in the docstring |
| 2. §13.4 describes an evaluation for the time alone | accepted, the sentence is gone |
| 3. A companion limits exact partials to explicit methods | accepted, master's sentence is back |
| 4. Two citations in the log do not support their sentence | accepted. One Jacobian per tick pays from 50 states, not 40, in D-596, in R3 and in section 3. D-597 cites `test1_fable_nansafe.txt` |
| 5. Eight faults that no test catches | accepted, eight pins. The mutants join `mutants.py` |
| 6. The Jacobian's frame has a branch on the attempt that no run reaches | accepted, removed |
| 7. Two helpers seed a value | accepted. `_seed` calls `_seed_slot`, both in `model.jl` |
| 8. The retry rule rests on pure stages | accepted, a sentence in D-596 |
| 9. A model with no continuous state is refused where a block takes no `Dual` | no change. The spec's rule covers it, and an exception would need a rule of its own |

Its accepted survivor is `chunk_size_of_its_own`, since the width of a chunk changes no result.

### The closing measurements, 2026-12-29

Taken on the branch with master at `c1be478c` in it. The files named here are in `studies/conference/`. The logs of the mutants, of the
`nansafe_mode` suite and of the docs build were not kept.

- `mutants.py`: 72 of 74 caught. `one_tag_for_both` showed a missing pin. A stage that drops one layer and multiplies meets the two
  scalars, which ForwardDiff refuses under two tags and gets wrong in silence under one. The pin is in `test_rosenbrock.jl`.
- `stepper_untied_from_the_model` showed that the tie of the two scalars in `attempt!` does nothing in this form. `test_precompile.jl`
  passes without it, and `count_discards.jl` gives the same counts beside Measurements, Unitful, Symbolics and
  OrdinaryDiffEq, 8, 23, 29 and 28 (`discards_tied.txt`, `discards_untied.txt`). The tie, its comment and its mutant are gone.
- The 12 trajectory hashes of the explicit methods equal master's (`hashes_built.txt`). The suite passes 17,002 of 17,002 under `nansafe_mode`. The docs
  build, their doctests included.
- `compare.py master .` marks no row. The first runs agree within 1% and the steps within 3%, and a step allocates nothing
  (`bench_compare_built.txt`).
- `first_session.jl`: `Rodas5P` shares under 10 ms with the image, where the first form had 88. `h_max_start` stands at 93 and 95 against
  99 to 103 on master, beside the limit of 100, and is not this unit's (`bench_first_session_built.txt`).
- The break-even against `BS3`, as the rate times the tick period, at 4, 12 and 48 states (`breakeven_built.txt`):

  | the run | `reltol = 1e-3` | `1e-6` |
  |---|---|---|
  | two seconds, over half of which the ticks hardly move the actuator | 35, 90, 190 | 100, 300, 970 |
  | the first second alone, where they kick it hard | 65, 130, 290 | 110, 340, 1090 |

  At `1e-3` stability holds `BS3`, which takes the same steps in both, and `Rodas5P` takes 2.6 to 4.1 a tick in the first row and 4.2 to
  5.9 in the second. The quiet second alone breaks even lower at
  `1e-3`, under 10 at 4 states and about 40 at 12, by the closing check's run on a loaded machine. The first form's figures, 38, 105 and 220, are of the first row.
- An attempt at `ServiceDual` costs 1.9, 2.9 and 3.9 times one at `Float64` under `BS3`, and 2.6, 4.3 and 6.9 times under `Rodas5P`.

### The closing check

A fresh agent read the fixes and the docs at `fd9a7fc9`. It found no defect in the code and no use for the tie that was dropped. Its four
findings are accepted and fixed: the docstring gave the break-even for the wrong ticks, `pending.md` still named the tie, and the notes and
the log had small inaccuracies. The examples passed 350 of 350 on that tip, and `count_discards.jl` under Julia 1.14 marks no package.

## 12. The close

`implicit-sandbox-opus-5` took the closing work over on 2026-12-29. Git holds the handover it worked from.

### Not run

- A model above 100 states, a paced run, and an interrupt inside a pass of a `Simulation`. The second cold review ran one on a
  `Model` alone, and a restore and an `init!` after it gave a clean run's bits.
- The local rule of §14.10 as a component at a nested `Dual`. A short script ran it on a sine.
- The inspector's suite. A text search found that it calls no name that changed, feeds no pinned entry from a `Source`, and has one
  `Source` function, which takes a `Dual`. So no pin bump is owed by this branch.

### Merged

The user cleared the merge and the push on 2026-12-29. Master took `1d14b685` as a fast-forward, after the gate had passed on it,
17,006 of 17,006 in each of its three runs, and the examples. `implicit-sandbox-fable-3` had checked it against the design of the
conference and found no defect.

CI passed on it, in all eight jobs of the suite.

The record needs nothing more of `implicit_fable_probes/`. The survey's private copy of `OrdinaryDiffEqSDIRK` 2.11.4 is kept as
`studies/survey/sdirk_2.11.4.patch`.

The record of the other solution is in `studies/implicit_opus/`: its notes, its mutants, the probes of its author and its two reviews,
and the branch `implicit_opus` as two patches on `9ef0b0f5`. The head of its notes says how to read them.

## 13. The handover of what is left, 2026-12-29

Written by `implicit-sandbox-opus-5` for `implicit-sandbox-opus-6`. `Rodas5P` is merged and published. What is left is to bring the
record of the other solution, the branch `implicit_opus`, into this folder, then a test, a stale line and the scratch. Delete this
section when that is done.

### Read first, in order

1. `~/.claude/CLAUDE.md`, and `AGENTS.md` at the root.
2. Section 11 and section 12 of this file.
3. `design/rules/code_rules.md` whole, before the test. Step 10 of `design/rules/increment_rules.md`, before the deletions.
4. `design/increments/20261228_implicit_opus/notes_implicit_opus.md` on the branch, by `git show implicit_opus:<path>`.

### The state

- `origin/master` is `1d14b685`, with the gate passed and CI green. Local master is ahead by design-only commits: `6c439637` and
  `7ac0bffb` of `redstone-design-docs-2`, `d6898efa` which closed this unit, and the commit of this note.
- `implicit-fable` stands at local master, its worktree `../Redstone.jl-worktrees/implicit_fable` clean. The main checkout is clean and
  on master. No run is going, and the machine lock is free.
- `implicit_opus` stands at `294eac78` on the base `9ef0b0f5`, its worktree clean. It was never pushed.

### What the user said

- They asked why `implicit_opus` and its probes were kept, since "1.6 GB is nothing to sneeze at on a 256 GB SDD", and then "Can't we
  bring the leftovers from `implicit_opus` to this increment's directory in `master`?"
- The four steps below were proposed to them, and they answered: "Yes, but do a handover first." That clears the steps as written
  here, the deletions included.
- **Nothing clears a push.** Their last clearance was for `1d14b685`.
- They have not answered whether to report the fault of `OrdinaryDiffEqSDIRK` upstream. Nobody was contacted.

### The next steps

Work in the worktree `implicit_fable` and bring master up by `git -C <main checkout> merge --ff-only implicit-fable`, as here. Take in
master first if it has moved. Each step is a commit of its own.

1. **The folder `studies/implicit_opus/`** in this increment's folder, about 300 kB.
   - From the branch: `notes_implicit_opus.md`, `mutants_implicit.py` and `probes/`, out of `design/increments/20261228_implicit_opus/`.
     Open the notes with a header that says where they come from, and that **the D-594 and D-595 they cite are the branch's own, in
     `design.patch`, and not those of `design/log.md`**. Drop their handover section or mark it as spent.
   - `code.patch`, from `git diff 9ef0b0f5 implicit_opus -- src test`, 91 kB.
   - `design.patch`, the same over `design` and `docs` without the increment's folder, 44 kB.
   - Never committed, from `../Redstone.jl-worktrees/implicit_opus_probes/`: `review/notes_review.md`, `review/mutants_review.py`,
     `review/p*.jl` with their small logs, `closing/notes_closing.md`, `closing/c*.jl`, `closing/pair.py` and `cures.jl`, about 45 kB.
   - Left out, as the user was told: the raw `methods/r2_*.txt`, which `results.txt` sums up, the logs, the edit scripts and the caches.
   - Check that both patches apply to `9ef0b0f5` and give the branch's files, before the branch goes.
   - Say in section 11 or 12 here where the folder is.
2. **The `BigFloat` test**, into `test/test_rosenbrock.jl`. In the branch's `test/test_implicit.jl` it is the testset "a `Rodas5P`
   attempt's end, its error estimate and the controller's three factors are the published method's", from line 188, with
   `rosenbrock_reference` and `coupled_pair` at lines 126 to 145 and the constants `PUBLISHED_*` above them.
   - It reads the estimate off `stepper.U[:, 8]`. This `RosenbrockStepper` keeps its stages in the tuple `k` and weighs them by the `e`
     of `_tableau`, so that line needs the estimate from there. The rest reads the seam and should stand.
   - Check on mutants that it catches a changed constant of `_tableau(Rodas5P)`. The second review's own five are in
     `studies/review/combined/mutants_review.py`.
   - Cite this log's entries. The routed files are `rosenbrock jacobian diagnostics`.
3. **The stale line**, `design/increments/roadmap_api_audit.md`, line 333. It says that `bind_stepper` widens from `(algorithm, T, n_x)`
   if the seam becomes public. It takes the algorithm, the deployment and the executor since D-595. The branch's wording is in its
   diff of that file.
4. **The deletions**, after the first step is committed and checked. All of it was looked through on 2026-12-29.
   - `implicit_opus_probes/` (1.6 GB), `implicit_fable_probes/` (457 MB) and `implicit_review_probes/` (92 kB), all under
     `../Redstone.jl-worktrees/`.
   - `~/.cache/redstone-bench/9ef0b0f5ef-6cface8786-09c918b6` and `~/.cache/redstone-bench/9ef0b0f5ef-cfb1c85dda-8f515ad7`, 543 MB.
   - The worktree and the branch `implicit_opus`. The branch is not merged, so git asks for `-D`. The user agreed to that once its record is here.
   - The worktree and the branch `implicit-fable`, last.

### Not run, and doubts

- No test has run on the commits after `1d14b685`. They touch `design/` and, in `7ac0bffb`, the description in `src/descriptor.json`. The new
  test needs the gate before the next push.
- Whether the `BigFloat` test finds anything that the order tests and the mutants of the tableau do not was not tried.
- The tree `implicit_opus_probes/review/scratch/site` is a clone with uncommitted edits. They were judged by the file names alone, all
  files that the branch went on to change.

### Decisions this session made itself

- The rulings on the second cold review and on the closing check, in section 11.
- The tie of the two scalars in `attempt!` was dropped, on the discard counts.
- The break-even in the docstring stands for a run whose ticks move the fast state hard at first and hardly later.

### Traps

- `locked.sh` is in `implicit_fable_probes/combined/` and goes with it. Take the lock first, or copy the script.
- The shell of a session whose folder is deleted stops working. The successor starts in the main checkout for that reason.
- A script of timings that runs for the first time under the lock is tried with a zero span before.

### The other sessions

- `julia-114-2` was told that one design-only commit would follow and no push. It plans commits to `test/test_trace.jl` and
  `test/test_devices.jl`, gates them on top of master, and asks that nobody push without asking it. Tell it of the new test, whose gate
  can be the same. Its worktrees are `split_test_functions` and `julia-114`.
- `redstone-design-docs-2` commits text to local master. Its two commits are not cleared for a push.
- `mac-m4-2` has had no contact with this unit. `flat_gap`, `tutorial_baseline`, `streamline-handover` and `~/.cache/redstone-mutants` belong to others.
- `implicit-sandbox-fable-3` and `implicit-sandbox-opus-4` are closed, and nothing is owed to them.
