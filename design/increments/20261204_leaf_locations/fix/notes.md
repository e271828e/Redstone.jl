# Fixer's notes: the leaf locations' review fixes

Worktree `leaf_locations_fix`, detached at `fddbb265`. Probes and logs in
`leaf_locations_fix_probes/`.

## 1. Start, 2026-12-05

- Read `AGENTS.md`, `code_rules.md`, notes sections 16, 18, 22 and 23, the
  review's report, D-510, Appendix C's `TapResolution` row and the code map's
  entries for `linearize.jl`, `readers.jl` and `diagnostics.jl`.
- The tree is clean at `fddbb265`. Copied the reviewer's `p04`, `p06`, `p08`
  and the `m6` patch into the probes folder. The reviewer's runner restores
  with `git checkout -- src test`, which would wipe the fixes, so mutants here
  are applied with `patch` and reverted with `patch -R`.

### Plan

- F1: warm the leaf's gather for the model's store, then pin the delta of
  `gather_cell`'s specializations across the leaf reads with
  `specialization_counts`.
- F2: `_fixed_part` steps back from the fixed part's parent past every part
  that is no struct to the nearest struct, or to the root input's type, and
  joins the steps. A struct here is D-507's: an `SArray` is none. An `SArray`
  can never be the fixed part's own parent, since its element type fixes its
  type, but it can sit above a tuple that is, as `SVector{2,Tuple{T,Float64}}`.
- F3, F4, F6: tests as the brief gives them.

## 2. The edits, 2026-12-05

- F2: `_fixed_part` (`src/linearize.jl`) steps back from the fixed part's
  parent while it is a `Tuple`, a `NamedTuple` or an `SArray`, stopping at
  the root input's type, and joins the steps. The comments above it and
  `_unseedable_clause`, and `TapResolution`'s `step` field comment, follow.
  `p04.log` here: `WithTup` at `in.t[2]` gives `WithTup{Float64}` and
  `.t[2]`; `WithNT` at `in.nt.b` gives `.nt.b`; `Outer3` at `in.o.p.b`
  still gives `Outer2{Float64}` and `.p`; an `SArray` of tuples gives
  `.arr[1][2]`; a tuple, a `NamedTuple` and a struct nested gives
  `.o[2].b`. A root input whose own type is a tuple names that tuple, as
  ruled: `Tuple{Plain, Float64}` fixes `[1]`.
- F1: the leaf's gather is compiled ahead from `_location(cell, (:b,))`, and
  `specialization_counts((gather_cell,))` is pinned across the leaf reads.
- F4: `TupleSource` gains a port `opaque = Tuple{Float64,Symbol}`;
  `opaque[1]` is `:opaque_leaf`. A constant `(1.5, :up)` made the Dual sweep
  refuse `TupleSource` (`routed_1.log`, `p09_opaque_dual.jl`): the walked
  entry is `Tuple{Dual,Symbol}`, so the value is built from `x.q`.
- F2, F3: fixtures `FixedMiddle{T}` and `FixedInside{T}` in
  `test_linearize.jl`, read by `HeldReader`, so no new component.
- F6: fixtures `FixedMix{T}` and the component `MixEmitter`, which joins the
  Dual sweep as covered; a new testset compares `C`, `D` and `y₀`.
- Rendering: a `.t[2]` case in `test_diagnostics.jl`.
- Mutants are rewritten for the fixed tree in `mutants/`, with a runner that
  restores the fixed files from a copy and checks the diff.

## 3. Runs, 2026-12-05

- `routed_1.log`: the Dual sweep refused `TupleSource` (see section 2).
  `routed_2.log`: `readers conditions trim linearize diagnostics build`
  green, 3297 of 3297; Dual sweep 164 covered, 63 skipped, 118 refused.
- F1: `p06_readers_twice.log`, the readers file twice in one process:
  466 of 466 both times.
- F6: `p10_g4d_in_suite.jl`. The precompile workload stops the load under a
  file mutant g4d, so the suite never runs. Redefining the `y` method in the
  session on an unmutated image runs the linearize file against g4d: red at
  the new testset (`test_linearize.jl:821`, `BoundsError` on a 2-element
  `Vector{Float64}` at 5), and also at two older testsets, `:810` (the
  `Bool` `y` tap) and `:907` (the `about` clock). So the review's "no test
  catches it" held only because the workload failed first.
- Mutants on the fixed tree: `mutants/batch.sh`, results in
  `mutants/results.log`.
- Mutants (`mutants/results.log`), each restored and the diff checked
  against `fixes.diff`:
  - m6 (readers): red at `test_readers.jl:344`, `:345` and the new delta
    `:359`, `[:gather_cell => 48] == [:gather_cell => 47]`.
  - g3a, rewritten for the fixed `_fixed_part` (linearize diagnostics): red
    at `test_linearize.jl:641` to `:644`, `:644` the middle case.
  - f2_no_stepback, the pre-fix rule (linearize diagnostics): red at `:641`
    to `:643`; the middle case `:644` holds, as it should.
  - x7 (readers linearize): errors in the testset at `test_readers.jl:308`,
    `diagnostics(::MethodError)`, since `_compile_reads` throws.
  - g4d as a file mutant: the precompile workload fails, as in the review;
    see P10 above for the suite.
- The gate runs in the background, `gate.log`.
- The gate: `Redstone | 12202 12202 12m45.3s`, exit 0, Dual sweep 164
  covered, 63 skipped, 118 refused. 12192 plus the ten assertions added:
  readers net zero, linearize nine, diagnostics one.

## 4. Done

The worktree's diff is the patch, five files. Report handed back.
