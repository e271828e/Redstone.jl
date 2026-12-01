All three changes are in, and the gate passes 315 of 315.

1. **The tracker's label check.** `tracker(linearization)` had no such check before, so I added one. It throws an `ArgumentError` unless the linearization's labels are `(V, γ, θ, q, h)` for the state, `(δe, δt)` for the inputs and `(h, V)` for the outputs, in that order.
   - I also check the input labels, beyond what the ruling named. The unpack wires `out1 => δe` and `out2 => δt` are written by hand too, so they rest on that order the same way.
   - The docstring now says this.
   - The pin sits in the `lqr_gains` testset: `@test_throws ArgumentError RedstoneExamples.tracker(permuted)`, beside `tracker(linearization) isa Group`.
   - Its mutant, `tracker_no_label_check`, deletes the check and turns that testset red: 314 of 315 pass (`tutorial_4_probes/mutants_label.out`).
2. **Imports dropped:** `Source` and `Step` only. Every other name the file imports is still used.
3. **Gate:** 315 of 315, the testset in 42.2 s and the whole run in 63.5 s wall, including a precompile (`tutorial_4_probes/gate3.log`).

The worktree's `git diff` is saved over `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_probes/prototype.patch`. It is 925 lines, +413 and −299, across 3 files:
- `examples/src/RedstoneExamples.jl`: 4 lines changed
- `examples/src/longitudinal.jl`: 343 lines changed
- `examples/test/test_longitudinal.jl`: 365 lines changed

The notes are updated (`tutorial_4_probes/notes_prototyper.md`).
