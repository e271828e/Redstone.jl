The clause is reworded so that each branch states only what its test establishes. Only `src/diagnostics.jl` and `test/test_diagnostics.jl` changed, with no payload change and no `T` in the frame. All three mutants turn their pins red, and the gate is green at 11947.

**The rule now.** The clause fires as before, on a `MethodError` whose arguments include a `Dual` the target type does not hold. It then branches on whether the target type holds any `Dual` at all.

**Final message text, verbatim.** These are the rendering pins' heads, with the leaf `x.p` at `a/b`. The line `\n  cause: …` follows each.

- Target holds a `Dual` (a `Dual` of another tag or width into a cell at the activation's scalar; pinned with a `ForeignTag` `Dual` into `D8`):
  `` `x.p` at `a/b`: `convert` to `ForwardDiff.Dual{Nothing, Float64, 8}` threw on the value a condition entered (§14.3, §13.2); the value carries a `Dual` of another tag or width than this type holds ``
- Target holds none, a foreign `Dual` at a `Float64` leaf (the nominal activation, or a frozen leaf):
  `` `x.p` at `a/b`: `convert` to `Float64` threw on the value a condition entered (§14.3, §13.2); the value carries a `Dual`, and this type holds none. A value whose type does not declare its `Dual`s, such as a `Vector{Any}`, converts as a constant, at the declared type ``
- Target holds none, the activation's own `Dual` hidden by a `Vector{Any}` and converted at the declared type:
  `` `x.p` at `a/b`: `convert` to `SVector{2, Float64}` threw on the value a condition entered (§14.3, §13.2); the value carries a `Dual`, and this type holds none. A value whose type does not declare its `Dual`s, such as a `Vector{Any}`, converts as a constant, at the declared type ``
- No clause, when the culprit is no `Dual`, or is a `Dual` the type holds:
  `` `x.p` at `a/b`: `convert` to `Float64` threw on the value a condition entered (§14.3, §13.2) ``

**Pins.** All are in the rendering testset of `test/test_diagnostics.jl`, through a local helper `conversion_head`. Each compares the whole message head with `==`.
- :1379 — foreign `Dual` into `D8`, the first branch.
- :1388 — foreign `Dual` into `Float64`, the second branch.
- :1390 — the activation's `D8` into `SVector{2,Float64}`, the hidden case, beside the foreign one.
- :1394 — a `Symbol` culprit, no clause.
- :1396 — a `D8` culprit into `D8`, no clause.

These five replace the two earlier, looser pins.

**Mutants.** Scripts and run logs are in `condition_entry_probes/mutants/`. Each ran the `diagnostics` file and was reverted; the stat of `src/diagnostics.jl` matches the patch after the reverts.
- `w1_branch_swapped.sh` inverts the branch. Red at :1379, :1388 and :1390.
- `w2_test_any_dual.sh` drops "the type does not hold" from the test. Red at :1396.
- `w3_old_wording.sh` restores the old sentence, which named the activation. Red at :1379.

**Gate.** Green: `Redstone | 11947 11947`, 11m08.8s, log `condition_entry_probes/gate_worktree_4.log`. That is 3 more than 11944, all in diagnostics (1175 → 1178). The standalone `diagnostics` run (`subset_6.log`) was also green.

**Patch:** `7 files changed, 502 insertions(+), 44 deletions(-)`

Notes are updated through milestone 7 in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_notes.md`.
