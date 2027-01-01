# A grid under the walk: static terrain, a moving deck, one consumer

*A companion explainer, not normative text. The ground truth is `design.md`
[§4.4][s4-4] (field handles and bulk data), [§6.1][s6-1] (the two wire clauses), [§7.3][s7-3]
(the frozen instance), [§8.2][s8-2] (the `Pinned` marker and the split of a bulk
field), [§9.5][s9-5] (the embedding guarantee), [§13.7][s13-7] (the `Freeze` component) and
[§14.10][s14-10] (the local rule), with decisions [D-263][d-263], [D-265][d-265], [D-266][d-266] and [D-518][d-518]. If
this document and the design document ever disagree, the design document wins.
It was written on 2026-09-25, when the two rulings on the marker landed, to keep
the worked example that grounded them. It was rewritten on 2026-12-14 for [D-518][d-518],
which moved the grid out of the signal and onto the component that queries it.
The earlier version, with the grid inside a handle, is in the history of this
file. `bits_only_signals.md` gives the patterns that replace a reference in a
port.*

Everything here answers one question. A landing-gear component computes its
clearance above a surface. Trim and linearization run `Dual` activations
over the whole assembly. **What does the gear author declare, what does
each surface author declare, and what happens when a `Float64` grid meets a
`Dual` pose inside a query?**

## 1. One consumer, two surfaces

The surface is a ship deck. Its geometry is a grid of heights, loaded once
and never written. Its motion is a heave and a pitch, which change during
the run. The two halves take two homes ([§4.4][s4-4], [§8.2][s8-2]). The grid is instance
data on the gear. The motion is an isbits signal, `DeckState`, which
follows the activation scalar.

```julia
struct DeckState{T}          # a signal: follows the activation scalar
    heave::T
    pitch::T
end

struct Gear{G} <: AbstractComponent
    grid::G                  # instance data: frozen build-time geometry
end
u_types(::Gear) = (deck = DeckState{Float64},)    # tolerant: any arrival
y_types(::Gear) = (clearance = Float64,)
y_feedthrough(g::Gear, (; x, u)) = (; clearance = x.p[3] - height(g.grid, u.deck, x.p))
```

The function that builds the component tree loads the grid and hands it to
the gear. A second consumer of the same deck, such as a deck camera, would
receive the same object, and nothing is copied ([§7.3][s7-3]).

```julia
Landing(grid) = Group((; sea = SeaMotion(), gear = Gear(grid), …); …)
Landing(load_deck("frigate.csv"))
```

The gear leaves its entry tolerant, because its math promotes and because
several producers should be able to stand behind one face ([§8.2][s8-2]).

**A moving deck walks.** The heave and the pitch are continuous state of a
sea-motion component. They carry partials, and the gear's contact force
differentiates through them. The author leaves the output unpinned.

```julia
y_types(::SeaMotion) = (deck = DeckState{Float64},)
y_state(::SeaMotion, (; x)) = (; deck = DeckState(x.heave, x.pitch))
```

**Static terrain pins.** A runway gives the same gear a terrain grid in
place of the deck's, and a deck state that never moves. The library's `Constant` is
the pinned source, so its output is `DeckState{Float64}` at every
activation ([§13.7][s13-7]).

```julia
Runway(grid) = Group((; level = Constant(DeckState(0.0, 0.0)), gear = Gear(grid), …); …)
Runway(load_dem("airfield.tif"))                  # wired "level/y" => "gear/deck"
```

A gear written for land alone needs no deck input at all. It queries its
grid and nothing else. A terrain that is a few numbers, such as a sloped plane,
needs no grid either. It travels as an isbits field handle, and its
producer pins it when it builds it from build-time data alone ([§8.2][s8-2]).

**Both wire into the same gear.** The walk clause ([§6.1][s6-1]) admits the moving
deck at the tolerant entry, because a walking producer needs an unpinned
entry. It admits the constant too, because a pinned producer satisfies
either entry. A discrete producer of the deck state, which pins wholesale
with no marker at all, is admitted on the same terms. None of this is
special to the deck. `DeckState` is two numbers, and the clause treats them
as it treats any two numbers.

## 2. What happens when the grid meets the pose

A bilinear lookup is the shape almost every terrain or table query takes.

```julia
function height(g::AbstractMatrix, d::DeckState, p::SVector{3})
    x = p[1] * cos(d.pitch) - p[3] * sin(d.pitch)   # Dual arithmetic
    y = p[2]
    i, j = floor(Int, x), floor(Int, y)             # index: an Int, partials dropped
    a, b = x - i, y - j                             # weights: Dual, partials kept
    z = (1 - a) * (1 - b) * g[i, j]   + a * (1 - b) * g[i+1, j] +
        (1 - a) * b       * g[i, j+1] + a * b       * g[i+1, j+1]
    return z + d.heave
end
```

Under a `Dual` activation `d.pitch`, `d.heave` and every component of `p`
are `Dual`s of one type, because an activation has exactly one scalar type.
The grid is a `Matrix{Float64}` at every activation, because the walk
retypes signals and state and never an instance. The query then meets three
kinds of operation.

- **Dual with Dual.** The frame rotation on the first line. Ordinary
  forward-mode arithmetic.
- **Dual with Float64.** Each product `a * g[i, j]`. Julia's promotion rule
  for the pair, defined by ForwardDiff, yields a `Dual` whose partials are
  `g[i, j]` times the partials of `a`. The grid entry is read as a plain
  `Float64` and never stored as a `Dual`. This is the embedding [§9.5][s9-5]
  describes, happening inside the author's expression rather than at a
  store.
- **Dual to Int.** `floor(Int, x)` floors the value and discards the
  partials. That discard is correct. The index is piecewise constant in `x`,
  so its derivative is zero almost everywhere, and the slope survives in the
  fractional parts.

Run with two seed directions, ship heave and aircraft `x`, on a grid whose
slope along `i` is 0.1.

```
typeof(g.grid) after the query: Matrix{Float64}
typeof(h) = Dual{:act, Float64, 2}
∂h/∂heave = 1.0    ∂h/∂x = 0.1
```

The output is a `Dual`, the grid was never touched, and the partials are the
ones wanted. Sensitivity to the pose flows through the pose's `Dual` fields.
Sensitivity to position flows through the weights. The grid contributes
slope but no partials of its own, because nobody seeded it. Fed the pinned
constant, the same query returns a `Dual` with a zero heave partial and the
same slope.

**Why the grid stays `Float64`.** A grid typed `Matrix{T}` would give the
same numbers. It would cost a copy of the whole grid per evaluation, every
entry a zero-partial wrapper around the same `Float64`. On the instance the
grid is never retyped, so the copy cannot arise. The split gets the same
derivatives for free.

## 3. Three habits that break tolerance

A frozen arrival at a tolerant entry asks nothing of the consumer that a
frozen `Float64` at a tolerant entry does not already ask. Three habits
break it, and each fails loudly at the `Dual` probe rather than silently.

**Tying one argument's scalar to another's.** For numbers, Julia promotes a
`Float64` and a `Dual` in any expression. For a parametric type there is no
such machinery. A signature that ties the grid, the deck state and the
position to one `T` fails at every `Dual` activation, since the grid stays
`Float64`. It also fails when the deck state is the pinned constant and the
position walks.

```julia
# fails at the Dual probe with a MethodError
height(g::AbstractMatrix{T}, d::DeckState{T}, p::SVector{3,T}) where {T} = ...
# promotes: the form every tolerant scalar consumer already writes
height(g::AbstractMatrix, d::DeckState, p::SVector{3}) = ...
```

**Writing into a `Float64` buffer.** A scratch array from `zeros(n)` inside
the stage cannot receive a `Dual`. Neither can a workspace allocated without
the `T` that `ws_init(c, T)` hands over.

**Casting to `Float64`.** `Float64(x)` on a `Dual` has no method. The one
sanctioned way to drop partials is `drop_partials`, and [§8.2][s8-2] asks that
the intent be spelled as a `Pinned` leaf rather than buried mid-expression.

A component that forwards the deck state needs no care of its own. If it
re-emits a `DeckState{Float64}` under an unpinned output at a `Dual`
activation, the write lifts the two `Float64` positions to the scalar, as it
lifts a lone `Float64` ([§9.5][s9-5]). A forwarder pins its output only where the
freeze is genuine.

## 4. The legacy consumer, and the `Freeze` component

A third actor is a ground-reaction model wrapping a C library that takes
the deck geometry as a raw pointer. The grid is a plain `Matrix{Float64}` on
the instance, so the wrapper passes its pointer as it is. The library cannot
take partials, and the wrapper says so at the leaf.

```julia
u_types(::LegacyGround) = (deck = Pinned{DeckState{Float64}},)
```

Wire the moving deck into it and `WalkingFaceAtFrozenEntry` fires with the
right message and the right remedies. That is the direction the kind was
built for.

The same consumer may still need to sit downstream of a walking producer. A
`Dual` can never become a `Float64` without discarding its partials, and no
lossy cast exists inside the framework ([§9.5][s9-5]). The framework does not do the
discard at the wire, on purpose, because dropping partials is a modeling
decision the design wants on the page. The `Freeze` component ([§13.7][s13-7]) is
that page for a scalar or an `SArray`. A struct takes a leaf of the
author's own, tolerant in and pinned out as `Freeze` is.

```julia
struct FreezeDeck <: AbstractComponent end
x_init(::FreezeDeck) = nothing
u_types(::FreezeDeck) = DeckState{Float64}
y_types(::FreezeDeck) = Pinned{DeckState{Float64}}
y_feedthrough(::FreezeDeck, (; u)) =
    DeckState(drop_partials(u.heave), drop_partials(u.pitch))

local_wires(::Rig) = (
    "sea/deck" => "freeze/u",
    "freeze/y" => "legacy/deck",      # legacy declares Pinned{DeckState{Float64}}
)
```

At nominal the strip is the identity. Under a `Dual` activation the
component drops the partials, and its output satisfies the pinned entry.
What the wire now declares is a zero coupling in every Jacobian along that
path. If that coupling matters to the Jacobian, no adapter fixes it, and
section 5 is the answer. A sampler is the other non-walking source, and it
changes the model. The value is held between ticks and arrives one sample
late. That is right for a flight computer reading a sensor, and wrong for a
continuous value the consumer merely cannot differentiate through.

## 5. Participating without `Dual`s: the local rule

The marker records that a leaf carries no partials. It does not record that
an implementation cannot take them. A component whose coupling matters to
the Jacobian, a C aerodynamic table whose slope the linearization must see,
keeps its entry tolerant and supplies its own local derivative inside the
stage ([§14.10][s14-10], [D-266][d-266]).

```julia
u_types(::Table)  = (u = Float64,)      # tolerant: this entry participates
y_types(::Table) = (y = Float64,)

y_feedthrough(tb::Table, (; u)) = (; y = lookup(tb, u.u))

lookup(tb, u::Float64) = c_lookup(tb, u)                       # nominal: straight to the table

function lookup(tb, u::ForwardDiff.Dual{Tag}) where {Tag}       # Dual: the local rule
    u0 = ForwardDiff.value(u)
    y0 = lookup(tb, u0)                                         # this method again under a nested `Dual`
    h  = sqrt(eps(drop_partials(u0)))                           # or a step the table's grid suggests
    dy = (lookup(tb, u0 + h) - y0) / h
    return ForwardDiff.Dual{Tag}(y0, dy * ForwardDiff.partials(u))
end
```

The stripping happens mid-expression, which [§9.5][s9-5] leaves legal at an unpinned
leaf, and the partials are rebuilt by the chain rule, so the seeded pass sees
the component as an ordinary differentiable one. The derivative is
finite-difference in quality on this one component and exact everywhere
else. At a nested `Dual`, as in a run at a `Dual` under `Rodas5P`, the rule differences its
own slope. The step above is too short for that, and one that the grid suggests serves.
Where an analytic slope is available, it goes in the same place.

This is why linearization keeps one mechanism and no perturbation-based
fallback ([D-266][d-266]). Every stage is a pure map, so the local rule always
exists; it puts the cost on the AD-opaque component alone rather than on
every model that contains it; and differencing one lookup at a step chosen
with knowledge of its grid is better conditioned than differencing the whole
nonlinear model at one global step.

## 6. A field that never walks

The per-parameter pin, `Mixed{Float64, Pinned{Float64}}`, is refused
([D-265][d-265]). A field that must not follow the scalar is typed concretely in its
struct instead.

```julia
struct Mixed{T}          # a walks, b is a count: pinned as Int leaves always are
    a::T
    b::Int
end

struct MixedRight{T}     # a walks, b is frozen for every user of the type
    a::T
    b::Float64
end
```

`MixedRight{Float64}` walks to `MixedRight{Dual}` with leaves `Dual` and
`Float64`, because the walk substitutes type parameters and never fields.
The struct's own constructor enforces the freeze on the producer side. A
stage that hands a `Dual` for `b` dies in `convert(Float64, ::Dual)`, whose
fallback calls `Float64(::Dual)`, which has no method. What the concrete
field cannot express is a freeze that differs per declaration, the same
struct with `b` walking in one component's contract and pinned in
another's. That is the recorded limit. A whole leaf that must freeze in one
component alone takes the marker, `Pinned{Mixed{Float64}}`.

The limit binds less than it did. Its chief client was a grid inside a
handle, typed `Matrix{Float64}` beside a pose typed `T`. Under [D-518][d-518] the
grid lives on the instance, so no signal holds one. A field of a signal
that must not walk is now frozen by nature, a count, an enum, a flag or a
calibration constant, and the struct definition is where a reader expects
to learn it.

One consequence for the reader's rule. "Every `Float64` position follows the
scalar" reads the declaration as written, the type expression
`MixedRight{Float64}`, not the fields in the struct body. A reader of the
contract cannot see that `b` is frozen without opening the struct. [D-263][d-263]
accepted that in exchange for one walk rule instead of two.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-263]: ../log.md#d-263--one-arity-on-both-tiers-plain-contracts-the-pinned-marker-and-the-mandatory-store
[d-265]: ../log.md#d-265--read-the-pinned-marker-at-the-top-of-an-entry-alone
[d-266]: ../log.md#d-266--two-doors-for-an-ad-opaque-implementation-the-local-rule-and-the-freeze-block
[d-518]: ../log.md#d-518--require-every-leaf-of-a-port-value-and-a-store-value-to-be-isbits
[s13-7]: ../design.md#137-tooling-consequences-face-routes-and-the-component-library
[s14-10]: ../design.md#1410-linearization-tap-selectors-one-seeded-pass-a-pure-query
[s4-4]: ../design.md#44-function-valued-signals-environment-access
[s6-1]: ../design.md#61-connections-and-hierarchy
[s7-3]: ../design.md#73-discrete-state-modes-and-workspace
[s8-2]: ../design.md#82-the-declaration-inventory
[s9-5]: ../design.md#95-the-always-on-conformance-check
