## 1. State

Done. F1, F2, F3, F4 and F6 are fixed in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix`. The patch is the uncommitted diff of five files. Nothing is committed, staged or stashed. After every mutant I restored the tree, and its `git diff` matches `leaf_locations_fix_probes/fixes.diff`. Notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_notes.md` and probes and logs in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/`. Nothing is handed on, but three points need the coordinator to confirm: the `SArray` reading under F2, the corrected claim under F6, and the root-tuple case under item 5.

## 2. Per finding

**F1** (`test/test_readers.jl`, testset "a read resolves to a location…").
- I removed the `gathered(whole_addr)` helper and both of its absolute asserts.
- The test now compiles the leaf's gather ahead of the reads: `gather_cell(located.exec.store, _location(cell, (:b,)))`.
- It then takes `counts = specialization_counts((gather_cell,))`, does the two leaf reads, and pins `specialization_counts((gather_cell,)) == counts` at `test_readers.jl:359`. The whole read's value check stays.
- Run twice in one process with `p06_compile_pins.jl` (`P06_ORDER=readers`, log `p06_readers_twice.log`): 466 of 466 on the first run and on the second.
- Mutant m6, the reviewer's patch, on a first run: red at `:344` and `:345` (the older entry checks) and at the new `:359`, which evaluates `[:gather_cell => 48] == [:gather_cell => 47]`.

**F2** (`src/linearize.jl`, `_fixed_part`).
- The fixed part is found as before. The code then steps back from its parent while that parent is a `Tuple`, a `NamedTuple` or an `SArray`, and stops at the root input's type. The steps are joined with `_step_string`.
- **Judgement call:** I also step back past an `SArray`.
  - An `SArray` can never be the fixed part's own parent, because its element type sets its type.
  - It can sit above a tuple that is the parent, as in `SVector{2,Tuple{T,Float64}}`.
  - Skipping only tuples and `NamedTuple`s would name `SVector{2,Tuple{Float64,Float64}}`. That is no struct in D-507's terms, so it would break the ruling's "nearest struct".
  - The test pins `.arr[1][2]`. Drop the `SArray` from the `Union` and that one assert if you read the ruling otherwise.
- Comments updated:
  - the comment above `_fixed_part`;
  - the comment above `_unseedable_clause` in `src/diagnostics.jl`, which now says "the type that fixes it beside the steps from that type to it";
  - `TapResolution`'s `step` field comment, now "the steps at fault".
- The message text itself is unchanged. It reads well with several steps (item 3).
- Tests:
  - New fixtures `FixedMiddle{T}` and `FixedInside{T}` (fields `t::Tuple{T,Float64}`, `nt::NamedTuple{(:a,:b),Tuple{T,Float64}}`, `arr::SVector{2,Tuple{T,Float64}}`, `o::FixedMiddle{T}`). They are read through the existing `HeldReader`, so no new component.
  - Added to the testset now at `test_linearize.jl:605`. I renamed it to "…is refused naming the type that fixes it, … (§14.10, D-510)".
  - A control: `in.t[1]` and `in.o.q` seed, with `B = [1 2]`.
  - Refusals: `in.t[2]` gives `.t[2]`, `in.nt.b` gives `.nt.b` and `in.arr[1][2]` gives `.arr[1][2]`, each with `declared === FixedInside{Float64}`, at `:641` to `:643`.
  - Rendering case at `test_diagnostics.jl:1478`.
- Mutant `f2_no_stepback`, the rule before the fix: red at `:641` to `:643`.

**F3.** In the same testset, `in.o.p.v` gives `declared === FixedMiddle{Float64}` and `step == ".p"` (`test_linearize.jl:644`). F2's rule does not change this case. Probe `p04.log` confirms the reviewer's `Outer3` at `in.o.p.b` still gives `Outer2{Float64}` and `.p`. I rewrote g3a for the new code, reporting from the leaf's parent. It is red at `:641` to `:644`, and `:644` is the middle case.

**F4.**
- `TupleSource` in `test_readers.jl` gains the port `opaque = Tuple{Float64,Symbol}`, valued `(3 * x.q, :up)`.
- My first version used the constant `(1.5, :up)`. The Dual sweep then refused `TupleSource` (`routed_1.log`, `p09_opaque_dual.jl`), because the walked entry is `Tuple{Dual,Symbol}`.
- The refusal batch in the testset at `:307` gains `e = get_output("c", "opaque[1]")`. It asserts `:opaque_leaf`, step `[1]` and declared `Tuple{Float64,Symbol}` at `test_readers.jl:334`. The fixture comment says a tuple holding a `Symbol` is an opaque leaf.
- Mutant x7 (`readers linearize`): error in the testset at `:308`, "`MethodError: no method matching diagnostics(::MethodError)`", because `_compile_reads` throws.

**F6.**
- New fixtures in `test_linearize.jl`: `FixedMix{T}` (fields `v::T`, `c::Float64`, `w::SVector{2,T}`, `d::Float64`) and the zero-argument component `MixEmitter`. It joins the Dual sweep as covered, now 164 covered and 63 skipped.
- New testset at `test_linearize.jl:821`, with `y` taps on `o.v`, `o.c`, `o.w[1]`, `o.w[2]` and `o.d`. It checks `C = [2;0;0;5;0]`, `D = [0;0;3;7;0]` and `y₀ = [1, 0.25, 6, 16.5, 1.5]` (`:829` to `:831`).
- g4d as a file mutant still fails at precompile, as in the review. To run the suite against it, `p10_g4d_in_suite.jl` redefines the `y` method in the session on an unmutated image and runs `test_linearize()` (log `p10_g4d_in_suite.log`).
  - The new testset `:821` is red, with "`BoundsError: attempt to access 2-element Vector{Float64} at index [5]`".
  - **The review's claim needs correcting:** two older testsets are red too. They are `:810`, the `Bool` `y` tap, and `:907`, the `about` clock. So "no test catches it" held only because the precompile workload failed before the suite ran.

## 3. F2's rendered messages, verbatim

These are from `p04.log`, with the reviewer's fixtures in module `P04`.

- Tuple: the read labeled `t` is get_input_face("in.t[2]") (tap `u`), and `Main.P04.WithTup{Float64}` fixes the type of `.t[2]`, which stays as declared at the seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)
- `NamedTuple`: the read labeled `t` is get_input_face("in.nt.b") (tap `u`), and `Main.P04.WithNT{Float64}` fixes the type of `.nt.b`, which stays as declared at the seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)
- Middle: the read labeled `t` is get_input_face("in.o.p.b") (tap `u`), and `Main.P04.Outer2{Float64}` fixes the type of `.p`, which stays as declared at the seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)

The same probe also gives:
- `.arr[1][2]` on `WithArrTup{Float64}`;
- `.o[2].b` on `DeepTup{Float64}`, a tuple, a `NamedTuple` and a struct nested;
- for a root input whose own type is `Tuple{Plain,Float64}`, tapped at `in[1].a`: "`Tuple{Main.P04.Plain, Float64}` fixes the type of `[1]`".

## 4. The gate

- Command, run from the worktree: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`
- Result: `Redstone | 12202 12202 12m45.3s`, exit 0. Dual sweep: 164 covered, 63 skipped, 118 refused.
- That is 12192 plus the ten assertions I added: readers net zero (two removed, two added), linearize nine, diagnostics one.
- Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/gate.log`
- Routed subset before the gate: `readers conditions trim linearize diagnostics build`, 3297 of 3297 (`routed_2.log`).

## 5. What the code map, D-510 or Appendix C must now say

- **Code map, `src/linearize.jl`** (lines 1072 to 1073): "`_fixed_part` gives the refusal the step into the part that keeps its type" is now false. It should say: the nearest struct that holds that part and the steps from it, stepping back past a tuple, a `NamedTuple` or an `SArray`, or none where the root input keeps its own type.
- **Code map, `src/diagnostics.jl`** (line 675): it still reads true. You could add "with the steps from the type that fixes it".
- **D-510 and Appendix C** say "the nearest struct that holds it". That matches the code only under D-507's sense that an `SArray` is no struct. If you want the `SArray` case stated outright, add it: "A tuple, a `NamedTuple` or an `SArray` fixes nothing".
- **Root-tuple case.** When the root input's own type is a tuple, the refusal names that tuple, as ruled ("or the root input's type"). The message then reads like F2's original complaint, for example "`Tuple{Plain, Float64}` fixes the type of `[1]`". Nothing in the docs is wrong. It is only noted in case you want a better wording.
- **The review record** (notes section 22, F6) says only the precompile workload caught g4d. In the suite, `:810` and `:907` catch it as well (item 2, F6). This is for the notes, not the spec.

## 6. `git diff --stat`

```
 src/diagnostics.jl       |  6 ++--
 src/linearize.jl         | 13 +++++++--
 test/test_diagnostics.jl |  8 ++++++
 test/test_linearize.jl   | 72 +++++++++++++++++++++++++++++++++++++++++++++++-
 test/test_readers.jl     | 25 ++++++++++-------
 5 files changed, 107 insertions(+), 17 deletions(-)
```
