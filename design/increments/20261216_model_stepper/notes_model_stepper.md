# The stepper on the `Model`: the increment's notes

The prototype is the implementation, so this file becomes the increment's
record and there is no brief. The shape comes from a discussion of implicit
methods on 2026-12-15 and 2026-12-16. It stands without them.

## State, 2026-12-16

- The shape below is ruled. The prototype starts from `69090b5b` in
  `../Redstone.jl-worktrees/model_stepper/wt`.
- The run log (`../20261214_run_log/`) lands first. This increment rebases
  over it, and its code, its spec text and its log entry land after. The two
  share files and, when the prototype started, no changed line of code.
- The log entry takes the first free number, D-534 as the log stands.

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

startpoint(stepper)                           # (xₙ, ẋₙ), kept from the last attempt
endpoint(stepper)                             # xₙ₊₁, the last attempt's trial end
```

- The public constructor always binds, so a user never meets `nothing`.
- `bind_stepper(algorithm, T, n_x)` keeps its signature.
- `endpoint` has no default, as `startpoint` has none. A backend's `attempt!`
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
  goes and `xnext` is the stepper's, behind `endpoint`.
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
3. `xnext` in the stepper, behind `endpoint`.

The spec's edits and the log entry are one docs commit ahead of them.

## What it touches

Counted at `69090b5b`:

- `exec.stepper`, 13 lines in `src/` and 62 in `test/`, nearly all a rename to
  `model.stepper`.
- `xnext`, written by the three backends of `src/` and by those of
  `test/test_stepper.jl` and `test/test_lattices.jl`. The wrappers of
  `test/test_lifecycle.jl` and `test/test_adaptive.jl` forward `endpoint`.
- The `compile` call of `test/test_trim.jl`, which passes `algorithm`, and the
  comment in `src/build.jl` on why that keyword has no default.
- The `Model`'s docstring, which counts and lists its fields.
- The spec: the step protocol and "The in-house backends" of §10.2, and "The
  run and the simulation" of §12.6, which gives the stepper and the arrival
  buffers to the executor and lists what a `Model` holds. One new sentence
  says that a service's scratch carries no stepper. The glossary's `Model`
  entry, there and in `docs/src/glossary.md`. Read Appendix B for the
  `Model`'s fields too.
- A quoted line of `design/companions/store_at_rest_walkthrough.md`, and
  whatever the other companions quote.
- A log entry that amends D-256 and D-317, with the alternatives above.

## Success criteria

- Every trajectory is bit-identical to the base's. The suite never compares
  against the base, so a probe dumps trajectories under `RK4`, `Heun` and
  `BS3` on both trees, localized events and a restore among them.
- A warm step allocates nothing, read through `phase_bodies` and `frame!`.
- No scratch binds a stepper. A test with a backend whose `bind_stepper`
  counts its calls pins it, across `trim!`, `linearize` and an `init!` at a
  `Dual`.
- First use costs no more. Today a nominal scratch has the user's `Model`
  type and shares its compiled code. With `nothing` for a stepper it has a
  type of its own, and the methods that take a `Model` compile again for it.
  The first `trim!` and the first `linearize` are timed in fresh processes on
  both trees, on a model outside the precompile workload.
- The gate passes.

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
