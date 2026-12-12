# The signal machinery before B and C: an audit for simplification

A top-tier agent wrote this report on 2026-12-12, on the brief in
`brief.md`. It is filed as handed back. Only the probes' location in
section 7 was changed, to `probes/`. "I" below is that agent.

Read-only audit at `3f1349e5`, 2026-12-12. Nothing in either repo or in the worktrees was changed. Baseline code is cited as `file:line` at that tip. Prototype code is cited by worktree, as `wt_combined/src/…:line`. The three patches equal their worktrees' diffs byte for byte (verified with `cmp`). Each claim is marked **[V]**, verified by a grep, a read of the cited lines or a probe I ran, or **[R]**, reasoned.

Two terms. A *leaf eltype* is the element type of one leaf of a port's value, and the signal table keeps one buffer per leaf eltype. A *bundle* is a `StoreBundle`, the named tuple of those buffers.

## 1. Summary

Ranked by what the codebase gains.

1. **One storage for the log, whole table or selection (inside B).** B stores a selection in a second kind of rows, with its own writer, reader, page builder and compiled `Reader`. Store a selection as a narrower table instead: per leaf eltype, the ranges of the live buffer the log copies. The whole table is the case of one range. One writer and one reader remain, a leaf of a logged port reads, and a new selection compiles nothing. Recommended.
2. **The terminal endpoint is `latest`, not a row (inside B).** B copies every boundary into a `last` slot so that the newest boundary is always in the log. The plane already holds that boundary as `latest`. Read the endpoint from there. The log then copies retained boundaries only, and `last`, `last_alone` and one slot go. Recommended.
3. **Type the holder of the published snapshot (inside C, or its own commit).** `Published.latest` is `Union{Nothing,Snapshot}`, untyped. A device's take-then-gather therefore dispatches dynamically and allocates. A probe measured 80 B and 61 ns per pass, against 0 B and 28 ns with the type known. Recommended. It closes one item of the roadmap's "Open after both".
4. **Two copy functions for every holder of the table (before B, after `CellStore` goes).** Five hand-written forms of "copy a table" exist across the baseline and the prototypes. With arrays held directly they are two functions. Recommended.
5. **Drop `Snapshot`'s scalar parameter (before B).** `Snapshot{T,S}` is built at one site, always with `T = Float64`. B and C add six more spellings of `Snapshot{Float64,…}`. Recommended, small.
6. **Names (a ruling before B).** The signal table's field is `store`, while the glossary's *store* is a component's `x`, `s` or `m`, and a docstring says "a snapshot carries no stores" about a struct whose field is `store`. `SnapshotLog` holds no snapshot after B. A matter of taste, but cheaper to rule before B and C add names on top.
7. **Small items**, listed in 3.7: C is built from D's part of the patch and not from `c_leased.patch`; the heartbeat needs no `NaN` code; B's four parallel page vectors; `signal`'s lookup.

I found no second leftover as plain as `CellStore`. The nearest are item 5 and the log's `last`.

## 2. The machinery today

**The table.** `Executor.store` is a `StoreBundle` (`build.jl:1440`, `store.jl:29`). It holds one `CellStore{L}`, a wrapper of a `Vector{L}`, per leaf eltype (`build.jl:1502`). A `CellAddr{P,K}` carries the port type and one offset per leaf eltype of `P` (`store.jl:11`). Every read of a cell ends in one generated function, `gather_cell(bundle, addr)` (`store.jl:46`), and every write in `scatter_cell!` (`store.jl:59`) [V].

**Publication.** `publish!` (`sim.jl:2835`) copies the table with `capture_stores` (`store.jl:164`), builds the status vector (`_status`, `sim.jl:2875`) and a `Snapshot{T,S}` (`dataplane.jl:596`), and stores it in `Published.latest` (`dataplane.jl:695`). The log then retains the same object (`log!`, `dataplane.jl:758`).

**How a value reaches each reader.**

- *Live table, stopped simulation.* `signal(model, path, name)` resolves an address with `signal_addr` (`readers.jl:1209`) and calls `gather_cell` (`model.jl:1081`). `gather(model, selector)` resolves through `_resolve_entries` (`readers.jl:772`) and reads each entry with `_home_value` (`readers.jl:1150`). A service compiles a `Reader` and runs `gather_reads(reader, exec)` (`readers.jl:697`).
- *A snapshot by hand.* `signal(snapshot, …)` and `gather(snapshot, …)` do the same over `snapshot.store` (`dataplane.jl:641`, `:674`). They use the snapshot's `store` and `build` and nothing else [V].
- *A device.* `latest(handle)` loads the holder (`devices.jl:288`). `gather(handle, snapshot)` runs the reader compiled at attach (`devices.jl:370`, `dataplane.jl:683`). `peek` calls `gather_cell` at a view's address (`devices.jl:577`).
- *The loop.* `_stop_hit` scans the `StopFlag` buffer of the latest snapshot directly (`sim.jl:585`).
- *The log.* `logged` collects the retained snapshots (`sim.jl:2930`). `series` compiles the read set for a table source and loops `_read(entry, snapshot.store)` per column (`sim.jl:3008`, `:3031`).
- *A checkpoint.* `checkpoint` copies the table into `ModelState.table` with `capture_stores` (`model.jl:1383`). `_restore_state!` copies it back with a hand-written `foreach` of `copyto!` (`checkpoint.jl:121`). A trace's header holds one such state.

So the read side is already one mechanism at the bottom. The variety is above it: two resolvers and four ways to iterate. Section 4 says why I would leave those.

**After B and C, as prototyped (D).** `publish!` picks a pooled record no reader names (`free_snapshot!`, `wt_combined/src/dataplane.jl:762`), copies into it with `capture_stores!` (`wt_combined/src/store.jl:170`), fills its status vector in place, and stores `latest` (`wt_combined/src/sim.jl:2859`). `log!` then copies the record's table and status into a slot of a page (`wt_combined/src/dataplane.jl:966`). A device takes through its hazard slot, the atomic cell that names the snapshot it holds (`hold_latest!`, `:747`). `latest(sim)` returns an owned copy cached on the record's `copied` field (`wt_combined/src/sim.jl:2947`). `logged` rebuilds a snapshot per retained row (`_rebuild_snapshot`, `wt_combined/src/dataplane.jl:1158`). `series` reads in place at a shifted address (`_row_addr`, `:1194`) or, for a selection, out of typed vectors (`wt_combined/src/sim.jl:3130`).

The holders of a copy of the table become five: a pooled record, an owned snapshot, a log page, `ModelState.table`, and a rebuilt snapshot.

## 3. Proposals

### 3.1 One storage for the log, whole table or selection

**What it is.** B has two kinds of rows. `TableRows` holds, per page, a bundle of the run's type with long buffers, beside the status. `SelectedRows` holds a compiled `Reader` and, per page, one typed vector per labeled entry, and no status (`wt_combined/src/dataplane.jl:823`, `:837`) [V].

**Evidence.** Each kind has its own method of `_row_bytes` (`:918`, `:921`), `_add_page!` (`:931`, `:938`), `_writers_width` (`:999`, `:1001`), `_write_row!` (`:1081`, `:1146`), `_column` (`wt_combined/src/sim.jl:3118`, `:3130`), `_logged` (`:2997`, `:3000`) and `_log_line`. The selection adds `_store_values!`, `_selected_column`, `_assert_logged` and `_labels` [V]. Three consequences follow from the selection's form:

- A leaf of a logged port is refused. `q[1]` is not the cell `q` (B's report, section 3) [V].
- A new label set compiles at the door, because the reader's labels sit in the log's type. On `wt_flat_log`, `init!` with `log = reads(a = …)` took 123 ms the first time and 0.1 ms the second. The same cell under the label `b` took 53 ms again (probe `selection_compile.jl`) [V].
- Whether a selected log keeps status is an open ruling only because the selection has no place for it.

**What changes.** The log keeps, per leaf eltype, a sorted list of *runs*. A run is a contiguous range of that eltype's live buffer. The whole table is one run per eltype. A selection is the ranges its entries' leaves occupy, merged where they touch. A boundary's write is one `copyto!` per run into a column of that eltype's matrix. A read translates the model's address into the log's narrower table, then goes through `gather_cell` on column views, as the roadmap already settled for the whole table.

```julia
# before: two storages, and a reader in the log's type
struct TableRows{S};      pages::Vector{S}; status; writers; rosters; noisy end
struct SelectedRows{R,C}; reader::R; pages::Vector{C} end

# after: one, whatever was selected
struct LoggedCells{RN,PG}
    runs::RN             # per leaf eltype: Vector{UnitRange{Int}} of the live buffer
    pages::Vector{PG}    # per leaf eltype: Matrix{L}, kept cells × boundaries
    # the status pages, as B has them
end
# log = true            → runs = (Float64 = [1:10240], …)
# log = reads(q = …)    → runs = (Float64 = [4:5, 9:9], …)
```

The probe `subtable_log.jl` built this on the baseline tree, on a model whose ports mix `Int`, `Float64` and `Bool` leaves. Whole table and selection used the same writer and the same reader. Every column equalled the one read from the snapshots. A leaf of a selected port read correctly. A cell outside the selection was detected as not logged. The write allocated 0 B. A column read through views allocated nothing beyond its vector, the mixed-leaf port included. On the whole table the translation is the identity [V]. This also runs the two checks the roadmap's note lists as not run: a view read without `CellStore`, and a port of mixed leaves.

**The variant from the discussion.** A sorted list of table positions per eltype with an indexed copy is this same design, and the probe covers it. I would keep ranges over positions. The whole table is then one range and one `copyto!`, where a list holds 10 240 indices and copies leaf by leaf. A range also translates an address by one containment test.

**What it buys.** One mechanism where B has two. The ruling "exact cells or also leaves of a logged port" is answered by construction. The ruling on status under a selection becomes a choice and not a consequence. The log's type depends on the model's leaf eltypes alone, so a selection compiles nothing [R]. About 60 lines of the prototype's selection code go, and about 35 come for the runs and the translation [R].

**Scope.** `dataplane.jl`'s log section and `series`, `_column` and `_assert_logged` in `sim.jl`. It replaces prototype code, and no baseline code beyond what B already replaces.

**Risk.** A selection of many scattered scalars makes many short runs. The write is then a loop of short `copyto!` calls where B runs an unrolled typed gather. Measure the publication cost for a selection of a few hundred scattered cells. Reference-typed cells copy as pointers, as in B's whole table. Not probed: more than 32 leaf eltypes.

**Spec and log.** Inside B's ruling on `log` taking a read set. §11.2's mechanism is not normative. The new entry that revises D-023 and D-137 would record "a second storage for a selection" as rejected. Needs the user's ruling, as part of B's.

**When.** Inside B.

### 3.2 The terminal endpoint is `latest`, not a row

**What it is.** §11.2 keeps the run's terminal snapshot whatever the stride (D-368). The baseline does it with `snapshot_log.last = snapshot` at every publication (`dataplane.jl:771`). That is one pointer store, and it stores the object `latest` already names: `publish!` is the only writer of `Published.latest` and calls `log!` right behind the store (`sim.jl:2843`-`2846`) [V]. So `last` has always been a second reference to `latest`.

B kept the field and made it a row. Every boundary is now copied into `last`'s slot, retained or not (`wt_combined/src/dataplane.jl:975`-`984`; B's report: "every boundary is copied once, into `last`'s slot") [V]. With `log_every = 10`, nine of ten table copies serve only `last`. After `k` thinning generations the share is `1 − 2^-k`. B measured the copy at 2.4 to 5 µs per publication at 10 240 cells.

**What changes.** The log keeps `first` and the middle. `logged` and `series` take the terminal boundary from `latest(sim)` when its ordinal is newer than the newest retained row's.

```julia
# before (B): every boundary pays a copy
_write_row!(snapshot_log, slot, snapshot)            # always
snapshot_log.last = slot;  snapshot_log.last_alone = !retained

# after: only a retained boundary is copied
retained || return nothing
_write_row!(snapshot_log, _claim_slot!(snapshot_log, snapshot), snapshot)

# and on the read side
slots = _retained_slots(snapshot_log)                # first, then the middle
newest = latest(sim)                                 # joins as the last element
```

**What it buys.** `last`, `last_alone`, the push of a superseded `last` onto the free list and one reserved slot go. Non-retained boundaries cost the log nothing. `logged(sim)[end] === latest(sim)` holds again, so the two identity assertions B rewrote keep their form, `test_log.jl`'s first testset and `test_lifecycle.jl:564` [R]. The terminal status is `latest(sim).status`, read with no decoding. That is what B's report already tells the user of a selected log.

**Risk.** It rests on one invariant: when the log has a first row, `latest` is the newest boundary of the same run. `sim.run` is assigned at one site (`sim.jl:702`) and `Published.latest` is written at one (`sim.jl:2843`) [V]. A door that throws between the two leaves a new empty log beside an old `latest`. The read handles it by taking `latest` only when a first row exists [R]. Test a door that fails before boundary zero, and a `replay!` that joins a trajectory in progress. Under C, `latest(sim)` is the cached owned copy, so the endpoint costs one table copy per call of `logged`, as D's rebuilt row does.

**Spec and log.** D-368's "retained unconditionally" holds, since the plane retains it. §11.2's "two extra references" becomes one row and the plane's reference. No ruling beyond B's.

**When.** Inside B. It does not need C: in B alone the plane holds the newest snapshot until the next publication.

### 3.3 Type the holder of the published snapshot

**What it is.** `Published` is `mutable struct Published; @atomic latest::Union{Nothing,Snapshot}; end` (`dataplane.jl:695`). `Snapshot` there is abstract. The run's snapshot type is concrete and fixed per model (D-241), but no holder says so. Every reader that needs the type recovers it by hand.

**Evidence.**

- A device's loop does `s = latest(handle); out = gather(handle, s)`. `latest(handle)` infers as `Union{Nothing,Snapshot}`, so the gather dispatches dynamically and boxes its result. Probe `device_gather_box.jl`, two `Float64` reads: 80 B and 61 ns per pass. With the snapshot's type asserted: 0 B and 28 ns [V]. The box grows with the read set. `test_readers.jl:668` pins 0 B only because the test passes a snapshot of known type across a function barrier [V].
- The loop asserts the type at `sim.jl:588`. `logged` rebuilds it at `sim.jl:2933`. `log!` takes it as an argument (`dataplane.jl:759`) [V].
- C adds two untyped fields beside it, `HazardSlot.held` and `DataPlane.pool::Vector{<:Snapshot}`, and one more assertion in `publish!` (`wt_combined/src/dataplane.jl:731`, `wt_combined/src/roster.jl:338`, `wt_combined/src/sim.jl:2863`) [V].

The roadmap lists "the boxing of a device's gather" under "Open after both". The report on tuple walks found the earlier half of it, the abstract `gatherer` field, which is since fixed (`20261002_tuple_walks/report.md`, section 5.1).

**What changes.**

```julia
# before
mutable struct Published;  @atomic latest::Union{Nothing,Snapshot}; end
mutable struct DeviceHandle{B,G}   … const published::Published … end

# after
mutable struct Published{P<:Snapshot};  @atomic latest::Union{Nothing,P}; end
mutable struct HazardSlot{P<:Snapshot}; @atomic held::Union{Nothing,P};   end   # C
mutable struct DeviceHandle{B,G,P} … const published::Published{P} … end
```

`DataPlane` can stay unparameterized, with one assertion on the loop's side in `publish!`, where C already asserts the pool's type.

**What it buys.** A device loop that takes and gathers allocates nothing of the framework's. The assertions at `_stop_hit` and in `logged` go.

**Scope.** `Published`, `DeviceHandle`, `attach!`, `publish!`, and under C `HazardSlot` and the pool: about 25 lines.

**Risk.** A handle's type gains the model's snapshot type, so a device's `loop` compiles once per pair of binding and model table type. The table type depends on the model's set of leaf eltypes, and not on the roster, which is what D-241 refused. Measure the compile cost of an attach, and check `test_build.jl`'s specialization pins and `test_precompile.jl`'s bound. No log entry records why the holder is untyped. `git log -S` puts it at increment 9 (`bccd9a56`) [V].

**Spec and log.** None names these types. No ruling, but a code change to propose.

**When.** Inside C, which rewrites every line involved. It can also land alone before B.

### 3.4 Two copy functions for every holder of the table

**What it is.** "Copy a table" is written five ways [V]:

| site | form |
|---|---|
| `capture_stores`, `store.jl:164` | fresh vectors, unrolled |
| `capture_stores!`, `wt_combined/src/store.jl:170` | `copyto!` per eltype, both bundles of one type |
| `_restore_state!`, `checkpoint.jl:121` | `foreach` of `copyto!` over `values(….stores)` |
| `_copy_row!` and `_copy_cells!`, `wt_combined/src/dataplane.jl:1087` | `copyto!` at a hand-computed offset |
| `_row_stores` and `_row_cells`, `wt_combined/src/dataplane.jl:1168` | a slice out of the flat page |

**What changes.** Once `CellStore` is gone and a bundle holds its arrays directly, a `Vector` or a column view, two functions cover every holder:

```julia
capture_stores(bundle)          # fresh Vectors; `copy` of a view is a Vector
capture_stores!(dest, source)   # `copyto!` per eltype; either side Vectors or views

capture_stores!(record.store, exec.store)        # C: publication
capture_stores!(exec.store, model_state.table)   # restore, replacing the foreach
capture_stores(column_bundle(page, c))           # B: `logged`'s rebuilt snapshot
capture_stores(snapshot.store)                   # `copy(snapshot)`, checkpoint
```

Under 3.1 the log's write is its own loop over runs. Without 3.1 it is `capture_stores!(column_bundle(page, c), snapshot.store)`.

**What it buys.** One rule to state: every holder of a table holds a bundle, and a table moves between two holders by one of two functions. B's two row copiers and the restore's loop go.

**Scope.** `store.jl` and one line in `checkpoint.jl`: about 10 lines. `capture_stores!` must accept two bundles with the same keys and different array types.

**Risk.** Low. The walk over 33 eltypes stays a generated unroll (`test_store.jl:228`).

**When.** `capture_stores!` and the restore site can land with or right after the `CellStore` commit. The log's sites land inside B.

### 3.5 Drop `Snapshot`'s scalar parameter

**What it is.** `Snapshot{T,S}` carries `t::T`. A snapshot is built at one site, `publish!` (`sim.jl:2839`), from a `Simulation`, whose model is `Model{Float64}` (`sim.jl:286`). So `T` is always `Float64` [V: a grep for `Snapshot(` and `Snapshot{` over `src`, `test`, `ext`, `examples` and `docs/src` finds no other construction].

**Evidence.** `T` is read at four methods (`dataplane.jl:641`, `:674`, `:676`, `:683`), each to pass it on. The baseline spells `Snapshot{Float64,typeof(…)}` twice (`sim.jl:588`, `:2933`). D spells it six times, and `free_snapshot!` writes `P(0.0, …)`, which already assumes `Float64` (`wt_combined/src/dataplane.jl:769`). B's `LogStamp` and `Series` hold `t::Float64` [V].

**What changes.** `struct Snapshot{S<:StoreBundle}; t::Float64; …`. `signal` and `gather` on a snapshot pass `Float64`. `gather_reads(reader::Reader{Float64,L}, snapshot)`.

**What it buys.** One parameter fewer in every spelling B and C add. A reader compiled at another scalar still meets a `MethodError` on a snapshot, as today [R].

**Scope.** `dataplane.jl`, `sim.jl`: about 8 lines. **Risk.** Low. **Spec and log.** Neither names the type's parameters [V]. **When.** Before B, its own commit.

### 3.6 Names

Each is a matter of taste. The reason to rule now is that B and C add names built on them.

- **`store` for the signal table.** The glossary's *store* is "the framework-owned home of one of a component's state letters", and "a store is never a cell" (`spec.md:17416`). In `src/` the table is `Executor.store`, `Snapshot.store`, `StoreBundle`, `capture_stores`. The readers use *store* in the glossary's sense in the same file: `StoreRead`, `StoreSelector`, `_stores(exec, K)`. The docstring of `gather(snapshot, …)` says "a snapshot carries no stores" (`dataplane.jl:664`) of a struct whose field is `store` (`dataplane.jl:600`). `ModelState` already calls it `table` (`checkpoint.jl:78`), and the resolver's source is `:table` [V]. A rename to `table`, with `capture_table` and a type named for the table, touches 35 field reads in `src/` and about 37 in `test/`, plus the executor's locals, which the naming rules tie to the code generators [V for the counts]. It is wide and reaches out of this audit's scope. If it is wanted, it costs least before B.
- **`SnapshotLog`.** After B it holds no snapshot, by its own docstring (`wt_combined/src/dataplane.jl:849`). The name and the local `snapshot_log` appear 155 times in D's `src/` [V]. The rows-to-columns renaming is already settled and rewrites the same lines, so a new name is free if chosen with it.
- **`_check_recording`.** In B it returns the compiled selection, and the doors rebind `log` to it (`wt_combined/src/sim.jl:673`). The name says it checks.

### 3.7 Small items

- **Build C from D's part, not from `c_leased.patch`.** `c_leased.patch` carries `_logged_copy!`, owned copies of `first` and of the middle, `log!` moved ahead of the store, and its own `logged` (patch lines 212-245) [V]. D dropped all of it once the log was B's (D's report, decision 1). With B landed first, that code has no reader. D's patch also carries A, behind a switch. The increment's source is D's diff less A.
- **The heartbeat needs no `NaN` code.** B stores `heartbeat` as a `Float64` with `NaN` for none (`wt_combined/src/dataplane.jl:1110`, `:1186`). A struct with a `Union{Nothing,Float64}` field is stored inline and free of pointers in an array, at the same 128 bytes (probe `status_rows.jl`) [V]. `task_state::Union{Nothing,Symbol}` does hold a pointer, so its code stays.
- **Four parallel page vectors.** B indexes `stamps`, `rows.pages`, `rows.status` and `rows.writers` by the same pair, through five calls of `_page_column` and 19 indexing lines [V]. One page struct holding the four, with the matrices already settled, gives one vector and one place that adds a page. Taste.
- **`signal`'s lookup.** `signal_addr` lists and sorts every name at the path before it looks the name up (`readers.jl:1211`). The list serves only the refusal. A probe measured 1.0 µs per `signal` at 100 cells and 7.9 µs at 1000, against under 0.1 µs for the dictionary lookup and the gather [V]. Looking up first is two lines. Low value, since `signal` is a read by hand.

## 4. Examined and left alone

- **`StoreBundle`.** A one-field wrapper, but six signatures dispatch on it, and it is what tells the table from any named tuple (`store.jl:46`, `:59`, `:164`, `readers.jl:673`, `:1158`, `dataplane.jl:596`) [V].
- **`CellRead{A}`.** A one-field wrapper of an address. It is the fourth member of a family with `StateRead`, `DerivRead` and `StoreRead`, and linearization dispatches a seed site on `Int` against `CellRead` (`linearize.jl:612`-`623`) [V].
- **Two resolvers, `signal_addr` and `_resolve_entries`.** D-488 keeps the value read apart: `signal` matches a name exactly, reads outputs, faces and root inputs alike, and "mirrors no selector". They share `_face_producer`.
- **The compiled `Reader` beside the read by hand.** D-488: a reader pays a compile per label set, which one evaluation never earns back.
- **`_home_value` beside `_read`.** Three of its four methods repeat `_read` (`readers.jl:1150`, `:1157`, `:1158`). The fourth differs for a reason: it walks a store's chain as data where `_read` compiles `walk_steps` per chain. A fallback `_home_value(entry, holder) = _read(entry, holder)` would save three lines. Taste.
- **`WriterStatus` beside B's `WriterRow`.** `WriterStatus` holds a `String`, a `Vector` and a `Symbol`, so an array of them holds pointers the collector traces (probe `status_rows.jl`) [V]. A row free of pointers needs a second type. Making the published record that type would change a documented API.
- **`Published` beside `HazardSlot`.** Two atomic cells of one shape and two roles. Merging saves four lines and loses the names.
- **C's `pooled`, `copied`, `inspected`, `inspection` and `_published`.** Each has a reader [V]. I tried to move `copied` to the plane. It needs a key that is unique per publication across runs, which nothing holds, so the record is its simplest home [R]. `pooled` exists for the lease check alone (`wt_combined/src/devices.jl:296`), and stands or falls with that ruling.
- **`_stop_hit`'s direct scan.** It bypasses addresses, on the layout's promise that the `StopFlag` buffer is the requesters in order. It could read the live table and drop its assertion, since it runs right after `publish!` on the loop's task [R]. Reading the snapshot states the guarantee that what stopped the run is in the final snapshot. Left.
- **`Snapshot.build`.** D-489.
- **`PortView.addr::CellAddr`, abstract.** A table of views over cells of every type, so `peek` returns `Any` by nature.
- **`ModelState.table::StoreBundle`, abstract.** Restore and checkpoint are cold.
- **The two families of leaf builders in `leaves.jl`.** `_reconstruct_expr` and `_flatten_expr` index one buffer with one running base. The `_m` pair indexes a buffer per eltype. They are one recursion with two maps from a leaf to its slot. The flat pair is not the `K = 1` case when a value mixes eltypes in one buffer, as `build.jl:158` does. A merge saves about 15 lines and emits the same code. Taste.
- **B's thinning by slot numbers.** Tested against an independent model of §11.2's sketch.

Out of scope, one line each: `store.jl` holds the `Clock` and the grid arithmetic in 90 of its 254 lines. `Writer.types` repeats what `Writer.addrs`' type parameters hold (`dataplane.jl:380`, `:390`). `gather(snapshot, selector)` by hand grows with the table, 4.5 µs at 100 cells and 15.9 µs at 1000 (probe `signal_lookup.jl`).

## 5. A suggested order of work

Against the roadmap's steps.

- **Before step 1.**
  1. Remove `CellStore` (settled).
  2. `capture_stores!` and the restore site (3.4). Small, same files.
  3. Drop `Snapshot`'s `T` (3.5). Small.
  4. Rule on the names (3.6), so that B's increment writes the chosen ones once.
- **Step 1, B.** Add to the rulings: one storage through runs (3.1), which answers the leaf question, and the terminal endpoint from `latest` (3.2). Build with matrix pages and column views as settled, one page struct, and the heartbeat as a union (3.7). The open rulings on memory, on `logged` and on the warning are untouched by any of this. One fact that bears on the `logged` ruling: `signal` and `gather` on a snapshot use its `store` and `build` alone [V], so a row read in place as a bundle of column views needs no new read code.
- **Step 2, C.** Build from D's diff less A (3.7). Type the holder and the hazard slot in the same increment (3.3). That retires the roadmap's open item on the boxing of a device's gather.
- **Step 3.** Unchanged.

## 6. Not checked

- The full gate, any test file run, and the prototypes' tests beyond what their reports state.
- The compile cost of 3.3 per attach, and its effect on the specialization pins.
- 3.1 with reference-typed cells, with more than 32 leaf eltypes, and its publication cost for a wide scattered selection.
- 3.2 across a `replay!` that joins a trajectory, and across a door that fails. The invariant is reasoned from two single-writer sites.
- `wt_leased`'s tree beyond its patch. A's code. The executor's own use of the table. The inspector repo. `docs/`.
- The spec's §11.8, §12.3 and §14.4 in full, and D-137's body. I read §9.8 and §11.2 whole, and D-023, D-162, D-241, D-368's position, D-406's position, D-407, D-488 and D-489.
- I stopped reading at about 360k tokens of context, as the brief asks.

## 7. Probes

All in `probes/` beside this report, run with `julia --startup-file=no --project=<tree>`.

- `subtable_log.jl`, baseline. One storage of runs and matrices for the whole table and for a selection, on ports of mixed leaf eltypes, read through column views with no `CellStore`. Every column equal to the snapshots'. A leaf of a selected port reads. Write 0 B. Column read 0 B beyond its vector.
- `selection_compile.jl`, on `wt_flat_log`. A selected log's door: 123 ms first, 0.1 ms repeated, 53 ms for the same cell under a new label, 99 ms and 53 ms for two cells and their relabeling.
- `device_gather_box.jl`, baseline. A device's take-then-gather: 80 B and 61 ns per pass through the untyped holder, 0 B and 28 ns with the snapshot's type asserted. `latest(handle)` infers as `Union{Nothing,Snapshot}`.
- `status_rows.jl`, baseline. `WriterStatus` is 264 bytes and holds pointers. B's `WriterRow` is 128 bytes. The same row with `heartbeat::Union{Nothing,Float64}` is 128 bytes, inline and free of pointers. With `task_state::Union{Nothing,Symbol}` it holds a pointer.
- `signal_lookup.jl`, baseline. `signal(snapshot, path)`: 1.0 µs at 100 cells, 7.9 µs at 1000, 144 B. `gather(snapshot, selector)`: 4.5 and 15.9 µs. Dictionary lookup and `gather_cell`: under the timer's resolution.
