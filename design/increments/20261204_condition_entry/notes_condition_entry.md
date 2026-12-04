# Notes: a condition's entry converts only what the store cannot lift

The record of the discussion and the proposal that precede this
increment's prototype. The session `signal-types-review` drafted it on
2026-12-04, out of the user's review of C1 and C7 in
`../20261203_no_constructors/notes_no_constructors.md`, sections 13, 15
and 26. No prototype exists. One probe ran, on StaticArrays' conversion
(section 7). The code was read at `d759575c`, and the line numbers below
are that tip's. This increment follows the no-constructors increment and
precedes the one in which an address resolves to a location.

## 1. What the discussion found

**Two ways into a seeded cell.** A value written at `Float64` reaches a
cell of the activation's scalar `T`, a `Dual`, in one of two ways.

- `convert(L, v)`, Base's conversion, dispatches to the methods a type's
  owner or a package defines. A plain parametric struct has none, so
  `convert(Pair2{Dual}, Pair2(0.1, 0.2))` is a `MethodError`. For a
  `FieldVector`, StaticArrays' method calls the author's constructor at
  the `Dual`.
- The store's write lifts. `scatter_cell!` (`src/store.jl:59`) is
  generated from the cell's type `P`. It reads the value's fields by
  position and stores each leaf into a buffer typed by its element type,
  so `setindex!` turns a `Float64` into a zero-partial `Dual`. No struct
  is built and no constructor runs. A stage's return already enters its
  cell this way, admitted by D-238's `_accepts` (`src/leaves.jl:367`).

**The two sites.** A root input's value reaches a seeded cell at the
default operating point of `linearize` (`src/linearize.jl:361` to
`:365`), and at a condition's root-input entry, on the dynamic path in
`_resolve_entries` (`src/conditions.jl:522`) and on the specialized path
in `Authored` (`src/conditions.jl:766`). The first went to the store's
lift under D-507. The second still calls `convert` on every value.

**Why section 12's ruling missed the second.** The ruling said a value
enters at `Float64` and the store lifts it. That holds at the default
operating point, whose nominal cell holds the declared type at
`Float64`. It does not hold at a condition's entry: trim seeds its
decisions as `Dual`s (`src/trim.jl:726`), and a condition writes them
into root inputs. Applied to the letter, the ruling converted
`Dual(0.3, 1.0)` to `Float64` and broke the precompile workload. C1 left
the site as it was. Under `about` and in trim a constant plain
parametric struct root input stays `:unconvertible`, and a constant
`FieldVector` is built through its constructor at the `Dual`.

**The principle under the ruling** is that the store, not an author's
constructor, carries a value across the scalar boundary. A `Dual` into a
`Dual` cell crosses no boundary.

**`convert` is not a guess.** D-507 removed calls whose meaning the
framework presumed: `P()` as a default, `P(fields...)` as a rebuild. A
`convert` method states its meaning, "this value as an `L`", and its
owner answers for it. How the owner implements it, a constructor
included, is the owner's business. StaticArrays' conversion into a
`FieldVector` is a contract between StaticArrays and the author, who
opted into it by subtyping. R6 already takes Base's fallback
`convert(T, 0)` as the owner's word.

**StaticArrays does not lift a constant.** `convert(CP{Dual}, SVector(2.0,
0.5))` hands the `Float64`s to the author's constructor at the `Dual`
type (`convert.jl:185`, then `FieldArray.jl:2`). A constructor ending in
`new{T}(a, b)` converts them. One typed on its scalar,
`Strict{T}(a::T, b::T)`, throws "The constructor for
`Strict{Dual}(::Float64, ::Float64)` is missing!", while the same type
converts from an `SVector` of `Dual`s.

## 2. The proposal

**The rule.** At a condition's entry for a root input or a store's
field, `x`, `s` or `m`, with the cell's or field's type `P` at activation
`T`, the declared type `D` at
`Float64`, and the authored value `v` of type `V`:

1. If `_accepts(P, V, T)`, `v` is written as it is, and the write lifts
   its `Float64` leaves.
2. Otherwise, if `V` carries no `Dual` leaf, `convert(D, v)::D` is
   written, and the write lifts it.
3. Otherwise, `convert(P, v)::P` is written.

Every step ends in the same write: `scatter_cell!` for a root input,
`flatten!` for a state field, and the store's overlay for a field of
`s` or `m`. `convert` meets only a change of type,
never a change of scalar alone. A constant is converted at the type its
owner declared, and a value that carries the scalar is converted at the
cell's type.

```julia
# a constant plain struct under `about`, step 1: lifted on the write
about = set(u = (pair = Pair2(0.1, 0.2),))
# a constant of another type under `about`, step 2: StaticArrays at Float64
about = set(u = (pose = SVector(1.0, 0.0),))
# a trim decision of another type, step 3: StaticArrays at the Dual
condition = d -> set(u = (pose = SVector(d.a, d.b),))
# a number, step 2 or 3: convert(Float64, 0) or convert(Dual, 0)
set(u = (disturbance = 0,))
```

**A missing method and a throw.** A `MethodError` of `convert` itself on
the entry's own arguments is `:unconvertible`, as today. A throw from
inside a conversion, as `Strict`'s, is framed as `UserCodeFraming`, as
R6 frames a `zero` that throws. Today `_convert`
(`src/conditions.jl:598`) reads every throw as `:unconvertible`.

**The step is chosen on types.** It depends on `P`, `V` and `T`. A
compiled plan is keyed on the tree's type, which carries every leaf
type (`src/conditions.jl:815`), so `compile_plan` bakes the step into
`Authored`, for instance as its target type: none, `D` or `P`. Both
paths take the step from the one resolution `_resolve_entries` does.

**The operating point's `_embed` goes.** The write at
`src/linearize.jl:364` lifts the nominal value by itself, so the
`_embed` before it is redundant. The store then has one lift for a
write. `_embed` stays where a value must exist whole, for the probe.

## 3. What is settled

The user's rulings, on 2026-12-04:

- **U1. The rule of section 2**, with its three steps. A value of
  another type is converted through `convert`, not refused.
- **U2. The result is asserted** as `::D` or `::P`, since Base does not
  enforce `convert`'s return type and the write reads fields by
  position.
- **U3. A throw inside a conversion is framed** as the owner's code.
- **U4. Every store's fields take the same rule**, so §14.3 keeps one
  converter. One per-field conversion serves `x`, `s` and `m` entries
  alike (`src/conditions.jl:545`), and `compile_plan` builds one
  `Authored` per field for all three (`src/conditions.jl:874` to `:890`).
  The `s` and `m` stores have one type at every activation, so step 1 is
  identity there and steps 2 and 3 coincide, and they gain U3's framing.
  Their whole-store `convert` (`src/conditions.jl:481` and `:806`) is out
  of scope.
- **U5. The `_embed` before the operating point's write goes.**
- **U6. C7 is folded in.** §8.2's obligation is restated where it now
  binds (section 6).
- **U7. This is an increment of its own**, after the no-constructors
  increment's push and before the leaf locations' prototype, whose seed
  inside a struct under `about` goes through this entry.

## 4. How the other increments relate

The no-constructors increment's D-507 takes the store's lift for the
default operating point, and its Rationale states the condition's entry
as a limit. This increment removes the limit. The increment in which an
address resolves to a location seeds a leaf at any depth of a root
input, under `about` included, and builds on a settled entry.

## 5. What the prototype's readings will meet

- **Where the hot path's framing sits.** Step 3 runs on every trim
  iteration with the solver's values, so a validating constructor can
  accept the first tree and refuse a later one. Today that throw escapes
  `apply!` raw inside trim's `eval!`. The framing can sit inside
  `apply!`, around the conversion, or at trim's hosting boundary. The
  prototype measures both against the 0 B pin and inlining, and states
  the reading taken.
- **The test for a `Dual` leaf.** Step 2 must test for any `Dual`, not
  `T` alone, so a `Dual` of a foreign tag goes to step 3 and ForwardDiff's
  tag check speaks. `_seeded_into_pinned` (`src/conditions.jl:677`) asks
  `T in leaf_types(V)` of authored values today. The prototype confirms
  `leaf_types` is safe on any authored `V`, such as a `Vector`.
- **The diagnostics.** Whether `:unconvertible` keeps its message, and
  whether `_seeded_into_pinned`'s hint still fires where step 3 meets a
  `Dual` at a pinned leaf.

## 6. What the docs owe

- **§14.3.** The converter's description, with the three steps.
- **§8.2.** The obligation, restated where it binds (C7):

  > The companion obligation is constructibility at `T` where a value is
  > built there. **A type that user code builds at the activation scalar
  > must be buildable at it** (D-079). A stage's return and a
  > condition's conversion of a value that carries the scalar are such
  > builds. The `Dual` probe runs every stage at the activation, so a
  > constructor that cannot accept the scalar fails there, framed as the
  > stage's code. The store lifts a value no code builds, such as a root
  > input's, leaf by leaf with no constructor, and asks nothing of its
  > type.

- **A log entry** amending D-507, whose Rationale paragraph on the
  condition's entry falls, D-079, whose position states the obligation
  for every Tier-1 type, and D-238, whose relation now also admits a
  condition's value. Its Rejected list: `_embed` before every write;
  the entry held to D-238 alone, which refuses a value of another type
  and a literal `0`; a lenient arm for numbers inside `_accepts`;
  `convert(P, v)` for a constant, which runs the owner's conversion at a
  scalar it may not accept; the universal obligation enforced by calling
  each declared type's constructor at the `Dual`.
- **`Authored`'s docstring**, which says "Both of §14.3's cases are this
  one call".
- **`companions/migration_outline.md`**, line 32: "constructor discipline
  that admits the walked scalar where a stage builds the value".
- **The code map's** entries for `_convert`, `Authored` and the
  operating point's write.

## 7. The probes

The discussion's one probe ran StaticArrays 1.9.25 on
Julia 1.13.3. It converted an `SVector{2,Float64}` into a `FieldVector`
fixture at a `Dual` type: the constructor saw `(Dual, Float64,
Float64)` and the result held zero-partial `Dual`s. A fixture whose
constructor is typed on its scalar threw StaticArrays' "constructor ...
is missing" error, and converted from an `SVector` of `Dual`s. The
script is `probes/sa_conv.jl`, run from the repository's root with
`julia --project=.`.

## 8. Out of scope

- The `s` and `m` stores' whole-store `convert`, at
  `src/conditions.jl:481` and `:806`.
- `stage!`'s `convert`, the author's own conversion at the boundary.
- A seed inside a struct, which the leaf locations' increment takes.

## 9. What the prototype must show

Each case runs on both paths, the dynamic one through `init!` or `about`
and the specialized one through `compile_plan` and `apply!`, with the
same outcome, for a root input, a state field and a field of a
discrete store.

- The `about` pin at `test/test_linearize.jl:497` to `:499` flips: a
  constant `LeafPose` under `about` linearizes.
- A constant `CountedPair` under `about` gives `DUAL_CONSTRUCTIONS[] == 0`.
- An `SVector{2,Dual}` into a `FieldVector` root input in trim is
  accepted, through step 3.
- A `Strict`-style type takes a constant `SVector` under `about`,
  through step 2.
- A `Vector` into a `FieldVector` root input under `about` reaches
  step 2 without the step's test throwing.
- An `Int` literal converts at a `Float64` leaf and at a `Dual` leaf.
- A `Dual` of a foreign tag is refused with a clear message.
- A missing `convert` method is `:unconvertible`. A throw inside one is
  `UserCodeFraming`, at resolution and on a later trim iteration whose
  value a validating constructor refuses.
- The specialized `apply!` stays at 0 B with the framing in place, and
  the precompile workload is green.
- With `_embed` gone at the default operating point, `LeafPose`
  linearizes, `CountedPair` gives `DUAL_CONSTRUCTIONS[] == 0`, and the
  seeded write allocates no more than on master.
- A mutant for each step goes red, and one that makes the specialized
  path take a different step than resolution does.

## 10. The handover, 2026-12-04

The session `signal-types-review` drafted this record and hands the
increment to a fresh coordinating session, at the user's wish. Master is
at `83dc6c1a`, the no-constructors increment is closed and pushed, and
`../Redstone.jl-worktrees/` is empty. The successor reads this record,
the bullet in `pending.md` and `rules/increment_rules.md`, writes the
prototyper's prompt by that file's rules, with section 9 as its
acceptance list and section 5 as its readings, and launches the
prototype in `../Redstone.jl-worktrees/condition_entry`.

## 11. The prototype's launch, 2026-12-04

The session `redstone-jl-22` coordinates. It launched one high-tier
prototyper with section 9 as its acceptance list and section 5 as its
readings.

- **The worktree** is `../Redstone.jl-worktrees/condition_entry`, detached
  at `138affff` with no branch, and the root `Manifest.toml` copied in.
- **The prototyper's notes** are
  `../Redstone.jl-worktrees/condition_entry_notes.md`. Its probes, mutant
  patches and logs go in `../Redstone.jl-worktrees/condition_entry_probes/`.
- **The launch's terms**, the coordinator's own. The prototype edits
  `src/` and `test/` alone and commits nothing, so the worktree's
  `git diff` is the patch. The coordinator lands section 6's docs after
  the readings round. A conflict with a ruling of section 3 is reported
  with its evidence, never worked around. The prototyper runs the gate
  once and reports the suite's assertion total at the tip and with the
  patch.

## 12. The prototype's return, 2026-12-04

The prototype reported done, with nothing handed on and no conflict with
a ruling of section 3. Its patch is the worktree's uncommitted diff over
`138affff`: seven files, `src/conditions.jl`, `src/diagnostics.jl`,
`src/linearize.jl` and four test files, 428 lines added and 44 removed.

- **The gate** passed in the worktree at 11902 assertions, against 11704
  on a copy of the untouched tip. The logs are `gate_worktree.log` and
  `gate_baseline.log` in `../Redstone.jl-worktrees/condition_entry_probes/`.
- **The four mutants** of section 9 each turned a test red. Their scripts
  and logs are in that folder's `mutants/`.
- **The report** is `../Redstone.jl-worktrees/condition_entry_report.md`,
  saved whole by the coordinator. It carries the acceptance list item by
  item, the shape built, the measurements and the bookkeeping.

**The readings that await the user's rulings**, by the report's labels:

- **R1.** The hot path's framing sits inside `Authored`'s call, around the
  conversion, not at trim's hosting boundary.
- **R2.** The test for a `Dual` leaf is a new `_carries(V, S)`, since
  `leaf_types` throws on some authored types and misses a `Vector`'s
  elements.
- **R2b.** ForwardDiff's `convert` has no tag check, against section 5's
  premise. A `Dual` of a foreign tag throws inside the conversion, so it
  is framed, and the frame's message gains a clause. The nested-`Dual`
  activation behind this reading was not probed.
- **R3.** `:unconvertible` keeps its message. The pinned refusal runs on
  the types before any `convert`. A conversion's frame is thrown
  fail-fast at resolution, not collected.
- **S1.** The rule's letter frames an `InexactError` and a number's
  missing constructor, which master read as `:unconvertible`.
- **S2.** A framed throw in the specialized `apply!` leaves the earlier
  writes standing.
- **S3.** A state leaf holds no struct (§7.1), so the struct cases cover
  `u`, `s` and `m`, and the state takes arrays, tuples and scalars.
- **S4.** Step 1 differs in effect from step 2 only for a value that
  mixes a constant and the activation's `Dual`, and its mutant dies on
  that fixture alone.

Section 13 holds the rulings.

## 13. The readings round, 2026-12-04

The user ruled on the readings of section 12, taking the coordinator's
recommendation on each. The shape built does not change.

- **U8. The hot path's framing sits inside `Authored`'s call** (R1),
  around the conversion of steps 2 and 3, with none in step 1's method.
  Every variant measured 0 B, the frame names the leaf, and it serves
  every caller of `compile_plan`. One `try` at trim's hosting boundary
  taxes every iteration, a step-1 plan included, names no leaf and
  frames trim alone.
- **U9. The test for a `Dual` is `_carries(V, S)`** (R2): the type itself,
  a parameter at any depth, or a leaf of a bits type. `leaf_types`
  throws on a type authored as a value and reads a `Vector`'s elements
  as `MemoryRef` and `Int`, so it cannot serve. `_seeded_into_pinned`
  takes the same test, which removes a raw `ArgumentError` on master. A
  non-bits type that hides a `Dual` outside its parameters, such as a
  `Vector{Any}`, reads as a constant. The round's checks probe it.
- **U10. `convert` runs on a `Dual` of a foreign tag** (R2b), and its
  throw is framed with a clause in the message. ForwardDiff's `convert`
  checks no tag, so section 5's premise fell. A refusal on types would
  also refuse an inner tag's `Dual` at a nested-`Dual` activation. The
  ruling holds on condition that the round's probe of that nested case
  passes.
- **U11. The diagnostics** (R3). `:unconvertible` keeps its message. The
  pinned refusal of §14.3 runs on the types before any `convert`, since
  the conversion would otherwise throw inside StaticArrays and lose the
  hint. A conversion's frame is thrown fail-fast at resolution, as
  `cell_layout` throws its own, since a throw in the owner's code is not
  a violation of the condition. A condition with such a throw reports it
  alone.
- **U12. The rule's letter stands for a number** (S1). Only a
  `MethodError` of `convert` on the entry's own arguments is
  `:unconvertible`. An `InexactError`, as `1.5` into an `Int` field, and
  a missing constructor behind Base's fallback `convert(L, v) = L(v)`
  are framed, where master read both as `:unconvertible`. One rule
  serves both paths, and the specialized path can only frame. The log
  entry states the change. The round's checks add the pins.

S2, S3 and S4 are facts of the build and took no ruling. The record
states them.

The round's checks went to the prototyper in one message: the nested
case of U10, the limit of U9, the pins of U12 with their mutants, and a
second gate. They had not returned when this section was written.
