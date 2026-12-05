# Leaf locations prototype: report

## 1. State

The prototype is done and the gate is green. Nothing from section 10 is handed on unshown. The patch is the uncommitted `git diff` of `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations`: 13 files, +505 / −160, touching `src/` and `test/` only. Nothing was committed, staged or stashed, and `design/` is untouched.

- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_notes.md`, milestones M0–M3.
- Probes, logs and mutants: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_probes/`.

Three open items, each in section 10 below:
- The descriptor's spelling of a tuple is unchanged (D-433 rules it). It is the user's call.
- The first by-hand `gather` of a nested leaf costs about 50 ms more in a fresh process. I name a likely cause but did not probe it.
- The record's section 6 misses a few docs items (section 9).

## 2. Acceptance list (record section 10)

**The location**
- **One function gives a sub-value's place, and reads and seeds both use it.** PASS. The function is `_location` in `src/readers.jl`, with two methods: a cell address gives a sub-address, and a flat-buffer offset gives `(Q, offset)`. Both sit over `_leaves_before`. Every table read, state read, derivative read, `u` seed site and `y` re-resolution calls it, and so does conditions.jl's `x` entry offset. The old `_leaf_offset` is gone, and `_linear_index` and `_resolved_type` are removed. Tested at `test/test_readers.jl:259` and `:317`.
- **It agrees with the generated gather, for every fixture type and every printed name, with a mixed-eltype fixture.** PASS. Testset `test/test_readers.jl:259` "every name `leaf_names` prints resolves as a leaf address, and the read at its location is the leaf the whole cell holds under it". It covers 11 types:
  - `LeafPose`, the mixed fixture `MixedLeaves{T}` (Int, Float64, Bool, an enum `Detent`, a nested tuple and `NamedTuple`, an `SVector`), a nested tuple, a nested `NamedTuple`, `SVector{2,Tuple{Float64,Int}}`;
  - `Pose3`, `CountedPair`, `BoundedPair`, `Normalized`, `UnitFV`, `DeepInput`;
  - sub-values, and a zero-leaf sub-value (`Tuple{}` gives `CellAddr{Tuple{},0}(())`).

  Mutant M1 turns it red.

**The read**
- **A chain ending on a scalar is one load; one ending on a sub-value gathers that sub-value alone.** PASS, `test/test_readers.jl:317`.
  - The entry is `CellRead(CellAddr{Float64,1}((offset,)))`.
  - A tuple sub-value gets `CellAddr{Tuple{Bool,Float64},2}`, with per-eltype offsets.
  - A by-hand read at a leaf compiles no `gather_cell` for the whole cell's type. Reading the whole port does.
- **State and derivative reads take the same form.** PASS. `StateRead{Float64}(field offset + 1)` is asserted at `test/test_readers.jl:317`. `DerivRead{P}` is built the same way through `_state_location`.
- **A logged column and the by-hand `gather` read through the location.** PASS.
  - `_column` takes its element type from the location (`src/sim.jl`). `test/test_readers.jl:290` runs `series` on `t[3][2]`.
  - `test/test_log.jl:369`: a new chain to a leaf of a type already read compiles no new `_column`.
  - By hand, `_home_value` gathers at the location (`test/test_readers.jl:290`, `:317`).
- **A discrete store's read stays as on master.** PASS. `StoreRead` keeps its chain and `walk_steps`, and by hand `_walk_data` runs inside `_home_value`'s store method. The existing tests at `test/test_readers.jl` ("the six selectors…", the `PoseStore` and `PoseModes` reads) pass.

**The seed**
- **One store into one slot, no constructor; `CountedPair` by field gives `DUAL_CONSTRUCTIONS[] == 0`.** PASS, `test/test_linearize.jl:548`. B is `[-1 1]`, and the counter stays 0 again at depth in `:528`. Mutant M2 reads 2.
- **A normalizing pass-through seeded at two fields gives the identity, in either order.** PASS, `test/test_linearize.jl:548`. The fixture is `UnitTriple` with `TripleReader`.
  - D is `[1 0; 0 1; 0 0]` in one order and `[0 1; 1 0; 0 0]` in the other.
  - Under M2 the two Ds are `[0.4096 -0.48; -0.3072 0.36; 0 0]` and `[-0.1728 0.64; 0.1296 -0.48; 0 0]`. The first is s01's matrix exactly.
- **Any depth: `LeafPose`'s `v[2]` and `m[1,2]`, a struct in a struct, a tuple element, a `NamedTuple` field, a `FieldVector` field.** PASS, `test/test_linearize.jl:528`. The fixture is `DeepInput` with `DeepConsumer`, taps `in.pose.v[2]`, `in.pose.m[1,2]`, `in.t[2]`, `in.nt.b` and `in.fv.a`. B is `[2 3 5 7 11]` and u₀ is `[2, 6, 9, 11, 12]`.
- **The same under `about` with a constant struct root input.** PASS: the same loop, `test/test_linearize.jl:528`.
- **Leaves that do not follow the scalar are refused.** PASS, `test/test_linearize.jl:569`, fixture `FixedField{T}(v::T, c::Float64, s::Float32)` with `HeldReader`.
  - `in.c` is `:unseedable` with step `.c` and declared `FixedField{Float64}`.
  - `in.s` is `:unseedable` with declared `Float32`.
  - The whole struct is `:vector_tap`.
  - `UnitFV` (no type parameter) at `in.x` is `:unseedable` with no step and declared `UnitFV`.
  - `in.v` seeds, with B = 1.
- **A pinned `FieldVector` tapped by field is refused naming its consumer.** PASS, `test/test_linearize.jl:660`, the flip. `BoundedPair` at `in.v` now gives pinning `[("c", :continuous, Pinned{BoundedPair{Float64}})]`; `in[1]` stays `:not_indexable`.
- **Two taps of one slot are `:duplicate_site` whatever their spelling.** PASS. `test/test_linearize.jl:719` covers `in.pose.m[1,2]` against `in.pose.m[3]`, and the existing matrix test at `:516` still holds. Mutant M5 turns both red.

**The grammar and the names**
- **A tuple takes one index step within its length, and a `NamedTuple` takes `.name`.** PASS, `test/test_readers.jl:290`.
  - Reads `t[2]`, `t[3][2]`, `t[3]`, `nt.v[2]`, `mixed.t[3].z` and `mixed.t[3].g` work on the compiled reader, by hand and in `series`.
  - Refusals: `t[4]` is `:index_bounds`, `t[1,1]` `:index_arity`, `t.x` `:no_such_field`, `t[1][1]` `:not_indexable` (on `Int`).
- **`leaf_names` and every position-naming diagnostic spell a tuple as a selector does.** PASS.
  - `test/test_leaves.jl:261` checks `["[1]", "[2][1]", "[2][2]"]` and `["a[1]", "a[2]", "b"]`.
  - The handed-on diagnostic, `IllegalPortType.position`, now reads `[2]` and `[2][2]` where it read `2` and `2.2` (`test/test_build.jl:1201`).
- **Every printed name parses and resolves to its leaf.** PASS, `test/test_readers.jl:259`.

**Measurements**
- **A device binding's reads and `gather_reads` stay at 0 B.** PASS. The existing `@ballocated == 0` testsets at `test/test_readers.jl:229` and the snapshot binding reads in `:609` (`pose.m[1,2]`, a 64-entry bank) are green in the gate.
- **The seeded write allocates no more than master.** PASS. Probe `p06_seed_alloc.jl`: 0 B and 1.92 ns on both trees, for a component seed and a scalar seed.
- **First-call latency and first build.** Taken; figures in section 6. The first by-hand gather is 50 ms slower on the prototype. That is a reported cost, not a pin.
- **The precompile workload is green.** PASS: the `precompile` testset passed in the gate (1 of 1).

**Mutants**: all six are red. See section 7.

## 3. Readings

**R1. The location's form**
- Reading: the candidate. A sub-value's location is itself an address, `CellAddr{Q,Kq}`. Its offset for each leaf eltype `L` of `Q` is the cell's offset for `L` plus the count of `L`-leaves the walk lays out before it. One plain cold-path function computes it with no generated code. `gather_cell` and `scatter_cell!` serve unchanged. Nothing broke: a zero-leaf sub-value gives `CellAddr{Q,0}`, and opaque and enum leaves are their own eltype. No reader needs the chain as data except the discrete store, which keeps it. The seeded activation re-resolves from `Tuple(read.steps)` against the seeded cell's address.
- Rejected: keeping the chain in the entry's type, with a generated partial gather and a one-slot store. That means a second pair of generated builders that take running counts, and one compiled body per (cell type, chain) instead of one per location type. It also leaves `walk_steps` on the table path.
- Probes: `p01_location.jl` (agreement on 5 types, sub-values, the zero-leaf case) and `p05_latency.out`.
  - With the candidate, a new chain to a leaf of a type already seen compiles nothing: a second new address takes 0.1 ms against 1 ms on master.
  - A new sub-value type compiles one `gather_cell` (26 ms).
- Hunks under the alternative: `src/readers.jl` (entry types, `_read`, the resolvers, `_home_value`), `src/linearize.jl` (`_seed_site!`, `_site_key`), `src/sim.jl` (`_column`), and new builders in `src/leaves.jl` and `src/store.jl`.

**R2. Section 2's points as built**
- Direct read: built as above.
- Direct seed: `_seed_site!(exec, site::CellRead, seed) = scatter_cell!(exec.store, site.addr, seed)`. That is one store, the one-leaf form of the whole-value write.
- What takes a seed: a `Float64` leaf at any depth, where the slot at the seeded activation holds `T`. The check runs after the pinning meet.
- Grammar: a tuple takes one index step. A `NamedTuple` and a struct take `.name`. An `SArray` takes an index step as before. No step enters an opaque leaf; a tuple of `Symbol`s is opaque, so `[1]` on it gives `:opaque_leaf`.
- Tested property: the `test/test_readers.jl:259` agreement test.
- Left alone: whole-value writes, the discrete store, `walk_steps` for stores and conditions, and the pinning rule.
- Rejected alternatives: those of record section 6.
- Probes: the tests above, and `p02` is not separate (the suite holds it).

**R3. Trim**
- Reading: section 9 is confirmed. The decisions enter as whole values through `problem.condition(decisions)` and `apply!` (`src/trim.jl:682-683`), never through `_seed_site!`. Trim's reads go through the compiled reader and so now read at locations. `trim.jl` is unchanged, and the gate's trim tests are green.
- Rejected: nothing to change.
- Hunks: none.

**R4. The `x` list and state reads**
- Reading: no change of behavior. A state field cannot be a tuple: `check_state_leaves` (`src/assembly.jl:672`) refuses anything but `Float64` or an `SArray` of `Float64` as `IllegalStateLeaf` (`:wrapper`). So a tuple's index step never meets a continuous state.
- What changed is the form. The seed site is the location's offset + 1, replacing `_linear_index`, and `StateRead{Q}` replaces `StateRead{P,C}`.
- Hunks: `_state_location` and the `GetState`/`GetDeriv` resolvers in `src/readers.jl`, and `_seeded_tap(:x)` in `src/linearize.jl`.

**R5. Latency**
- Reading: the first build is equal. Steady per-address cost is lower. The first by-hand gather in a process is about 50 ms slower.
- Probe: `p05_latency.jl`, run in 3 alternating fresh processes per tree; figures in section 6.
- Alternative: the generated partial gather would compile per (cell, chain).

**R6. The key of `:duplicate_site`**
- Reading: the key is the `u` site's location, the sub-address itself (`_site_key(::Val{:u}, entry::CellRead) = entry.addr`). The `x` key is the `xbuf` slot as before.
- Rejected: `(cell, linear index)`, which only covers one `SArray` step, and the spelling (mutant M5).
- Probe and test: `test/test_linearize.jl:516` and `:719`.

**R7. Refusal of a leaf that does not follow the scalar**
- Reading: `:unseedable` serves, with two payload shapes told apart by `step` and `declared`.
  1. A part that keeps its type: `step` is the step into the first part along the chain whose type the seeded activation leaves as declared, `declared` is the type that step leaves, and `field` is the root input.
     - Example: `in.c` gives `step = ".c"`, `declared = FixedField{Float64}`.
     - Message: "`.c` steps into a part `FixedField{Float64}` fixes, which keeps its type at the seeded scalar, so no seed enters the leaf below it — a seed is a `Float64` direction written into one slot, and only a `Float64` leaf that follows the scalar takes one through a type parameter (§14.10)".
  2. The whole cell keeps its type, as with `UnitFV`: no step, and `declared` is the root type. Message: "root input `in` keeps its declared type `UnitFV` at the seeded scalar, so no leaf of it takes a seed — … (§14.10)".

  A real of another type keeps the existing shape (`declared = Float32`), with the message's tail reworded to the slot form. The computation is `_fixed_part` in `src/linearize.jl`.
- Rejected: a new reason such as `:fixed_leaf`. The remedy and the Appendix C group are the same ("the leaf takes no seed"), and `:unseedable` already covers "not exactly `Float64`".
- Tests: `test/test_linearize.jl:569`, and the rendered messages in `test/test_diagnostics.jl:843` (the block at about line 1465).
- Hunks: `_unseedable_clause` in `src/diagnostics.jl` and `_fixed_part`.

**R8. Where `_walked_type` and the pinning refusal sit**
- Reading: they stay where they were, before the location.
  - Order: nominal leaf check (vector tap, other real), then the pinning meet and its `InternalInvariant` witness, then the location at the seeded activation and the follows-the-scalar check.
  - A pinned cell keeps its declared type, so a later pinning check would be pre-empted by the fixed-leaf refusal. The consumer would go unnamed.
- I first widened the witness for "no walked type and no pinning", then found that case unreachable. A root input with no walked type has every concrete consumer `Pinned` or discrete, since an unpinned walked entry is `:scalar_bound` (`src/build.jl:931-960`). I reverted it; the witness is unchanged.
- Test: `test/test_linearize.jl:660`.

**R9. The descriptor's tuple**
- Reading: left as is, `kind = "struct"` with fields `"1"`, `"2"`. D-433 rules it, `test/test_descriptor.jl:599` pins it, and `test/fixtures.jl`'s `TupleOut` docstring says so. The descriptor lists fields, not addresses.
- Alternatives for the user: fields spelled `"[1]"`, `"[2]"`, which needs no schema change but reverses D-433's spelling, or a new `tuple` kind, which bumps the format.
- No hunk.

**R10. `FieldVector` spelling**
- Reading: one spelling, by field. `in[1]` stays `:not_indexable` (`test/test_linearize.jl:660`), `leaf_names(UnitFV) == ["x","y","z"]`, and seeds by field work (`:548`).
- Rejected: an index spelling beside the fields, which gives two addresses for one leaf.

**R11. Allocation testsets**
- Reading: all green at 0 B. The binding reads go through `gather_cell` at the location.
- Tests: `test/test_readers.jl:229` and `:609`.

**R12. Who calls `walk_steps` and `_walk_data`; by-hand compile**
- `walk_steps` is called by `_read(::StoreRead)` (two methods) and by conditions.jl (`src/conditions.jl:823`, `:826`, `:1032`).
- `_walk_data` is called only by `_home_value(::StoreRead)`.
- By hand, a new address to a leaf of a type already seen compiles nothing new. On master the first address compiled the whole cell's gather; the prototype compiles the location's. Over three reads on a wide bundle, master adds +1/+0/+0 `gather_cell` instances and the prototype +2/+0/+1, the last being a new sub-value type (`p05_latency.out`).

**R13. Position spellings (the handed-on diagnostic)**
- Every site goes through `_named_parts`, which now spells a tuple position `[i]`:
  - `leaf_names`, used by the nonfinite sweep (`src/model.jl:991`; state only, so no tuples there) and by `_walking_leaf` (`src/build.jl:983`), which feeds `WalkingFaceAtFrozenEntry.leaf`;
  - `unstorable_position`, which feeds `IllegalPortType.position` and its message (`src/diagnostics.jl:976-981`).
- `ConditionShapeDrift`'s position already prints through `_step_string`.
- The descriptor is R9.
- Test: `test/test_build.jl:1201`.

**R14. A tuple index step on a discrete store's read**
- Reading: it works through `walk_steps` (`getindex(t, k)`) and by hand through `_walk_data` (`value[k]`), once `resolve_leaf` admits it. Neither needed a code change.
- Not separately tested on an `s` field. The resolver path is shared, and `PoseStore`'s `w[2][1]` already covers chained index steps there. A one-line test on a tuple `s` field would close it.

## 4. Conflicts with section 3 or section 2

None. Both rulings hold: one increment, and reads and seeds moved to the location together. The only point that needed a choice of my own was R7's reason and payload, reported as a reading.

## 5. The shape built

**`src/readers.jl`**
- `resolve_leaf`: new tuple branch (one index, within `fieldcount`, opaque checked first). Docstring updated.
- `_location`: new, two methods, docstring.
- `_leaves_before`: new.
- `_state_location`: new. It locates a state leaf in `xbuf`, keying a bare `x` by its letter.
- `StateRead{P}`, `DerivRead{P}`, `CellRead{A}`: the chain parameter is dropped.
- `_read` for those three: gathers or reconstructs at the location.
- The `GetState`, `GetDeriv`, `GetOutput` and `GetInputFace` resolvers build locations.
- `_home_value`: returns the value at the location; the `StoreRead` method walks its chain.
- `_entry_chain` and `_resolved_type`: removed.
- Comments updated: the compiled reader's header, the `walk_steps` docstring, and the by-hand section header.

**`src/linearize.jl`**
- `_site_key(:u)`: the location.
- `_check_seedable(read, leaf_type, diags)`: the step limit is gone.
- `_seeded_tap(:x)`: site is offset + 1.
- `_seeded_tap(:u)`: pinning first, then the location, then the slot type checked against `T`.
- `_fixed_part`: new, the refusal's payload.
- `_seeded_tap(:y)`: the location at the seeded activation.
- `_seed_site!(::CellRead)`: one `scatter_cell!`.
- `_linear_index`: removed.
- The comments over `_site_key` and `_check_seedable` are rewritten.

**`src/leaves.jl`**
- `_named_parts`: a tuple's parts are spelled `[i]`.
- `leaf_names` docstring updated.

**`src/conditions.jl`**
- An `x` entry's offset comes from `_state_location`.
- `_leaf_offset` is removed: one leaf counter, not two.

**`src/sim.jl`**
- `_column`'s element type comes from the location.

**`src/diagnostics.jl`**
- `:not_indexable` text now reads "an `SArray` or a tuple".
- `:index_arity` handles a tuple (`ndims` throws on a tuple type).
- `_unseedable_clause` has the three non-pinning clauses.
- `_vector_tap_remedy` loses the "seed enters no struct" arm.
- The `TapResolution` field comment is updated.

**Tests**
- `test/imports.jl`: imports `_location`, `_walk_data`, `CellAddr`, `CellRead`, `StateRead`, `parse_leaf`, `resolve_leaf`.
- New fixtures:
  - `test/test_readers.jl`: `Detent`, `MixedLeaves`, `mixed_leaves`, `TupleSource`, `LocatedOnly`, `LocatedSource`, `located_table`.
  - `test/test_linearize.jl`: `DeepInput`, `deep_input`, `DeepConsumer`, `UnitTriple`, `TripleReader`, `FixedField`, `HeldReader`, `held_lead`, and `probe_value` methods for `DeepInput`, `UnitTriple`, `FixedField` and `UnitFV`.
- New testsets: three in readers, three in linearize.
- Flipped: the `.v` and `in[1]` tests (`test/test_linearize.jl:528` replaces the old `:466`; `:660`), and `test/test_build.jl:1201` (`"2"` becomes `"[2]"`).
- Updated: `test/test_log.jl:369` and `test/test_leaves.jl:261`.
- Added: rendering cases in `test/test_diagnostics.jl`.

## 6. Measurements

- **Seeded write**, `p06_seed_alloc.jl`, `@ballocated`/`@belapsed` at `LinearizeDual` on an `SMatrix` root input's component and on a scalar: master 0 B / 1.92 ns, prototype 0 B / 1.92 ns. The master site was `CellRead{CellAddr{SMatrix…},((1,2),)}`; the prototype site is `CellRead{CellAddr{Dual,1}}`.
- **Latency**, `p05_latency.jl` → `p05_latency.out`. Each run is a fresh process with `--startup-file=no`, 3 alternating runs per tree, through `Simulation`/`init!`, `gather(sim, …)` and `series`. The bundle is a `NamedTuple` of 32 `SVector{4}` (128 leaves). Medians, prototype against master:

| | prototype | master |
|---|---|---|
| first build (`Simulation` + `init!`) | 1.022 s | 1.033 s |
| first `gather` of `w.f20[3]` | 0.232 s | 0.179 s |
| second new address `w.f21[2]` | 0.0001 s | 0.001 s |
| new sub-value `w.f22` | 0.026 s | 0.001 s |
| first `series` of `w.f20[3]` | 0.094 s | 0.142 s |

  The extra 50 ms on the first gather comes with +2 `gather_cell` instances against +1. It is likely the first compile of the cold-path `_location`/`_leaves_before` code, paid once per process. I did not probe it, and it is not added to the precompile workload.
- **Gate wall time**: 12m01.7s against 12m46.8s.

## 7. Mutants

Patches are in `leaf_locations_probes/mutants/`. `make.py` builds them, `run_mutants.sh` applies, runs and reverts each in the copy `mutant_tree`, and the results and per-mutant logs are in `results.log` and `m*.log`. Every mutant was reverted, and the tree diffs clean against the worktree.

- **M1, place counted in walk order** (`length(before)` for every eltype), `m1_walk_order.patch`. Red: `test/test_readers.jl:259`, wrong leaf values, plus bounds errors under `--check-bounds=yes`.
- **M2, seed by rebuilding the cell through constructors**, `m2_rebuild_seed.patch`. Red:
  - `test/test_linearize.jl:528`: `DUAL_CONSTRUCTIONS` 2 == 0;
  - `:548`: 2 == 0, and D is the projected matrices quoted in section 2.

  The first version of this patch was buggy (it splatted a `Symbol`). The fixed one was rerun alone.
- **M3, scalar check dropped**, `m3_no_scalar_check.patch`. Red: `test/test_linearize.jl:569`, failures and errors (`in.c` is accepted, and its seed lands in a `Float64` slot).
- **M4, a tuple's index step refused**, `m4_tuple_refused.patch`. Red: `test/test_readers.jl:259` and `:290`, and the linearize depth test.
- **M5, duplicate key from the spelling**, `m5_key_spelling.patch`. Red: `test/test_linearize.jl:516` and `:719`; no refusal is thrown.
- **M6, a read that gathers the whole cell and steps**, `m6_whole_gather.patch`. It changes no value. Two pins hold it:
  - Honest: `test/test_readers.jl:337`. A by-hand read of a leaf of a cell type no one reads whole must compile no `gather_cell` for that type; under M6 it does.
  - Structural: `:323` and `:324` check the entry's identity.

  Its `test_log.jl:294` error is the mutant's own `_column` artifact, not a pin.

## 8. The gate

- Command: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`
- Result: PASS, 12190 of 12190. Log `leaf_locations_probes/gate_proto.log`.
- Untouched tip `e612ce53`: 12023 of 12023, run in `leaf_locations_probes/baseline_tree` (a `git archive` of the tip). Log `gate_baseline.log`.
- Delta: +167 assertions.
- The examples runner was not run. No name the examples import changed, but `leaves.jl` and `diagnostics.jl` are in the table's last row, so the coordinator may want it.

## 9. Bookkeeping for the coordinator

**`code_map.md`**
- `readers.jl`:
  - `resolve_leaf` admits a tuple's index step;
  - `_location`, `_leaves_before` and `_state_location` are added;
  - `StateRead`, `DerivRead` and `CellRead` hold a location, with no chain; `StoreRead` keeps its chain, and `walk_steps` serves `StoreRead` and conditions;
  - by hand: `_home_value` reads at the location, and `_walk_data` serves stores only;
  - `_resolved_type` and `_entry_chain` are gone.
- `linearize.jl`: the bullet "a seeded tap reaches its scalar through one index step at most…" is replaced by: a seed is one slot write at the location; any `Float64` leaf that follows the scalar; the pinning meet first, then the slot check, with `_fixed_part`'s payload; the `:duplicate_site` key is the location.
- `leaves.jl`: `leaf_names` and `unstorable_position` spell a tuple position `[i]`.
- `store.jl`: no change, though its entry could note that a sub-address is an ordinary `CellAddr`.
- `conditions.jl`: an `x` entry's offset comes from readers.jl's `_state_location`; `_leaf_offset` is gone.
- `sim.jl`: `_column` is specialized on the location.
- `diagnostics.jl`: the `:unseedable` clauses and the vector-tap remedy, as in section 5.

**New reasons, diagnostics and kinds**: none. `:unseedable` gains two payload shapes.

**New fixtures**: listed in section 5. `HeldReader`, `DeepConsumer`, `TripleReader`, `TupleSource` and `LocatedSource` are components. The gate's `build` Dual sweep passed with them (the `UnionAll` ones are skipped by design).

**§14.4**
- An index step takes an `SArray` (one index or one per dimension) or a tuple (one index).
- A `NamedTuple` takes `.name`.
- A read resolves once to a location and gathers that sub-value's leaves alone; "unrolled field loads" becomes a location.

**§14.10**
- A seeded tap reaches any `Float64` leaf that follows the scalar, at any depth, in a root input no consumer pins.
- A seed perturbs one stored component and nothing restores an invariant.
- The meet is checked before the leaf.
- The `:duplicate_site` key is the slot.

**Appendix C**: `:unseedable`'s text. Drop "one index step at most, never a `.name` step". Add "a leaf that does not follow the scalar, with the step into the part that keeps its type and the type it leaves, or the root input's type".

**What section 6 misses**
- D-433's tuple spelling in the descriptor, if the user changes it (R9).
- conditions.jl's `_leaf_offset` removal, in the code map.
- `test_log.jl`'s changed `_column` pin.
- The `fixtures.jl` `TupleOut` docstring is still accurate.
- D-276's "Diagnostics spell a matrix leaf `m[i,j]`" extends to a tuple's `[i]`.

## 10. Out of scope, and what I could not show

- **Not probed:** the cause of the 50 ms first-gather cost (likely the cold `_location` compile). Adding `_location` to the precompile workload is a possible follow-up.
- **Not tested:** a tuple index step on a discrete `s` field (R14). The code path is shared.
- **Left alone:**
  - Path segments of children held in a tuple container (`"pair/1"` in the descriptor and the structure's membership keys). These are path addresses, not leaf addresses, but they spell a tuple slot as `1`.
  - The pinning rule stays per root input.
  - A trim decision cannot target one leaf of a struct root input; it builds the whole value through the condition.
- **Descriptor tuple spelling:** unchanged pending the user (R9).
