# The table's type as a parameter: the rulings ahead of the increment

The section "Ahead of step 2" of `../roadmap_publication_garbage.md`.
They stood in that roadmap until 2026-12-20 and moved here whole when it was
pruned. The text is as it stood, and only its relative paths changed. Where
it says "this file" it means the roadmap. The increment's record is
`notes_table_type.md`, and the design content is D-537.

The user ruled on 2026-12-18 that the signal table's concrete type surfaces
as a type parameter through the hierarchy, with `Simulation` as the bridge
between the model's side and the periphery's. It landed on 2026-12-18, ahead
of step 2. The shape below was the proposal.
The prototype settled it on 2026-12-18 as D-537, and its record is
`../20261218_table_type/notes_table_type.md`. Two points differ from the
proposal, both the coordinator's rulings for the user's review. The parameter
is spelled `ST`, on `Snapshot` too. The inner constructor reads the table's
type off the model and checks nothing, so a mismatched pair cannot be built.

The question came from step 2's pool. `DataPlane` has no type parameter, so
the loop cannot reach a `Published` of a known table type through it.

- Rejected: an assertion in one helper,
  `sim.data_plane.publication::Publication{typeof(sim.model.exec.table)}`.
  It is the smallest change. But it checks at every read that an object of
  the plane agrees with an object of the model, which the constructor alone
  makes true. The pool's shape is the model's, its life is the
  simulation's, and its home is a plane that knows no type of the model.
- Rejected: the typed publication carried by `LoopHooks`. It recovers the
  type by the same assertion once an advance, and `latest(sim)` and
  `attach!` need it outside the loop.

The periphery holds things shaped by the model in four places today, and
each recovers the type its own way:

| what | how it is held | how the type comes back |
|---|---|---|
| the run's log | `Run.log`, abstract | a dynamic call to `log!` |
| a device's drain | `RosterEntry.drain::Function` | a compiled closure |
| a roster's handle | `RosterEntry.handle::Any` | an assertion in `_handle` |
| the latest snapshot | `Published.latest`, abstract | an assertion in `_stop_hit`, and none for a device |

`Simulation` took its model's type as a parameter with D-534. Before it no
part of a simulation could know the model's types.

The proposed shape:

- `Simulation{M<:Model{Float64}, S<:SignalTable}`, the model's type first.
  The user's reading of 2026-12-18 is that a simulation is qualified first
  by the model it simulates, and `Simulation{X}` keeps the meaning D-534 gave
  it. `S` repeats what `M` holds inside, as the length does in
  `SMatrix{3, 3, Float64, 9}`. The inner constructor checks once that `S` is
  the type of the model's table, and no other code builds a `Simulation`.
  - Rejected: `Simulation{S, M<:Model{Float64,<:Executor{Float64,S}}}`, where
    the bound makes the compiler refuse a mismatched pair. The bound can only
    name a parameter that stands before it, so the table's type would come
    first. A probe with stand-in types,
    `../20261217_pooled_snapshots/probes/bridge_bound.jl`, shows that Julia
    1.13.5 accepts the form, with concrete fields and a `latest` that
    infers. It was not tried on the real types or on the Julia floor.
  - `Simulation{M}` is then an abstract type, as `SMatrix{N, M, T}` is. A
    field or a container declared so boxes. None is today, and
    `../../rules/code_rules.md` takes a line on it when the item lands.
- `Published{S}`, `DataPlane{S}` and `DeviceHandle{B,G,S}` carry it. Step 2
  adds the pool and the slots to the plane under the same parameter.
- The roster stays as it is. Its handles differ by binding and read set, and
  the loop reads no handle's snapshot.
- The run's log stays behind its dynamic call, which allocates nothing.
  `RunLog{C,R}` follows from the table's type alone: `C` is the table's
  `NamedTuple` with a `Matrix{L}` for each `Vector{L}`, and `R` has the same
  keys with one value type. No field declaration can state that, so the
  log's type could surface only as a third parameter that the constructor
  alone ties to `S`. The retirement report's section 8, the table as one
  byte buffer, would leave the log no parameter at all.

What it removes: the assertion in `_stop_hit`, `_record_received!`, the
80 B of a device's gather that the audit measured, and the assertion step 2
would have added.

The prototype measured what was open here: the compile cost, the bound in
`test_precompile.jl`, the pins in `test_build.jl` and a device's gather on the
typed tree. The figures are in the record. The first run of a table type
costs 24 ms more, and nothing else grew.
