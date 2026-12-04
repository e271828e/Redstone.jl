REPORT: the rebase of the no-constructors prototype onto `ed4bb5ed`

The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors` is now detached at `ed4bb5ed`. The prototype is its unstaged diff. No conflict marker remains, and there is no commit, no stash, no branch and no edit under `design/`. Notes: section 8 of `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`. Every probe and log named below is in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/`, with the prefix `rb_`.

## 1. Blocker or reading

No blocker, and no reading the record leaves unsettled. There is one new seam, handled under step 5 of the prompt (section 4 below).

Step 1 held: the saved `rb_prototype_at_9681d307.patch` has SHA-1 `f59578164959f00f4152a9c8770dac5e4d7a5a73`, equal to `diff_before_mutants2.sha`.

Step 2 method: `git checkout -f --detach ed4bb5ed`, then `git apply --3way` of the saved patch, then `git reset -q`. Twelve files applied cleanly and three conflicted.

## 2. Conflicts and overlaps

**Textual conflicts:**
- **`src/leaves.jl`, the `retype` docstring.** I kept the patch's drop of "and so do those of a static array stored in one, which placement refuses" (section 12) and the fix's reflow of the lines after it.
- **`test/test_build.jl`, the fixture block after `FloatBound`.** I kept both sides: the patch's `probe_value(::Type{FloatBound{Float64}})` and the fix's `FloatBoundPair`.
- **`test/test_build.jl`, the SizedPair testset.** I took the patch's replacement, since section 12 drops the static-array clause. The fix's F6 citation of D-506 carries into the new title, which now cites (§4.3, §8.2, D-237, D-506). D-506's `:scalar_bound` is what that testset pins.
- **`test/test_build.jl`, the fix's new co-consumer testset.** I kept it whole, placed before the patch's renamed "a root input of each kind the framework values…" testset.
- **`test/test_linearize.jl`, two hunks.** I kept the patch's `BoundedPair` comment and its `CountedPair`/`Drifting` block. The fix's `TimedDecay` comment moves to just above `struct TimedDecay` (F5).

**Overlaps the merge did not show:**
- **`PinnedProbed`, a fixture the patch retired.** The prototype deleted it along with the lift frame's second remedy, and the fix's new testset uses it in six places. The first routed run was stopped once I found this (`rb_routed_aborted.log`). I restored the fixture at master's place with a new comment: "Any type `P` as a `Pinned` entry, which keeps the input at its declared type. A `UnionAll`, as `Probed`."
- **`FloatBoundPair{Float64}` as a root input.** The fix's testset builds it in its three cures and four pinning reads. Under the strict chain (N1, N4, and section 12's "a `FieldVector` root input … takes its owner's" method) it needs a method, so I added `probe_value(::Type{FloatBoundPair{Float64}}) = FloatBoundPair(0.0, 0.0)`. This follows what the prototype did for `FloatBound`.
- **Nothing else overlaps.** The patch touches none of `_check_wires`, `pinning_consumers`, `_accepts_wire`, `_walked_type`'s body or `WalkingFaceAtFrozenEntry`. The fix's hunks read none of `_stored_mutable`, `mutable_position`, `MissingProbeValue`'s fields, `PartialDefault`/`Banded`/`Vec3` or `Frame`. A sweep of `src test ext examples` for every retired name finds nothing.

**Tests of the fix I changed:** none of their assertions. The two fixture additions above exist only so the fix's testset runs under the strict chain; its outcomes are unchanged. The one fix-touched title I changed is the SizedPair testset's, which section 12 replaces whole: the old pin was `:mutable` at every site, and the new one is `:scalar_bound` at both ends, `Pinned` building at both activations, and `:handle_at_root`.

## 3. Totals

- **Routed subset** (leaves build readers linearize descriptor diagnostics conditions trim declare assembly show, under the gate's flags): 4613 of 4613, exit 0 (`rb_routed.log`).
- **Gate:** 11661 of 11661, exit 0, 11m26s (`rb_gate.log`).
- **Arithmetic:**
  - The fix's +37 (11645 → 11682) splits as build +36 and diagnostics +1.
  - The prototype's −24 at `9681d307` splits as leaves +34, build −44, readers +3, linearize +1 and diagnostics −18.
  - Against 11682 − 24 = 11658, the rebase reads +3. These are the seam pin in the SizedPair testset: one `@test` line became a loop of two cases with two `@test` lines each, so 1 assertion became 4.
  - By file against master: leaves +34, build −41 (−44 + 3), readers +3, linearize +1, diagnostics −18.
  - All of the fix's assertions survive.
- **`Dual` sweep:** 158 covered, 63 skipped, 118 refused, the baseline's counts.
- **Examples:** 344 of 344, exit 0 (`rb_examples.log`).

## 4. Mutants

All sixteen are red (`rb_mutants.out`; script `rb_mutants.py`, copied from `mutants2.py`).
- **M1–M15:** every anchor is a string and matched exactly once on the rebased tree, so none needed re-anchoring. M4's anchor sits in `place!`, which the fix did not move.
- **Added, M16: the static-array clause restored at `pinning_consumers`' root walk alone.**
  - The seam: the fix's stand-in branch (`candidate = _walked_type(T, entry)` where no type walks from the root input) now reads this patch's walk. A `SizedVector{2,Float64,Vector{Float64}}` root input no longer walks.
  - The probe (`rb_seam_probe.jl`/`.out`) ran on `fed(Probed{Pinned{SizedPair}}(), :q)` and `fed(DProbed{SizedPair}(), :q)`. Both are `:handle_at_root`, both read root walked type `nothing`, and in both the carried structure names `c` as pinning, CONTINUOUS and DISCRETE respectively.
  - I pinned both cases in the patch's SizedPair testset.
  - M16 is red in that testset alone, so the new pin is what kills it.
- **Diff SHA-1:** `bcf4eb83f38d25e3c40d303d66000aa6ffbcc3c2` before and after the mutants (`rb_diff_before_mutants.sha`, `rb_diff_after_mutants.sha`). It is the same hash as at the gate's launch.

## 5. The patch

- **Path:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors.patch`
- **SHA-1:** `bcf4eb83f38d25e3c40d303d66000aa6ffbcc3c2`
- **Stat:** 15 files changed, 490 insertions(+), 642 deletions(-)
- **Checks:**
  - `git apply --check -R` in the worktree passes.
  - A forward `git apply --cached --check` on a throwaway index read from `ed4bb5ed` also passes.

## 6. The docs

**Sentences of `9a0a4290` in spec.md and log.md.** None is made false or stale by the rebased code. The fix's testset that pins them (four refused shapes, three cures, four pinning reads, direct and through `pinned_by`) is green on the rebase.
- `spec.md:3288-3294` ("The entries left either pin the root input or admit its declared type at any scalar. An entry pins it when the entry itself refuses to walk with the scalar, by `Pinned` or by its tier. An abstract entry whose bound excludes the scalar … ([D-506][d-506]).") holds. The patch's `SizedVector` root input now meets it as well, and the probe above shows the same rule.
- `log.md:23680-23681` (D-506's third bullet), `log.md:23728-23740` and `log.md:23742-23746` hold as written.

**Outside `9a0a4290` but stale under the patch** (line numbers at `ed4bb5ed`, three later than report 3's for the spec):
- spec.md:1019-1022 (§4.3), spec.md:3384-3386 (§8.2's echo), spec.md:16475-16476 (Appendix C's `:mutable`), and log.md:23671-23673 (D-506's first bullet). Report 3's last section gives their wordings, and they stand.
- **log.md:11760-11763, the D-263 annotation.** Report 3 does not cover it. It reads: "Annotation (2026-12-03): amended by [D-506][d-506]. A static array stored in a mutable type pins as a mutable type does. An entry whose parameters a bound keeps from following the scalar is refused on the continuous tier, unless `Pinned` keeps it as declared." I propose dropping the second sentence and appending a new annotation: "Annotation (2026-12-04): amended by [D-5xx][d-5xx]. A static array is a struct to the walk, so its parameters follow the scalar as any struct's do; one over mutable storage is an opaque leaf whose bound D-506's `:scalar_bound` refuses."

**code_map.md entries.** Each pair is the text at `ed4bb5ed` with its lines, then the replacement. D-5xx is the new entry.

**`src/leaves.jl`, lines 835-840.** Old:
"- The leaf walk includes the enum leaf, D-237's opaque leaf and `mutable_position`. `Symbol` counts among the opaque leaves by D-243. The walk covers flatten `flatten!` and `_mflatten_expr`, reconstruct `reconstruct` and `_mreconstruct_expr`, and the activation retype. `mutable_position` reads `_stored_mutable`, a mutable type or a static array stored in one (D-506)."
New:
"- The leaf walk includes the enum leaf and D-237's opaque leaf, a function type among them (D-433, D-5xx). `Symbol` counts among the opaque leaves by D-243. A static array is a struct to the walk. The walk covers flatten `flatten!` and `_mflatten_expr`, reconstruct `reconstruct` and `_mreconstruct_expr`, both over `_rebuild_expr`, which rebuilds a struct with `new` and calls no constructor (§7.1, D-5xx), and the activation retype. `unstorable_position` finds the first type the walk cannot store, a mutable type or one `_unstored_primitive` holds for (D-237, D-5xx), and spells an `SArray` element by index through `_named_parts`, as `leaf_names` does."

**`src/leaves.jl`, lines 847-849** (inside the `retype_entry` sub-bullet). Old:
"sits over `retype`, which replaces each `Float64` position by the scalar and pins a mutable type's parameters, a static array stored in one included (D-263, D-506)."
New:
"sits over `retype`, which replaces each `Float64` position by the scalar and pins a mutable type's parameters (D-263); a static array's walk as any struct's do (D-5xx)."

**`src/leaves.jl` Spec list, lines 871-873.** New:
"Spec: §4.1, §4.3, §4.4, §6.1, §7.1, §7.2, §8.2, §9.5, §13.4, §13.5, §13.9, D-235, D-236, D-237, D-238, D-243, D-263, D-264, D-265, D-276, D-316, D-433, D-438, D-500, D-506, D-5xx."

**`src/build.jl`, lines 133-141.** Old: the probe bullet, from "- The probe and the event probe." to "…the probe value's spelling in `inputs` (§9.3, §13.2).", plus line 141, "- The probe's embedding of products and of root inputs' probe values, `_embed`."
New:
"- The probe and the event probe. The dead-stage rule applies at both stage probes. `cell_layout` synthesizes each root input's probe value at its declared type and lifts it to the cell with `_embed`. It turns the chain's `ProbeValueMiss` into `MissingProbeValue`, collected, and fills the face into its `UserCodeFraming`, fail-fast (§9.3, §13.2). The lift calls no constructor, so it has no frame (§7.1, D-5xx).
- `ProbeTag`/`ProbeDual`, the canonical probe scalar (§9.4).
- The probe's embedding of products and of root inputs' probe values, `_embed`, which rebuilds a value as a gather does; linearize.jl's default operating point lifts each root input through it (§14.10, D-5xx)."
(Line 140, the `ProbeTag` bullet, is unchanged and repeated here for placement.)

**`src/build.jl`, lines 171-172.** Old:
"- The layout, with the root-input meet (D-168, D-236), `IllegalPortType`'s three layout arms (D-237) and its two stop-request arms (D-316), and the flat"
New:
"- The layout, with the root-input meet (D-168, D-236), `IllegalPortType`'s four layout arms, `:mutable` and `:primitive` read off leaves.jl's `unstorable_position` (D-237, D-5xx), and its two stop-request arms (D-316), and the flat"
The rest of the bullet is unchanged.

**`src/build.jl` Spec list, lines 202-205.** Append D-5xx after D-506.

**`src/declare.jl`, lines 384-394.** Old: the bullet from "- `probe_value`, the synthesis chain over the leaf walk's four arms…" to "…the type's own or its unparameterized name's (D-503, D-505)."
New:
"- `probe_value`, the synthesis chain, whose methods value a number by `zero`, an enum by its first instance, and an `SArray`, a `Tuple` and a `NamedTuple` from their parts; any other type is a miss, a struct's value its owner's method. `synthesize_probe_value`, its one call at the root and at every part, frames an author's throw as `UserCodeFraming` and refuses a value of another type; the number's method frames a throw of `zero` by name. The chain's miss is `ProbeValueMiss`, a private exception on the type it failed on, which `_passes_chain` lets through every catch in the chain. The chain calls no constructor (§9.3, §13.2, D-501, D-5xx)."

**`src/declare.jl` Spec list, lines 416-418.** New:
"Spec: §2.3, §5.2, §6.3, §8.1, §8.2, §8.5–§8.7, §9.3, §9.7, §13.5, Appendix B, D-051, D-179, D-185, D-195, D-211, D-246, D-248, D-263, D-289, D-316, D-437, D-438, D-459, D-478, D-500, D-501, D-5xx."

**`src/diagnostics.jl`, lines 675-676.** Old:
"- `MissingProbeValue`, and `UserCodeFraming`'s probe-value frame `_probe_value_frame` (§9.3, §13.2, D-501, D-503)."
New:
"- `IllegalPortType`'s `:primitive`, whose message names the type at the position it reads off leaves.jl's `unstorable_position` (§4.3, D-5xx).
- `MissingProbeValue`, and `UserCodeFraming`'s probe-value frame `_probe_value_frame`, which names an author's `probe_value` or `zero` on a number (§9.3, §13.2, D-501, D-5xx)."

**`src/diagnostics.jl` Spec list, lines 722-723.** Old: "…D-500, D-501, D-503,\nD-506." New: "…D-500, D-501, D-506,\nD-5xx."

**`src/linearize.jl`, lines 1014-1017.** Old:
"- At the default point each root input's checkpoint value enters the seeded half through conditions.jl's `_convert`, and a type that does not convert is `ConditionResolution` `:unconvertible` with the checkpoint as its origin, every root input in one throw (D-428)."
New:
"- At the default point each root input's checkpoint value enters the seeded half through build.jl's `_embed`, lifted leaf by leaf with no constructor, and nothing is refused there (§14.10, D-5xx)."

**`src/linearize.jl` Spec list, lines 1044-1046.** Drop D-428 and append D-5xx after D-500.

**`src/readers.jl`, lines 1236-1237.** Old: "`resolve_leaf` checks each step against the declared type and returns the chain or a `LeafRefusal`,"
New: "`resolve_leaf` checks each step against the declared type, an index step on an `SArray` alone and a `.name` step on any other isbits struct, a static array included, as descriptor.jl's kind marker reads it (§14.4, D-5xx), and returns the chain or a `LeafRefusal`,"
Spec list, lines 1270-1271: append D-5xx.

**`src/descriptor.jl`, lines 539-541.** Old: "…and the kind marker `_kind_marker`, §13.9's table in test order, its `struct` row the leaf walk's isbits cut and its `vector` row over `_static_shape` (D-433)."
New: "…and the kind marker `_kind_marker`, §13.9's table in test order, its `struct` row the leaf walk's isbits cut and its `vector` row an `SArray` over `_static_shape`, any other static array falling to the `struct` row, as readers.jl's `resolve_leaf` reads it (D-433, D-5xx)."
Spec list, lines 552-553: append D-5xx.

**Not added, against report 3:** a "`CHECKPOINT_ORIGIN` is gone" sentence and a `_vector_tap_remedy` sentence. The map never named either construct, and its head puts behavior in docstrings. The `test/fixtures.jl` and `test/imports.jl` entries are not stale.

## 7. Handed on

- **`src/linearize.jl:197-198`.** The service's `# Design:` header still cites D-428, and the patch retires D-428's whole position. On the code commit, replace D-428 there with the new entry's number. I did not edit it, since the number does not exist yet.
- **`test/imports.jl`.** The prototype put `unstorable_position` where `mutable_position` stood, which breaks the list's alphabetical order. Cosmetic; left as built.
- **C1's seam** at `src/conditions.jl:522` stays as master has it, as ruled. The `about`-form pin stays `:unconvertible`.
