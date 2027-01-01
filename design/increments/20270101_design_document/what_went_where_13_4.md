# §13.4, where everything went

The old §13.4 is in `design/spec.md` at `dab580b4`, 3,304 words. The new one landed as
`4fb51159`, about 1,900. "Kept" means the draft still states it. A removed fact lists the places
that state it today, each one checked.

## The rulings

All 21 are kept. The three on the cursor's phases share one bold sentence now.

| Ruling | Entry | In the draft |
|---|---|---|
| One `try` around each whole step | D-317 | How the failure is located |
| Never per stage or component | D-059 | How the failure is located |
| Model code runs only under the one catch | D-482 | Failures outside a step |
| A phase each for the restore, the starting estimate and the Jacobian | D-533, D-590, D-595 | How the failure is located |
| The cursor records the attempt | D-452 | How the failure is located |
| No component outside a dispatch | D-502 | How the failure is located, with the exception of finding 1 |
| `t_entry` is the replay pointer | D-577 | What the error carries |
| `:trim` and `:linearize` as hosts | D-482 | Failures outside a step |
| A single diagnostic becomes the `cause` | D-221 | What the error carries |
| The cause's type is the parameter | D-225 | What the error carries |
| An interrupt is wrapped like any throw | D-441 | Interrupts |
| `run!` logs or rethrows by the roster | D-268 | What a failure leaves behind |
| Boundary zero is caught too | D-223 | Failures outside a step |
| A throw in a door returns the simulation to `built` | D-527 | Failures outside a step |
| A failure marks its model not consistent | D-527 | What a failure leaves behind |
| A boundary-zero failure reproduces under `init!` | D-274 | Failures outside a step |
| The nonfinite check is the boundary's first act | D-157 | Divergence |
| It reads the trial before the commit | D-452 | Divergence |
| The derivative is not checked | D-157 | Divergence |

## The facts removed

| Fact | Where it lives |
|---|---|
| The fields of `StepError`, and what `t` and `t_entry` hold in each case | field comments of `StepError`, `src/diagnostics.jl` |
| The full list of phases | field comments of `ExecutionCursor`, `src/executor.jl`; Appendix C |
| The component is recorded by its index | the same comments |
| A service's evaluation is a phase that counts evaluations | D-482; the same comments |
| A run's start is stage 1, and a retry counts on from stage 2 | D-604; a testset of `test/test_stepper.jl` |
| How the compiler merges or drops the cursor's stores, and what a forced interrupt then finds | D-502 and its annotation of 2026-12-03; comments in `src/executor.jl` and `test/test_failures.jl` |
| A throw in publication reads as the last phase entered | D-502 |
| The hooks `step_start!` and `settled!`, and when they run | D-317, D-577; docstrings of the `NoHooks` methods, `src/model.jl` |
| A boundary with nothing due runs no ticks | §10.5, D-445 |
| Stretches never nest, and a bare `evaluate!` has no catch | D-482; comment above `_hosted`, `src/model.jl` |
| The nominal half of `init!` at another scalar reports `:boundary_zero` | D-482 |
| A `StepError` that reaches the catch is an invariant failure | D-221; `_wrap_step`, `src/model.jl` |
| A collected `DiagnosticError` stays whole as the cause | D-221, D-225; comment above `_species`, `src/model.jl` |
| A bare value thrown by model code loses the error, and the model is still marked | D-225, D-441; a testset of `test/test_failures.jl` |
| A conformance failure is thrown like any other check | §9.5, D-235 |
| The error shows paths and names, never instances | §13.2 |
| The trace header is taken after boundary zero publishes | §11.5, D-274 |
| A failed door writes no termination record and keeps the stores until the next door | D-223 |
| Why the derivative's buffers could not be checked | D-157 |
| The glosses in parentheses | the glossary, Appendix D, by the link on each term |
| "Placement, not cost, decides" and similar emphasis | nowhere, dropped on purpose |

## Findings

1. **The current text has an error.** It says the cursor names no component
   outside a dispatch, and so does D-502. The nonfinite check does name one. It
   writes the diverged component into the cursor itself (`_nonfinite`,
   `src/model.jl`). Only a comment there says so. The draft states the exception.
   D-502 has an annotation of 2027-01-01.
2. **Some Positions in the log are out of date, and only their annotations say
   so.** D-223 still says that `replay!` reproduces a boundary-zero failure and
   that an interrupt there propagates raw. D-441 still gives the model's status
   two values by host. D-561 still gives the pointer a boundary index. "The latest
   entry wins" holds only for a reader who reads the annotations too.
3. **`StepError`'s docstring does not say that a diagnostic becomes the
   `cause`.** This is on the API audit's list now, commit `4008a7df`.
