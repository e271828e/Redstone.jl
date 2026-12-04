# Delta check of d042debe (fixes) and bec0aa3e (spec)

Every fixed finding is sound. I found one new low-severity message defect, D1. The routed subset passes 3422 of 3422 under the gate's flags.

My worktree `no_constructors_review` is detached at `d042debe` and its diff is empty. I made no commit, stash or branch. Probe outputs carry the suffix `.delta.out` in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_probes/`, and the notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_notes.md`, under M8.

## Verdict per fixed finding

**F1 — sound.**
- **Fix:** `_leaf_values`'s generic arm now stops where `_opaque` holds (`src/leaves.jl:341`). That is exactly what the ruling asks.
- **Probe:** `r01_function_in_container.delta.out`. `Tuple{Gain,Float64}` and `Holder{Gain,Float64}` build at `Float64`, `ProbeDual` and `LinearizeDual`, and linearize with A = [-1.0]. `_embed` at `ProbeDual` gives the declared type for the tuple, the NamedTuple and the struct.
- **The fixer's sweep:** `_leaf_values` is the only walk over values in `src/`, and I found no other.
  - Its readers are `_embed`, `_drop_partials` and `retype_value`. `establish_defaults!` reads state only, and a state holds no function type.
  - Every walk over types reads `_atom` or `_opaque`: `nleaves`, `leaf_types`, `_leaf_names!`, `_unstorable_position`, the four expression builders, and `_accepts` with its `at_wire` lift.
  - In `_kind_marker`, the `Function` row comes before `_struct_fields`.
- **Tests:** the fixer's mutant X1 is red at `test_build.jl:1223`, and the new `test_leaves` pins are red too.

**F2 — sound.**
- **Fix:** the sentence is gone from `linearize`'s docstring, and nothing else changed there.
- **Probe:** `r09_lift_operating_point.delta.out` reads as before. All seven cases linearize with the right ẋ₀ and A = -2, with zero constructor calls at the `Dual`.

**F3 (C9) — sound.**
- **Probe:** `r02_opaque_sarray_steps.delta.out`.
  - On `SVector{2,Symbol}`, `SVector{2,Matrix{Float64}}` and `SMatrix{2,2,Symbol,4}`, every index step is refused as `:opaque_leaf`, and the descriptor's marker is `opaque`.
  - `SVector{2,Pt}`, an isbits struct element, still takes its steps: `h[1]` reads `Pt(1.0, 2.0)` and `h[2].y` reads 4.0. Its marker stays `vector` of `struct`.
- **Tuple behaviour:** `Tuple{Symbol,Symbol}` is unchanged, `:not_indexable` with an `opaque` marker.
- **Tests:** X3a and X3b are red.
- **Docs:** the `bec0aa3e` sentences agree with the code. In §13.9 these are the table row "`SArray` the leaf walk opens" and the clause "an `SArray` of elements that are not isbits is opaque". In §14.4 they are "an `SArray` the leaf walk opens" and the opaque-leaf list.

**F5 — sound.**
- **Probe:** `r11_delta_hint.delta.out`.
- **Where it must fire, it does.** Two cases now name a handle's two cures ("build it at the activation's scalar, or declare the port `Pinned`…"):
  - a closure capturing a `Float64`, built from literals at a walking port at `ProbeDual`;
  - a non-isbits handle `Field{Float64}` built the same way.
- **Where it must not fire, it does not.** Two cases keep "remove its `Pinned`":
  - a `Pinned{Float64}` port receiving a `Dual`;
  - a pinned `@NamedTuple{a::Float64, b::Float64}` with a `Dual` at `a`.
- **The condition `_accepts(P, V, T, true)` cannot misfire on a walked type.** For a type that is not opaque, the store's own `_accepts` would already have admitted any arrival the wire lift admits, so no `ConformanceFailure` reaches the hint.
- **Tests and docs:** `r07_function_type.delta.out` shows the new hint. X5 is red, and Appendix C's sentence matches.

**F8 — sound.** The four code map sentences agree with the code: the descriptor's `vector`/`opaque` split, the `:primitive` message naming "the type below the top", the repaired `retype` fragment, and `resolve_leaf`.

**F9 — sound.** `Char` at the top of a port now reads "declares Char, which is a primitive type — …" (r11). X9 is red.

**M17, M20 and M21 — each new test can fail.** The fixer's run shows all three red: `test_diagnostics.jl:1401` for M17, `:1283` for M20, and `test_leaves.jl:255` for M21.

## New finding

**D1 — the vector tap's remedy still advises index steps on an opaque `SArray`. Defect of a message (low).**
- **What:** the C9 refusal did not reach `_vector_tap_remedy`, which still tests `d.declared <: SArray ?` (`src/diagnostics.jl`, about line 2288).
- **Probe:** `r02_opaque_sarray_steps.delta.out`, its "y tap h" lines. A whole `y` tap on `SVector{2,Symbol}`, `SVector{2,Matrix{Float64}}` or `SMatrix{2,2,Symbol,4}` is told "write one tap per component, each with an index step", and C9 now refuses that step as `:opaque_leaf`.
- **Measured against:** C9, and §14.4's "an index step needs an `SArray` the leaf walk opens".
- **Smallest fix:** `d.declared <: SArray && !_opaque(d.declared) ? …`. That lets an opaque `SArray` fall to the next branch.

## Routed total

On `d042debe`, under the gate's flags, `leaves build diagnostics readers descriptor linearize` passes 3422 of 3422, as expected (`delta_routed.out`). I did not run the gate again.

## What I hand on

- **D1** above.
- **A side remark on a related remedy, not a finding of this delta.** The same message tells a whole tap on `SVector{2,Pt}` to use "an index step" alone, while a scalar there needs `[k].x`. The remedy's wording is older, and I leave it to the coordinator.
- **The two findings older than the commit** stay as the record's section 23 hands them on: the `Ptr{Float64}` `InternalInvariant` and the tuple slot spellings `2` and `2.2`.
