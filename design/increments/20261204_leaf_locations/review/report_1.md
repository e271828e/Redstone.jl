## 1. Verdict

The increment is sound. I found no wrong result. The location matched the generated gather on every type I probed, at both activations. Every seed matched a finite difference of the probe's own functions, flat, at a mount, under `about`, with fan-out and at widths 8, 1 and 3. The gate passed, 12192 of 12192. The six record mutants all go red on the commit.

What I did find: one compile pin that fails when its file is run twice in one process, which breaks a `code_rules.md` rule; one misleading refusal payload; two survivors that are missing tests; one D-510/§14.4 sentence the code does not honor; one under-pinned path; two nits. Nothing is handed on. The scratch parent worktree is removed, and the review worktree is clean at `d5b1904b`.

All probe paths below are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/`. Notes are at `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_notes.md`.

## 2. Findings

**F1. The compile pin at `test/test_readers.jl:353` is absolute, so the readers file fails its second run in one process.** Severity: missing test (rule broken).
- **What:** `@test !gathered(whole_addr)` asserts that no `gather_cell` specialization exists for `CellAddr{LocatedOnly{Float64},1}`. The testset itself compiles that specialization two lines later, when it reads `l` whole. Any second `test_readers()` in the same process therefore fails. That is the live-session loop `code_rules.md` recommends.
- **Rule:** `code_rules.md` says "a specialization pin uses `test_build.jl`'s `specialization_counts` and pins deltas across calls, never absolute counts".
- **Evidence:** `p06_compile_pins.jl`, logs `p06_a.log` and `p06_b.log`. In both orders: `== readers first: pass=466 fail=0`, then `Test Failed at .../test_readers.jl:353  Expression: !(gathered(whole_addr))`, then `readers second | 465 1 466`. The `test_log.jl:369` pin is a delta and passes on both runs in both orders.
- **Smallest fix:** record `before = gathered(whole_addr)` ahead of the leaf reads and assert `gathered(whole_addr) == before` after them. Or pin the delta of `gather_cell` specializations across the two leaf reads, as `specialization_counts` does. The M6 mutant still turns either form red on a first run.

**F2. A field fixed through a tuple or `NamedTuple` names the tuple as "the type that fixes it".** Severity: misleading diagnostic.
- **Where:** `src/linearize.jl:574-578`, `_fixed_part`.
- **What:** tuple types are structural, so `Tuple{T,Float64}` already differs between the activations. The first part that keeps its type is therefore the leaf itself, and the payload's `declared` is the nominal tuple type. The type that actually fixes the leaf is the enclosing struct, which declares `t::Tuple{T,Float64}`.
- **Evidence:** `p04_refusals.jl` → `p04.log`, for `struct WithTup{T}; t::Tuple{T,Float64}; u::T; end` tapped at `in.t[2]`:
  - `step="[2]" declared=Tuple{Float64, Float64}`
  - message: "`Tuple{Float64, Float64}` fixes the type of `[2]`, which stays as declared at the seeded scalar"
  - The `NamedTuple` field case is the same: "`@NamedTuple{a::Float64, b::Float64}` fixes the type of `.b`".
- **Why it misleads:** the printed tuple shows both slots as `Float64`, so the reader cannot see which one is fixed or where to fix it. D-510 and Appendix C say the payload holds "the type that fixes it".
- **Smallest fix:** in `_fixed_part`, step back while the parent part is a `Tuple` or `NamedTuple`. Report the enclosing struct (`WithTup{Float64}`) and the joined steps from it (`.t[2]`), or the root input's type when no struct encloses the tuple.

**F3. No test pins a fixing part in the middle of the chain.** Severity: missing test.
- **Where:** `src/linearize.jl:577`.
- **What:** the mutant g3a sets `declared = landed(P, length(chain) - 1)` and `step = chain[end]`, which is the leaf's parent rather than the fixing part. It survives `linearize diagnostics`, 1399 of 1399 (`mutants/g3a_fixed_part_leafparent.*`, `results.log`).
- **Why:** the only test (`test_linearize.jl:569`, `FixedField`) has the fixing part at the leaf. The behavior itself is correct (P04): `Outer3{Float64}` tapped at `in.o.p.b` gives `step=".p" declared=Outer2{Float64}`, and a fixed `SVector` field gives `.v`.
- **Fix:** add the `Outer2`/`Outer3` case to the testset at `:569`.

**F4. No test pins the tuple arm's opaque check.** Severity: missing test, and the unguarded path crashes.
- **Where:** `src/readers.jl:518`.
- **What:** the mutant x7 drops `_opaque(in_hand) && return LeafRefusal(:opaque_leaf, …)` in the tuple arm. It survives `readers linearize`, 682 of 682.
- **Evidence:** `p08_tuple_opaque.jl`, on a port `Tuple{Float64,Symbol}`:
  - on the commit: `t[1] => (:opaque_leaf, "[1]")`
  - under x7: `MethodError: no method matching getindex(::Tuple{Int64}, ::Nothing)`, because `_location` finds no `Float64` buffer in an opaque cell.
- **Why:** section 16 names this case ("a tuple of `Symbol`s is an opaque leaf"), but the only `:opaque_leaf` index test (`test_readers.jl:443`) uses `SVector{2,Symbol}`.
- **Fix:** add the `Tuple{Float64,Symbol}` case to the testset at `test_readers.jl:306`.

**F5. "Every name the framework prints for a leaf resolves as a leaf address" is false for `NamedTuple` field names that are not identifiers.** Severity: a doc that disagrees with the code.
- **Where:** D-510's bullet, §14.4 (spec ~line 13917), `src/leaves.jl:88-96`.
- **Evidence:** `p05_names.jl` → `p05.log`. A port `NamedTuple{(Symbol("x.y"), Symbol("a b"), Symbol("v[1]"))}` builds and reads whole. `leaf_names` prints `["x.y", "a b", "v[1]"]`, and the selectors give:
  - `p.x.y => (:no_such_field, ".x")`
  - `p.a b => (:leaf_syntax, ".a b")`
  - `p.v[1] => (:no_such_field, ".v")`
- `IllegalPortType` likewise prints the position `a.b` for `@NamedTuple{var"a.b"::Char}`. The same holds for any struct field declared with `var"…"`.
- **Smallest fix:** narrow the sentence to field names that are identifiers, or refuse such names at build. Either is a ruling; a `pending.md` item is the minimum.

**F6. The `y` list's resolution at the seeded activation, where leaf types differ between activations, has no test of its own.** Severity: missing test, low.
- **What:** the mutant g4d reuses the nominal sub-address's offsets with the seeded type. No test catches it. Only the package's precompile workload fails, with `BoundsError … 5-element Vector{Dual…} at index [6]` (`mutants/g4d_y_nominal_offsets.log`). The cruder g4c goes red at `test_linearize.jl:492`.
- **Behavior:** correct. In `p02_seed_fd.jl`, `y` taps on a `FixedMix{T}` output (fixed `.c` and `.d` interleaved with `T` leaves) match the finite difference in `C`, `D` and `y₀`.
- **Fix:** add a `y` tap on such a port to `test_linearize.jl`.

**F7. Nit: `design/code_map.md:1286-1287` is ambiguous.** "Both take their arguments unspecialized" follows the sentence on `_state_location`, which takes its chain as a typed `Tuple`. Name the two functions, `_leaves_before` and `_location`.

**F8. Nit, outside the increment: one second counter remains.** `src/model.jl:1115-1123` (`state(model, path)`) sums `nleaves` over the earlier components to find the block offset, beside `layout.xblocks`. It counts a block, not a leaf in a cell, so D-510's principle is not breached. It is a second home for a layout fact; a candidate `pending.md` item.

**Aside, not counted (pre-existing).** A root input with a function-typed field (`EF{T}` holding `f::typeof(sin)`, nested inside `Deep2{T}`) is refused as `IllegalPortType`. The message calls the whole `Deep2{Float64}` "an opaque leaf" and gives no position (seen during `p02_seed_fd.jl`'s first build).

## 3. The charter

- **The gate:** green on 1.13.3, the floor `Project.toml` declares (`julia = "1.13"`). See section 5.
- **The sweep:** the only site that locates a leaf from an address is `_location`/`_leaves_before` (`readers.jl:549-584`), reached by readers, seeds and conditions. Every other counting site:
  - the walk's own builders: `leaves.jl:177,188` and `store.jl:47-66`;
  - the layout allocators: `build.jl:403-418,495,1486`;
  - the inverse map from a flat index to a name: `model.jl:986-994`;
  - `conditions.jl:556` goes through `_state_location`;
  - the one block-level second counter is F8;
  - `ext/` counts nothing.
- **The location against the gather (P01, `p01_location_vs_gather.jl`/`p01.log`):** every leaf and every prefix of its chain, at `Float64` and `LinearizeDual`, all clean (`bad=0`):
  - an `SVector` of structs and an `SMatrix` of tuples;
  - enum and function leaves between reals;
  - a size-0 `SArray`, an empty struct and `Tuple{}`;
  - `Float64` fields fixed beside `T` fields, whose eltypes differ between activations;
  - nested 1-tuples, `NamedTuple`s with function leaves.
  - Limits: a non-isbits opaque leaf makes its container opaque, so it can only sit whole. An abstract element type cannot be a port.
  - `p03_reads.jl` repeats the comparison through real models.
- **The seed (P02, `p02_seed_fd.jl`/`p02.log`):** 13 taps at depths 2 to 3 into a struct holding an `SVector` of structs, an `SMatrix` of tuples, a fixed-field struct, a `NamedTuple` with a tuple, and an enum struct, with two consumers (fan-out).
  - `A`, `B`, `C`, `D`, `u₀` and `y₀` all OK at: the default point (widths 8, 1, 3), `about`, under `at("g")` with and without `about`, and on a `Model`.
  - An invariant type (`Anti`, whose constructor sets `b = -a`) seeded at `.a` and `.b` gives `D = [1 0; 0 1; -0.6 0.6]`, the derivative with respect to each stored component, as §14.10 says.
  - `m[1,2][1]` and `m[3][1]` are refused as one site.
- **The refusals (P04, `p04_refusals.jl`/`p04.log`):** the fixing part at the top (`Plain`, no step), in the middle (depth 1 and 2), through an `SArray` of fixed structs, at a fixed `SVector` field, and at the leaf. All correct except F2.
  - A pinned root input tapped at a fixed leaf names its consumer.
  - `Pinned{Plain}` is no pin under the meet, since the walked type equals the declared one, so the whole-type clause speaks instead. That reads right.
  - Each clause was checked flat and at a mount, plus the `Float32` real.
  - `_fixed_part`'s `nothing - 1` path cannot be reached: a leaf neither `T` nor identical to the declared one does not occur.
- **The `y` and `x` lists:**
  - `y`: on `FixedMix` outputs whose leaf types change at the seeded activation, correct (P02); see F6.
  - `x`: on a matrix state (all four entries) and a bare state (`[i]` and `x[i]`), `A` and `C` match FD, and duplicate spellings are refused (`p03_reads.jl`).
- **The reads (P03, `p03_reads.jl`/`p03.log`):** every leaf and prefix of six port types, by hand on a model, a simulation and a snapshot, and compiled: `bad=0`.
  - Zero-leaf parts read.
  - `series` gives typed columns for a sub-value, an enum, an opaque handle, a function, a tuple element and a size-0 `SVector`, and agrees with the whole column.
  - The discrete store (tuple, struct, `SVector`, enum) is unchanged.
  - Conditions on states land at the location.
- **The names:** `leaf_names`, `unstorable_position`, `_walking_leaf` and `NonfiniteState`'s `leaf` all go through `_named_parts`/`_step_string`. Tuple positions print `[i]` and resolve. The exception is F5.
- **The compile pins:** `test_log.jl:369` holds alone, twice and in both orders. `test_readers.jl:353` fails a second run (F1).
- **The latency:** see section 6. `_state_location` compiled nothing per chain.
- **The docs against the code:** no sentence of §14.4, §14.10, Appendix C, `code_map.md` or the exported docstrings still states the one-step limit or a chain in a table read's type. The docstrings of `resolve_leaf`, `_location` and `leaf_names` match the code. Disagreements: F5, F7.
- **Mutants:** see section 4.
- **The survivors I accept:** g6 (`@nospecialize` removed), and g5-type wording changes outside the asserted text. Not accepted: g3a (F3) and x7 (F4).

## 4. The mutants

All are in `mutants/` (scripts or patches, logs, `results.log`). Each ran on the commit through `run_mutant.sh` under the gate's flags, with routed files, and the tree was restored each time.

| Mutant | Change | Result |
|---|---|---|
| M1 | count the place in walk order | red at `test_readers.jl:278, 292, 300, 302, 307` |
| M2 | rebuild the cell through a constructor | red at `test_linearize.jl:545` |
| M3 | no slot-type check | red at `test_linearize.jl:569, 581, 582` |
| M4 | tuple index refused | red at `test_readers.jl:240, 242, 275, 290, 306, 315-316`, `test_linearize.jl:528` |
| M5 | site keyed by spelling | red at `test_linearize.jl:516, 719` |
| M6 | whole gather, then step | red at `test_readers.jl:339, 340, 353`, `test_log.jl:294, 382` |
| g1 | tuple spelled `"i"` | red at `test_build.jl:1208`, `test_leaves.jl:276-277`, `test_readers.jl:275` |
| g2 | slot check before the meet | red at `test_linearize.jl:657-687, 834` |
| g3a | middle fixing part reported from the leaf's parent | **survived** (F3) |
| g3b | always the whole-type payload | red at `test_linearize.jl:582` |
| g4a | `y` returns the nominal entry | red at the package precompile workload |
| g4c | `y` counts from the nominal type | red at `test_linearize.jl:492` |
| g4d | `y` uses nominal offsets with the seeded type | red only at the precompile workload (F6) |
| g5 | wording inside the asserted text | red at `test_diagnostics.jl:846, 1470` |
| g6 | `@nospecialize` removed | **survived**, accepted: results unchanged, charter |
| x1 | `SArray` step uses the first index | red, `test_readers` and `test_linearize:499` |
| x2 | struct off-by-one | red at the precompile workload |
| x3 | eltype index taken from the sub-type | red at `test_readers.jl:315-316` |
| x4 | condition offset = block start | survived `conditions` alone; red at `test_trim.jl:258…` and `test_linearize.jl:274…` in the routed set |
| x7 | tuple arm without the opaque check | **survived** (F4) |
| x8 | tuple bounds `<` | red |
| x9 | tuple arity check removed | red at `test_readers.jl:306` |
| x10 | `Vector{Any}` column | red, `test_log` and `test_readers:321` |
| x11 | store chain not walked | red at `test_readers.jl:242, 1029…` |
| x13 | `index_arity` text for tuples removed | red at `test_diagnostics.jl:843, 846` |
| x14 | whole-type clause removed | red at `test_diagnostics.jl:846, 1476` |

Notes on the runs:
- The record's "TREE NOT RESTORED" no longer matters: all six M patches were rerun on the commit and all are red.
- `patch` left `src/*.orig` backups after the M runs; I removed them, and `git status` is clean.

## 5. The gate

- **Command:** `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`
- **Run:** in the review worktree, Julia 1.13.3.
- **Result:** `Redstone | 12192 12192 13m33.0s`, EXIT 0. That is the 12192 the record expects.
- **Dual sweep:** 163 covered, 63 skipped, 118 refused.
- **Log:** `gate.log`.

## 6. The latency

- **Probe:** `p07_latency.jl`, driven by `p07_run.sh`, output `p07_latency.out`.
- **Method:** fresh processes with `--startup-file=no` and `JULIA_LOAD_PATH="@"`, one warm-up per tree, then six runs alternating the commit with its parent. The parent is a scratch worktree at `4a410a36`, whose code is identical to `0da2fe22`; it has been removed.
- **Model:** a source with a bundle of 32 `SVector{4}` and a state holding a matrix and a vector.
- **Machine:** background load about 2.5 of 10 cores (Firefox, macOS StorageManagement, Transmission), with load average about 4.2 to 4.5. No peer Julia process was seen. This load touched both trees equally.

Medians, commit against parent:

| | commit | parent |
|---|---|---|
| first build (`Simulation` + `init!`) | 1.299 s | 1.289 s |
| first `gather` of `w.f20[3]` | 0.179 s | 0.187 s |
| a second new address | 0.0001 s | 0.0011 s |
| a new sub-value type | 0.0082 s | 0.0011 s |
| first `series` | 0.102 s | 0.154 s |
| first state reads, three chain types | 0.036, 0.019, 0.031 s | 0.042, 0.020, 0.034 s |
| a fourth state read | about 0 | about 0 |

- **First build:** the commit is slower in 5 of 6 pairs, by a median of 13 ms, about 1%. The ranges overlap (1.276 to 1.344 s against 1.263 to 1.317 s). So the commit's first build is marginally slower than its parent's, well below the 0.1 s the builder saw.
- **`_state_location`:** its specialization count stays at 2 from before the first state read through all four reads, so the typed chain costs no compile per chain.

## 7. Record claims my probes contradict

- **Section 18**, "Not pinned by a mutant … the `y` list's resolution at the seeded activation": partly contradicted. g4c goes red at `test_linearize.jl:492`, and g4a and g4d at the precompile workload. Only the variant that differs where leaf types change between activations lacks a named test (F6).
- **Sections 17 and 14 on latency:** the "first by-hand `gather` about 50 ms slower" no longer holds on the commit, which is 8 ms faster than its parent. The first build is about 1% slower, not the 70 to 100 ms the builder's single loaded session suggested.
- **Section 18 cites `test_readers.jl:333`** as the compile pin. On the commit the assertion sits at `:353` and fails on a rerun (F1). The record does not say it rests on what ran before; section 20 suspected it.

No other claim in sections 16 to 19 was contradicted.
