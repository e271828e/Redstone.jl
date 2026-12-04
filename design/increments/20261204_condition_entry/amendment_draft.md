# Draft: the docs amendment for U1 to U12

The texts the docs commit of this increment lands, drafted on 2026-12-04
at `0ecdf219` for the user's reading. Nothing here is in the spec or the
log yet. Citations are bare, as `linkify.jl` expects them, and the entry's
number is `D-5xx` until the commit takes the next free one. Line numbers
are `git show 0ecdf219:design/spec.md`'s.

## 1. The log entry

<!-- begin: log-entry -->
### D-5xx — Convert at a condition's entry only what the store's write cannot lift

**Status.** ratified

**Position.** A condition's entry converts a value only where the store's
write cannot lift it. The bundled rulings:

- A value the store accepts at the cell's or field's type, by D-238's
  relation, is written as authored, and the write lifts its `Float64`
  leaves.
- Any other value that carries no `Dual` is converted at the declared
  type, which is the cell's type at `Float64`, and the write lifts the
  result.
- A value that carries a `Dual`, of any tag, is converted at the cell's or
  field's type.
- The rule serves a root input and every field of `x`, `s` and `m`.
- The step is decided on the types alone, and both ways of applying a plan
  take it from one resolution.
- A type carries a `Dual` when it is one, when a type parameter at any
  depth carries one, or when it is a bits type with a `Dual` leaf.
- The result of a conversion is asserted to be of the type asked for.
- A value with no `convert` method for the entry's own arguments is
  `:unconvertible`. So is the activation's `Dual` bound for a type that
  holds none, refused on the types before any conversion runs.
- Any other throw from inside a conversion is `UserCodeFraming`, naming
  `convert`, the leaf and the type. It is thrown fail-fast at resolution
  and from the specialized `apply!`.
- A type that user code builds at the activation scalar must be buildable
  at it. A stage's return and a condition's conversion of a value that
  carries the scalar are such builds. The store asks nothing of a type
  whose value no code builds there.

Amends D-079, D-148, D-238 and D-507.

**Spec.** §8.2, §13.2, §14.3, Appendix C

**Rationale.** A value written at `Float64` reaches a cell at a `Dual` in
one of two ways. `convert` dispatches to the methods a type's owner or a
package defines. The store's write reads the value's fields by position
and stores each leaf into a buffer of the cell's element type, so a
`Float64` becomes a zero-partial `Dual` and no constructor runs. D-507
took the second way for `linearize`'s default operating point and left a
condition's entry on the first, for every value. Under `about` and in
trim, a constant plain parametric struct root input was therefore
`:unconvertible`, since such a struct has no `convert` between its
instantiations, and a constant `FieldVector` was built through its
author's constructor at the `Dual`.

D-507's ruling could not be applied to the entry by its letter. Trim seeds
its decisions as `Dual`s, and a condition writes them into root inputs. A
lift from the declared type refuses such a value. The principle under the
ruling is narrower: the store, not an author's constructor, carries a
value across the scalar boundary. A `Dual` into a `Dual` cell crosses no
boundary, and a value of another type needs a conversion whatever its
scalar.

`convert` is not one of the calls D-507 removed. Those were calls whose
meaning the framework presumed, a zero-argument constructor as a default
and a constructor on the fields as a rebuild. A `convert` method states
its meaning, this value as that type, and its owner answers for it. How
the owner implements it, a constructor included, is the owner's business.
The rule therefore keeps `convert` for a change of type and never asks it
for a change of scalar alone.

A constant converts at the declared type because an owner's conversion may
not accept the scalar. Measured on StaticArrays 1.9.25 and Julia 1.13.3,
the conversion of an `SVector` of `Float64`s into a `FieldVector` at a
`Dual` type hands the `Float64`s to the author's constructor at that
type. A constructor typed on its scalar, taking `(a::T, b::T)`, throws
there, and the same type converts from an `SVector` of `Dual`s. At the
declared type no `Dual` reaches the owner's code, and the write lifts the
result.

The first step differs in effect from the second only for a value that
mixes a constant with the activation's scalar in a struct with no
`convert`. The store lifts it, and the entry refused it before. For a
constant of exactly the declared type the second step's conversion is the
identity.

The test for a `Dual` reads the type and its parameters. The walk's leaf
list throws on a type authored as a value and reads a `Vector`'s elements
as its memory reference, so it serves only for a bits type. A container
that does not declare its elements' type, such as a `Vector{Any}`, hides
its `Dual`s from the test. It reads as a constant, its conversion at the
declared type throws, and the throw is framed.

ForwardDiff's `convert` checks no tag. A `Dual` of another tag bound for
the activation's scalar throws a `MethodError` from inside ForwardDiff,
and the frame's message names the case. An inner tag's `Dual` at a nested
`Dual` activation is no such case. Measured, it takes the third step and
lands as a constant of the outer differentiation, the inner `Dual` whole.

The frame sits inside the baked write, around the conversion, and the
first step's write has none. Measured, every variant allocates nothing. A
conversion that cannot throw costs 5.2 ns, since the compiler drops the
handler, and one behind a validating constructor 15.0 ns. The frame names
the leaf and serves every caller of a compiled plan.

Only a missing `convert` method for the entry's own arguments is
`:unconvertible`. An `InexactError`, as `1.5` for an `Int` field, and a
missing constructor behind Base's fallback `convert(L, v) = L(v)` are
throws from inside a conversion and are framed, where the entry read both
as `:unconvertible` before. One rule then serves both ways of applying a
plan, of which the specialized one can only frame.

D-079 stated the obligation to be constructible at the walked type for
every Tier-1 type. Since D-507 the store lifts a root input's value with
no constructor, so nothing builds a declared type at the scalar unless a
stage returns it or a condition converts a value that carries the scalar
into it. The obligation is restated for those builds.

At the default operating point the write lifts the checkpoint's value by
itself, so the lift that preceded it went. Measured on a plain struct, a
`FieldVector` and a `Float64` root input, that statement allocated 2896,
512 and 144 B before and nothing after.

The probes are in `increments/20261204_condition_entry/`.

**Rejected.**
- *The store's lift before every entry's write:* D-507's ruling applied to
  the letter. A lift from the declared type refuses a decision's `Dual`,
  and it refuses a value of another type.
- *The entry held to D-238's relation alone:* it refuses a value of
  another type and a literal `0`, both of which a condition has always
  taken.
- *A lenient arm for numbers inside the accept relation:* the relation
  serves every table write, where a number of another type is a fault
  (D-053).
- *`convert` at the cell's type for a constant:* it runs the owner's
  conversion at a scalar the owner may not accept.
- *The obligation enforced for every declared type, by calling its
  constructor at the `Dual`:* the framework would call a constructor it
  does not own, which D-507 ended, to enforce what nothing depends on.
- *One handler at trim's hosting boundary:* it costs every iteration, 2.5
  to 7.0 ns on a plan that converts nothing, names no leaf, and frames
  trim alone.
- *The walk's leaf list as the test for a `Dual`:* it throws on a type
  authored as a value and misses a `Vector`'s elements.
- *A refusal on the types of a `Dual` whose tag is not the activation's:*
  it would refuse an inner tag's `Dual` at a nested activation, which
  converts.
- *An `InexactError` and a number's missing constructor read as
  `:unconvertible`:* two arms at resolution that the specialized path
  cannot mirror. The second also catches a foreign `Dual` bound for a
  `Float64` leaf and hides its cause.
- *The conversion's frame collected with the condition's violations:* a
  throw in the owner's code is not a violation of the condition.
<!-- end: log-entry -->

## 2. §14.3, lines 13687 to 13720

From "**The converter is baked now" through "wherever it is linearized."

<!-- begin: s14-3 -->
**A condition's entry converts only a value the store's write cannot
lift** (D-5xx). An entry is a value authored for a root input or for a
field of `x`, `s` or `m`. Three types decide its treatment. `P` is the
type of the cell or field at the activation's scalar `T`. `D` is the
declared type, which is `P` at `Float64`. `V` is the type of the authored
value. The entry takes the first step that applies.

| step | applies when | what the entry writes |
|---|---|---|
| 1 | the store accepts `V` at `P` by the embed-accept relation (§9.5, D-238) | the value as authored |
| 2 | `V` carries no `Dual` | `convert(D, value)` |
| 3 | `V` carries a `Dual` | `convert(P, value)` |

Every step ends in the same write. The write lifts each `Float64` leaf to
the scalar where `P` holds the scalar, leaf by leaf, and calls no
constructor (§7.1, D-507). `convert` therefore meets a change of type and
never a change of scalar alone.

Step 1 takes a held constant of the declared type. Against a non-nominal
activation's [scratch](#g-scratch) (mutable working storage whose contents
are never authoritative), the write's lift is the `Float64 → Dual`
zero-partial embedding. That embedding is semantically exact for a held
constant, and for nothing else. "Held at the operating point" *is* zero
partials. Zero partials are the whole of a linearization operating-point
condition, which is authored decision-free (§14.10). The default operating
point of `linearize` writes each root input's checkpoint value the same
way (§14.10). Step 1 also takes a value that mixes constants with the
activation's scalar, where `P` holds the scalar at those positions.

Step 2 takes a constant of another type and converts it at the type its
owner declared. No `Dual` reaches the owner's code there. An authored
`SVector(1.0, 0.0)` becomes a `Pose2{Float64}` root input, where `Pose2`
is an illustrative planar pose, a `FieldVector` of two coordinates. The
write then lifts the result. A literal `0` for a `Float64` leaf becomes
`0.0` the same way.

Step 3 takes a decision-descended value. Under a `Dual`-seeded evaluation
of a type-stable `trim_condition(d)`, every decision-descended value
carries the `Dual` in its type (§14.7). Such a value converts at the
cell's type, through the type's ordinary `convert` methods at that scalar.
An authored `RQuat` (an illustrative unit-quaternion type for rotations)
of `Dual`s becomes the `SVector{4}` state leaf at `Dual`, with the
partials flowing through untouched. That untouched flow of partials is
what makes the seeded decisions reach the [sweep](#g-sweep) at all. **A
value carries a `Dual` when its type says so** (D-5xx). The type says so
when it is a `Dual`, when a type parameter at any depth carries one, or
when it is a bits type with a `Dual` leaf. The test asks for a `Dual` of
any tag.

At the [nominal](#g-nominal) activation (the `Float64` one), `P` is `D`
and steps 2 and 3 are the same ordinary conversion. An authored `RQuat`
value becomes the `SVector{4}` state leaf it initializes. The `s` and `m`
stores hold one type at every activation, so the same holds of their
fields everywhere.

**The step is baked now, selected per leaf from the value's type in the
resolved shape** (D-065, D-148). Leaf types are shape facts, carried by
the tree type along with the full nesting and every field name (§14.4).
Selection therefore consults no runtime fact and stays a resolution-time
bake. Both ways of applying a plan take the step from the one resolution.
**The result of a conversion is asserted to be of the type asked for**
(D-5xx), since Base does not hold `convert` to its target and the write
reads fields by position.

Two values are `:unconvertible`. One has no `convert` method for the
entry's own arguments. The other carries the activation's `Dual` and is
bound for a type that holds none, such as a field of `s`. It is refused on
the types before any conversion runs. **A throw from inside a conversion
is framed as `UserCodeFraming`** (§13.2, D-5xx), naming `convert`, the
leaf and the type. A conversion is its owner's code, and Base's own
conversions count. A `1.5` for an `Int` field throws an `InexactError` and
is framed. The frame is thrown alone at resolution. The specialized
`apply!` throws it too when a later value is refused, as when a validating
constructor accepts a trim's first iterate and refuses a later one. A
`Dual` of another differentiation, one whose tag is not the activation's,
converts to no scalar of the activation. Its conversion throws inside
ForwardDiff, and the frame's message says so.
<!-- end: s14-3 -->

## 3. §8.2, lines 3469 to 3473

From "The companion obligation" through "its own name in the message."

<!-- begin: s8-2 -->
The companion obligation is constructibility at `T` where a value is built
there. **A type that user code builds at the activation scalar must be
buildable at it** (D-079, D-5xx). A stage's return and a condition's
conversion of a value that carries the scalar are such builds (§14.3). The
`Dual` probe runs every stage at the activation, so a constructor that
cannot accept the scalar fails there, framed as the stage's code. The
store lifts a value no code builds, such as a root input's, leaf by leaf
with no constructor, and asks nothing of its type.
<!-- end: s8-2 -->

## 4. The smaller edits

- **§14.3's opening**, line 13638: "the converter rule with its two cases"
  becomes "the entry's rule with its three steps".
- **§14.3's check list**, line 13651: "the value type is convertible to the
  declared leaf type" becomes "the value enters its leaf as authored or
  converted, by the entry's rule below".
- **§13.2**, after "path and no face (§9.3, D-501).":

  > A conversion that a condition's entry runs is framed as well, at
  > resolution and in the specialized `apply!`. That frame carries the leaf
  > the value entered and the type converted to (§14.3, D-5xx).

- **Appendix C, the `UserCodeFraming` row**, after its last sentence:

  > The frame of a conversion at a condition's entry carries the store, the
  > field or the face, and the type converted to. A service raises it, at
  > resolution or from the specialized `apply!` (§14.3, D-5xx).

- **Annotations in the log**, each dated 2026-12-04 and placed before the
  entry's Rejected list:
  - D-079: amended by D-5xx. The obligation binds a type that user code
    builds at the walked scalar, a stage's return or a condition's
    conversion of a value that carries the scalar. The store lifts a root
    input's value with no constructor (D-507) and asks nothing of its
    type.
  - D-148: amended by D-5xx. The selection reads the authored value's
    type, in three steps. A held constant the store accepts is written as
    authored and lifted by the write, a constant of another type converts
    at the declared type first, and a value that carries a `Dual` keeps
    case (i).
  - D-238: amended by D-5xx. The relation also admits a condition's value.
    An entry it accepts is written as authored, and any other is converted
    first.
  - D-507: amended by D-5xx. A condition's entry writes a value the store
    accepts as authored and converts a constant at its declared type. The
    Rationale's limit on a condition's root-input entry no longer holds.
    Under `about` and in trim a constant plain parametric struct root
    input enters by the lift, and a constant `FieldVector` meets no
    constructor at the `Dual`.
- **`companions/migration_outline.md`**, line 32: "constructor discipline
  that admits the walked scalar" gains "where a stage builds the value".

## 5. With the code commit

- **The code map.** `src/conditions.jl` gains a bullet on the entry's
  converter: `_conversion_target`, `_carries`, `_converted`,
  `_conversion_framing`, and `Authored{P,L}` with its baked step.
  `src/linearize.jl`'s bullet on the default point says the value is
  written as it stands and the scatter lifts it. `src/build.jl`'s bullet
  on `_embed` loses its sentence on the default operating point.
  `src/diagnostics.jl`'s bullet on `UserCodeFraming` names the conversion
  frame and its `store` and `field` fields.
- **`pending.md`.** This increment's bullet retires when the arc closes.
