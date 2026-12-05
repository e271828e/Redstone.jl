# Draft: the docs amendment for the leaf locations

The texts the docs commit of this increment lands, drafted on 2026-12-05
at `2bb3e4f4` for the user's reading. Nothing here is in the spec or the
log yet. Citations are bare, as `linkify.jl` expects them, and the entry's
number is `D-5xx` until the commit takes the next free one, D-510 today.
Line numbers are `git show 2bb3e4f4:design/spec.md`'s and
`git show 2bb3e4f4:design/log.md`'s.

## 1. The log entry

<!-- begin: log-entry -->
### D-5xx — Resolve a leaf address to a location, for a read and a seed alike

**Status.** ratified

**Position.** A leaf address resolves once to a location, the place in
the signal table or the state buffer of the value it names. A read and a
seed both go through that location. The bundled rulings:

- The cell's address and type determine the location of every part of
  the cell. The location of a part is itself an address, of the part's
  type.
- A read of a port, a root input, a continuous state or its derivative
  gathers the leaves at the location alone. A discrete store is held
  whole and is no table, so its read steps into the stored value as
  D-276 has it.
- A seed is one store into one slot. No value of the cell's type is
  built, so no constructor runs.
- A seeded tap takes any leaf address whose leaf is a `Float64` that
  follows the activation scalar, at any depth, in a root input no
  consumer pins.
- A leaf that does not follow the scalar is `:unseedable`. The refusal
  holds the step into the part that keeps its type and the type that
  fixes it, or the root input's type where the whole cell keeps its
  type.
- The pinning meet is checked before the leaf, so a pinned root input is
  refused naming its consumer whatever the tap's address.
- A seed perturbs one stored component, and nothing restores an
  invariant of the value's type. The column is the derivative with
  respect to that component.
- A tuple takes one index step, within its length.
- Every leaf the walk lays out has exactly one address, and every name
  the framework prints for a leaf resolves as a leaf address. A tuple's
  element is spelled `[i]`.
- A seed site's identity is its location, so two spellings of one slot
  are one site.

Supersedes D-424. Amends D-272, D-276 and D-507.

**Spec.** §14.4, §14.10, Appendix C

**Rationale.** The build fixes each cell's address, and the cell's type
fixes the slot of each of its leaves, since the walk lays the leaves out
in one order per leaf type (D-162). The slot of a leaf was recorded
nowhere and used by nobody but the generated gather and scatter. A read
of `pose.q[2]` on a pose of a 3-vector and a 4-vector loaded seven
slots, rebuilt three values and kept one leaf. A seed of one component
of a root input gathered the cell, replaced the element with
StaticArrays' non-mutating `setindex` and scattered the cell back.

That seed ran a constructor. For an `SArray` it was StaticArrays' own,
which is inert. For a `FieldVector` it was the author's. On a
normalizing `FieldVector` at `(0.6, 0.8, 0)` with its first two
components seeded, the matrix read
`[0.4096 −0.48; −0.3072 0.36; 0 0]` where an `SVector` gives the
identity. The first seed was projected, the second overwrote a partial
the first produced, and the constructor projected again. The result
depended on the order of the taps. D-507 closed that case by making
every static array but an `SArray` a struct, which no index step enters,
and left a `FieldVector` root input with no component taps.

Every other writer of the table writes a whole value: a stage's outputs,
a staged root input, an authored condition, the probe values and the
lift of the operating point. A port is atomic (D-036), so a stage has no
part to write. The component seed was the one writer of a part, and it
borrowed the whole-value write. D-424 recorded its limit, one index step
and no `.name` step, with the reason that "there is no lens into a
struct's fields". The location is that lens. It needs no rebuild, since
it names the slot.

The location of a part is an address of the part's type. Its offset for
each leaf type is the cell's offset plus the count of that type's leaves
the walk lays out before the part. One plain function computes it at
resolution. The store's gather then reads the part and its scatter
writes it, so a read of one scalar is one load and a seed is the
one-leaf form of the write every other writer uses (D-509). A second
address into a type already read compiles nothing.

The read moves with the seed for symmetry with the write. A direct seed
beside a read that gathers the cell and steps into the value would be
two mechanisms for one question, where a leaf of a cell lives. The read
returns what it returned before, since the store rebuilds with no
constructor (D-507).

A leaf takes a seed where its slot holds the activation scalar. The
check reads the leaf's type in the cell at the seeded activation. A
field fixed at `Float64` inside a parametric struct keeps its type
there, and so does every leaf of a struct with no type parameter. The
pinning meet runs first, because a pinned cell keeps its declared type
too and the later check would refuse it without naming the consumer.

A tuple's element had no address. An index step was refused on a tuple,
a `.name` step needs a field named by a symbol, and the naming walk
spelled the element `q.2`, which no selector took. One index step gives
it the address the names now print.

Trim is unchanged. Its decisions enter as whole values through the
condition's entry (D-509) and never reach a seed site.

**Rejected.**
- *The read left as a gather of the cell beside a direct seed:* two
  mechanisms for where a leaf lives, and the read would keep loading and
  rebuilding leaves it discards.
- *The chain kept in the read's type, with a generated gather started at
  the counts before the part and a generated one-slot store:* a second
  pair of generated builders beside the store's, and one compiled body
  for each pair of a cell type and a chain where the location compiles
  one for each type read.
- *The seed as a rebuild of the cell through the walk:* it builds a value
  of the cell's type to change one leaf, where the slot is known.
- *`Base.setindex` kept where the constructor is inert:* it serves an
  `SArray` alone, so a struct's field and a tuple's element would need
  the slot write beside it.
- *An index spelling kept for a `FieldVector` beside its fields:* two
  addresses for one leaf, against the one spelling D-507 gave it.
- *A lens that rebuilds through constructors:* it runs an author's
  constructor on a value with one seeded component, which is the defect.
- *A new reason for a leaf that does not follow the scalar:* the remedy
  is the one `:unseedable` already groups, and the payload tells the
  cases apart.
- *The seed site keyed by the cell and a linear index, or by the
  spelling:* the first covers one index step of an `SArray` alone, and
  the second takes `m[1,2]` and `m[3]` for two sites.
- *Superseded position — a seeded tap reaches its scalar through one
  index step at most and never a `.name` step (D-424):* the limit
  recorded what the code did, and its reason falls with the location.
<!-- end: log-entry -->

## 2. The annotations

Each is dated 2026-12-05 and added below the passage it amends.

- **D-424.** Status becomes `superseded → D-5xx`.
- **D-272**, below the bullet "Seeds are written at the resolved tap's
  own site" (`log.md:12586`):

  > Annotation (2026-12-05): amended by D-5xx. A root input's site is
  > the slot of the leaf the tap names, at any depth of the cell, and a
  > seed is one store into it. Two taps are one site where they resolve
  > to one slot.

- **D-276**, below the bullet "Each step is checked at resolution"
  (`log.md:12940`):

  > Annotation (2026-12-05): amended by D-5xx. A tuple takes one index
  > step, within its length.

- **D-276**, below the bullet "The address is a field of the selector
  value" (`log.md:12945`):

  > Annotation (2026-12-05): amended by D-5xx. The address resolves to a
  > location, and a read of the signal table or of the state buffer
  > gathers the leaves there and carries no chain. A discrete store's
  > read keeps the chain as this bullet has it.

- **D-276**, below the bullet "Diagnostics spell a matrix leaf `m[i,j]`"
  (`log.md:12959`):

  > Annotation (2026-12-05): amended by D-5xx. A tuple's element is
  > spelled `[i]`, so every name printed for a leaf resolves as a leaf
  > address.

- **D-507**, below its Rejected item "The seed of one component written
  leaf by leaf through the walk" (`log.md:24030`):

  > Annotation (2026-12-05): amended by D-5xx. A seed is one store into
  > the leaf's slot, for an `SArray`'s element and a struct's field
  > alike, and a `FieldVector` root input takes component taps by field.

## 3. The spec

### §14.4, the paragraph "Each step is checked at resolution" (`spec.md:13911` to `:13925`)

Two sentences change and one is added. The index step's sentence becomes:

> An index step needs an `SArray` the leaf walk opens, with one index or
> one per dimension, or a tuple, with one index within its length
> (D-5xx). A vector leaf thereby yields named scalars.

After "A `.name` step reaches a field of a `FieldVector` subtype, and an
index step is refused there." comes:

> **Every leaf has exactly one address**, and every name the framework
> prints for a leaf resolves as a leaf address (D-5xx).

The paragraph's last sentence, "The address is checked once and baked,
and **the read runs as field loads and indexing unrolled at compile
time** (D-276).", becomes:

> **The address resolves once to a location** (D-5xx). The location is
> the place in the signal table or the state buffer of the value the
> address names, which the cell's address and type determine. A read of
> a port, a root input, a continuous state or its derivative gathers the
> leaves at that location alone, so a read of one scalar is one load. A
> discrete store is held whole, and its read runs as field loads and
> indexing unrolled at compile time (D-276).

D-276's bold goes with its sentence, since D-5xx now states the ruling's
headline.

### §14.10, the paragraph "A tap names one scalar" (`spec.md:15140` to `:15151`)

The paragraph becomes:

> **A tap names one scalar** (D-272). Its leaf address (the field name
> with dotted and bracketed steps below it) resolves to one scalar leaf
> (§14.4, D-276). So a vector leaf yields *named scalars*, one tap per
> element. **A seeded tap, in the `x` or `u` list, takes any leaf
> address whose leaf is a `Float64` that follows the activation scalar**
> (D-5xx). Such a leaf holds the seeded `Dual` at the seeded activation
> (§7.2). A field fixed at `Float64` inside a parametric struct keeps
> its type there and takes no seed, and neither does a leaf of another
> real type. Either is rejected at resolution as a `TapResolution`. A
> seed is one store into the leaf's slot, at the location the address
> resolves to (§14.4). No value of the state's or the root input's type
> is built, so no constructor runs. **A seed perturbs one stored
> component, and nothing restores an invariant of the value's type**
> (D-5xx). The column is the derivative with respect to that component.
> A `y` tap is a read and takes any leaf address. A tap resolving to a
> vector or a struct is rejected at resolution as a `TapResolution`, and
> so is a member in the wrong list. A second tap resolving to a site
> already seeded is rejected naming the earlier label, since one site is
> one column and a second seed there would overwrite the first (D-272,
> D-419). A site is a slot, so `m[1,2]` and `m[3]` on a 2-by-2 matrix
> are one site (D-5xx).

The gloss and glossary link on "leaf address" and "root input" stay as
the paragraph has them today.

### §14.10, the paragraph "Selecting such a root input" (`spec.md:15253`)

One sentence is added after "Under fan-out the rejection names the
pinning consumer, not the face alone.":

> The meet is checked before the tap's leaf, so the rejection names the
> consumer whatever the address (D-5xx).

### Appendix C, `TapResolution`'s `:unseedable` (`spec.md:16779` to `:16783`)

> - `:unseedable`. A seeded tap's leaf is a `Float64` that follows the
>   activation scalar (D-5xx). A leaf of another real type is in hand.
>   For a leaf that does not follow the scalar, the step into the part
>   that keeps its type and the type that fixes it are in hand, or the
>   root input's type where the whole cell keeps it. A declaredly
>   unseedable root input is the same reason, with each pinning
>   consumer's path, tier and `u_types` entry.

Appendix C's `ReadResolution` row needs no change: `:not_indexable`,
`:index_arity` and `:index_bounds` serve a tuple as they serve an
`SArray`.

## 4. What stays as it is

- The glossary's entry for the leaf address, whose grammar holds.
- §13.9 and D-433, on the descriptor's tuple. The `tuple` kind is an
  item of `../../pending.md`.
- §8.2's passages on a pinned root input, which the meet's order does
  not touch.

## 5. With the code commit

- `code_map.md`'s entries for `readers.jl`, `linearize.jl`, `leaves.jl`,
  `conditions.jl`, `sim.jl` and `diagnostics.jl`, as section 9 of the
  prototyper's report lists them. Line 1061 holds the one-step limit.
- The bullet of `../../pending.md`'s work order retires at the push.
