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
second gate. Section 14 has their return.

## 14. The round's checks and the coordinator's ruling, 2026-12-04

The prototyper answered the checks, and the shape did not change.

- **U10's condition holds.** Redstone builds a `Model` at a nested
  `Dual`. A value that carries only the inner tag's `Dual` takes step 3
  at a root input and at an `SVector` state field. Both paths land `===`
  values, each leaf keeps the inner `Dual` whole and its outer partials
  are zero (`prototype/probes/p5_nested_dual.jl`).
- **U9's limit is as expected.** A `Vector{Any}` of the activation's
  `Dual`s takes step 2, and its conversion at the declared type throws
  and is framed. At a `FieldVector` root input the cause is StaticArrays'
  "constructor is missing" error, and at the state it is
  `MethodError(Float64, …)`. The suite pins both.
- **U12's pins are in.** `1.5` into an `Int` field of `m` and of `s` is
  framed with an `InexactError` cause, at resolution, at `compile_plan`
  and on a later value in the specialized `apply!`. A number type whose
  constructor from the value is missing is framed with a `MethodError`
  of that type.
- **The report's "S5" was a slip.** No seam is missing from it.

**C1, the coordinator's ruling: the frame's clause states only what its
test establishes.** The second check found that the clause on a foreign
`Dual` also fired for the activation's own `Dual` hidden in a
`Vector{Any}`, and called it "of another tag or width than the
activation's". The test behind the clause is a `MethodError` on a `Dual`
the target type does not hold. The clause now branches on whether the
target holds any `Dual`. Where it does, the value's `Dual` is "of
another tag or width than this type holds". Where it holds none, the
message says so and adds that a value whose type does not declare its
`Dual`s, such as a `Vector{Any}`, converts as a constant at the declared
type. The frame's payload and `src/conditions.jl` did not change. The
user ruled the clause's existence in U10, and its wording is within the
coordinator's remit. The user was told.

## 15. The shape built

By file, on the worktree at `138affff`. Names are given for a grep,
since the patch is the reference.

- **`src/conditions.jl`.** `_resolve_entries` reads the declared type `D`
  off the nominal activation: the nominal port type for a root input,
  the nominal declaration's field type for `x`, and `P` itself for `s`
  and `m`. `_conversion_target(P, D, V, T)` is the rule: `nothing` where
  `_accepts(P, V, T)`, else `P` where `_carries(V, ForwardDiff.Dual)`,
  else `D`. `_carries(V, S)` is U9's test. `_converted(target, entry, T)`
  replaces `_convert`. With `nothing` it returns the value as authored.
  With a type it applies the pinned refusal on the types, then
  `convert(L, v)::L`. A `MethodError` of `convert` on the entry's own
  arguments is `(false, nothing)`, what `_passes_frame` passes is
  rethrown, and any other throw is `_conversion_framing`'s
  `UserCodeFraming`, `@noinline`, shared with the hot path.
  `_seeded_into_pinned` asks `_carries(V, T)`. `Resolved.leaf_type`
  becomes `Resolved.target`. `Authored{P,L}` carries the step as `L`,
  `nothing` or the target type, with the fields `path`, `store`, `field`
  and `face` that name the leaf. Its method at `L === nothing` converts
  nothing and holds no `try`, and its other method holds the framed
  `try`. `compile_plan` bakes `Authored{entry.position, survivor.target}`
  for inputs, the state and the stores, so both paths take the step from
  the one resolution. The `Authored` docstring is rewritten, and the
  specialized `apply!`'s gains a sentence on S2.
- **`src/diagnostics.jl`.** `UserCodeFraming` gains `store` and `field`,
  `nothing` by default. `message` goes to `_conversion_frame` where
  `store` is set. It names the leaf and the type, with C1's clause.
- **`src/linearize.jl`.** The `_embed` before the default operating
  point's `scatter_cell!` goes. `_embed` stays in `src/build.jl` for the
  probe and `cell_layout`.
- **`test/`.** `test_conditions.jl` gains a section, "a condition's
  entry", with nine testsets and the fixtures `StrictPair`, `GuardedPair`,
  `MixedPair`, `Meters`, `HeldValue`, `HeldStore`, `held_world`,
  `held_homes`, `both_ways`, `both_failures`, `ForeignTag` and
  `foreign_dual`. `both_ways` applies one tree to fresh models by the
  dynamic walk and by `compile_plan` and the specialized `apply!`, and
  the tests assert the two results `===`. `test_linearize.jl`'s `about`
  pin flips into a testset, `test_trim.jl` gains one, and
  `test_diagnostics.jl` gains the payload's two fields and five
  rendering pins.

No source of `ext/` or `examples/` changes.

**Three facts of the build that took no ruling.**

- **S2.** A framed throw in the specialized `apply!` leaves the earlier
  writes standing. Trim discards its scratch, so nothing leaks there.
- **S3.** A state leaf holds no struct (§7.1), so the struct cases cover
  `u`, `s` and `m`. The state takes an `SVector`, a `Vector`, a `Tuple`,
  scalars and `Dual`s.
- **S4.** Step 1 differs in effect from step 2 only for a value that
  mixes a constant and the activation's `Dual` in a struct with no
  `convert`, as `MixedPair{Float64,D8}` into `MixedPair{D8,D8}`. For a
  constant of exactly the declared type, step 2's `convert` is the
  identity.

## 16. Measurements

On Julia 1.13.3, on the worktree, by `@ballocated` and `@belapsed`.

- **The specialized `apply!` allocates nothing** with the framing in
  place, at step 3 into a root input and step 2 into the state at `D8`.
  The suite pins it, and the existing pins on `apply!` and on a whole
  `eval!` of trim stay green.
- **The framing's cost** (`prototype/probes/p3_framing.jl`, its log
  beside it). Inside `Authored`, a conversion that cannot throw takes
  5.2 ns for steps 2 and 3 together, since the compiler drops the
  handler, and one behind a validating constructor 15.0 ns. Trim's
  step-1 plan takes 2.5 ns. With one handler at trim's boundary instead,
  the same three read 10.5, 10.6 and 7.0 ns. Every variant reads 0 B.
- **The seeded write at the default operating point**
  (`prototype/probes/p4_seeded_write.jl`), for a `LeafPose`, a
  `CountedPair` and a `Float64` root input. The statement read 2896, 512
  and 144 B with `_embed` and reads 0 B without. The loop as `_linearize`
  runs it fell from 3536, 736 and 192 B to 96, 64 and 48 B. A whole
  default `linearize` fell from 53344, 49648 and 51984 B to 49904, 48976
  and 51840 B.
- **Not taken:** the compile latency of `compile_plan` and the first
  `apply!` in a fresh process. `Authored` gained four fields and a `try`.
  The cold review measures it on the commit and on its parent.

The gate reads 11947 of 11947 on the worktree
(`prototype/probes/gate_worktree_4.log`), against 11704 on a copy of the
tip (`gate_baseline.log`). The patch accounts for +243: `conditions`
+221, `diagnostics` +10, `trim` +8 and `linearize` +4. The fixtures'
components are parametric, so the `Dual` sweep still skips 63.

## 17. What the tests pin, by property

Each mutant was applied to the worktree, seen red and reverted, with the
diff's stat equal after (`prototype/mutants/`, each script with its
log). Lines are the patched tree's.

The mutants: M1 drops step 1. M2 converts a constant at the cell's type.
M3 converts a `Dual`-carrying value at the declared type. M4 makes the
specialized path bake step 1 whatever resolution chose. M5 adds an
`InexactError` arm to `_converted`'s catch, and M6 the number fallback's
arm. M7 is M2's substitution, seen on the `Vector{Any}` pin. W1 swaps
the clause's branches, W2 drops "the type does not hold" from its test,
and W3 restores the old sentence.

- **`test_conditions.jl:859`, "a value the store's write lifts enters as
  written, with no constructor"** (§14.3, D-238, D-507). A constant
  `CountedPair` on each home at `D8` counts no construction at the
  `Dual`, and a `MixedPair` that mixes a constant and the scalar lifts.
  Red under M1, as is the `Authored{…,nothing}` pin at `:524`.
- **`:888`, "a constant of another type converts at the declared type,
  and the write lifts it"** (§14.3). `StrictPair` takes an `SVector`, a
  `Vector` and a `Tuple`, and an `Int` literal enters a `Float64` leaf
  and a `Dual` leaf, on each home. Red under M2 and M4.
- **`:915`, "a value that carries the activation's `Dual` converts at the
  cell's type"** (§14.3, §9.4). An `SVector` and a `Vector` of `Dual`s
  enter a root input and the state, and the pinned refusal holds for `m`
  and `s`. Red under M3 and M4.
- **`:934`, "a missing `convert` is `:unconvertible`, and a throw inside
  one is the owner's code"** (§14.3, §13.2). An `SVector` into `LeafPose`
  and a `Symbol` into the state are collected. `GuardedPair`'s
  validating constructor and a state `Vector` of the wrong length are
  framed. Red under M2.
- **`:961`, "a later value a conversion refuses is framed in the
  specialized `apply!`"** (§14.3, §13.2), at `D8` and at `Float64`, for
  `u`, `x`, `m` and `s`. Red under M3 and M4.
- **`:979`, "a `Dual` of another tag is refused, naming the conversion
  that cannot cross tags"** (§14.3, §9.4), on each home and both paths.
  Red under M3 and M6.
- **`:989`, "a throw inside Base's own conversion is framed too"**
  (§14.3, §13.2). Red under M5 and M6.
- **`:1015`, "a `Dual` its type does not declare reads as a constant, and
  its conversion is framed"** (§14.3). Red under M7.
- **`:1030`, "the specialized `apply!` converts on the hot path without
  allocating"** (§14.4, §9.8), with the two `Authored` types asserted.
  Red under M2, M3 and M4.
- **`test_linearize.jl:498`, "under `about` a constant enters the seeded
  cell through the store's lift, or its declared type's conversion"**
  (§14.10, §14.3, D-507). A constant `LeafPose` linearizes, a constant
  `CountedPair` counts no construction, and `StrictPair` takes an
  `SVector` and a `Vector`. Red under M2.
- **`test_trim.jl:1147`, "a decision enters a struct root input through
  its owner's conversion at the `Dual`"** (§14.3, §14.7). `CountedPair`
  and `StrictPair` root inputs converge, and `GuardedPair` frames a later
  iterate. Red under M3 and M4.
- **`test_diagnostics.jl`, the rendering**, `:1379` to `:1396`. The whole
  head of the conversion's frame is compared for a foreign `Dual` into a
  `Dual` type, a foreign `Dual` into `Float64`, the activation's `Dual`
  into a `Float64` type, and the two cases with no clause. Red under W1,
  W2 and W3.

**Not pinned by a mutant.** The `_embed` restored at the default
operating point changes no result, and section 16's figure is its
evidence. No mutant was run on U2's assertion, on `_carries`' three
arms one by one, on the order of the pinned refusal, or on the frame
being thrown and not collected. Section 20 hands these to the review.

## 18. Bookkeeping

- **Docs.** `amendment_draft.md` in this folder holds the log entry, the
  replacement text for §14.3 and §8.2, and the smaller edits, for the
  user's reading. It lands as the docs commit before the code.
- **This folder** holds a copy of what the record rests on.
  `condition_entry.patch` is the worktree's diff against `138affff`, with
  the SHA-1 `145e80e4…`. `prototype/` holds the launch prompt, the
  prototyper's notes and its three reports, `prototype/probes/` the
  probes with their logs and the two gate logs, and `prototype/mutants/`
  the ten scripts with their logs. Sections 12 and 13 cite the first
  report by its path in the scratch.
- **The code map.** The entries of `src/conditions.jl`, `src/linearize.jl`,
  `src/build.jl` and `src/diagnostics.jl` change, as the draft's last
  section says. The code commit carries them.
- **`pending.md`.** This increment's bullet retires when the arc closes.

## 19. Out of scope, as the prototype met it

Beside section 8:

- **A struct in a state field**, which §7.1 refuses at build (S3).
- **The nested `Dual` activation in the suite.** The probe of section 14
  shows it, and no test holds it.
- **A container that hides its `Dual`s** (U9). It reads as a constant by
  the rule, and the frame's message names the case.
- **Atomicity of the specialized `apply!`** under a framed throw (S2).
  No caller reads a model after such a throw.

## 20. The cold review

One high-tier agent, independent of the prototyper, reviews the code
commit against the new log entry, the spec's §8.2, §13.2, §14.3, §14.4,
§14.10 and Appendix C, and sections 2, 3 and 13 to 19 above. Its stance
is open, its probes sit outside the tree, and an empty review is
acceptable.

- **The gate** runs on the Julia floor `Project.toml` declares.
- **The sweep.** The entry states a principle, that `convert` meets a
  change of type and never a change of scalar alone. The reviewer greps
  every `convert` in `src/` and `ext/` that sits on a write path, and
  says of each that the rule covers it, or that section 8 records it, or
  shows a scalar crossing it.
- **The three steps.** It probes values the tests do not hold, on both
  paths and each home: a `Tuple` and a `NamedTuple` that mix a decision
  and a constant, a nested parametric struct, a struct with a
  non-scalar type parameter, a `Pinned` root input, an `SMatrix`, an
  enum, a `Bool` and an `Int` leaf, a bare store, and an entry under an
  `at` prefix.
- **The `Dual` test.** `_carries` must never throw. It probes a `Dual`
  inside a `Tuple`, a `NamedTuple`, a `Matrix`, a `Dict`, a `Ref`, a
  mutable struct and a `Union` parameter, and a type, a function and
  `nothing` authored as values.
- **The assertion.** A `convert` method that returns another type, at
  resolution and in the specialized `apply!`.
- **The framing.** The three exceptions `_passes_frame` passes stay
  unwrapped on both paths. A frame at resolution is thrown alone. A
  framed iterate inside `trim!` leaves the model and the report as a
  failed trim leaves them.
- **Both paths agree.** For every case it probes, the dynamic walk and
  the specialized `apply!` land `===` values or the same diagnostic.
- **The default operating point** with `_embed` gone: struct root inputs
  of each kind, a pinned one and one with a discrete consumer among
  them.
- **The messages.** Every sentence of the conversion frame's branches is
  checked at each raiser, resolution and `apply!`, for a root input and
  for a field of `x`, `s` and `m`. `:unconvertible`'s message is checked
  at its two causes.
- **The docs against the code.** No sentence of §14.3, §14.10 or
  Appendix C may still say that the entry converts every value, or name
  two cases. The `Authored` docstring and the code map agree with the
  patch.
- **Mutants.** It reverts each change alone on a scratch copy and shows a
  test goes red. The ten of section 17 are a start, and the four gaps
  that section names come first.
- **The latency.** It measures `compile_plan` and the first `apply!` in a
  fresh process, on the commit and on its parent.
- **Survivors it may accept**: a mutant of a message's wording outside
  the asserted heads, the `_embed` restored at the operating point, and
  the items of section 19, each named with its reason.

## 21. The landing and the state at the tip, 2026-12-04

The user read the record and the amendment's draft and said to go ahead.
C1 stands. So does U8, with the figure the recommendation had left out:
behind a validating constructor, the handler at trim's boundary reads
10.6 ns against 15.0 ns inside `Authored`.

- **The docs commit** is `3baf7938`. The entry took the number D-509. It
  lands the draft as written: §14.3's three steps, §8.2's obligation,
  the frame's sentences in §13.2 and Appendix C, the annotations on
  D-079, D-148, D-238 and D-507, and the migration outline's line. The
  battery passed.
- **The code commit** is `81f69487`. The patch applied clean on
  `3baf7938`, its diff's SHA-1 equal to the saved patch's. The commit
  carries the code map's entries for `src/conditions.jl`,
  `src/linearize.jl`, `src/build.jl` and `src/diagnostics.jl`.
- **The runners.** `src/diagnostics.jl` changed beyond a new kind, so the
  routing table sent the commit to the whole suite under the gate's
  flags. It reads 11947 of 11947 on the real tree (`landing/gate.log`).
- **Known and left for the review.** The patch predates the entry's
  number, so its comments and testset names cite §14.3 and D-507 where
  D-509 now rules.

Nothing is pushed. `origin/master` is at `138affff`. The cold review of
section 20 is next, in a scratch worktree of its own at
`../Redstone.jl-worktrees/condition_entry_review`, with its probes in
`../Redstone.jl-worktrees/condition_entry_review_probes/` and its notes
in `../Redstone.jl-worktrees/condition_entry_review_notes.md`. The
prototype's worktree and probes stay until the scratch is cleared.

## 22. The cold review and its rulings, 2026-12-04

The review ran on `da4bd812` in its own worktree. Its report is
`review/report_1.md`, with its launch prompt beside it. Its probes and
mutants are in `../Redstone.jl-worktrees/condition_entry_review_probes/`
until the scratch is cleared.

**What it found sound.** The gate reads 11947 of 11947. Over 284 cases
on the four homes, two activations and both paths, the two ways of
applying a plan land `===` values or the same diagnostic. `_carries`
threw on none of 35 kinds of value. The default operating point lands
what `_embed` landed, for ten kinds of root input. No other `convert`
on a write path crosses a scalar. Of its 18 mutants, 9 went red.

**The findings and the coordinator's rulings.**

- **F1, accepted.** No test pins that the pinned refusal runs before the
  conversion. With the check moved after it, a `convert` that drops the
  partials lands a decision as a constant in a frozen field, with no
  error. The fix adds the pin. U11's stated reason for the order did not
  hold: the hint survives the move. The order guards the conversion
  that succeeds by dropping partials, and D-509's Rationale and §14.3
  now say so.
- **F2, accepted.** No test pins U2's assertion on either path. Without
  it the dynamic walk throws a raw `MethodError` from inside the store's
  write. The fix pins a `convert` that returns another type, at
  resolution and on a later value in the specialized `apply!`.
- **F3, accepted.** No test pins that only a `MethodError` on the entry's
  own arguments is `:unconvertible`. The fix pins a `NamedTuple` with a
  `Symbol` field as framed.
- **F4, accepted.** No test pins the three exceptions `_passes_frame`
  passes, at resolution or on the hot path. The fix pins an
  `InterruptException` arriving raw on both.
- **F5, the wording kept and the limit recorded.** A `Dual` of the
  activation's tag and another width throws from inside ForwardDiff's
  `Partials` conversion with no `Dual` among the error's arguments, so
  the frame carries no clause. Nothing false is said where the clause
  fires. An arm for that case would rest on ForwardDiff's internals. A
  comment at the clause states the limit.
- **F6, ruled as C2: the `Dual` test reads a `Union` parameter through
  its members.** A `Vector{Union{Nothing,D8}}` read as a constant, and
  the frame told it that its type declares no `Dual`. D-509's "a type
  parameter at any depth carries one" reads naturally as covering it,
  so the code conforms: such a value takes step 3. A parameter that is
  itself a `Dual` type, an abstract one included, carries one too. The
  entry and §14.3 name the `Union`'s members. The user is told, since
  the review called it a change of the rule.
- **F7, accepted.** `companions/linearization_walkthrough.md` quoted the
  removed `Authored` method and described one converter per leaf. Its
  section 4.3 is rewritten around the first step.
- **F8, accepted.** §14.7 and `trim!`'s docstring listed no throw of a
  conversion. A refused later iterate arrives as the conversion's frame,
  names no evaluation and leaves the simulation as it was. Both now say
  so.
- **F9, accepted as sized.** Three test names cite D-507 for the entry's
  rule and take D-509. Two source comments gain D-509 beside D-507.
- **F10, accepted.** A comment naming §14.3's "converter table", and
  three spec sentences: the `:unconvertible` check, the dynamic plan's
  "converted values" and Appendix C's "build" on the frame's row.
- **The bits-leaf arm of `_carries`**, whose mutant survived. The fix
  adds a pin on a bits struct that holds a `Dual` in a field no
  parameter names.

**Survivors accepted.** The `V <: S` arm of `_carries` dropped, which
differs only for a `Dual` that is not a bits type. The `_embed` restored
at the default operating point, which changes no result.

**The latency**, which section 16 left to the review. In a fresh
process, the first `compile_plan` of a seven-leaf tree takes 0.476 s
against 0.398 s on the parent, a rise of 78 ms or 20%. The first
specialized `apply!` takes 52.8 ms against 56.9 ms. The cost is paid
once per condition shape. No ruling changes on it, and the user is
told.

**The docs fixes** landed as their own commit, named in section 23 when
the fix lands. The fixer takes the tests, C2 and the comments, in a
scratch worktree at `../Redstone.jl-worktrees/condition_entry_fix`.

## 23. The fix commit, 2026-12-04

One fresh high-tier fixer worked in
`../Redstone.jl-worktrees/condition_entry_fix` at `79ac2a22`, from
section 22 and the review's report. It reported every item done and no
conflict with a ruling. Its report and prompt are in `fix/`, and its
patch is `condition_entry_fix.patch`, SHA-1 `5b1ec3a7…`, six files with
141 lines added and 13 removed.

- **The docs fixes** are `9a933639` and `377f9fbf`: §14.3's reason for
  the pinned refusal's order, its `Union` phrase and its two looser
  sentences, §14.7's sentence on the conversion's frame, Appendix C's
  row, the walkthrough's section 4.3, and three sentences in D-509's
  Rationale.
- **The code commit** is `bdcdfc1a`, "Fix the condition-entry
  increment's review findings". The patch applied clean on `377f9fbf`.
- **The new pins**, all in `test_conditions.jl`'s section, lines of the
  patched tree, each with the mutant seen red (`fix/mutants/summary.txt`):
  - `:971`, a `Dual` the type declares through a `Union`, an abstract
    parameter or a bits field converts at the cell's type. Red under the
    bits-leaf arm dropped, the `Union` arm returning false and the
    `UnionAll` arm returning false.
  - `:991`, the pinned refusal runs on the types before a conversion
    that would drop the partials. Red under the refusal moved after the
    conversion.
  - `:1047`, a conversion that returns another type is framed, its cause
    the assertion's `TypeError`, at resolution and on a later value in
    the specialized `apply!`. Red under the assertion dropped on either
    path.
  - `:1068`, a `MethodError` met inside a conversion is framed. Red under
    the check on the entry's own arguments dropped.
  - `:1080`, an interrupt inside a conversion passes raw, at resolution
    and in the specialized `apply!`. Red under either `rethrow` dropped.
- **C2 as built.** `_carries` hands each type parameter to
  `_parameter_carries`: a `DataType` recurses, a `Union` is read through
  `Base.uniontypes`, a `UnionAll` holds where it is a subtype of the
  type asked for, and anything else holds none. It threw on none of 58
  kinds of type (`fix/p_c2.jl`). A `Vector{Union{Nothing,D8}}` of
  `Dual`s takes step 3 and lands with its partials. With a `nothing`
  among its elements it is framed on `u` and `x` and `:unconvertible` on
  `m` and `s`.
- **A limit the fixer raised, kept and recorded.** A vector of the
  abstract `Dual` carries a `Dual` but not the activation's by its type,
  so the pinned refusal does not meet it at a frozen field, as it does
  not meet a `Vector{Any}`. A test by `typeintersect` would catch the
  first and never the second. D-509's Rationale states the limit. The
  user was told.
- **Elsewhere.** `trim!`'s docstring states the conversion's frame among
  its throws. Three test names and two comments cite D-509. Two comments
  state F5's limit and name §14.3's table of steps.
- **The gate** read 12023 of 12023 in the fixer's worktree
  (`fix/gate.log`) and on the real tree with the patch applied
  (`fix/landing_gate.log`), 76 more than before: `conditions` rose from
  409 to 485.

Section 24 has the delta check.

## 24. The delta check and the state at the tip, 2026-12-04

The reviewer, resumed with its context, verified `da4bd812` to
`bdcdfc1a`. Its answer is `review/report_2_delta.md`.

- **Every prior finding is closed**, F5 as ruled and F7 apart from the
  nit below. Nothing in the code's delta traces to no finding.
- **The seven mutants that survived the first review are red** on the
  fix, and so are its own two on C2's `Union` and `UnionAll` arms.
- **C2 by its own probe.** `_carries` throws on none of its hostile
  parameters. A full `Vector{Union{Nothing,D8}}` takes step 3 on both
  paths with its partials, and is refused for `m` and `s`. Its 284 step
  cases are byte-identical to the first review's, so C2 changes no step
  for them.
- **The abstract-`Dual` limit.** It found the record accurate and
  reproduced the stake: with a `convert` that accepts an
  `AbstractVector{<:Dual}` and keeps the values, a decision lands as a
  constant in a frozen field. `Vector{Real}`, `Some{Dual}` and a struct
  with an abstract field are of the same class. It advised against a
  wider refusal, which would turn a foreign tag's `Dual` into
  `:unconvertible` where the suite pins a frame.
- **D1, a nit, fixed.** The walkthrough said the plan writes every trim
  decision as authored. A decision in a struct root input converts at
  the cell's type. The sentence now says both, in `3b9a8148`.
- **The gate** was not run again: the fixer ran it on this content and
  the suite read the same 12023 on the real tree.

**The state at the tip.** The arc sits on `138affff`, which is
`origin/master`, and nothing is pushed.

| commit | what |
|---|---|
| `3baf7938` | docs: D-509, §14.3, §8.2, §13.2, Appendix C, annotations |
| `81f69487` | code: the entry's rule, the frame, the operating point |
| `9a933639`, `377f9fbf`, `3b9a8148` | docs: the review's fixes and D1 |
| `bdcdfc1a` | code: the review's fixes |

The record's own commits sit between them. What is open: the user's
diff of the arc, then the push, then the scratch. The scratch is three
worktrees under `../Redstone.jl-worktrees/`, `condition_entry`,
`condition_entry_review`, `condition_entry_fix` and none other, with
`condition_entry_probes/`, `condition_entry_review_probes/`,
`condition_entry_fix_probes/`, the three agents' notes and
`condition_entry_report.md` beside them. This folder already holds what
the record rests on from the prototype and the fix. The review's probes
are copied in before the scratch is cleared.

## 25. The push and the scratch, 2026-12-05

The user diff-verified the arc and said to close it.

- **A correction to sections 21 and 24.** They state that `origin/master`
  sat at `138affff`. It did not. A push by another session had already
  carried `956242b2`, this increment's launch record, and the user's
  README edit `6080f75d` sat on it. A peer session's commit `ec100dbc`,
  which retires the inspector's format 3.0 bullet, sat inside the arc on
  the shared tree. The user approved pushing it with the arc.
- **The push.** `6080f75d..037b47cf`, on 2026-12-05. It carried the
  arc's fifteen commits and `ec100dbc`.
- **What the record rests on** is in this folder: the prototype's patch,
  probes, mutants, notes, prompt and three reports in `prototype/`; the
  review's prompt, its two reports, its notes, probes and mutant scripts
  in `review/`; the fixer's patch, prompt, report, probe, mutant runner
  and summary in `fix/`. Sections 12 to 14 and 22 cite some of them by
  their old paths in the scratch, under `condition_entry_probes/` and
  `condition_entry_review_probes/`, where the same file names now sit
  under `prototype/probes/` and `review/probes/`.
- **The scratch.** The three worktrees went by `git worktree remove`. The
  prototype's and the fixer's held uncommitted diffs, each byte-equal to
  its saved patch, so they went with `--force` after that check. The
  review's was clean. Their probe folders, the three agents' notes and
  the saved report were deleted by path. No branch was made.
  `../Redstone.jl-worktrees/` is empty on this machine.

The increment is closed. Its `pending.md` bullet is retired. The
abstract-`Dual` limit lives in D-509's Rationale, F5's in a comment at
the frame's clause, and the latency in section 22. None of them took a
bullet.

