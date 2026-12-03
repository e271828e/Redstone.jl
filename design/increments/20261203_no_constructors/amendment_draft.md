# Draft: the docs amendment for N1 to N8

Not in the tree. Citations are bare, as written before `linkify.jl`. The
entry's number is whatever is free when it lands, `D-5xx` here. D-506 went
to the walk refusals, so it is D-507 or later. The two
readings under test, the store's array arm and the function type, are
left out.

## 1. The log entry

### D-5xx — Call no constructor of a struct the framework does not own, in the store or in `probe_value`'s chain

**Status.** ratified

**Position.** The framework calls no constructor of a struct it does not own.
The bundled rulings:

- The store rebuilds a struct from its leaves without calling its
  constructor, at every gather and at the lift. A `Tuple` and a `NamedTuple`
  keep their own forms.
- `probe_value`'s framework methods value a `Number` by its `zero`, an enum by
  its first instance, and a static array, a `Tuple` and a `NamedTuple` from
  their parts' probe values.
- A struct's probe value is its owner's to state, through a `probe_value`
  method. The chain consults no zero-argument constructor and builds no struct
  from its fields' probe values.
- A struct with no method is `MissingProbeValue`, at any depth. The message
  names the method for a type the reader owns, and a wrapper struct for one
  they do not.
- A primitive type that is neither a `Real` nor an enum, such as `Char`, is
  refused at placement as `IllegalPortType`, with its position.
- The lift runs no user code and has no frame.

Supersedes D-503 and D-505. Amends D-501.

**Spec.** §4.3, §7.1, §9.3, §13.2, Appendix C

**Rationale.** The framework ran the code of types it does not own at three
sites, and at each it guessed what that code meant. The gather and the lift
called a struct's constructor on its fields. The chain called a zero-argument
constructor where it found one, then the unparameterized name's, then the
constructor on the fields' probe values, and read a throw as an invariant
refusing. Each guess failed on some type. A struct whose only constructor
takes no argument built and then failed at `init!`. One with its constructor
on the name alone threw a raw `MethodError`. A normalizing constructor turned
the fields' zeros into `NaN`s (D-503). A partial `@kwdef` threw, and
`NamedTuple()` returned another type. A promoting vararg constructor
overflowed the stack past every frame (D-505). Each fix was one more rule
about someone else's type.

A gather constructs nothing. It reads back a value its producer built, so a
rebuild that calls no constructor returns what was written. Measured on
2026-12-03 on Julia 1.13.3, such a rebuild returns each of those structs, at
`Float64` and at a `Dual`, with no allocation and an inferred type. A leaf of
another type throws a `TypeError` and corrupts nothing. With the call gone,
placement needs no check that the call has a method.

A constructor called on a read also acted on a value the stepper had advanced
leaf by leaf. A validating one threw there and a normalizing one projected.
Neither effect was designed, and `x_projection` is where a state's invariant
is restored (§5.3).

The framework cannot tell a struct that holds an invariant from one that does
not. D-501's test was the constructor, which catches one that refuses and
passes one that projects, as D-503 recorded. Only the owner knows a valid
value, so the owner states it. One seam then replaces three, and a miss has
one cause. The cost is one method for each struct that surfaces at a root
input, where D-501 valued a struct with no invariant for free. Root inputs are
predominantly scalar (§4.3), and the design takes the strict rule over that
convenience.

No remedy asks for type piracy. A foreign type in a tuple, a `NamedTuple` or a
static array, or a foreign number, is valued by the framework's own methods.
One inside a struct the author owns is never asked about, since the author's
method builds the whole value. One at the face itself has no lawful method,
and a wrapper struct of the author's carries it.

A `Number` takes `zero` because its owner defined it. A `Complex` is then
valued by Base's word, and no list of adopted types is kept. An enum takes its
first instance, the one value the framework still picks. Every instance of an
enum is valid. The probes are in `increments/20261203_no_constructors/`.

**Rejected.**
- *Superseded position — the chain consults a zero-argument constructor, the
  unparameterized name's included (D-501, D-503, D-505):* a `T()` states a
  default for some purpose, and the chain guessed that purpose was this one.
  The partial `@kwdef`, `NamedTuple()`, a family's default of another type and
  the vararg overflow each needed a rule.
- *Superseded position — a struct with no `T()` is built from its fields'
  probe values by its constructor (D-501):* the constructor as the test of
  validity passes one that projects, and the chain calls the code of a type
  for which nobody stated a value.
- *The fields' fallback kept, built without the constructor:* no struct with
  no invariant would need a method and no foreign struct a wrapper. Nothing
  would refuse any more, so a clamped type takes a zero in silence, and a
  stage that throws on it at the probe cannot be told from an author's bug,
  which D-142 says it is.
- *The declared type's own `T()` kept as the one arm:* keeps the partial
  `@kwdef` and the value of another type as cases, and two seams for one
  statement.
- *A context argument, `probe_value(::Type{P}, context)`:* gives the model
  author a lawful method for a foreign struct at a face. With the root as
  context it fails for a `Group` root, and with the consuming primitive it
  fails for a generic library consumer. It adds a precedence rule and an
  ambiguity hazard for a case a wrapper covers. It waits for a model that
  needs it.
- *Base types adopted by name, `Complex` first:* a list that grows by taste,
  where `zero` is the owner's own word.
- *A check at placement that the walk's constructor call has a method:* it
  refuses a type for lacking a positional constructor, which says nothing of
  whether its value can be stored, and it refuses a validating constructor
  written on the name alone.
- *`Char` stored as a leaf of its own, as an enum is:* the framework would
  give a storage rule to a type its vocabulary does not name, at the cost of
  an arm in every walk.

Annotations owed: D-501 ("amended by D-5xx", naming the last arm, the
`:refused` reason and the lift's frame), D-503 and D-505 (status
`superseded → D-5xx`), D-051 ("amended by D-5xx").

## 2. §9.3, from "Exactly one kind of terminal" to "Synthesis never meets"

Exactly one kind of terminal has no producer, the
[root inputs](#g-root-input). **The build
synthesizes their values via `probe_value(::Type)`** (D-051).
**The framework's methods value only what holds no invariant of its own**
(D-5xx). They cover four kinds of type:

- a `Number`, with `zero(T)`, which is `false` for a `Bool`;
- an enum, with its first instance;
- a static array, built element by element from the element type's
  `probe_value`;
- a `Tuple` and a `NamedTuple`, built from their fields' probe values.

A `Number` takes `zero` because its owner defined it, so a complex number
needs no method. Every instance of an enum is valid. The three containers hold
no invariant beyond their shape.

**A struct's probe value is its owner's to state** (D-5xx). The owner writes a
`probe_value` method on the type. For `RQuat`, an illustrative unit-quaternion
type, the method returns the identity rotation:

```julia
probe_value(::Type{RQuat{T}}) where {T} = RQuat{T}(1, 0, 0, 0)
```

The framework cannot tell a struct that holds an invariant from one that does
not, so it values none. It calls no constructor of the struct, with arguments
or without.

`probe_value` is overridable, and **an author's method wins at any depth**
(D-501). The chain values every part through `probe_value`, so a method on an
element type also serves the arrays and tuples that hold it. An owner's method
builds the whole value, and the chain never asks about that struct's fields.

**The build synthesizes at the root input's declared type and lifts the value
to each [activation](#g-activation)** (the build's typed products at one
scalar type) (D-501). The declared type is the root-input type the structure
step fixed (§8.2). The lift goes leaf by leaf, as a `Float64` product embeds
into a cell (§9.5). It rebuilds the value without the type's constructor, as
every gather does (§7.1). A method written at `Float64` therefore serves every
activation, and no user code ever meets a `Dual`.

**A struct with no method is `MissingProbeValue`, a collected build error**
(D-501, D-5xx). A `probe_value` method or a `zero` that returns a value of
another type is the same error. The diagnostic is didactic. It names the
[face](#g-face), the declared type and the type the chain stopped at, which
may sit inside the declared one. Take the root input `engine.mixture`, the
fuel-to-air ratio a cockpit lever sets, typed as the illustrative clamped
scalar `Ranged{Float64, 0.06, 0.09}`, a struct of one field. The build reports
"root input `engine.mixture` declares `Ranged{Float64, 0.06, 0.09}`, and the
build synthesizes no probe value for it: a struct's probe value is its owner's
to state — define `probe_value(::Type{Ranged{Float64, 0.06, 0.09}})` if the
type is yours, or wrap it in a struct of your own and define the method on
that".

No remedy asks an author for a method on a type they do not own. The
framework's methods value such a type in a tuple, a `NamedTuple` or a static
array, and as a number. Inside a struct the author owns, the author's method
builds it with the rest. At the face itself it takes a wrapper struct of the
author's.

**A `probe_value` method that throws is framed as `UserCodeFraming`**
(§13.2, D-501). It is user code, so its throw is the author's bug and not a
missing value. The frame names the face and the method, and the build stops at
it.

## 3. What the amendment also owes, not drafted yet

- §4.3 or §7.1: the bold sentence that the store rebuilds a struct without
  its constructor, and the refusal of a primitive type with no arm.
- §13.2 and Appendix C: the lift's frame and the `T()` frame go, the
  `MissingProbeValue` reasons change, `IllegalPortType` gains a reason.
- Appendix D: the probe value's entry, if it names `T()`.
- `code_map.md`'s entries for `declare.jl` and `leaves.jl`, with the code.
