# Notes: the framework calls no constructor of a type it does not own

The record of the analysis and the rulings that precede this increment's
prototype. The session `signal-types` drafted it on 2026-12-03 and
committed it on `5d2a9a00`. No prototype exists yet. The increment
replaces change 1 of `../20261203_walk_refusals/notes_walk_refusals.md`
and supersedes D-503 and D-505, whose arc is
`../20261202_probe_value/notes_probe_value.md`.

## 1. What the analysis found

The user asked whether a simpler design exists for the reconstruction,
retyping and probing of signal types, after a week of corner cases. The
analysis read `src/leaves.jl`, `src/declare.jl` and `src/build.jl` at
`3a8c40f2`.

The framework runs code of a type it does not own, or guesses at it, at
three sites:

| Site | Where | What it calls |
|---|---|---|
| the gather | `_reconstruct_expr`, `_mreconstruct_expr` | `P(fields...)`, on every read of a cell and of a state |
| the lift | `_embed`, through `reconstruct` | `P(fields...)` at the activation's scalar |
| the chain | `probe_value`'s struct arm | `P()`, the unparameterized name's `P()`, then `P(fields...)` on the fields' probe values, with a throw read as a refusal |

Each guess has failed on some type:

| Type | Guess that failed | Entry or item |
|---|---|---|
| `Q4`, with a zero-argument inner constructor alone | a positional constructor exists | walk refusals, change 1 |
| `WR{T}`, with its constructor on the name alone | the concrete type has the constructor | walk refusals, change 1 |
| a normalizing `RQuat` | a constructor that returns has kept its invariant | D-503 |
| a default written as `RQuat()` | the declared type owns its `P()` | D-503 |
| a partial `@kwdef` | a `P()` that exists returns | D-501 |
| `NamedTuple()` | a `P()` returns the declared type | D-503 |
| a promoting vararg constructor | a method that takes no argument is a default | D-505 |

`retype` is not such a site. It maps a type to a type by parameter
substitution and calls no method of the type. Its one assumption is that
a `Float64` parameter follows the scalar. The author writes that position
and opts out with a concrete field or with `Pinned`.

## 2. The two cuts

**Cut A. The store calls no constructor.** The struct arm of both
builders emits `Expr(:new, P, args...)` in place of `Expr(:call, P,
args...)`. A gather reads back a value its producer built. The `Tuple`
and `NamedTuple` arms keep Base's forms. With it go the lift's frame in
`cell_layout` and the lift branch of `_probe_value_frame`.

**Cut B. The chain guesses nothing about a struct.** The framework's
methods value a real, an enum, a static array, a `Tuple` and a
`NamedTuple`. A struct's owner states its value through a `probe_value`
method. The `P()` arm, `_construct` and `_refusing` go. A miss is a
struct with no method.

**The cuts are one increment.** `_construct` goes through `reconstruct`.
Under Cut A alone the chain's refusal test vanishes, and a clamped type
at a root input takes a zero in silence.

**Piracy.** A foreign type sits in one of three positions. In a plain
container or as a number, the framework's own methods value it. Inside a
struct the author owns, the author's method builds the whole value. At
the face itself, or directly under a plain container, nobody can write a
lawful method, and the remedy is a wrapper struct.

## 3. What is settled

The user's rulings, on 2026-12-03:

- **N1. The chain is strict.** Asked to weigh the strict chain against
  one that keeps a fallback to the fields, the user chose the strict one:
  "I value strictness, clarity and control over convenience. This is
  reflected in the framework's design philosophy."
- **N2. The two arcs in flight stop now.** Neither lands the superseded
  work to have it reverted. The walk refusals are rescoped to changes 2
  and 3. The probe value arc is parked with its delta check and the
  user's diff-verification of `8f757f2b` deferred. Both sessions were
  told on the user's go.

The coordinator's readings of N1, which the user ratified together the
same day:

- **N3.** Cut A lands with the strict chain.
- **N4.** `probe_value` is the one seam. The `P()` arm goes whole, the
  declared type's own included.
- **N5.** No second-argument seam. A foreign struct at the face takes a
  wrapper, and the message says so.
- **N6.** A `Char` field is refused at placement with its position, and
  is not stored as a leaf.
- **N7.** The checks deferred by N2 come due again if the prototype
  meets a blocker, since D-503 would then stand.

A later ruling of the user's, the same day:

- **N8. The `Real` arm widens to `Number`.** A `Number` takes `zero`,
  which its owner defined, so a `Complex` needs no method and the
  framework adopts no Base type by name. The walk's atom stays a `Real`.

## 4. What falls elsewhere

- Change 1 of the walk refusals' S1, the constructor check in `place!`,
  and S2, the walk's call of the concrete type's constructor. Changes 2
  and 3, S3 and S4 stand.
- D-503 and D-505, superseded. D-501 is amended: its last arm, its
  `:refused` reason and the lift's frame go.
- `8f757f2b` and `e84c4d29` stay in history. This increment's diff
  deletes their lines.

Both sessions acted on N2 the same day. `walk-refusals` saved its full
prototype as a patch and reduced it to changes 2 and 3. Its prototyper's
notes say neither leans on change 1. `root-input-probes` parked its
bullet as `0f0cc861`, with its running delta check left to finish and
no fixer. This increment's prototype is cut at the walk refusals' code
commit, ahead of their review.

## 5. What the prototype's readings will meet

None of these is ruled. On three of them the user agreed, on 2026-12-03,
to the reading the prototype tests, and each says so.

- The enum arm keeps the first instance. It is the one value the
  framework still picks, and every instance of an enum is valid.
- **The store takes no array arm**, the reading the user agreed to test.
  Under Cut A alone the array arm still calls `P(elements...)`, and for
  a `FieldVector` subtype that is the author's constructor. One with no
  positional constructor fails there today
  (`probes/p03_fieldvector_child`). An `SArray` is a struct of one tuple
  field. The struct arm finds the same leaves in the same order, and
  `new` rebuilds it as its own constructor does, with no allocation
  (`probes/p04_sarray_struct`). The array arms of `nleaves`,
  `leaf_types`, the two rebuild builders, the two flatten builders,
  `_leaf_values` and `_mutable_position` then go. `SArray` keeps an arm
  in `leaf_names`, for the index spelling of a leaf address, and a
  method in the chain, as a plain container with no invariant. A
  `FieldVector` subtype is then a struct like any other: rebuilt with
  `new`, named by its fields and valued by its owner. Left to read:
  - a malformed `SArray` type, whose length and stored tuple disagree,
    which the walk would lay out;
  - where the walk refusals' storage check sits once `_mutable_position`
    has no array arm, and what a `SizedVector` then is;
  - the allocation testsets on real models.
- **A function type is one opaque leaf, whatever it captures**, the
  reading the user agreed to test in place of a ban. Today a closure's
  treatment follows its captures. One that captures a `Float64` is
  walked, builds and fails at `init!`. One that captures a `String` is
  an opaque leaf and runs. One that captures nothing has no leaves
  (`probes/p05_closure_port`). `new` rebuilds the first at `Float64` and
  at a `Dual` (`probes/p06_closure_new`), so Cut A alone would admit it
  as a walked value, while §13.9 and D-433 mark a function type opaque
  in the descriptor. A ban on `P <: Function` was set aside. It would
  retire D-433's row, and it would refuse a named callable struct, which
  is a field handle by the glossary. Owed before a ruling: a probe of
  `retype` on a captured `Float64`, which is a type parameter, at a
  `Dual` activation.
- `new` does not convert. A leaf of another type throws a `TypeError`
  where `P(args...)` converted. `_embed`, `retype_value` and
  `_drop_partials` pass exact types by the code's reading.
- The `Char` refusal: its reason, how the position is spelled, and
  whether `Ptr` and a user's `primitive type` take it too.
- Whether a `zero` that throws is framed as a throw out of
  `probe_value`, or stays a miss.
- `MissingProbeValue`'s fields and its message, with the wrapper named
  for a type the reader does not own.
- The fixtures of `test_build.jl`'s probe value testset that flip from a
  value to a miss, and the pins that retire.
- Whether an example or a companion has a struct root input the chain
  values today with no method. `examples/src/longitudinal.jl` declares
  scalars alone.
- A value written leaf by leaf. The stepper advances the flat state
  buffer and linearization seeds single sites of it, so a struct read
  back after either was built by no constructor. By the code's reading a
  constructor acts on such a read today: a validating one throws and a
  normalizing one projects. Cut A ends both, and `x_projection` is where
  an invariant is restored. No probe has observed either effect. A port
  that is no root input is written whole from a stage's return, and is
  unaffected.

## 6. What the docs owe

- §9.3's chain paragraphs, rewritten, and its didactic message.
- A sentence in §4.3 or §7.1 that the store rebuilds a value without
  its constructor, and what placement refuses for it.
- §13.2 and Appendix C, for the frames and reasons that go and the one
  that arrives.
- A log entry that amends D-501 and supersedes D-503 and D-505. Its
  rejected alternatives: the fallback to the fields built without a
  constructor, the declared type's own `P()` kept as an arm, the
  second-argument seam, and Base types adopted by name.
- The two bullets of `../../pending.md`'s work order.

## 7. The probes

All ran on Julia 1.13.3. None loads Redstone.

- `probes/p01_new_rebuild.jl`, `.out`: a rebuild through `Expr(:new)`
  of `Q4`, `WR{T}`, a normalizing struct and a nested struct, at
  `Float64` and at a `Dual`. All rebuild, the normalizing one with its
  leaves untouched, the nested one with zero allocations and an inferred
  type.
- `probes/p02_new_any.jl`, `.out`: the same rebuild from an `Any[]`
  buffer. A leaf of the wrong type throws `TypeError: in new`.
  `Expr(:new, Char)` returns uninitialized bits with no error, `'\0'`
  in the recorded run and `'\x10\x01\xe4\xb0'` in an earlier one.
- `probes/p03_fieldvector_child.jl`, `.out`: the walk's call on a
  `FieldVector` whose only constructor takes no argument. It is the walk
  refusals' prototyper's `w01b_fieldvector_child`, copied from its
  scratch.
- `probes/p04_sarray_struct.jl`, `.out`: an `SArray` walked as a struct,
  on StaticArrays 1.9.25. A vector, a matrix, a vector of vectors and a
  `Dual` vector keep their leaves and order, and a struct of two static
  arrays comes back `===` to the constructor's.
- `probes/p05_closure_port.jl`, `.out`, `.tip.out`: three closures as
  port values, at the tip and on the walk refusals' prototype with its
  change 1. It is that prototyper's `w05_closure`, copied from its
  scratch, and it ran against that worktree.
- `probes/p06_closure_new.jl`, `.out`: a closure that captures a
  `Float64`, rebuilt through `Expr(:new)` at `Float64` and at a `Dual`.

StructArrays rebuilds a concrete struct the same way, in
`bypass_constructor`.

## 8. Out of scope

- The second-argument seam, `probe_value(::Type{P}, context)`. With the
  root as context it fails for a `Group` root, and with the consuming
  primitive it fails for a generic library consumer. It waits for a
  model that needs it.
- `retype`, with a parameter that is `Float64` and types no field.
- The heap reals, as in the walk refusals' S4.
