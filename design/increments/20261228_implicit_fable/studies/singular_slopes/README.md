# Singular slopes under `Rodas5P`

The probes behind D-605, run on 2026-12-31. Two sessions worked apart and then conferred.
All figures are counts or errors, but for those of `cost`, which are times.

Run one from this folder with `julia --startup-file=no --project=<repo>/test <file>.jl`.
`rest`, `near2`, `mid` and `tyre` take the number of a case or a group as argument. To run
one under ForwardDiff's `nansafe_mode`, put `../conference/prefs` on `JULIA_LOAD_PATH`, as
`"@:<that folder>:@stdlib"`.

| File | Question |
|---|---|
| `rest` | what a spoiled row costs, and what the preference leaves of it |
| `near2`, `band` | starts near a singular slope, six models |
| `mid`, `tyre` | the same reached in mid-run, by a braked body that a tick releases |
| `sign` | the collapse of the Jacobian over a step, as a sign of the fault |
| `orifice` | the infinite slope inside the stiff row itself |
| `told`, `lin`, `trim` | the warning, `linearize` and `trim!` at rest |
| `hook` | the rule put on Redstone's own tag, by methods of ForwardDiff's internals |
| `cost` | what the preference costs in time, by `cost.py`, which runs `cost.jl` in fresh processes |
| `fixed_form_nansafe.txt` | `../fixed_form/singular_row.jl` under the preference |
