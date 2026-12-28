# The prototype's brief

The prompt of the agent that builds the implicit method. The coordinator
launches a high-tier agent with this file as its whole task.

First read `/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable_probes/COMMON.md`.
It binds you, with one change: you edit the worktree and you commit there, on the
branch `implicit-fable`. Your probes and your notes file go in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable_probes/prototype/`.

## The task

Build `Rodas5P`, an in-house implicit integration method for stiff models, in
Redstone.jl, as the rulings R1 to R13 of
`design/increments/20261228_implicit_fable/notes_implicit_fable.md` state it.
Read sections 1, 2 and 4 of that file first. They are decisions. Where you
find one wrong, or blocked by the code, stop building that part, go on with
the rest, and say so in your report with the evidence.

## Read before writing

- `design/rules/code_rules.md`, whole. It binds every line of `src/` and `test/`.
- `design/rules/docstring_rules.md`, for the token's docstring.
- `design/spec.md` §10.2, §10.3, §10.4, §13.4 and §14.10, by section.
- `src/stepper.jl`, whole. In `src/model.jl`: `_materialize`, `_scratch`, `_lifted`,
  `_establish_frozen!`, `evaluate!`, `integrate_substep!`, `_start_stepper!`. In
  `src/step.jl`: `_integrate_step!`, `_localize!`. In `src/deployment.jl`: the tokens
  from `AbstractAlgorithm` to `proposes`. `src/executor.jl`: the cursor and `Entry`.
- `test/test_stepper.jl` and `test/test_adaptive.jl`, for how a backend is tested.

## What exists to build from

Nothing below is package code. Each is a study's probe, to read and to rewrite
under the code rules, never to copy in.

- `design/increments/20261228_implicit_fable/studies/jacobian/jac.jl`: a compiled plan
  that keeps a `ServiceDual` scratch in step with a model, and the seeded Jacobian
  over it. It allocates nothing and matches `linearize`'s `A` to the bit.
  `report.txt` beside it lists what the plan copies and two traps: `bind_stepper`
  receives no deployment, and sharing the mode `Ref`s is wrong, since `compile`
  resets them.
- `studies/roslab/rosenbrock.jl`: a generic Rosenbrock integrator under the
  framework's error test and control, with the `Rodas5P` tableau and its dense
  output, checked for order. `budget2.jl` has the second-rejection rule,
  `timeder.jl` the time increment, `dual.jl` the run at a `Dual`.
- `studies/survey/models.jl` and `models.txt`: the stiff models, as plain
  functions, with their eigenvalues. Your fixtures are Redstone components
  that restate some of them.
- The tableau's source is `OrdinaryDiffEqRosenbrockTableaus` under
  `~/.julia/packages`. State the coefficients as the package's tableaus are
  stated in `src/stepper.jl`, and cite Steinebach's paper in the comment.

## The build, in two commits

1. **The binding, the scratch and the Jacobian.** `bind_stepper(algorithm,
   deployment, executor)` replaces `bind_stepper(algorithm, T, n_x)`, in `src/`
   and in every test fixture that extends it. The compiled copy plan and the
   seeded Jacobian land with tests: equality with `linearize`'s `A` in mid-run,
   after ticks, a drain and an event; one mutant per copied item; no allocation.
   The commit message: "Bind a stepper to the deployment and the executor, and
   compute the state Jacobian by the seeded pass over a scratch kept in step".
2. **The method.** The token `Rodas5P(; reltol = 1e-3, abstol = 1e-6)`, its
   stepper, the linear algebra, the control rule, the dense output, the time
   derivative, the diagnostics of R7 to R9 and R13, and the tests. The commit
   message: "Ship Rodas5P, a Rosenbrock method of order 5(4), as the implicit
   backend for stiff models".

Share what the explicit stepper already has: the `StepController`, `_decide!`
and the starting estimate serve both, moved to a shape both use. BS3's and
DP5's trajectories keep their bits, and the suite's bitwise pins prove it.

## The tests, each a property with its section cited

- The order: 5 for the solution and 4 for the dense output, on a smooth stiff
  problem with an analytic solution, a forced one included.
- Stiff decay: one step far longer than the fast time constant lands on the
  slow manifold.
- The error tracks the tolerance on each stiff fixture, against an analytic
  solution or a reference from `DP5` at a tight tolerance and a short `h_max`.
- The attempt loop, the Jacobian and the dense output allocate nothing, at
  `Float64` and at `ServiceDual`, rejections included.
- A run at a `Dual` takes the steps of its `Float64` twin.
- A checkpoint, a restore, a replay and a cut run reproduce the run to the bit.
- A tick that kicks a fast state: no step ends at the floor and no budget is
  spent under the defaults, and a guard on the kicked state fires no false
  event.
- A localized event on a stiff model lands within its tolerance of the
  reference.
- The time derivative is taken only where a continuous stage takes `t`, and a
  `Source(sin)` into a fast lag keeps the order.
- A partial that is not finite is refused as R7 says. A model that refuses a
  `Dual` is refused at construction. A declared zero warns as R8 says. A throw
  inside a Jacobian evaluation names its component.
- A singular matrix is a rejection.
- A model with one state, and a model with none.

For each new pin write the mutant that should turn it red, as a set for
`design/tools/mutants` in the increment's folder. Run none.

## Measure, and report each as a figure

1. Under the default floor and budget, how many steps end at the floor or
   spend the budget on each stiff fixture, with `h_max` at the tick period and
   at 10 s.
2. Whether a natural model meets R7: a body at rest with a drag in
   `norm(v)·v`, an angle of attack from `atan(w, u)` at rest, a `sqrt` at zero.
   Say what the user sees.
3. Whether R8's warning adds anything to a step, and how a warning kind is
   counted in the status.
4. The cost of a step against `RK4`, `BS3` and `DP5` on each fixture, by
   `BenchmarkTools` minimum, and the fast rate times tick period where
   `Rodas5P` starts to win.
5. The partials of a run at a `Dual` against differences of two runs, on a
   nonlinear stiff fixture, at both tolerances, in units of `reltol·|partial|`.
6. The time from `build` to the end of a first `run!` under `Rodas5P` against
   `BS3`, in fresh processes, under the machine lock.

## Runners

After each commit run, from the worktree's root, under the default flags:
`julia --project=test test/runtests.jl` with no file named, since the change
reaches `model.jl`. Then `julia --project=examples -e 'using Pkg; Pkg.test()'`.
Send output through `tail`. A full run under the gate's flags and the lock is
the coordinator's to order, not yours.

## The report

Under 30,000 characters. State the shape built in half a page. Then each
choice the rulings leave open, in one form: the seam, the reading you took,
the alternative you rejected, the probe behind the choice, and the hunks that
change under the alternative. Then the six figures. Then every defect or
doubtful pattern you met in code that predates you, which you do not fix.
Then what is not done.
