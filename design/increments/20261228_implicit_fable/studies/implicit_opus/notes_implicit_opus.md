# An implicit method for stiff models: notes

> The record of the other solution, moved here from the branch `implicit_opus`, base `9ef0b0f5`, tip `294eac78`,
> which was never merged. Section 11 of `../../notes_implicit_fable.md` says what the merged design took from it.
>
> - **D-594 and D-595 in these files are the branch's own entries**, in `design.patch`. They are not those of
>   `design/log.md`, which took the same numbers for the merged design. The sections of the spec that the notes
>   cite are the branch's too.
> - `code.patch` is the branch's `src/` and `test/`, and `design.patch` its `design/` and `docs/` but for this folder.
>   Both apply to `9ef0b0f5`.
> - `review/`, `closing/` and `cures.jl` are the probes of the cold review and the closing check, never committed
>   there. Their paths, and those in the notes, are of worktrees that are gone.
> - The handover at the end of the notes is cut, but for what was verified and the doubts left.

The work on the "implicit method" item of `design/pending.md`, on the branch
`implicit_opus`. The user gave this increment its own process: every design
decision is the session's, recorded here with its reason, and nothing merges or
is pushed without the user's clearance.

## What the user fixed

- The aim is offline simulation of stiff models in general. No one model drives it.
- The method is in house. The `OrdinaryDiffEq` extension that §10.2 names is dropped.
- Limits for models with pinned signals are acceptable.
- A second session, `implicit-sandbox-fable`, works on the same item alone. The two
  exchange nothing on the problem until the user asks for a conference.
- The report `design/reports/20261216_implicit_methods/` is outdated and was not read.
  The bullet, D-534 and `roadmap_api_audit.md` repeat a few of its conclusions, so
  those were known here, and were taken as claims to test.

## Decisions

1. **The method is Rodas5P**, Steinebach's Rosenbrock method of order 5(4), eight
   stages, L-stable and stiffly accurate, with a dense output of its own of order 4.
   - The study is `probes/methods/`. It ran 13 methods over 11 stiff problems at 8
     tolerances and compared the work each needs to reach a given error.
   - Rodas5P is the cheapest over the set for errors of 1e-3, 1e-4 and 1e-6, and about
     20% dearer than the best at 1e-2. Its error stays near the tolerance on every problem.
   - At one tolerance the SDIRK methods with Newton (`TRBDF2`, `KenCarp4`,
     `Kvaerno5`) leave errors up to a thousand times larger. They win at loose errors on
     the models of 40 states and on some small ones, `KenCarp4` above all.
   - Radau IIA comes close, and costs a complex factorization and a Newton
     iteration, with its own failures to handle.
   - The ranking holds for a Jacobian pass worth 4 evaluations. At 7 Radau IIA is level
     at 1e-3 and 1e-4, and at 10 it is about 10% cheaper there. The absence of a Newton
     iteration then decides. `KenCarp4` is 42% cheaper at 1e-2 at a weight of 10, and it
     fails to reach 1e-6 on six of the eleven problems.
   - The `mid` rows of `probes/methods/results.txt`, the errors inside a step, are not to be
     trusted. The review's order study and runs of its own contradict them, and the study's
     interpolation settings are the suspect. Nothing rests on them.
   - The low orders (`Rosenbrock23`, `Rodas23W`, `Rodas3P`) cost 2 to 30 times more.
     The case for low order in §10.2 rests on ticks that cap the step, and
     offline studies of stiff models mostly escape it.
2. **No Newton iteration.** A linearly implicit method solves linear systems alone,
   so an attempt costs the same always and has no convergence failure to report.
3. **One token, `Rodas5P(; reltol, abstol)`**, named by its method as `BS3` and `DP5` are.
   A second one for loose errors would gain a fifth to two fifths of the cost at 1e-2, by
   the weight of a pass, and one more method to maintain and to explain.
4. **The Jacobian comes from a second executor** that the stepper owns, at `ServiceDual`.
   `bind_stepper` therefore takes the deployment and the executor. The second executor
   shares the model's mode stores and cursor and copies the root inputs and the discrete
   outputs by leaf. A copy by cell would compile per model, and the services' `_lifted`
   allocates.
5. **A retry keeps the Jacobian, told by the clock.** No new call of the seam is needed.
6. **A row with a partial that is not finite is taken beside the state**, to one side and
   then to the other. A throw there is caught, and what is still not finite counts as zero.
   - The first version put a zero for each such partial. The cold review found that one
     `sqrt` or `norm` at zero then loses the rate's whole row, and that `Rodas5P` took
     99754 steps where it now takes 3 and `DP5` takes 60478.
   - The reviewer advised methods of our own for `sqrt` and `norm`. The displaced pass was
     preferred because one mechanism serves every function. The throw that ruled it
     out for the reviewer is caught.
   - The closing check found that equal states moved alike, so `norm(x₁ - x₂)` stayed
     lost, and that a clock moved by a thousandth of the step cost many steps at tight
     tolerances. Each state now moves by a fraction of its own, and the clock by 1e-8 of
     the step. A row lost all along then costs no steps, down to a tolerance of 1e-10.
   - A model that throws on both sides keeps the old cost, and pays for the exceptions
     too, about 0.1 ms a step.
7. **A coupling hidden by a pinned leaf is a documented limit**, with no warning. The
   error test holds. The method falls to order 2, so it can take many times `DP5`'s steps,
   17067 to 195 in the review's Van der Pol run at 1e-6.
8. **The factorization is in house and dense**, one path for `Float64` and `Dual`.
9. **The step control is shared.** `_decide!` and the starting estimate now serve both
   steppers, with the same bits as before for `BS3` and `DP5`.
10. **The dense output is the method's own.** It needs no derivative at the step's end. The
    loop still evaluates that derivative after a validated trigger, one evaluation
    wasted per localization, since skipping it would add a call to the seam.
11. **A stage that is not finite ends the attempt**, as a singular matrix leaves one. The
    explicit methods run their stages on, so there a model's code can meet such a state.
12. **Paced runs are out of scope**, as for the other adaptive methods.
13. **`attempt!` ties the stepper's scalar to the model's.** Without it a run of a simulation
    of unknown type infers the factorization over unknown numbers, and any package that
    adds operators discards the compiled loop. `test_precompile.jl` caught it.
14. **A door compiles only the chunks that a pass walks**, and no projection of the second executor.

The rejected alternatives and their figures are in D-594 and D-595.

## The shape built

`src/implicit.jl` holds the Jacobian (`FlowJacobian`), the factorization (`_factor!`,
`_solve!`), the coefficients and `RosenbrockStepper`. The `Model`'s side of the seam did not
change. `compile` takes the mode stores and the cursor it should use. The cursor has one
more phase, `:jacobian`.

## Figures

Measured on an Apple M4 with one thread, by `probes/timing.jl` under the machine lock.

| model | states | evaluation | Jacobian | factorization (LAPACK) |
| --- | --- | --- | --- | --- |
| motor loop | 4 | 0.03 µs | 0.12 µs | 0.03 µs (0.08) |
| chain of nodes | 20 | 0.05 µs | 1.3 µs | 0.44 µs (1.5) |
| chain of nodes | 100 | 0.23 µs | 29 µs | 20 µs (35) |

| run | Rodas5P | BS3 | DP5 | RK4 at its stable step |
| --- | --- | --- | --- | --- |
| motor loop, 2 s | 2.2 ms | 7.9 ms | 7.7 ms | 25 ms |
| chain of 100, 20 s | 2.7 ms | 100 ms | 118 ms | 87 ms |

The adaptive methods ran at their default tolerances.

Against master at `9ef0b0f5`, `compare.py` marks no row of the first run or of the step time, a step
still allocates nothing, and the package loads in 251 ms to 249. That run was on `6cface87`, before
the closing check's fixes, which touch `src/implicit.jl` and a docstring alone.

## Accepted survivors

They are the cold review's. The author's own set has none.

- The finite test of a stage over one state alone: the solve spreads a nonfinite value to
  the whole column, so the mutant changes nothing.
- The services' tag in place of `JacobianTag`: no case was found that tells them apart.
- The default chunk size for the second executor: it changes only how the code compiles.

## Open

- Large sparse models would gain from fewer directions, by coloring the couplings the
  wiring allows. At 100 states the Jacobian is the largest part of a step, about half.
- The start at rest that §10.2 describes stays unguarded, as under `BS3` and `DP5`. The
  Jacobian could judge it, and no attempt was made.

## Verified and in doubt at the end

**Verified**, on `c7264a2e` where no other tip is named.

- The gate passes in both runs, 17101 assertions each, and the examples' tests, 350.
- All 52 mutants of the set are caught. 45 of them were caught at `6cface87`. The two that survived there, the
  five added since and the others of the changed code were caught at `3a50d6e1` or `c7264a2e`. The rest did not run again.
- `compare.py` marks no row at `6cface87`. It did not run again after the closing check's fixes.
- A cold review of `c5af3c23` and a closing check of `6cface87`, by two fresh agents. Nobody but this session has read
  `7ff49574`, `3a50d6e1` and `c7264a2e`, which answer the closing check.
- The Documenter site built from the sources of `3a50d6e1`, but for the notes' last section.

**Doubts left.** ForwardDiff 1.5 breaks a tie in `<` by the partials, so at an exact switch a seeded pass can take the
other branch than the flow does. The error test still holds, and it is not documented. What the
displaced rows do has been tried on small models alone.
