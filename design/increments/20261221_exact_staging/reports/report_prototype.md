# Exact types at staging: the prototyper's reports

Two reports by the prototyper, on 2026-12-21, written here by the coordinator.
The first came before the user's rulings on its readings, the second after the
two changes those rulings asked for. The figures and the pins are in the notes
file's record.

## The first report

The prototype is complete, and the full gate and the examples pass on the
final tree. Ruling 2 holds as worded: contention on the roster's lock
allocates nothing. The reversal on pairs that hide their value's type is built.

### State of the diff

15 files, 267 lines added and 293 removed, over `dc9a7427`. The gate, under
its exact command on Julia 1.13.5, passed with 13 823 assertions in 37 files,
and the examples with 344. `comment_check.jl` is clean on `src/`, and
`docstring_roster.jl` finds no forbidden token.

What was built:
- `_stage_findings!` has no `convert` and no `try`. It compares
  `fieldtype(typeof(write), 2)` with the declared type, the comparison
  `_typed_position` makes.
- A device's entry becomes `EntryTypeMismatch`, and the rest of the batch
  stands. The harness writer throws `ArgumentInvalid` `:type_mismatch` for the
  whole call, type before roster.
- `_staging_remedy` in `src/diagnostics.jl` writes the end of both messages, in
  three cases: a cast exists ("4::Int64 — an integer where a real is declared,
  and `stage!` never converts: write the cast, `Float64(4)`"), no `convert`
  method exists ("write a value of the declared type"), and the pair hides the
  type.
- Gone: `peek`, `pending`, `_pending_slot`, `_copy_slot!`, `PortView.slot`, the
  `::declared` assertion, `NarrowConvert`, `LockWitness` and the
  `precompile(stage_writes!, …)` line.

### Readings

1. **A pair whose type hides its value's type, refused (ruled).** The hunks the
   reversal changed: the comparison in `_stage_findings!`, the first branch of
   `_staging_remedy`, one sentence in each `stage!` docstring, the testset of
   the hidden pair and two message assertions. `probes/partition.jl` made 480
   calls through a handle, the harness writer, and the harness writer beside a
   claim: 22 clean at 0 B, 458 with a finding, none outside. The partition also
   follows from the code, since both paths make one comparison. The one gap is
   a user-defined key whose `Symbol(key)` answers differently on its second
   call. No line of `docs/`, `examples/` or the tests splats `pairs(nt)` into a
   `stage!`.
2. **The bound of 32 pairs (ruled).** Both docstrings state it, and the pin
   runs 32 pairs through a splatting wrapper on both writers. The tuple entry
   would need one method per writer, `stage!(target, writes::Tuple{Vararg{Pair}})`,
   and an unrolled `_value_offsets` that stays free past about 81 pairs, and
   the `map_input` idiom would lose its splat in the docs and §11.6. Estimated
   at 20 to 30 lines of source plus pins, not built or probed.
3. **The reason's name, `:type_mismatch` (ruled).** It matches the counter name
   of `EntryTypeMismatch`.
4. **`TableBinding` does not cast.** The binding does not know the faces'
   types, so `map_input`'s docstring says the loop builds the datum at them.
   `probes/cond.jl` found that a `Float32` axis under `deadzone = 0.1` came out
   `Float32` inside the band and `Float64` outside, so its entry would stand or
   be refused by the stick's position. `_condition` now returns `float(value)`'s
   type through one `oftype`. Rejected: always `Float64`, which refuses a
   `Float32` face.
5. **`PortView.slot` goes, `PortView.addr` stays as instructed.** With `peek`
   gone nothing in `src/` reads `addr`. Alternative: remove it too, about four
   lines and two test expressions.
6. **The device's precompiled shim rests on the workload's harness stage.**
   With the `precompile` line gone the package image still holds the device
   route's shim, likely because inference of `workload()` reaches both
   `stage!` methods; not traced. The proposed pin reads 0 with the line, 0
   without it, and 1 without the workload's `stage!` line. Recommended.

### The rest

- Measurements: see the record's table.
- User code inside a `stage!` (`probes/keys.jl`): none runs on a value.
  `Symbol(key)` runs user code for a key of the user's own type, its `print`,
  its own `Symbol` method or a string type's `iterate`, before the word is
  taken but under the roster's lock on the harness writer. Restricting keys to
  `Symbol` and `AbstractString` would not fully close it.
- `MalformedDatum` and `loop` need no docstring change. The cast for a parser
  that returns an `Int` is taught in `stage!`.
- D-498 no longer passes by timing.
- An audit logged every type mismatch across the suite before the hidden-pair
  reversal: all 10 were intended by their tests.
- Tests removed with their subject: `pending` allocating nothing, `pending`
  waiting out a stage, and the edge widget's multi-click through `peek`.
- The spec passages and log entries the prototype made false, with proposed
  wording, were listed, and the coordinator's docs commit `918627cf` carries
  them.
- Not done then: the Documenter build, the suite at `-t 1`.

## The second report

Both changes and the comment fix are in. The gate, the examples and the docs
build pass on the final tree, and the patch is `patches/prototype.patch`, 16
files, 294 lines added and 300 removed.

- **Totals.** The gate, exact command, final tree: 13 824 assertions in 37
  files. The examples: 344. The routed subset `precompile devices` after the
  changes: 341.
- **`PortView.addr` removed.** `port_views` walks `keys(handle.layout.addr)`.
  The docstring keeps `signal(snapshot, view.source...)`. In
  `test/test_devices.jl` the assembly-face tuple compares `source`, `live` and
  `incumbent`, and the fan-out check compares the two views' `source`.
- **The pin on a device's first one-pair stage.** A new testset in
  `test/test_precompile.jl`, whose script `DEVICE_STAGE_ON_WORKLOAD_MODEL`
  attaches a claiming device to the workload's model, stages one pair and
  prints the change in `stage_writes!`'s specializations, asserted "0". It has
  a process of its own: a trace run (`probes/combined.trace`) shows the
  device's `stage!` compiling for the new handle type, which the existing
  filter on traced "stage" lines would see. A helper `fresh_julia()` shares the
  launch command with `compiled_in_fresh_process`, and drops the coverage flags
  as before. The pin holds under the gate's flags, `--check-bounds=yes`
  included. The mutant `no_workload_stage` turns the new pin and the
  traced-lines pin red.
- **The comment above `_typed_position`** reads as the coordinator gave it.
- **The docs build** ran `docs/make.jl` without `deploydocs`, doctests and
  `checkdocs = :exports` included, and exited 0 with no warning. Its output
  under `docs/` was deleted.
- **Chosen differently:** `comment_check.jl` reports the new script constant at
  `test/test_precompile.jl:45`, the same false positive as line 36, left as it
  is.
