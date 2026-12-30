# What the stepper seam hands a backend: the notes

The user approved the shape, the name `open_substep!` and the increment on 2026-12-30. The shape is
the joint recommendation of two sessions, `stepper-seam-opus`, which coordinates, and
`stepper-seam-fable`.

## State

Stage 2, the prototype. The branch is `stepper-seam`, its worktree
`../Redstone.jl-worktrees/stepper_seam`. The working material is beside it, in
`../Redstone.jl-worktrees/stepper_seam_work`: a scratch prototype of the shape, the probes, and what
they read on the old tree.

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

## Left to experiment, and the rule that judges it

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

## The docs that step 6 owes

§10.2, §10.3 and, where its words change, §13.4. D-447, D-452, D-534, D-590, D-595 and D-596 are amended.
`design/companions/step_walkthrough.md`, and the two bullets on the seam, in `pending.md` and
`design/increments/roadmap_api_audit.md`.
