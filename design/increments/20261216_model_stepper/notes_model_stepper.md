# The stepper on the `Model`: design notes

Opened ahead of the increment, to hold the design its `../../pending.md`
bullet points at.

## State

Not started. There is no worktree and no prototype, and nothing here is
ruled. The shape below is a proposal from a discussion of 2026-12-15 and
2026-12-16 on implicit methods. It stands without them.

The increment starts after the run log (`../20261214_run_log/`) lands, since
both change `Simulation` and the files around it.

## Why

`compile` binds the deployment's algorithm to a stepper and stores it on the
`Executor`. Only `frame!` and `integrate!` step, and both take a `Model`.
Five calls of `_scratch` build a scratch `Model`, and no scratch steps:

- `trim!`, its nominal half and its seeded half. The commit goes through
  `init!`, which does not step either.
- `linearize`, its nominal half and its seeded half.
- `init!` at a scalar other than `Float64`, for the held discrete cells.

Each of them binds a stepper, with scratch vectors of the state's size, and
leaves it unused.

D-256 gave the stepper to the executor because the executor was the one thing
that wrote it. The `Model` was not yet a type. D-317 then made it one and gave
it the frame, so the owner that D-256's criterion names today is the `Model`.

The algorithm's token stays on the `Deployment` (D-442). It is part of the
deployment's identity, which replay and restore compare, and it decides
whether `h_min` is required.

## Shape

```julia
mutable struct Model{T,E,S}
    const deployment::Deployment
    const exec::E
    const stepper::S      # an `AbstractStepper`, or `nothing` on a scratch
    ...
end

mutable struct Simulation{E,S}
    const model::Model{Float64,E,S}
    ...
end

compile(build, act, schedule; chunk_size)     # takes no algorithm
Model(deployment, T; chunk_size)              # compiles, then binds the stepper
_scratch(model, T)                            # compiles, and passes `nothing`
```

- The public constructor always binds, so a user never meets `nothing`.
- `Simulation` takes the parameter too. Its field `model::Model{Float64,E}`
  would no longer be a concrete type.
- `bind_stepper(algorithm, T, n_x)` keeps its signature.
- `xnext` and `ẋnext`, the arrival pair, stay on the executor.

**The restore splits.** `trim!` and `linearize` call the executor's
`_restore_state!` on a scratch, and it ends in `restore_stepper!`. That call
moves to the `Model`'s method, so a scratch restores the stores alone.

**A scratch that steps by mistake.** `frame!` refuses a model that is not
`:consistent` (D-526), and no service makes its scratch so. A bare
`integrate!` would reach a `MethodError` on `nothing`. No further guard is
proposed.

## Alternatives rejected

- *The stepper on the `Simulation`:* a `Model` steps without one, and its
  event times are the model's behaviour (D-317). `ModelState` also carries
  the stepper's state.
- *A field typed `Union{Nothing, AbstractStepper}`:* the abstract type makes
  each `propose` and `attempt!` a runtime dispatch inside the loop, against
  §9.8's zero allocation.
- *A `NoStepper` type for a scratch:* it needs no-op methods that nothing
  calls.
- *The arrival pair moved too:* the two are buffers of the state's size and
  scalar and know nothing of the method. A scratch would hold three empty
  fields for one.
- *`bind_stepper` widened in the same change:* only an implicit method needs
  it (see the last section).

## What it touches

Counted at `42faff8f`:

- `exec.stepper`, 13 lines in `src/` and 62 in `test/`, nearly all a rename to
  `model.stepper`.
- The `compile` call of `test/test_trim.jl`, which passes `algorithm`, and the
  comment in `src/build.jl` on why that keyword has no default.
- The `Model`'s docstring, which counts and lists its fields.
- The spec: "The in-house backends" (§10.2) and "The run and the simulation"
  each give the stepper to the executor, and the second also lists what a
  `Model` holds. Read Appendix B for the `Model`'s fields too.
- A log entry that amends D-256 and D-317, with the alternatives above.

## Success criteria

- Every trajectory is bit-identical to the base's.
- A warm step allocates nothing, read through `phase_bodies` and `frame!`.
- No scratch binds a stepper. A test with a backend whose `bind_stepper`
  counts its calls pins it, across `trim!`, `linearize` and an `init!` at a
  `Dual`.
- The gate passes.

## What it enables

An implicit method's stepper needs a second executor at a `Dual` scalar. Two
things stand in its way today.

- `compile` would bind the same algorithm for that executor, which would
  compile another, without end.
- Its `bind_stepper` takes a finished executor as an argument. Today the
  stepper is bound while the executor is being built, so there is none to
  pass. The move is a prerequisite for that signature.

The signature itself and the rest of that design are out of this increment's
scope. They are open, in
`../../reports/20261216_implicit_methods/report.md`.
