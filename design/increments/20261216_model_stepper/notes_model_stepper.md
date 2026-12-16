# The stepper on the `Model`: the increment's notes

The prototype is the implementation, so this file becomes the increment's
record and there is no brief. The shape comes from a discussion of implicit
methods on 2026-12-15 and 2026-12-16. It stands without them.

## State, 2026-12-16

- Done: ruled, built, reviewed and fixed. It lands as seven commits: the design
  text, this record, the three code commits, the review's fix and the retired
  item.
- `prototype.patch` is the three code commits' diff over `e3896a4a`, before the
  review.

## Why

`compile` binds the deployment's algorithm to a stepper and stores it on the
`Executor`. Only `frame!` and `integrate!` step, and both take a `Model`.
Five calls of `_scratch` build a scratch `Model`, and no scratch steps:

- `trim!`, its nominal half and its seeded half. The commit goes through
  `init!`, which does not step either.
- `linearize`, its nominal half and its seeded half.
- `init!` at a scalar other than `Float64`, for the held discrete cells.

Each of them binds a stepper, with scratch vectors of the state's size, and
leaves it unused. Each also holds an arrival pair it never uses.

The two ends of a step have different owners today. The stepper owns the
start, `x₀` and `k₁`, and gives it through `startpoint`. The executor owns the
end, and the backend writes it as `model.exec.xnext`.

The algorithm's token stays on the `Deployment` (D-442). It is part of the
deployment's identity, which replay and restore compare, and it decides
whether `h_min` is required.

## Who owns what

D-256 gave the stepper and the arrival pair to the executor because the
executor was the one thing that wrote them. The log entry replaces that
criterion by this one:

| Owner | Holds |
|---|---|
| executor | the compiled bodies and the buffers they close over, fixed by the build and the scalar |
| stepper | its method's scratch and both ends of the last attempt |
| `Model` | the deployment, the executor and the stepper |

No compiled body reads or writes `xnext` or `ẋnext`, so neither is the
executor's. `compile` takes no algorithm by the same rule.

## Shape

```julia
mutable struct Model{T,E,S}
    const deployment::Deployment
    const exec::E
    const stepper::S      # an `AbstractStepper`, or `nothing` on a scratch
    ...
end

mutable struct Simulation{M<:Model{Float64}}
    const model::M
    ...
end

compile(build, act, schedule; chunk_size)     # takes no algorithm
Model(deployment, T; chunk_size)              # compiles, then binds the stepper
_scratch(model, T)                            # compiles, and passes `nothing`

start_point(stepper)                          # (xₙ, ẋₙ), where the last attempt started
end_point(stepper)                            # xₙ₊₁, where it ended, accepted or not
dense!(stepper, x̂, ẋ₁, θ, h′)                 # reads both ends from the stepper
```

- The public constructor always binds, so a user never meets `nothing`.
- `bind_stepper(algorithm, T, n_x)` keeps its signature.
- `end_point` has no default, as `start_point` has none. A backend's `attempt!`
  writes its own trial vector, and the `Model` still commits it.

**`ẋnext` goes.** It is a copy of `ẋbuf`, and nothing writes `ẋbuf` while the
copy is in use. The trials run the two sweeps and the guards, and only the
flow writes `ẋbuf`. `dense!` takes `exec.ẋbuf` in its place. The seam gains
one rule, that a backend's `dense!` never evaluates the model. A trial on a
scratch copy of `69090b5b` passed the localization, stepper, lattices,
adaptive and events files, 684 assertions. Two localized models under `RK4`,
`Heun` and `BS3` matched the base bit for bit over 40 frames.

**The restore splits.** `trim!` and `linearize` call the executor's
`_restore_state!` on a scratch, and it ends in `restore_stepper!`. That call
moves to the `Model`'s method, so a scratch restores the stores alone. It
stays inside the `_hosted` stretch and before `settled!`, so a throw there is
still a `StepError` with host `:restore`.

**A scratch that steps by mistake.** `frame!` refuses a model that is not
consistent (D-526), and no service makes its scratch so. A bare `integrate!`
would reach a `MethodError` on `nothing`. No further guard is proposed.

## Rulings, 2026-12-16

- **`Simulation` takes the model's type as its one parameter.** Its field
  stays concrete, and a later parameter of `Model` does not reach it.
  Rejected: `Simulation{E,S}`, which repeats the `Model`'s parameters.
- **The arrival pair leaves the executor**, by the ownership above. `ẋnext`
  goes and `xnext` is the stepper's, behind `end_point`.
  - Rejected: the pair kept on the executor. The compiled bodies do not know
    it, and each scratch would carry it unused.
  - Rejected: `xnext` as a field of the `Model`. A backend would write into the
    `Model`, and a scratch would still carry a vector it never uses.
- **`bind_stepper` is not widened here.** An implicit method would need
  `bind_stepper(algorithm, deployment, exec)`. No method uses it today, and
  seven would ignore the new arguments. It would also promise backends that a
  store's `Ref` is never replaced, with none to test it. The seam is internal
  (§10.2), and a stale method fails at the `Model`'s construction. The API
  audit decides it if the seam becomes public.
- **The prototype starts before the run log lands**, and lands after it.

The readings round, the same day:

- **One private helper builds a `Model` and a scratch**,
  `_materialize(deployment, T, chunk_size, algorithm)`, where `nothing` binds no
  stepper. Rejected: a positional `Model(deployment, exec, stepper)`, with which
  a user could build a `Model` that has none.
- **The seam's two reads are `start_point` and `end_point`.** The prototype had
  `endpoint` beside the old `startpoint`. An endpoint is a wire's end (§8.6),
  and the name made it rename locals in `src/structure.jl` and
  `test/test_descriptor.jl`. Two words keep the pair, clash with nothing and
  follow the rule that a function spells its words in full. Rejected:
  `trial_end`, which says the value is not committed and breaks the pair.
- **`dense!` loses `x₁`**, which the caller fetched from the stepper to hand
  back to it.
- **The spec parts a service's scratch from a `Model` at another scalar.** It
  called the second the first, in §9.2 and in the glossary. A user's `Model` at
  a `Dual` steps. A service's scratch does not, and may be at `Float64`.

## Alternatives rejected

- *The stepper on the `Simulation`:* a `Model` steps without one, and its
  event times are the model's behaviour (D-317). `ModelState` also carries
  the stepper's state.
- *A field typed `Union{Nothing, AbstractStepper}`:* the abstract type makes
  each `propose` and `attempt!` a runtime dispatch inside the loop, against
  §9.8's zero allocation.
- *A `NoStepper` type for a scratch:* it needs no-op methods that nothing
  calls.

## The commits

1. `ẋnext` removed, with the rule on `dense!`.
2. The stepper on the `Model`, with the parameter of `Simulation` and the
   restore's split.
3. `xnext` in the stepper, behind `end_point`, with `startpoint` renamed
   `start_point` and the shorter `dense!`.

The spec's edits and the log entry are one docs commit ahead of them.

## What it touches

Counted at `69090b5b`:

- `exec.stepper`, 13 lines in `src/` and 62 in `test/`, nearly all a rename to
  `model.stepper`.
- `xnext`, written by the three backends of `src/` and by those of
  `test/test_stepper.jl` and `test/test_lattices.jl`. The wrappers of
  `test/test_lifecycle.jl` and `test/test_adaptive.jl` forward `end_point`.
- The `compile` call of `test/test_trim.jl`, which passes `algorithm`, and the
  comment in `src/build.jl` on why that keyword has no default.
- The `Model`'s docstring, which counts and lists its fields.
- The spec: the step protocol and "The in-house backends" of §10.2, and "The
  run and the simulation" of §12.6, which gives the stepper and the arrival
  buffers to the executor and lists what a `Model` holds. One new sentence
  says that a service's scratch carries no stepper (§14.8). §9.2's sentence on a
  `Model` at another scalar, Appendix B's on the constructor, and the
  glossary's entries on the `Model` and the attempt. The site's glossary is
  generated from that one.
- The code that `design/companions/frame_walkthrough.md` and
  `design/companions/store_at_rest_walkthrough.md` quote.
- D-534, which amends D-256, D-317 and D-452.

## Success criteria

- Every trajectory is bit-identical to the base's. The suite never compares
  against the base, so a probe dumps trajectories under `RK4`, `Heun` and
  `BS3` on both trees, localized events and a restore among them.
- A warm step allocates nothing, read through `phase_bodies` and `frame!`.
- No scratch binds a stepper. A test with a backend whose `bind_stepper`
  counts its calls pins it, across `trim!`, `linearize` and an `init!` at a
  `Dual`.
- First use costs no more. On the base a nominal scratch has the user's `Model`
  type and shares its compiled code. With `nothing` for a stepper it has a
  type of its own, and the methods that take a `Model` compile again for it.
  The first `trim!` and the first `linearize` are timed in fresh processes on
  both trees, on a model outside the precompile workload.
- The gate passes.

## The measurements

Taken at `9032f8f6` against `e3896a4a`, with the probes in `probes/`. Each
asserts which tree it loaded.

- **Trajectories are bit-identical** (`bitid.jl`), 19 305 lines a tree. Under
  `RK4`, `Heun` and `BS3` it runs a localized model with ticks and a staged
  root input as a `Simulation`, as one restored from its checkpoint, as a bare
  `Model` with a restored twin, and as a `Model` at a `Dual`. Before the rebase
  each commit was compared alone, and a fault in the arrival evaluation
  changed 1059 lines.
- **A warm `frame!` and every phase body allocate 0 B** (`alloc.jl`), under
  each backend, at `Float64` and at `LinearizeDual`.
- **The gate passes**, 13 637 assertions, which are the base's 13 626 and the 11
  new ones. The examples pass, 344.
- **The first `trim!` costs 17 ms more**, against the criterion below
  (`firstuse.jl`, ten runs a tree at a load of about 4). Medians in seconds,
  with the extremes:

  | | first `trim!` | first `linearize` |
  |---|---|---|
  | base | 0.831 [0.828, 0.839] | 0.546 [0.544, 0.550] |
  | prototype | 0.848 [0.843, 0.853] | 0.546 [0.541, 0.552] |

  It does not grow with the model. With a chain of 4 and of 64 more components
  (`firstuse_chain.jl`, five runs) the medians differ by 16 and by 17 ms. The
  likely cause is the one the criterion names, the nominal scratch's own type.
  **Accepted**, 2026-12-16: it is compile time, paid on first use and of a fixed
  size. Rejected: a stepper on the scratch again, against D-534, and the
  services on the bare executor, which loses the `Model`'s hosting of a throw.

## What the tests pin

`probes/mutant.py` applies the restore's mutants. The scratch's are edits of one
line, the last argument of `_materialize` in `_scratch`.

- `test_stepper.jl`, a service's scratch binds no stepper. A backend counts its
  bindings across `trim!`, `linearize` and an `init!` at a `Dual`. Red when
  `_scratch` binds (3 assertions), and when only the frozen cells' scratch does
  (1).
- `test_failures.jl`, a throw from the stepper's restore is the restore's. Red
  when the call is dropped, when it moves out of the `_hosted` stretch on either
  side, and when it follows `settled!`. No other test catches the three moves.
- Dropping the call also turns red the checkpoint test of `test_stepper.jl`,
  the replay test of `test_adaptive.jl` and the doors' test of
  `test_lifecycle.jl`.

## The cold review's charter

An open-mind review of the whole increment, docs and code, by an agent that
took no part in it. Empty is acceptable. Beside its own questions:

- Does any path reach the seam with a stepper of `nothing`?
- Does anything write `ẋbuf` between the arrival evaluation and the last
  `dense!` of a step, an adaptive method and a second localization included?
- May a trial buffer read through `end_point` be stale, after a rejection, a
  restore, an `init!` or an abandoned frame?
- Is every hot path still inferred, with the `Model`'s third parameter and the
  `Simulation`'s new one?
- Do the spec, D-534 and the code say the same thing, and is any sentence left
  that gives the stepper to the executor?
- Revert each change of behaviour alone and name a mutant no test catches.

It runs the gate on the Julia floor of `Project.toml`.

## The cold review

It found no fault in the behaviour. Its own comparison, with two localized
events in one step, is bit-identical to the base. Every hot path is inferred as
on the base, and its first `trim!` costs 12 ms more on another model. Its probes
and mutants are in `review/`. Seven findings, all fixed with the user's approval:

1. Nothing pinned the derivative `dense!` is handed. A trial that wrote `ẋbuf`
   turned one assertion red by 1% of its tolerance, and a dropped arrival
   evaluation passed the gate. `test_stepper.jl` now records what `dense!`
   receives and compares it with the flow at the step's end, and calls the
   default `dense!` on literal cubics.
2. The epoch-caused fall-through could lose a step unseen, since its test had no
   continuous state. `test_localization.jl` now gives it one.
3. `_localized_step!` read `start_point` once, before the first attempt, so a
   backend had to return the same vector each time, which nothing said. It reads
   it where it is used. A test backend that alternates its vectors pins it.
4. Appendix B offered the stepping calls for a service's scratch.
5. The spec's gloss of the `Model` left the stepper out, in five places. It is
   now "a deployment materialized at one scalar".
6. D-461 counts seven calls on the seam. An annotation says what the eighth
   changes there.
7. D-534 did not list `trial_end` among the rejected names.

The first two gaps predate the increment, which changed the lines they guard.
After the fixes the gate passes with 13 650 assertions and the examples with
344, the trajectories are bit-identical to those before them, and the
allocations read 0 B. The fixes' six mutants each turn red the test meant for
them.

The reviewer then checked the fixes and rejected none. Their six mutants and the
early read turn red again in its own runs. One mutant of its own, an arrival
evaluation that reads a stale table, passes the `stepper` and `localization`
files, since the new test's flow reads the state alone. The gate catches it, at
`test_library_continuous.jl:528`, so no test is added.

Seen on the way, and no defect: where a component's `x_projection` moves the
state back across a guard at a `t*` boundary, the event does not fire there, as
§10.4 says. It fires at a second localization, 1e-7 to 1e-6 s later on the
reviewer's rig, which spends one more unit of the localization budget. The base
does the same, bit for bit.

## What it enables

An implicit method's stepper needs a second executor at a `Dual` scalar. Two
things stand in its way today.

- `compile` would bind the same algorithm for that executor, which would
  compile another, without end.
- Its `bind_stepper` takes a finished executor as an argument. Today the
  stepper is bound while the executor is being built, so there is none to
  pass. The move is a prerequisite for that signature.

The rest of that design is out of this increment's scope. It is open, in
`../../reports/20261216_implicit_methods/report.md`.
