# Notes: an address resolves to a location

The record of the analysis and the proposal that precede this increment's
prototype. The session `signal-types-handover` drafted it on 2026-12-04,
out of the readings round of
`../20261203_no_constructors/notes_no_constructors.md`, whose section 12
holds the rulings this record leans on. No prototype exists and no probe
ran for this increment. The code was read at `da0b68cb`, and the line
numbers below are that tip's. This increment follows that one and starts
from its landed code.

## 1. What the discussion found

**Where a signal lives.** Each activation's `Layout` (`src/build.jl:354`)
keeps one address per signal, a `CellAddr{P,K}` (`src/store.jl:11`). It
holds the signal's type `P` and `K` base offsets, one per leaf type that
`P` contains. The table holds leaves alone, one buffer per leaf type. The
slot of a leaf is recorded nowhere. It follows from `P` by the walk: the
builders `_mreconstruct_expr` and `_mflatten_expr` (`src/leaves.jl:182`,
`:199`) keep one running count per leaf type and index each leaf as
`buffer<k>[offsets[k] + n]`.

**How a read works.** A selector resolves to a `CellRead{A,C}`, the
cell's address with the step chain `C` in its type. Reading it gathers
the whole cell and steps into the value (`src/readers.jl:667`):

```julia
_read(entry::CellRead{A,C}, store) = walk_steps(gather_cell(store, entry.addr), Val(C))
```

For a `Pose{T}` of an `SVector{3,T}` and an `SVector{4,T}`,
`get_output("kin", "pose.q[2]")` reads seven slots, rebuilds three
values, and keeps one leaf. On master the rebuild calls each type's
constructor. The state reads have the same shape on the flat state
buffer. A logged snapshot is read the same way (`src/sim.jl:3029`).

**How a seed works.** Linearization seeds one scalar at a time
(`src/linearize.jl:606` to `:614`). A state's site is an index, and the
seed is `exec.xbuf[site] = seed`. A scalar root input is scattered whole.
A component of a root input goes the long way:

```julia
cell = gather_cell(exec.store, site.addr)
scatter_cell!(exec.store, site.addr, Base.setindex(cell, seed, k))
```

`Base.setindex` is StaticArrays' non-mutating form, whose body is
`typeof(a)(tuple(...))`. For an `SArray` that is StaticArrays' own
constructor. For a `FieldVector` it is the author's. The other
increment's probe `s01_read_effects` measured the result on a normalizing
`FieldVector` at `(0.6, 0.8, 0)` with `in[1]` and `in[2]` seeded:
`D = [0.4096 −0.48; −0.3072 0.36; 0 0]`, where an `SVector` gives the
identity. The first seed is projected, the second seed overwrites a
partial the first produced, and the constructor projects again. The
matrix is neither the identity nor `I − ppᵀ`, and it depends on the
seeds' order.

**Every other writer writes a whole value.** A stage's outputs, a staged
root input, an authored condition, the build's probe values, the lift of
the operating point and a scalar seed all scatter a complete value, one
store per leaf. A port is atomic (D-036), so a stage never has a part to
write. The component seed is the one writer of a part.

**Three gaps in how a leaf is addressed.**

- *The index step is wider than the spec.* §14.4 says "An index step
  needs an `SArray`", and `resolve_leaf` (`src/readers.jl:502`) admits
  any `StaticArray`. That is how a `FieldVector` came to be seeded. The
  other increment conforms the code and makes every static array but an
  `SArray` a struct.
- *A tuple's element has no address.* An index step is refused on a
  tuple as `:not_indexable`, and a `.name` step needs a field named by a
  symbol, which a tuple has none of. The naming walk spells the element
  `q.2`, which no selector accepts. A tuple can be read whole and no
  further.
- *A seeded tap takes one index step and no `.name` step* (D-424,
  `_check_seedable`, `src/linearize.jl:517`). D-424 gives one reason: "A
  seed is a `Float64` direction written into a whole cell or one `SArray`
  component, and there is no lens into a struct's fields". The entry says
  of itself that it records the limits as the code states them and
  decides nothing new.

**A struct root input could not be linearized at all.** The operating
point was lifted through `convert`, which a plain parametric struct has
no method for, so it failed as `:unconvertible`. The other increment's
ruling on the lift cures it, and a seed inside a struct needs that.

## 2. The proposal

**The principle.** The build fixes each cell's address, and the cell's
type fixes the slot of each of its leaves. So an address, a cell with a
step chain, resolves once to a location in the table. A read and a seed
both go through that location.

**One location function.** From the cell's type and the chain it gives
the leaf's place in walk order, then the buffer of the leaf's type and
the leaf's rank among the leaves of that type. For `Pose{T}` and the
chain `(:q, (2,))`: the step `:q` skips the three leaves of `r`, the step
`(2,)` adds two, and the leaf is the fifth. A sketch, not built:

```julia
p = flat_position(P, chain)                  # the leaf's place in walk order
L = leaf_types(P)[p]                         # its type
n = count(==(L), leaf_types(P)[1:p])         # its rank among the leaves of that type
buffer_of(L)[addr.offsets[j] + n]            # j: the index of L among the cell's leaf types
```

The generated gather keeps this same count as it emits each load.

**A direct seed.** One store into one slot. The site is plain data, a
buffer and a slot, as a state's site is an index. No value of the cell's
type is built, so no constructor runs, StaticArrays' or an author's.

**A direct read.** A chain that ends on a scalar is one load. A chain
that ends on a sub-value gathers that sub-value alone: the gather's
builder takes its running counts as an argument, so it is started at the
leaves that come before the sub-value and given the sub-value's type. A
state read takes the same form on the flat buffer. The seed's read of a
site's value is the scalar case.

**What takes a seed.** Any `Float64` leaf that follows the scalar, at any
depth, in a root input that no consumer pins. The check reads the leaf's
own type at the activation, so a field fixed at `Float64` inside a
parametric struct is refused. D-424's limit goes with the reason it
gave.

**The step grammar.** An index step for an `SArray` and a tuple, a
`.name` step for a struct and a `NamedTuple`, no step into an opaque
leaf. A tuple takes one index, and the step resolves to the type at that
position.

**One tested property.** Every leaf the walk lays out has exactly one
address, and every name the framework prints resolves as a selector. A
test takes each name `leaf_names` prints for every fixture type, parses
it and resolves it.

**What it leaves alone.** Whole-value writes. A discrete store, which is
a `NamedTuple` held by reference and not slots in a table, so its reads
still step into a value, and `walk_steps` stays for them and for the
authored conditions. The pinning rule, which stays per root input.

**What the spec says of a seed.** It perturbs one stored component, and
nothing restores an invariant. The matrix is the derivative with respect
to that component.

## 3. What is settled

- **This is an increment of its own**, the user's ruling of 2026-12-04,
  recorded in section 12 of the other increment's notes. That one leaves
  the seed site alone, which is safe once only an `SArray` takes an index
  step. This one moves reads and seeds to the location together.
- **The reason for the direct read is symmetry with the write**, in the
  user's words. A direct seed beside a gather-and-step read would be two
  mechanisms for one question, where a leaf of a cell lives.

The user raised each point of section 2 in the discussion, and none is
ruled by name. The prototype's readings round rules them.

## 4. How the other increment relates

What it gives this one:

- *The store rebuilds with `new`.* A rebuild is then inert, so a direct
  read returns what the gather-and-step read returns. On master the
  direct read would skip the constructors on the way and change results.
- *The walk has no array arm.* One layout rule covers every type, so one
  location function does.
- *A function type is one opaque leaf*, which fixes where a chain stops.
- *The `Char` refusal.* Every slot holds a real, an enum or an opaque
  leaf.
- *Every static array but an `SArray` is a struct*, in names, selectors
  and the descriptor. That is one address per leaf for those types.
- *A value enters at `Float64` and the store lifts it.* A struct root
  input is then linearizable.

What is independent of it: the strict chain, `MissingProbeValue`, the
framed `zero`, and the removal of the static-array clause of
`_stored_mutable`.

What this one supersedes. Nothing built there is reverted, and three
interim states end:

- *The seed site.* It stays `Base.setindex` there and becomes a slot
  write here.
- *A `FieldVector` root input with no component taps.* They come back
  here, by field.
- *D-424's limit*, which stands there.

The leaf-wise seed through the walk, R9 of that increment's first report,
was never built, and the slot write replaces the idea. One test of D-506
taps `in[1]` on a pinned `FieldVector` to show that the refusal names the
consumer. It needs another form there and can return to a `FieldVector`
here.

## 5. What the prototype's readings will meet

None of these is ruled or probed.

- Whether trim seeds its decisions through the same site.
- The `x` list and the state reads under the same rule. A state holds no
  struct (§7.1), so no change of behavior is expected.
- The first-call latency of a nested read on a wide bundle, direct
  against rebuilt, and the first build of a fresh process.
- The key of `:duplicate_site`. With one address per leaf the spelling
  and the slot agree, and the slot is the simpler key.
- The refusal of a leaf that does not follow the scalar, its reason and
  its message.
- Where the walk refusals' `_walked_type` call and the refusal that names
  the pinning consumer sit once a tap resolves to a slot.
- How the descriptor describes a tuple.
- Whether a `FieldVector` keeps one spelling, by field, as the proposal
  has it.
- The allocation testsets on the reads a device's binding runs.
- The lift at a condition's root-input entry, which the other increment
  left as on master by its ruling C1. Under `about` and in trim a
  constant plain parametric struct root input is `:unconvertible` at the
  activation, so no leaf of it can take a seed there. Trim resolves its
  decisions at the activation's scalar, and its lift on every iteration
  must allocate nothing. Section 13 of that record has the two readings.

## 6. What the docs owe

- A log entry that supersedes D-424's limit. Its rejected alternatives:
  the read left as gather-and-step beside a direct seed, the seed as a
  rebuild through the walk, `Base.setindex` kept for a constructor that
  is inert, an index spelling kept for a `FieldVector` beside its fields,
  and a lens that rebuilds through constructors.
- §14.4 for a tuple's index step, §14.10 for the seeded tap and for what
  a seed means on a type with an invariant, and Appendix C's
  `:unseedable`.
- `code_map.md`'s entries for `readers.jl`, `linearize.jl`, `store.jl`
  and `leaves.jl`, with the code.
- The bullet of `../../pending.md`'s work order.

## 7. Out of scope

- Pinning leaf by leaf. One pinning consumer freezes the whole root
  input, as now.
- A discrete store laid out as slots.
- A stage that writes a part of a port, and a `stage!` of one leaf.

## 8. The probes

None ran for this increment. The measurements section 1 cites are the
other increment's: `s01_read_effects` for the seed, `s09_names` for the
names against the selectors, and `s10_constructor_sites` for the lift.
That increment's record gives their paths.

## 9. What the condition-entry increment changes, 2026-12-04

The session `signal-types-review` took the user's review of C1 and C7
and opened `../20261204_condition_entry/notes_condition_entry.md`. Its
record holds the rule and its rulings U1 to U7. Nothing section 3 settles
changes. Four passages above are now out of date, and this section
stands in for them.

- **The order.** This increment follows the condition-entry increment as
  well as the no-constructors one (U7). Its seed at any depth of a root
  input under `about` needs that entry to admit a constant struct.
- **Section 4's bullet "A value enters at `Float64` and the store lifts
  it"** held at the default operating point alone. D-507 lifts the
  checkpoint's value there. At a condition's entry a trim decision is a
  `Dual`, and C1 left the entry calling `convert` on every value. The
  condition-entry rule writes a value `_accepts` admits as it is and
  lets the store's write lift it, so a constant plain struct root input
  under `about` is written and its leaves can take a seed. Section 1's
  last paragraph holds in the same two parts.
- **Section 5's last reading**, the lift at a condition's root-input
  entry, is ruled in that increment and leaves this one's round. The two
  readings of section 13 of the no-constructors record gave way to its
  three-step rule.
- **Trim's decisions.** Under that rule they enter as whole values
  through the condition's entry, at step 1 or step 3, and not through
  linearize's seed site. Section 5's reading on whether trim seeds
  through the same site stays this increment's to rule, with that as its
  starting point.

The two increments use one mechanism. The condition-entry increment
drops the `_embed` before the operating point's write (U5), so every
write the store makes lifts a `Float64` leaf by storing it into a typed
slot. The direct seed of section 2 is the one-leaf form of that write.

## 10. What the prototype must show

The coordinator's own list, drawn from sections 2 and 5 on 2026-12-05 by
the session `redstone-jl-e5`. No ruling stands behind it, and the
readings round may change it. Section 2's proposal is the working shape,
and each of its points comes back as a reading.

**The location.**

- One function gives a sub-value's place from the cell's type and a
  resolved chain. Reads and seeds both use it, and nothing else counts
  leaves for them.
- It agrees with the generated gather. For every fixture type and every
  name `leaf_names` prints, the direct read returns the leaf a gather of
  the whole cell holds under that name. One fixture mixes leaf types, so
  a place counted in walk order, where the rank within the leaf's type
  is due, reads the wrong slot.

**The read.**

- A signal read whose chain ends on a scalar is one load. One that ends
  on a sub-value gathers that sub-value's leaves alone.
- The state and derivative reads take the same form on their buffers.
- A logged snapshot's column and the by-hand `gather` read through the
  same location.
- A discrete store's read stays as on master.

**The seed.**

- A seed is one store into one slot, and no constructor runs.
  `CountedPair` seeded by field gives `DUAL_CONSTRUCTIONS[] == 0`.
- A root input of a normalizing type that feeds a pass-through, seeded
  at two of its fields, gives the identity block, in either order of the
  taps. The other increment's probe `s01_read_effects` is the case.
- A `Float64` leaf that follows the scalar takes a seed at any depth of
  a root input: `LeafPose`'s `v[2]` and `m[1,2]`, a struct inside a
  struct, a tuple's element, a `NamedTuple`'s field and a
  `FieldVector`'s field.
- The same holds under `about` with a constant struct root input,
  through the condition's entry.
- A leaf that does not follow the scalar is refused: a field fixed at
  `Float64` inside a parametric struct, a real of another type, and a
  sub-value that is no scalar.
- A pinned root input is refused naming its consumer, on a `FieldVector`
  tapped by field.
- Two taps of one slot are `:duplicate_site`, whatever their spelling.

**The grammar and the names.**

- A tuple takes one index step, within its length. A `NamedTuple` takes
  a `.name` step.
- `leaf_names` spells a tuple's element as a selector does. So does
  every diagnostic that names a position, the one the no-constructors
  increment handed on among them.
- Every name `leaf_names` prints for every fixture type parses and
  resolves to that leaf.

**Measurements.**

- The reads a device's binding runs and `gather_reads` stay at 0 B.
- The seeded write allocates no more than on master.
- The first call of a nested read on a wide bundle, direct against
  rebuilt, and the first build, each in a fresh process through the real
  entry point.
- The precompile workload is green.

**Mutants.** Each turns a named test red: the place counted in walk
order, a seed written by rebuilding the cell, the scalar check dropped
for a field fixed at `Float64`, a tuple's index step refused, and the
duplicate's key taken from the spelling. A sixth, a read that gathers
the whole cell and steps, changes no result once a rebuild is inert. The
prototyper says what pins it, or names it a survivor with its reason.

## 11. The prototype's launch, 2026-12-05

The session `redstone-jl-e5` coordinates. It checked sections 1 and 2
against the tip, found them to hold, and launched one high-tier
prototyper with section 10 as its acceptance list.

- **The worktree** is `../Redstone.jl-worktrees/leaf_locations`, detached
  at `e612ce53` with no branch, and the root `Manifest.toml` copied in.
- **The prototyper's prompt** is
  `../Redstone.jl-worktrees/leaf_locations_prompt.md`. It gives the sites
  of sections 1 and 2 by their lines at `e612ce53`. Its notes are
  `../Redstone.jl-worktrees/leaf_locations_notes.md`, and its probes,
  mutant patches and logs go in
  `../Redstone.jl-worktrees/leaf_locations_probes/`.
- **The launch's terms**, the coordinator's own. The prototype edits
  `src/` and `test/` alone and commits nothing, so the worktree's
  `git diff` is the patch. Section 2 is the working shape, and each of
  its points comes back as a reading. The coordinator lands section 6's
  docs after the readings round. A conflict with section 3 or with a
  point of section 2 is reported with its evidence, never worked around.
  The prototyper runs the gate once and reports the suite's assertion
  total at the tip and with the patch.
- **A candidate form of the location**, the coordinator's suggestion
  and no ruling. The location of a sub-value is itself an address: a
  `CellAddr` of the sub-value's type, whose offset for each leaf type is
  the cell's offset plus the count of that type's leaves before the
  sub-value. A read is then `gather_cell` on it and a seed is
  `scatter_cell!` on it, with no chain left in the entry's type and no
  new generated code. The prototyper tries it first and reports it as a
  reading against section 2's sketch, a generated gather started at the
  counts.
- **The readings asked for** are those of section 5 as section 9 amends
  them, and five more: the location's form, a tuple's index step on a
  state field, the callers `walk_steps` and `_walk_data` keep, every site
  that spells a position, and a tuple's index step on a discrete store's
  read.

## 12. The prototype's return, 2026-12-05

The prototype reported done, with nothing of section 10 handed on and no
conflict with section 3 or with a point of section 2. Its patch is the
worktree's uncommitted diff over `e612ce53`: 13 files, six under `src/`
and seven under `test/`, 505 lines added and 160 removed.

- **The gate** passed in the worktree at 12190 assertions, against 12023
  on a copy of the untouched tip. The logs are `gate_proto.log` and
  `gate_baseline.log` in `../Redstone.jl-worktrees/leaf_locations_probes/`.
  The examples runner did not run.
- **The six mutants** of section 10 each turned a test red. Their patches
  and logs are in that folder's `mutants/`.
- **The report** is `../Redstone.jl-worktrees/leaf_locations_report.md`,
  saved whole by the coordinator. It carries the acceptance list item by
  item, the shape built, the measurements and the bookkeeping.
- **The prototyper's context** stood at 396k tokens at its return, so
  the round's checks go to it only if they are small.
- **Another unit's worktrees**, `latency_*`, stood beside this one's
  during the run. They are a peer session's and stay.

**The readings that await the user's rulings**, by the report's labels:

- **R1.** The location of a sub-value is itself an address, the
  candidate of section 11. A zero-leaf sub-value, an opaque leaf and the
  seeded activation's re-resolution all hold under it. The chain leaves
  `StateRead`, `DerivRead` and `CellRead`, and stays on `StoreRead`.
- **R2.** Section 2's points as built: the direct read, the direct seed,
  what takes a seed, the step grammar, the tested property and what is
  left alone.
- **R3.** Trim is unchanged. Its decisions enter as whole values through
  the condition's entry, as section 9 has it.
- **R4.** The `x` list keeps its behavior. A state field is a `Float64`
  or an `SArray` of them, by `check_state_leaves`, so no tuple meets a
  state. Section 11's premise for that reading was wrong.
- **R5.** The first build is equal to master's. A second new address
  compiles nothing. The first by-hand `gather` of a process is about
  50 ms slower, 0.232 s against 0.179 s, and its cause is not probed.
- **R6.** `:duplicate_site`'s key is the sub-address.
- **R7.** A leaf that does not follow the scalar is `:unseedable`, with
  no new reason. Its payload names the step into the part that keeps its
  type and the type that step leaves, or no step and the root input's
  type.
- **R8.** The pinning meet stays ahead of the location, so a pinned root
  input still names its consumer.
- **R9.** The descriptor still describes a tuple as a struct with fields
  `"1"` and `"2"`, as D-433 rules. The prototype left it for the user.
- **R10.** A `FieldVector` keeps one spelling, by field.
- **R11.** The allocation testsets on the binding's reads stay at 0 B.
- **R12.** `walk_steps` serves the discrete store's read and the
  conditions. `_walk_data` serves the by-hand store read alone.
- **R13.** Every position a diagnostic spells goes through
  `_named_parts`, which spells a tuple's slot `[i]`.
- **R14.** A tuple's index step works on a discrete store's read with no
  change of code, and no test covers it on an `s` field.

Three more points the report raises:

- conditions.jl's `_leaf_offset` goes, and an `x` entry's offset comes
  from the location, so one function counts leaves.
- The pin on the sixth mutant is a test that a by-hand read of a leaf
  compiles no `gather_cell` for the whole cell's type.
- Left alone: a child held in a tuple container keeps its path segment
  `1`, a path address and no leaf address, and a trim decision still
  builds a struct root input whole.

Section 13 holds the rulings.

## 13. The readings round, 2026-12-05

The user's rulings on the readings of section 12:

- **R1 to R4, R6, R8 and R10 to R13 are ratified as built.** The
  location of a sub-value is an address, and section 2's points stand as
  the prototype built them.
- **R7. `:unseedable` serves, and its message is reworded.** The
  remedy is the one the reason already groups, so no new reason is due.
  The message names the type that fixes the part and the step into it,
  in this form: "`FixedField{Float64}` fixes the type of `.c`, which
  stays as declared at the seeded scalar, so it takes no seed". A
  message is presentation (D-058) and takes no entry.
- **R9. The descriptor gets a `tuple` kind, outside this increment.**
  The user prefers a new kind to fields spelled `"[1]"`. It changes the
  format the inspector reads, so it is an item of `../../pending.md`
  and this increment leaves the descriptor as D-433 has it.
- **R5. The cause of the slower first by-hand `gather` is probed
  first.** Whether the precompile workload gains a line is ruled on the
  figure.
- **R14. The test on an `s` field is added.**
- **The sixth mutant's pin stays**, and the cold review's charter names
  it as a pin on compile state to try to break.
- **`_leaf_offset`'s removal and what the prototype left alone are
  accepted.**

**The round's checks**, sent to the prototyper in one message: the
reworded message with its rendering test, the cause of the 50 ms with a
figure and a candidate workload line kept outside the patch, the test of
a tuple's index step on an `s` field, the examples runner, and the gate
once more.

## 14. The round's checks, 2026-12-05

The docs amendment the user read as `amendment_draft.md` landed as
`4a410a36`, with the entry numbered D-510. The prototyper returned the
five checks of section 13, its context at 416k tokens.

- **R7.** The clause reads "`FixedField{Float64}` fixes the type of
  `.c`, which stays as declared at the seeded scalar, so it takes no
  seed", and the clause with no step takes the same voice. The payload
  is unchanged.
- **R5.** The cause is found, and no precompile line cures it.
  `_location` and `_leaves_before` specialize on the cell's type, so the
  first location of each new cell type compiles its own copy, about
  68 ms on the wide bundle. Warming `_location` on an unrelated type
  leaves the first by-hand `gather` at 0.235 s. Warming it on the wide
  cell brings it to 0.169 s, against master's 0.179 s. The candidate
  fix is `@nospecialize` on both functions' type and chain arguments,
  kept as `p07_nospecialize.patch` and not applied. In a scratch copy
  with it the first `gather` took 0.178 s to 0.208 s over three fresh
  processes, the first read of a new sub-value 0.008 s against 0.027 s,
  and the `precompile`, `readers` and `linearize` runners passed. The
  probe is `p07_location_warm.jl` with its output beside it.
- **R14.** A test reads `t[1]`, `t[2][1]` and `t[2]` on an `s` field,
  compiled and by hand, on the fixture `TupleStore`.
- **The examples runner** passed, 344 of 344.
- **The gate** passed again at 12192 assertions, against 12023 at the
  tip. Its log is `gate_proto2.log`.

The worktree's diff now stands at 13 files, 520 lines added and 160
removed. The ruling on `@nospecialize` awaits the user.

## 15. The ruling on the location's compile, 2026-12-05

**The user ruled that `_location` and `_leaves_before` take the cell's
type and the chain unspecialized.** Both run once per resolved address,
on the cold path, and return plain data, so a compiled copy per cell
type buys nothing. `rules/code_rules.md` asks the same of code that runs
once per build. The prototyper applied `p07_nospecialize.patch` and ran
the gate again, 12192 of 12192 (`prototype/probes/gate_proto3.log`). Its
context stood at 425k tokens at the end, and it is not resumed.

`_state_location` still takes the chain as a typed tuple, only to pass
it on. No test needs the change, and section 20 hands it to the review.

## 16. The shape built

By file, on the worktree at `e612ce53`. Names are given for a grep,
since the patch is the reference: `leaf_locations.patch` in this folder,
13 files, 521 lines added and 160 removed.

- **`src/readers.jl`.** `resolve_leaf` admits a tuple's index step, one
  index within the tuple's length, with the opaque check first.
  `_leaves_before(P, chain)` returns the type the chain lands on and the
  leaf types the walk lays out before it. `_location(addr, chain)` gives
  the sub-address from it: a `CellAddr` of the part's type, each offset
  the cell's offset for that leaf type plus the count of its leaves
  before the part. `_location(offset, P, chain)` gives the part's type
  and offset on a flat buffer. `_state_location` locates a state leaf in
  `xbuf` and keys a bare `x` by its letter. `StateRead{P}`,
  `DerivRead{P}` and `CellRead{A}` lose their chain parameter, and their
  `_read` is `reconstruct` or `gather_cell` at the location.
  `StoreRead{K,S,F,C}` keeps its chain and `walk_steps`. The resolvers
  of `get_state`, `get_deriv`, `get_output` and `get_input_face` build
  locations. By hand, `_home_value` returns the value at the location,
  and its `StoreRead` method walks the chain with `_walk_data`.
  `_entry_chain` and `_resolved_type` go.
- **`src/linearize.jl`.** `_seed_site!` on a `CellRead` is one
  `scatter_cell!`. `_site_key` of a `u` entry is its address.
  `_check_seedable` keeps the vector tap and the real of another type
  and loses the step limit. `_seeded_tap` of the `x` list takes its site
  from the location's offset. That of the `u` list checks the nominal
  leaf, then the pinning meet with its witness, then resolves the
  location at the seeded activation and checks the slot's type against
  the scalar, with `_fixed_part` giving the refusal's step and type.
  That of the `y` list resolves the read's steps again at the seeded
  activation. `_linear_index` goes.
- **`src/leaves.jl`.** `_named_parts` spells a tuple's part `[i]`, so
  `leaf_names` and `unstorable_position` do.
- **`src/conditions.jl`.** An `x` entry's offset comes from
  `_state_location`, and `_leaf_offset` goes.
- **`src/sim.jl`.** `_column` takes its element type from the
  location.
- **`src/diagnostics.jl`.** `:not_indexable` names an `SArray` or a
  tuple, and `:index_arity` reads a tuple's one index.
  `_unseedable_clause` has three clauses beside the pinning one: a part
  that keeps its type, a root input that keeps its type, and a real of
  another type. `_vector_tap_remedy` loses the arm that said no seed
  enters a struct.
- **`test/`.** `test_readers.jl` gains three testsets and one test, with
  the fixtures `Detent`, `MixedLeaves`, `mixed_leaves`, `TupleSource`,
  `TupleStore`, `LocatedOnly`, `LocatedSource` and `located_table`.
  `test_linearize.jl` gains three testsets, with `DeepInput`,
  `deep_input`, `DeepConsumer`, `UnitTriple`, `TripleReader`,
  `FixedField`, `HeldReader`, `held_lead` and four `probe_value`
  methods. The tests of the `.v` step and of `in[1]` flip, and so does
  `test_build.jl`'s position. `test_leaves.jl`, `test_log.jl` and
  `test_diagnostics.jl` follow, and `imports.jl` names seven internals.

No source of `ext/` or `examples/` changes.

**Three facts of the build that took no ruling.**

- A tuple of `Symbol`s is an opaque leaf, so an index step on it is
  `:opaque_leaf`.
- A sub-value with no leaf, as `Tuple{}`, sits at a `CellAddr` with no
  offset.
- A root input with no walked type has a pinning consumer, since an
  unpinned walked entry is refused at build as `:scalar_bound`. So the
  meet's witness stands unchanged.

## 17. Measurements

On Julia 1.13.3, on the worktree. The probes are in `prototype/probes/`.

- **The seeded write** (`p06_seed_alloc.jl`), by `@ballocated` and
  `@belapsed` at `LinearizeDual`, for one component of an `SMatrix` root
  input and for a scalar: 0 B and 1.92 ns on the prototype and on
  master.
- **The reads a device's binding runs and `gather_reads`** stay at 0 B,
  by the suite's existing pins.
- **Latency** (`p05_latency.jl`), in fresh processes through
  `Simulation`, `init!`, `gather` and `series`, three alternating runs a
  tree, medians, on a bundle of 32 `SVector{4}`. These figures predate
  section 15's ruling.

  | | prototype | master |
  |---|---|---|
  | first build | 1.022 s | 1.033 s |
  | first `gather` of `w.f20[3]` | 0.232 s | 0.179 s |
  | a second new address | 0.0001 s | 0.001 s |
  | a new sub-value | 0.026 s | 0.001 s |
  | first `series` of `w.f20[3]` | 0.094 s | 0.142 s |

- **With `@nospecialize`** (`p07_location_warm.jl`), three fresh
  processes: the first `gather` read 0.178 s, 0.187 s and 0.208 s, and
  a new sub-value 0.008 s to 0.010 s. The first build read 1.122 s to
  1.252 s there, against 1.054 s to 1.147 s without it in the same
  session. A peer session ran latency probes on the machine that day,
  and the review measures the build again.
- **The gate** reads 12192 of 12192 on the worktree, against 12023 on a
  copy of the tip (`gate_baseline.log`). The examples runner reads 344
  of 344 (`examples.log`).

## 18. What the tests pin, by property

Each mutant ran in a copy of the worktree, `prototype/mutants/` holding
its patch and its log. Lines are the patched tree's. The mutants ran
before section 14's round, and the review runs them again on the commit.
The runner's own last check printed "TREE NOT RESTORED" in
`results.log`. The copy was never the worktree, so the patch is as the
gate ran it.

The mutants: M1 counts a leaf's place in walk order for every leaf
type. M2 writes a seed by rebuilding the cell through its constructor.
M3 drops the check that the slot holds the scalar. M4 refuses a tuple's
index step. M5 keys a seed site by its spelling. M6 reads by gathering
the whole cell and stepping.

- **`test_readers.jl:275`, "every name `leaf_names` prints resolves as a
  leaf address, and the read at its location is the leaf the whole cell
  holds under it"** (§14.4, §7.1, D-276). Eleven types, `MixedLeaves`
  with four leaf types among them, with sub-values and a part of no
  leaf. Red under M1 and M4.
- **`:306`, "a tuple takes one index step within its length and a
  `NamedTuple` a `.name` step, on every reader"** (§14.4). Compiled, by
  hand and in `series`, with the four refusals. Red under M4.
- **`:333`, "a read resolves to a location and gathers that sub-value's
  leaves alone"** (§14.4). The entries' types, and no `gather_cell`
  compiled for a cell type that is read by leaf alone. Red under M6.
- **`:235`, a tuple's index step on a discrete `s` field**, compiled and
  by hand, inside the testset of the six selectors. No mutant ran on it.
- **`test_linearize.jl:528`, "a seed enters a `Float64` leaf at any
  depth of a root input, by `.name` and index steps, at the default
  point and under `about`"** (§14.10, §14.4). Five taps into
  `DeepInput`, with `B` and `u₀` compared. Red under M2 and M4.
- **`:548`, "a seed is one store into one slot and runs no constructor"**
  (§14.10, D-507). `CountedPair` by field counts no construction, and
  `UnitTriple` gives the identity in either order of the taps. Red
  under M2, which gives section 1's matrix.
- **`:569`, "a leaf that does not follow the scalar is refused, as are a
  real of another type and a sub-value that is no scalar"** (§14.10).
  Red under M3.
- **`:516` and `:719`, one seed site under two spellings** (§14.10,
  D-276). Red under M5.
- **`:660`, the pinned root input names its consumer**, on
  `BoundedPair` tapped by field, with `in[1]` still `:not_indexable`.
  No mutant ran on the meet's order.
- **`test_log.jl:369`, "labels and chains reach no compiled body"**
  (D-407, §14.4). A new chain to a leaf of a type already read compiles
  no `_column`. Red under M6.
- **`test_leaves.jl:261` and `test_build.jl:1201`**, a tuple's slot
  spelled `[i]` in `leaf_names` and in `IllegalPortType`'s position.
- **`test_diagnostics.jl:843`, the rendering**, with the clauses of
  `:unseedable` and the reworded `:not_indexable`.

**Not pinned by a mutant.** The spelling of a tuple's part, the order of
the meet and the slot check, each shape of `_fixed_part`'s payload, the
`y` list's resolution at the seeded activation, and the messages'
wording. `@nospecialize` removed changes no result, and section 17's
figure is its evidence. Section 20 hands these to the review.

## 19. Bookkeeping and what is out of scope

- **Docs.** The amendment landed as `4a410a36`, D-510, ahead of the
  code. `amendment_draft.md` is the text the user read.
- **This folder** holds what the record rests on. `leaf_locations.patch`
  is the worktree's diff against `e612ce53`, with the SHA-1
  `5f1d1fa0…`. `prototype/` holds the launch prompt, the prototyper's
  notes and its three reports, `prototype/probes/` the probes with
  their outputs and the gate's logs, and `prototype/mutants/` the six
  patches with their logs and the runner. Sections 11 to 14 cite these
  by their paths in the scratch.
- **The code map.** The entries of `readers.jl`, `linearize.jl`,
  `leaves.jl`, `conditions.jl`, `sim.jl` and `diagnostics.jl` change,
  and the code commit carries them.
- **`pending.md`.** The descriptor's `tuple` kind is an item under
  "Unordered". This increment's bullet retires when the arc closes.

Out of scope, beside section 7:

- **The descriptor's tuple** (R9), as D-433 has it.
- **A child held in a tuple container**, whose path segment is `1`. It
  is a path address and no leaf address.
- **A trim decision into one leaf of a struct root input.** The
  condition builds the value whole.

## 20. The cold review

One high-tier agent, independent of the prototyper, reviews the code
commit against D-510, the spec's §7.1, §8.2, §14.4, §14.10 and
Appendix C, and sections 2, 3 and 13 to 19 above. Its stance is open,
its probes sit outside the tree, and an empty review is acceptable.

- **The gate** runs on the Julia floor `Project.toml` declares.
- **The sweep.** D-510 states a principle, that one function gives the
  place of a leaf. The reviewer greps `src/` and `ext/` for every site
  that counts leaves or offsets into a cell or a flat buffer, and says
  of each that it is the walk's own builder, or the location, or a
  second counter.
- **The location against the gather.** It probes types the tests do not
  hold, at both activations: an `SArray` of structs and of tuples, a
  struct with an enum and an opaque leaf between reals, a `Symbol` and a
  function-type leaf, a size-zero `SArray`, an empty struct, an abstract
  element type, and a struct with one field at the scalar beside one
  fixed at `Float64`, whose leaf types differ between activations.
- **The seed.** It seeds at each such depth, at the default point, under
  `about` and under an `at` prefix, on a root input with fan-out, and
  compares each column with a finite difference. It seeds a type with an
  invariant and reads §14.10's sentence against the result.
- **The refusals.** Each shape of `_fixed_part`'s payload, with the
  fixing part at the top, in the middle and at the leaf. A pinned root
  input tapped at a fixed leaf still names its consumer. Every sentence
  of `:unseedable`'s clauses is checked at each raiser.
- **The `y` list** where the seeded activation changes the cell's leaf
  types, and the `x` list on a matrix state and on a bare state.
- **The reads.** By hand on a model, a simulation and a snapshot. In
  `series` over a log, on a sub-value, an enum and an opaque leaf. On a
  discrete store, unchanged.
- **The names.** Every site that prints a position. It looks for a type
  whose printed name does not resolve, such as a `NamedTuple` whose
  field name is no identifier.
- **The compile pins** of `test_readers.jl:333` and `test_log.jl:369`
  rest on what the process compiled before. It runs each alone and in
  the suite, and in another order if it can.
- **The latency.** The first build, the first `gather` and the first
  `series` in fresh processes, on the commit and on its parent. It says
  whether `_state_location`'s typed chain costs a compile per chain.
- **The docs against the code.** No sentence of §14.4, §14.10,
  Appendix C or the code map may still state the one-step limit or a
  chain in a table read's type. The docstrings of `resolve_leaf`,
  `_location` and `leaf_names` agree with the patch.
- **Mutants.** It runs the six of section 18 on the commit and reverts
  each change alone on a scratch copy. The gaps that section names come
  first.
- **Survivors it may accept**: M6 beyond the compile pins,
  `@nospecialize` removed, a mutant of a message's wording outside the
  asserted text, and the items of section 19, each named with its
  reason.

## 21. The landing and the state at the tip, 2026-12-05

The session `address-resolves`, formerly `redstone-jl-e5`, applied
`leaf_locations.patch` to the real tree with `git apply`, and the tree's
diff matched the patch byte for byte. The gate passed at 12192 of 12192
and the examples runner at 344 of 344, their logs in `landing/`. The code
commit is `d5b1904b`, with the code map's entries for the six source
files, which now cite D-510.

**The cold review** is launched, with section 20 as its charter.

- **The worktree** is `../Redstone.jl-worktrees/leaf_locations_review`,
  detached at `d5b1904b`, with the root `Manifest.toml` copied in.
- **The prompt** is `review/prompt.md` in this folder. Its notes are
  `../Redstone.jl-worktrees/leaf_locations_review_notes.md`, and its
  probes and logs go in
  `../Redstone.jl-worktrees/leaf_locations_review_probes/`.
- **Two known items** go to it to size: the mutants' runner log, which
  ends with "TREE NOT RESTORED" and predates sections 14 and 15, and
  the first build's figure with `@nospecialize`.

The prototyper is not resumed. Its worktree,
`../Redstone.jl-worktrees/leaf_locations`, and its probes stay until the
push.

## 22. The cold review, 2026-12-05

The reviewer reported once, its report saved whole as `review/report_1.md`
and its probes, mutants and gate log in
`../Redstone.jl-worktrees/leaf_locations_review_probes/`. Its context
stood at 286k tokens at the end.

**The verdict.** No wrong result. The location agreed with the generated
gather on every type probed, at both activations, and every seed matched
a finite difference: flat, at a mount, under `about`, with fan-out, at
three widths and on a type with an invariant. The gate passed at 12192 of
12192 on Julia 1.13.3, the floor. All six mutants of section 18 went red
on the commit, so the runner's "TREE NOT RESTORED" no longer matters. Of
nineteen more, three survived: g3a (F3), x7 (F4) and g6, `@nospecialize`
removed, which the charter accepts.

**The latency**, six alternating fresh processes against the parent on
a machine under light load: the first build 1.299 s against 1.289 s, the
first by-hand `gather` 0.179 s against 0.187 s, the first `series`
0.102 s against 0.154 s. `_state_location` compiles nothing per chain.
Section 17's slower first `gather` and slower first build do not hold on
the commit.

**The findings**, with the coordinator's proposals, which await the
user's rulings:

- **F1. The compile pin at `test_readers.jl:353` is absolute**, so the
  file fails a second run in one process, against `code_rules.md`'s rule
  that a specialization pin is a delta. Proposed: pin the delta.
- **F2. A part fixed inside a tuple or a `NamedTuple` names the tuple as
  the type that fixes it.** A tuple type is structural, so
  `Tuple{T,Float64}` changes between activations and the first part that
  keeps its type is the leaf. The refusal then prints
  "`Tuple{Float64, Float64}` fixes the type of `[2]`". Proposed: step
  back past a tuple or `NamedTuple` to the enclosing struct, or to the
  root input, and report the steps from it, `.t[2]`. D-510's bullet and
  Appendix C then say "the steps from the type that fixes it".
- **F3. No test holds a fixing part in the middle of a chain.** Proposed:
  the reviewer's `Outer3` case.
- **F4. No test holds a tuple's opaque check**, and without it a tuple
  holding a `Symbol` throws a `MethodError`. Proposed: the
  `Tuple{Float64,Symbol}` case.
- **F5. A field name that is no identifier prints a name no selector
  takes**, as a `NamedTuple` field `Symbol("x.y")` or a struct field
  declared `var"a b"`. D-510 and §14.4 claim every printed name resolves.
  Proposed: narrow the claim to names spelled in identifiers, and record
  whether the build refuses such a name as an item of `pending.md`.
- **F6. No test holds the `y` list's resolution where the leaf types
  change between activations.** Only the precompile workload caught g4d.
  Proposed: a `y` tap on a port mixing fixed and walked leaves.
- **F7. The code map says "both" after the sentence on
  `_state_location`.** Proposed: name `_leaves_before` and `_location`.
- **F8. `state(model, path)` in `src/model.jl` sums `nleaves` over
  earlier components**, beside the layout's `xblocks`. It counts blocks,
  not leaves in a cell, and predates the increment. Proposed: left as it
  is, recorded here.
- **An aside**, older than the increment: a root input holding a
  function-typed field at depth is refused as `IllegalPortType`, its
  message calling the whole type "an opaque leaf" with no position.
  Proposed: a loose fix, recorded in `pending.md`.

## 23. The rulings on the review, 2026-12-05

The user ratified section 22's proposals for F2 and F5, and with them the
rest.

- **F2.** The refusal names the type that fixes the leaf and the steps
  from it. A tuple or a `NamedTuple` fixes nothing, so the type named is
  the nearest struct that holds the leaf, or the root input's type. D-510
  is edited in place, since it is unpushed and this increment's own, as
  the condition-entry increment edited D-509. Its bullet, its Rationale,
  and Appendix C's `:unseedable` say so.
- **F5.** D-510 and §14.4 claim a resolving name only where the leaf's
  field names are identifiers. Whether the build refuses another name is
  an item of `../../pending.md`.
- **F1, F3, F4, F6 and F7** are fixed as proposed. F8 stays as it is. The
  aside is a loose fix in `../../pending.md`.

The docs land first. A fresh fixer then fixes F1 to F4 and F6 in a
scratch worktree, and the coordinator lands its patch with F7 as one
commit.

The docs landed as `fddbb265`. The fixer works in
`../Redstone.jl-worktrees/leaf_locations_fix`, detached at `fddbb265`,
with its prompt kept as `fix/prompt.md` in this folder, its notes at
`../Redstone.jl-worktrees/leaf_locations_fix_notes.md` and its probes in
`../Redstone.jl-worktrees/leaf_locations_fix_probes/`.

## 24. The fixer's return, 2026-12-05

The fixer reported done, with nothing handed on. Its report is
`fix/report_1.md` and its patch `fix/leaf_locations_fix.patch`, five files,
107 lines added and 17 removed. The gate passed in its worktree at 12202
of 12202, the tip's 12192 and ten new assertions. Its probes and logs are
in `../Redstone.jl-worktrees/leaf_locations_fix_probes/`.

- **F1.** The pin is a delta of `gather_cell`'s specializations across
  the two leaf reads, after one warming gather of the leaf. The readers
  file passes twice in one process, and m6 still turns it red.
- **F2.** `_fixed_part` steps back from the fixed part's parent while it
  is a tuple, a `NamedTuple` or an `SArray`, and joins the steps. Three
  refusals and a rendering case pin it, and the rule before the fix turns
  them red.
- **F3.** A fixing part in the middle, `.p` on `FixedMiddle{Float64}`.
  The rewritten g3a turns it red.
- **F4.** `TupleSource` gains a port `Tuple{Float64,Symbol}`, refused at
  `[1]` as `:opaque_leaf`. x7 turns it red.
- **F6.** A `y` tap on `FixedMix{T}`, with `C`, `D` and `y₀` compared.
  With g4d loaded into a session past the precompile workload, the new
  testset goes red, and so do two older ones. Section 22's "only the
  precompile workload caught g4d" held only because the workload failed
  before the suite ran.

**The coordinator's rulings on the fixer's three points.**

- **An `SArray` is stepped past as a tuple is.** It takes its type from
  its elements, and D-507 makes it no struct, so "the nearest struct"
  already excludes it. D-510's bullet, its Rationale and Appendix C now
  name it, a clarification of the user's F2 ruling.
- **A root input whose own type is a tuple** is named whole, as the
  ruling has it. The message then names a tuple, as F2's complaint did,
  but no struct holds the leaf to name instead. It stays as built.
- **F6's correction** is recorded here.

## 25. The fix commit, 2026-12-05

The coordinator applied `fix/leaf_locations_fix.patch` to the real tree
on top of `02b72f3a`, which holds another session's loose fix to
`_carries` in `src/conditions.jl` (`23216bc4`). It fixed the code map's
sentence on `_fixed_part` and F7's. The gate passed at 12202 of 12202 on
the real tree (`fix/gate.log`). The fix commit is `8c65300a`.

The reviewer is resumed for the delta check over `fddbb265`, `712c4d80`
and `8c65300a`, its worktree moved to `8c65300a`.

## 26. The delta check and the state at the tip, 2026-12-05

The reviewer checked `fddbb265`, `712c4d80` and `8c65300a`, its report
saved as `review/report_2_delta.md`. F1 to F7 are closed. Each surviving
mutant of the first round goes red in the suite, g3a rewritten for the
new code and g4d loaded past the precompile workload. F2's refusals read
right on its own fixtures, flat, at a mount and pinned. It read the root
input whose own type is a tuple as no misleading case: the walk retypes a
tuple's `Float64` elements, so such a root input fixes only an element
that is a struct, which the printed type shows. The other session's
`23216bc4` broke nothing it probed.

**F9**, a nit: the name claim survived un-narrowed in D-510's
annotation on D-276, in the code map's `leaf_names` line and in
`leaf_names`' docstring. The coordinator narrowed all three, the log as
`62f8d575` and the other two in the commit that follows it, a
docstring-sized fix. That commit touches `src/leaves.jl`, so it ran the
gate (`fix/gate_f9.log`).

**What is left:** the user's diff check of the arc, the push, and the
scratch: the worktrees `leaf_locations`, `leaf_locations_review` and
`leaf_locations_fix` under `../Redstone.jl-worktrees/`, with their
probes, notes and prompts beside them. The record rests on the copies in
this folder: `prototype/` for the build, `review/` for the review's
prompt, notes, two reports and probes with their mutants, and `fix/` for
the fixer's prompt, notes, report, patch, probes and the two gate logs.
None of the scratch needs keeping.

## 27. The push and the scratch, 2026-12-06

The user diff-checked the arc and the coordinator pushed master at
`7815f4be`, with the other session's `23216bc4` and `02b72f3a` among the
commits. The worktrees `leaf_locations`, `leaf_locations_review` and
`leaf_locations_fix` were removed after their uncommitted diffs were
checked equal to `leaf_locations.patch` and `fix/leaf_locations_fix.patch`.
Their probes, notes, prompts and the prototype's report were deleted by
explicit path. None of this unit's scratch is left, and the bullet of
`../../pending.md` retires with this section.
