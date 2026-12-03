# The declaration layer (§8.1, §8.2): a plain-Julia trait layer. Declarations
# are ordinary functions of the *instance*, written at concrete `Float64`; the
# framework's activation walk (§7.2) retypes them. No macros, no stage tags.
#
# Both tiers live here, and so does the event declaration surface (§2.3, §8.2).

# --- the one root type (§8.5) -------------------------------------------------
# There is no `AbstractAssembly`: primitives and assemblies share one root, so a
# field declared `E <: AbstractEngine` accepts either, and class is read off
# declaration shape (`src/assembly.jl`).

# Design: §8.1, §8.5, D-039, D-117, D-246.
"""
    AbstractComponent

The abstract type every [component](@ref g-component) subtypes,
[primitive](@ref g-primitive) and [assembly](@ref g-assembly) alike.

A component is a plain struct, `MyComp <: AbstractComponent`, whose fields are
inert parameters or child components. There is no separate assembly type, so a
field typed by a domain supertype accepts a primitive and an assembly alike.

The declarations a type defines fix its [class](@ref g-class). Defining
[`local_wires`](@ref) makes it an assembly, whose component-typed fields are its
children. Defining any primitive declaration, such as [`x_init`](@ref),
[`u_types`](@ref) or the [stage](@ref g-stage-function) [`y_feedthrough`](@ref),
makes it a primitive.

A component's module extends the declarations it defines, importing each one by
name, as in `import Redstone: x_init, y_types, y_feedthrough`. It defines them
at module top level.

The build refuses a type that defines neither family as `ClassUnreadable`, and
one that defines both as `ClassMixed`. A module that binds a declaration name
to a function of its own, the sign of a missing import, is refused as
`DeclarationShadowed`.
"""
abstract type AbstractComponent end

# --- what an author declares --------------------------------------------------

# Design: §7.1, §8.2, §8.5, D-263.
# The store is the tier marker, as `local_wires` is the class marker. The
# fallback serves the value readers; the classifier asks whether the method is
# declared.
"""
    x_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial continuous state, as a
`NamedTuple` of named values or as one [bare](@ref g-bare-store) value.

A continuous [primitive](@ref g-primitive) declares its state by value, written
with `Float64` values, as in `x_init(::Engine) = (ω = 0.0,)`. The value fixes
the state's type. Its real values follow the scalar of each
[activation](@ref g-activation). Each field, or the bare value, is one `Float64`
or one `SArray` of `Float64`. Integers, `Bool`s and enums belong in
[`m_init`](@ref).

A state of one leaf may be that leaf alone, as in
`x_init(c::Integrator) = c.x0`. This bare state's one field is named `x`. The
component's functions then receive it bare.

Every primitive defines exactly one of `x_init` and [`s_init`](@ref). The one it
defines makes it continuous or discrete. A stateless continuous primitive
declares `x_init(::C) = nothing`. A non-empty state needs an [`x_deriv`](@ref)
method.

The build refuses `(;)` as `EmptyStore`, and a field or bare value of any other
type as `IllegalStateLeaf`. A non-empty state with neither `x_deriv` nor
`s_update` is refused first as `StoreWithoutUpdate`. A primitive that defines
neither `x_init` nor `s_init` is refused as `TierUnreadable`, and one that
defines both, or an update law of the other [tier](@ref g-tier), as
`DeclarationOnWrongTier`.
"""
x_init(::Any) = nothing

# Design: §8.2, D-195, D-231, D-263.
# `s` is the discrete tier's own letter (D-195). The store is the tier marker,
# and it is disjoint from `x_init`. The fallback serves the value readers; the
# classifier asks whether the method is declared.
"""
    s_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial discrete state, as a
`NamedTuple` of named values or as one [bare](@ref g-bare-store) value.

A discrete [primitive](@ref g-primitive) declares its state by value, as in
`s_init(::Counter) = (n = 0,)`, or `s_init(::Counter) = 0` for the bare form,
whose one field is named `s`. Every field, or the bare value, is isbits or a
`Symbol`. Its type stays as written at every [activation](@ref g-activation).
Text and bulk data belong on the component instance.

Every primitive defines exactly one of [`x_init`](@ref) and `s_init`. The one it
defines makes it continuous or discrete. A stateless discrete primitive declares
`s_init(::C) = nothing`. It holds its outputs between its [ticks](@ref g-tick).
A non-empty state needs an [`s_update`](@ref) method.

The build refuses `(;)` as `EmptyStore`, and a field or bare value that is
neither isbits nor a `Symbol` as `IllegalStoreField`. A non-empty state with
neither update law is refused as `StoreWithoutUpdate`. Past that, a primitive
that also defines `x_init` or `x_deriv` is refused as `DeclarationOnWrongTier`.
"""
s_init(::Any) = nothing

# Design: §8.2, D-231.
"""
    m_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial modes, as a `NamedTuple` of
named values or as one [bare](@ref g-bare-store) value.

A continuous [primitive](@ref g-primitive) declares its modes by value, as in
`m_init(::Engine) = (phase = off,)`, or `m_init(::Switch) = false` for the bare
form, whose one field is named `m`. Every field, or the bare value, is isbits or
a `Symbol`, as for [`s_init`](@ref).

Within a [frame](@ref g-frame), [event](@ref g-state-event) handlers alone write
the modes. A [condition](@ref g-condition) sets them at `init!` or `overlay!`. A
primitive may declare modes that no event of its own changes. A primitive
without modes defines no method.

Modes are continuous-only, because the event system is continuous-side only.
The build refuses modes declared on a discrete primitive as
`DeclarationOnWrongTier`, `(;)` as `EmptyStore`, and a field or bare value that
is neither isbits nor a `Symbol` as `IllegalStoreField`.
"""
m_init(::Any) = nothing

# Design: §8.2, D-077, D-263.
"""
    ws_init(c, ::Type{T}) -> Any

Allocate the [component](@ref g-component)'s [workspace](@ref g-workspace) at
the scalar type `T`.

The framework calls the allocator and hands its result to the component's
functions as the `ws` field of their [bundle](@ref g-bundle). The declaration
allocates, so `ws_init` is the one declaration that takes the scalar. Sizes
come from the instance and eltypes from `T`, as in
`ws_init(c::KF, ::Type{T}) where {T} = (P = Matrix{T}(undef, c.n, c.n),)`.

The allocator takes `T` on both [tiers](@ref g-tier). The framework calls a
continuous allocator at the scalar of each [activation](@ref g-activation), and
a discrete one always receives `Float64`.

The contents at each call are unspecified, and the framework never reads or
writes them. A component that needs no [scratch](@ref g-scratch) defines no
method.
"""
function ws_init end

# Design: D-263, D-437.
"""
    u_types(c) -> NamedTuple or Type

Return the types the [component](@ref g-component) accepts on its inputs, as a
`NamedTuple` by input name or as one type.

The [entries](@ref g-entry) are written at `Float64`. The declaration takes the
component alone on both [tiers](@ref g-tier), as in
`u_types(::Engine) = (throttle = Float64, starter = Bool)`. The default declares
no inputs.

A component with one input may declare it [bare](@ref g-bare-contract), as in
`u_types(::Integrator{V}) where {V} = V`. The input's [face](@ref g-face) is
then `u`, and a wire names it `"integrator/u"`. The [bundle](@ref g-bundle)'s
`u` is its value.

On a continuous [primitive](@ref g-primitive) every `Float64` position follows
the scalar of each [activation](@ref g-activation), and an entry wrapped in
[`Pinned`](@ref) does not. On a discrete primitive every entry stays as written.

An entry states what the component allows to arrive. An unwrapped `Float64`
position tolerates both the activation scalar and a frozen `Float64`, and a
`Pinned` entry demands an arriving value that never carries partials.

An entry wrapped in [`NoFeedthrough`](@ref) is an input that no output stage
reads. [`y_feedthrough`](@ref) does not receive it, and it adds no
[feedthrough](@ref g-feedthrough) edge.

The build refuses a wire whose producer type does not fit the entry as
`WireTypeMismatch`, and a producer that follows the scalar at a `Pinned` entry
as `WalkingFaceAtFrozenEntry`. A `Pinned` marker below the top of an entry is
refused as `IllegalPortType`, and a `Pinned` entry on a discrete primitive as
`DeclarationOnWrongTier`. An entry that is no type, a tuple of types, a number
or `nothing`, is refused as `IllegalPortType` too. An entry name that is empty
or holds `/` is refused as `FaceNameIllegal`.
"""
u_types(::Any) = NamedTuple()

# Design: §8.2, §9.3, D-263, D-437.
"""
    y_types(c) -> NamedTuple or Type

Return the types of the [component](@ref g-component)'s output
[ports](@ref g-port), as a `NamedTuple` by port name or as one type.

The [entries](@ref g-entry) are written at `Float64`. The declaration takes the
component alone on both [tiers](@ref g-tier), as in
`y_types(::Engine) = (M_shaft = Float64, P = Float64)`.

The build reads the declaration literally. On a continuous
[primitive](@ref g-primitive), a port's value at each
[activation](@ref g-activation) has the declared type with every `Float64`
position, alone or as a type parameter, at that activation's scalar. An entry
wrapped in [`Pinned`](@ref) keeps its type at every activation. On a discrete
primitive every entry stays as written.

A component with one output may declare it [bare](@ref g-bare-contract), as in
`y_types(::Integrator{V}) where {V} = V`. The port's [face](@ref g-face) is then
`y`. A wire names it `"integrator/y"`, and a reader by the path `"integrator"`
with that name or alone. The [stage](@ref g-stage-function) that produces it
returns its value rather than a `NamedTuple`.

One declaration covers both output stages, [`y_state`](@ref) and
[`y_feedthrough`](@ref), and no port names its stage. The build finds which
stage produces each port by its [probe](@ref g-probe). It checks each return
against this declaration.

A primitive with an empty state and no `y_types` is refused as
`StatelessWithoutOutputs`. A declared port no stage returns is refused as
`DeclaredNotProduced`, a returned name the declaration lacks as
`UndeclaredReturnField`, and a port both stages return as `ProducedByTwoStages`.
An entry that is no type, a tuple of types, a number or `nothing`, is refused as
`IllegalPortType`. An entry name that is empty or holds `/` is refused as
`FaceNameIllegal`.
"""
y_types(::Any) = NamedTuple()

# Design: §8.2, D-263, D-265.
# Defined in `leaves.jl` beside the entry walk that dispatches on it.
# The build strips the marker at `Float64`, so no value or layout carries the
# wrapper itself. The refusals of a misplaced marker, of a walking producer and
# of a tap on a root input it pins name it.
"""
    Pinned{P}

The marker that keeps one `u_types` or `y_types` [entry](@ref g-entry) at type
`P`, whatever scalar the model runs at.

`Pinned` wraps a whole entry of [`u_types`](@ref) or [`y_types`](@ref), as in
`Pinned{Float64}` or `Pinned{SVector{3,Float64}}`, to say the entry never
follows the scalar of an [activation](@ref g-activation). On an output the
[port](@ref g-port)'s value is a `P` at every activation. On an input the entry
demands an arriving value that never carries partials.

`Pinned` is a type-level marker, never instantiated, and no value or layout
carries it.

A marker below the top of an entry, in a type parameter, is refused as
`IllegalPortType` on both [tiers](@ref g-tier). The marker is continuous-only. A
discrete [primitive](@ref g-primitive)'s entries never follow the scalar, so a
`Pinned` entry there is refused as `DeclarationOnWrongTier`.
"""
Pinned

# Design: §5.2, §5.3, §8.2.
# Defined in `leaves.jl` beside `Pinned`, since the entry walk strips it.
# `withheld_faces` reads the mark, `classify_tier` and the descriptor read and
# strip it, and `contract_at` and `_seeded_tap` strip it.
"""
    NoFeedthrough{P}

The marker on a [`u_types`](@ref) [entry](@ref g-entry) that no output stage
reads, withheld from [`y_feedthrough`](@ref).

`NoFeedthrough` wraps a whole entry of `u_types`, as in
`u_types(::C) = (r = Float64, v = NoFeedthrough{Float64})`, or a
[bare](@ref g-bare-contract) declaration whole. Over [`Pinned`](@ref) it stands
outermost, as in `NoFeedthrough{Pinned{Float64}}`. The input is otherwise an
ordinary input of type `P`, on both [tiers](@ref g-tier).

The [bundle](@ref g-bundle) of `y_feedthrough` carries the unmarked inputs
alone, and no `u` when every input is marked. [`x_deriv`](@ref),
[`s_update`](@ref), the guards and the handlers receive every input. The build
adds no [feedthrough](@ref g-feedthrough) edge for a marked input, so a wire
into it closes no algebraic loop through the component's stage-2 outputs.

A read of a marked input in `y_feedthrough` is refused as `BundleFieldError`, at
the build's probe or as the `StepError` of the first evaluation that takes the
branch. A marker below the top of an entry is refused as `IllegalPortType`, and
so is a `NoFeedthrough` entry of [`y_types`](@ref).
"""
NoFeedthrough

# --- what an assembly declares (§8.6) -----------------------------------------
# All three are ordered collections of `Pair`s of strings, and every arrow reads
# along the signal flow. Direction is declared by the method, never inferred: the
# resolved endpoints only cross-check it.

# Design: §8.5, §8.6, D-170, D-477.
# Defining it is the assembly class marker, which is why it has no fallback to
# match.
"""
    local_wires(c) -> collection of Pair

Return the [assembly](@ref g-assembly)'s internal [wires](@ref g-local-wire), an
ordered collection of `"child/face" => "child/face"` pairs.

Every pair runs from a child's output [face](@ref g-face) to a child's input
face, and its arrow reads along the signal flow. Both endpoints are relative to
the declaring assembly, each one an immediate child and one of its faces. The
path `"aircraft/2/face"` names a [container](@ref g-container-children)
element's face in one level.

Defining `local_wires` is what makes a [component](@ref g-component) an
assembly, so an assembly defines it even with no wires, as
`local_wires(::A) = ()`. [`input_wires`](@ref) and [`output_wires`](@ref)
declare the assembly's own boundary.

The build refuses an endpoint whose [port](@ref g-port) has the wrong direction
as `FaceDirectionConflict`, an input fed twice as `TwoProducers`, and a
component that defines `local_wires` beside any
[primitive](@ref g-primitive) declaration as `ClassMixed`.

A value that is no collection of pairs is refused as `IllegalWireEntry`. A bare
`Pair` is one, so a single wire is written as the one-entry tuple
`("a/y" => "b/u",)`. The same holds for the two boundary declarations.
"""
function local_wires end

# Design: §8.6, D-170, D-210, D-477.
"""
    input_wires(c) -> collection of Pair

Return the [assembly](@ref g-assembly)'s inward boundary, an ordered collection
of input name => internal endpoint path pairs.

Each input name is a [face](@ref g-face), and it routes inward to an input of an
immediate child, as in `"throttle" => "engine/throttle"`. A face that feeds
several children takes a tuple of paths,
`"trn" => ("left/trn_field", "right/trn_field")`, fanning out through the
boundary. The default declares no input face. At the root of a build these
faces are the [root inputs](@ref g-root-input).

Face names contain no `/`, and are unique across `input_wires` and
[`output_wires`](@ref) together. The build refuses a face name holding `/` as
`FaceNameIllegal`, a name declared twice as `FaceNameCollision`, an endpoint
that resolves to an output as `FaceDirectionConflict`, an empty tuple of
paths as `UnknownPort`, and a value that is no collection of pairs as
`IllegalWireEntry`.
"""
input_wires(::Any) = ()

# Design: §8.6, D-170, D-477.
"""
    output_wires(c) -> collection of Pair

Return the [assembly](@ref g-assembly)'s outward boundary, an ordered collection
of internal source path => output name pairs.

Each output name is a [face](@ref g-face), and it exposes an output of an
immediate child, as in `"aircraft/pose" => "view_pose"`. The source comes first,
so the pairs read along the signal flow, like every pair of
[`local_wires`](@ref) and [`input_wires`](@ref). The default declares no output
face.

The build refuses a face name holding `/` as `FaceNameIllegal`, a name declared
twice across the two boundary declarations as `FaceNameCollision`, a source
that resolves to an input as `FaceDirectionConflict`, and a value that is no
collection of pairs as `IllegalWireEntry`.
"""
output_wires(::Any) = ()

# Design: §8.5, D-211.
# "At most one" is the return's shape: one `Symbol` or `nothing`, anything else
# refused.
"""
    transparent_container(c) -> Symbol or nothing

Return the name of the one [container field](@ref g-container-children) whose
children go by bare key, or `nothing`.

Its elements are children of the [component](@ref g-component), named
`"field/key"` or `"field/1"`. Returning that field's `Symbol` names them `"key"`
and `"1"` instead, everywhere a child name appears, in wiring endpoints,
[`sample_times`](@ref) keys, read paths, [`at`](@ref) prefixes and diagnostics.
Naming is the only thing it changes. The container still has no wires,
[faces](@ref g-face) or rate of its own.

The declaration is optional, and a component may name at most one field. The
default, `nothing`, keeps every container's key segment.

On an [assembly](@ref g-assembly), the build refuses a return that is neither
`nothing` nor the name of a container field as `TransparentContainerUnknown`. It
refuses a bare key as `ChildNameCollision` when the key collides with a sibling
child's name, equals its own field's name, or equals the name of a sibling
container field that holds children. A [primitive](@ref g-primitive)'s is never
read.
"""
transparent_container(::Any) = nothing

# Design: §8.2, §13.5, D-316.
"""
    stop_reason(c) -> String

Return the reason the [component](@ref g-component)'s
[stop requests](@ref g-stop-request) report, `""` by default.

A component publishes a stop request as an output [port](@ref g-port) of type
[`StopFlag`](@ref). The build reads `stop_reason` for every component that
publishes such a port. All of the component's requests share the reason. It is
a method's return, never a port value. A run that a request ends carries the
reason on its [`ModelRequestedStop`](@ref) source.
"""
stop_reason(::Any) = ""  # COV_EXCL_LINE

# --- rate scopes (§6.3, §8.7) ---------------------------------------------------
# The two forms of the sample-time declaration are the whole value vocabulary,
# and a bare number in a `sample_times` entry is a declaration error. They are
# plain data carriers (D-185): range validation is the structure step's, with
# path attribution, in the fold. The one constructor-side refusal is floats,
# because it is a normalization failure rather than a range check: grid
# derivation is GCD arithmetic, ill-defined over floats, so every period and
# offset is an exact `Rational{Int}` and a float argument throws the teaching
# error naming the exact spelling. A value that `Rational{Int}` cannot hold
# finitely fails the same normalization, and is refused as `:range`: an integer
# or a part past `Int`.
# `Relative`'s counts normalize to `Int` alike: a count past it is `:range`, and
# a float or a rational is `:not_a_count`, the whole ones included (D-459).

# `fn()`, or `nothing` where its exact arithmetic leaves `Int`: the one catch the
# time surface's doors share, each refusing the `nothing` under its own reason.
function _exact_or_nothing(fn)
    try
        fn()
    catch err
        err isa Union{InexactError,OverflowError,DivideError} || rethrow()
        nothing
    end
end

# A declaration door's exact value, `to_exact(value)` held finitely, or the
# door's refusal.
function _declared_quantity(to_exact, call::Symbol, value)
    quantity = _exact_or_nothing(() -> to_exact(value))
    quantity !== nothing && isfinite(quantity) && return quantity
    throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range, value = value)))
end

# Design: §6.3, §8.7, §9.1, D-459, D-478.
"""
    Relative(D::Integer, Φ::Integer = 0) -> Relative

A sample time in [ticks](@ref g-tick) of the enclosing
[scope](@ref g-rate-scope), every `D`-th tick starting from the `Φ`-th.

A [`sample_times`](@ref) [entry](@ref g-entry) `Relative(D, Φ)` runs its child
at every `D`-th tick of the enclosing rate scope, starting from its `Φ`-th. `Φ`
defaults to `0`. They are the child's [divisor](@ref g-divisor) `Dₛ` and
[phase](@ref g-phase) `Φₛ`. Relative entries count scope ticks, so they compose
affinely down the tree. Under a scope `s` that ticks every `D₀(s)`
[base ticks](@ref g-tick) at phase `Φ₀(s)`, the child ticks every `D·D₀(s)`
base ticks at phase `Φ₀(s) + Φ·D₀(s)`.

`D = 1` admits no stagger. Stagger two same-rate siblings one level down
instead. Declare their scope at twice their rate, and give them `Relative(2, 0)`
and `Relative(2, 1)`.

`D` and `Φ` are integers of any type. A count that `Int` cannot hold is refused
as `ArgumentInvalid`, and so is a float or a rational. A child that ticks faster
than its scope, or at a period in seconds, takes [`Absolute`](@ref). The
constructor checks no range. The build refuses `D < 1`, or a `Φ` outside
`0 ≤ Φ < D`, as `RatesViolation`.

The build also refuses the entry as `RatesViolation` when the multipliers
composed down the tree leave no [`Δt_base`](@ref g-dt_base) to deploy at. Their
count of base ticks then leaves `Int`, or leaves no room in it for one
[frame](@ref g-frame).
"""
struct Relative
    D::Int
    Φ::Int
    Relative(D::Integer, Φ::Integer = 0) =
        new(_declared_quantity(Int, :Relative, D), _declared_quantity(Int, :Relative, Φ))
    Relative(D::Real, Φ::Real = 0) =
        throw(DiagnosticError(ArgumentInvalid(call = :Relative, reason = :not_a_count,
                                              value = D isa Integer ? Φ : D)))
end

# Design: §6.3, §8.7, §9.1, §9.2, D-186, D-469, D-478, D-479.
"""
    Absolute(Δt::Union{Integer,Rational{<:Integer}},
             τ::Union{Integer,Rational{<:Integer}} = 0) -> Absolute

A sample time in exact rational seconds, with [ticks](@ref g-tick) at `t₀ + τ`,
then every `Δt`.

`Δt` is the period and `τ` the offset, each in seconds. Each is an integer or a
`Rational` of any integer type. `Absolute(1//50)` is a 50 Hz entry, and
`Absolute(50)` a period of 50 s.

The [entry](@ref g-entry) is an [anchor](@ref g-anchor). It detaches its child
from the enclosing [scope](@ref g-rate-scope)'s grid, so the child may tick
faster than its scope. The child's ticks count in [base ticks](@ref g-tick)
only once a [`Deployment`](@ref) fixes `Δt_base`. Anchor periods and nonzero
offsets constrain the base grid together. An offset of `Δt/1000` can cost a grid
1000 times finer.

A float or any other inexact real, in either argument, is refused as
`ArgumentInvalid`, and so is a value that `Rational{Int}` cannot hold or that is
not finite. Write `Absolute(1//50, 1//500)`. The build refuses a period that is
not positive, or an offset outside `0 ≤ τ < Δt`, as `RatesViolation`.

The build also refuses the entry as `RatesViolation` when it leaves the tree no
`Δt_base` to deploy at. No common divisor of the anchors' periods and offsets
then counts its period in an `Int` with room for one [frame](@ref g-frame).
"""
struct Absolute
    Δt::Rational{Int}
    τ::Rational{Int}
    Absolute(Δt::Union{Integer,Rational{<:Integer}},
             τ::Union{Integer,Rational{<:Integer}} = 0) =
        new(_declared_quantity(Rational{Int}, :Absolute, Δt),
            _declared_quantity(Rational{Int}, :Absolute, τ))
    function Absolute(Δt::Real, τ::Real = 0)
        exact = Δt isa Union{Integer,Rational{<:Integer}}
        throw(DiagnosticError(ArgumentInvalid(call = :Absolute, reason = :inexact,
                                              argument = exact ? :τ : :Δt,
                                              value = exact ? τ : Δt)))
    end
end

# Design: §8.7.
"""
    sample_times(c) -> NamedTuple

Return the [assembly](@ref g-assembly)'s sample times, a `NamedTuple` of
immediate child name => [`Relative`](@ref) or [`Absolute`](@ref).

A [rate scope](@ref g-rate-scope) schedules the assembly's discrete children and
sub-assemblies, as in
`sample_times(::A) = (nav = Relative(5), gnss = Absolute(1//10))`. The
declaration is optional, and so is every key. An unlisted discrete child
defaults to `Relative(1)`, so only multiplied, [phased](@ref g-phase) or
[anchored](@ref g-anchor) children appear. A
[container field](@ref g-container-children)'s bare name keys one
[entry](@ref g-entry) for all its elements.

The rates belong to the assembly type, as design ratios or a modeled
instrument's own rate. Expose a rate that is a deployment preference as a
constructor parameter, and read it off the instance here.

The build refuses a value that is not such a `NamedTuple`, a bare number in
place of a wrapper, a key that names no immediate child, and a key on a
continuous child, each as `RatesViolation`. An entry's own refusals, a value
out of range or a tree left with no base tick to deploy at, are stated at
`Relative` and `Absolute`.
"""
sample_times(::Any) = (;)

# --- state events (§2.3, §8.2) -------------------------------------------------

# Design: §5.2, §10.4, D-090, D-179.
# The policy is read off the probe the build already runs, so the illegal
# form/policy pairing is unrepresentable rather than merely diagnosed.
"""
    StateEvent(guard, handler) -> StateEvent

One [state event](@ref g-state-event) of a [`state_events`](@ref) declaration, a
[guard](@ref g-guard) and its handler and nothing else.

The guard and the handler both take the [component](@ref g-component) and its
[bundle](@ref g-bundle). The bundle may carry `x`, `m`, `y`, `u`, `t` and `ws`.

There is no detection keyword, because the guard's return type declares the
policy. A `Bool` guard is [non-localized](@ref g-non-localized). A guard
returning a `Float64` is [localized](@ref g-localized), and its event holds
where the value is `≥ 0`.

The handler returns a `NamedTuple` of the [stores](@ref g-store) it writes, such
as `(; m = (; phase = running))`. A present `x` replaces the whole continuous
state, and a present `m` merges into the modes. Against a
[bare](@ref g-bare-store) mode store, `m` is one value at its type and replaces
it whole.

The build refuses a guard that returns neither form as `GuardForm`, a missing
guard or handler method as `EventHalfMissing`, and a handler key that names no
store of the component as `HandlerReturnKey`.
"""
struct StateEvent{G,H}
    guard::G
    handler::H
end

# Design: §5.2, §8.2, §10.6.
"""
    state_events(c) -> NamedTuple

Return the [component](@ref g-component)'s [events](@ref g-state-event), a
`NamedTuple` of name => [`StateEvent`](@ref), in priority order.

A continuous [primitive](@ref g-primitive) declares its events as named entries,
`state_events(::Engine) = (start = StateEvent(start_guard, start_handler),)`.
Nothing here is inferred. The default declares no events.

The order of the entries decides which event fires. At a
[boundary](@ref g-boundary) a component fires at most one event per round, the
first eligible one in declaration order. The rounds repeat until none fires, so
the [guards](@ref g-guard) are decided again after each firing.

Events are continuous-only, like [`m_init`](@ref), because the event system is
continuous-side only. The build refuses a non-empty `state_events` on a discrete
primitive as `DeclarationOnWrongTier`, and an entry that is not a `StateEvent`
as `EventHalfMissing`.
"""
state_events(::Any) = (;)

# Design: §5.3, §8.2, §9.3.
# It runs between a state write and its decode, and its return is written back
# to the buffer wholesale, so the probe holds it complete against the state
# shape.
# One store goes in and the same store comes out, which is why it alone stays
# positional.
"""
    x_projection(c, x) -> NamedTuple or value

Return the continuous state `x` [projected](@ref g-projection) back onto the
[component](@ref g-component)'s manifold.

`x_projection` takes the state alone, not a [bundle](@ref g-bundle). One
[store](@ref g-store) goes in and the same store comes out. An attitude model
might declare `x_projection(c::Attitude, x) = (; q = normalize(x.q))`.

It runs after each integration step, after each event handler fires, and at
`init!` and `overlay!`, so it also reshapes an authored state. Its return
replaces the whole continuous state, so it carries every state field at the
state's type, or for a [bare](@ref g-bare-store) state one value at its type.

The method is optional and continuous-only. The build refuses it on a discrete
[primitive](@ref g-primitive), or on one with an empty state, as
`DeclarationOnWrongTier`, and a return whose fields or types differ from the
state's as `ConformanceFailure`.
"""
function x_projection end

"""The §2.3 predicate of a guard's return: the `Bool` form itself, or `σ ≥ 0`."""
_holding(σ::Bool) = σ
_holding(σ) = σ ≥ 0

# --- what an author defines (the §5.2 signatures) -----------------------------
# Every stage takes the component and exactly one NamedTuple bundle of views,
# destructured by name: `y_feedthrough(c::MyComp, (; x, u)) = ...`. The
# framework's call is one fixed shape; the bundle law (below) decides what the
# tuple carries.
#
# The two output stages are one pair of names shared by both tiers (D-220):
# `y_state`/`y_feedthrough`, whose legal bundle set is tier-dependent —
# `x, m, t [, ws]`/`x, m, u, y_x, t [, ws]` continuous, `s, t, Δt [, ws]`/
# `s, u, y_s, t, Δt [, ws]` discrete. "No `feedthrough` in the name" is the
# no-feedthrough marker within either tier's pair.
#
# A component defines the stages it needs. `has_stage` is how the build asks,
# and it is a question about method existence, not a declaration the author
# repeats — the definition site is the single source of truth.

# Design: §5.2, §5.3, §6.3, §8.2, D-220, D-252.
"""
    y_state(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s
[stage-1 outputs](@ref g-stage-function).

`y_state` is the first of a [primitive](@ref g-primitive)'s two output stages,
defined by a method for the component's type, as in
`y_state(::Engine, (; x)) = (; ω = x.ω)`. Its [bundle](@ref g-bundle) carries no
inputs, so a stage-1 [port](@ref g-port) never depends instantly on an input.
That breaks would-be feedback loops.

A primitive sits on one [tier](@ref g-tier). On the continuous tier the bundle
may carry `x`, `m`, `t` and `ws`, and on the discrete tier `s`, `t`, `Δt` and
`ws`, each only if the component has it.

The stage returns a `NamedTuple` of port values at their [`y_types`](@ref)
types, or the port's value itself under a [bare](@ref g-bare-contract)
`y_types`, the port `y`, as in `y_state(::Integrator, (; x)) = x`.
[`y_feedthrough`](@ref) receives the return as `y_x`, or `y_s` on the discrete
tier, so a value both stages need, declared as a port, is computed once. A
component exposes a state or mode field by returning it here.

A discrete primitive's stages run at `init!` and then only at its
[ticks](@ref g-tick), and its ports hold their values in between.

The stage is optional, and a component with no stage-1 ports defines no method.
The build refuses a read outside the bundle as `BundleFieldError`, a return of
bare `(;)` under a named `y_types` as `DeadStage`, and a returned name `y_types`
lacks as `UndeclaredReturnField`.
"""
function y_state end

# Design: §5.2, §5.3, §8.2, D-006, D-220, D-252.
"""
    y_feedthrough(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s
[stage-2 outputs](@ref g-stage-function).

`y_feedthrough` is the second of a [primitive](@ref g-primitive)'s two output
stages, as in
`y_feedthrough(eng::Engine, (; x, m, u)) = (; M_shaft = ..., P = ...)`. Beside
the state, its [bundle](@ref g-bundle) carries the inputs `u` and the return of
[`y_state`](@ref) as `y_x`, or `y_s` on the discrete [tier](@ref g-tier). Under
a [bare](@ref g-bare-contract) [`u_types`](@ref) the bundle's `u` is the value
of the one input, the [face](@ref g-face) `u`.

A primitive sits on one tier. On the continuous tier the bundle may carry `x`,
`m`, `u`, `y_x`, `t` and `ws`, and on the discrete tier `s`, `u`, `y_s`, `t`,
`Δt` and `ws`, each only if the component has it.

The build takes every stage-2 [port](@ref g-port) to depend on every wired
input.

The stage returns a `NamedTuple` of port values at their [`y_types`](@ref)
types, or the port's value itself under a bare `y_types`, the port `y`, as in
`y_feedthrough(g::Gain, (; u)) = g.k * u`. The two stages together produce each
declared port exactly once.

The stage is optional. The build refuses a read outside the bundle as
`BundleFieldError`, a port that both stages return as `ProducedByTwoStages`,
and a returned name `y_types` lacks as `UndeclaredReturnField`.
"""
function y_feedthrough end

# Design: §5.2, §5.3, §8.2, D-015, D-220.
"""
    x_deriv(c, bundle) -> NamedTuple or value

Return the time derivative of the [component](@ref g-component)'s continuous
state.

`x_deriv` is the continuous [primitive](@ref g-primitive)'s update law, its
[flow](@ref g-flow), as in
`x_deriv(eng::Engine, (; x, y, u)) = (ω = (y.M_shaft - u.M_load) / eng.J,)`. It
runs after the output [stages](@ref g-stage-function), when every
[port](@ref g-port) is fresh, so it reads the component's own outputs `y`
instead of computing them again. Its [bundle](@ref g-bundle) may carry `x`, `m`,
`y`, `u`, `t` and `ws`, each only if the component has it.

The return has exactly the fields of [`x_init`](@ref), each at the state's type.
For a [bare](@ref g-bare-store) state, the field `x`, it is one value at the
state's type, as in `x_deriv(::Integrator, (; u)) = u`. There a
[bare](@ref g-bare-contract) [`u_types`](@ref) makes `u` the value of the one
input, the [face](@ref g-face) `u`. A continuous primitive with a non-empty
state must define it.

The build refuses a non-empty `x_init` with no `x_deriv` as
`StoreWithoutUpdate`, a return whose fields or types differ from the state's
as `ConformanceFailure`, and a read outside the bundle as `BundleFieldError`.
A primitive that also defines [`s_update`](@ref) or [`s_init`](@ref) is refused
as `DeclarationOnWrongTier`.
"""
function x_deriv end

# Design: §5.2, §5.3, §6.3, §8.2, D-195, D-220.
"""
    s_update(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s discrete state after one
[tick](@ref g-tick).

`s_update` is the discrete [primitive](@ref g-primitive)'s update law, as in
`s_update(::Counter, (; s)) = (n = s.n + 1,)`. It runs at each of the
component's ticks, once the [boundary](@ref g-boundary)'s outputs and
[events](@ref g-state-event) have settled. Its [bundle](@ref g-bundle) may carry
`s`, `y`, `u`, `t`, `Δt` and `ws`, each only if the component has it. `Δt` is
the component's own tick period.

The return replaces the whole state, so it has every field of the value
[`s_init`](@ref) returns, in any order and each of exactly its type. For a
[bare](@ref g-bare-store) state, the field `s`, it is that one leaf. A discrete primitive with a non-empty state must define it.

The build refuses a non-empty `s_init` with no `s_update` as
`StoreWithoutUpdate`, a return of other fields or types as
`ConformanceFailure`, and a read outside the bundle as `BundleFieldError`. A
primitive that also defines [`x_deriv`](@ref) or [`x_init`](@ref) is refused as
`DeclarationOnWrongTier`.
"""
function s_update end

# --- the family, and the forgotten import (§8.1, D-246) -----------------------
# The declaration and stage family, in §8.1's import-list order. Every name here
# is a generic function this module owns, which is what makes the check below a
# comparison against `Redstone`'s own object.

const DECLARATION_FAMILY = (:x_init, :s_init, :m_init, :ws_init,
    :u_types, :y_types, :state_events, :y_state, :y_feedthrough,
    :x_deriv, :s_update, :x_projection, :local_wires,
    :input_wires, :output_wires, :sample_times,
    :transparent_container, :stop_reason)

"""
The family names `comp`'s parent module binds to something other than the
framework's function, in family order — the forgotten-import evidence of
§8.1 (D-246). Empty for a module that imported what it extends.
"""
function foreign_declarations(@nospecialize(comp))
    author_module = parentmodule(typeof(comp))
    Symbol[name for name in DECLARATION_FAMILY
           if isdefined(author_module, name) &&
              getfield(author_module, name) !== getfield(@__MODULE__, name)]
end

# Any method on the component's type declares the stage, whatever its last
# argument's annotation (§8.2, D-350). One that rejects the value fails at the
# probe, so a typed `x_projection` never vanishes silently.
has_stage(fn, @nospecialize(comp)) = !isempty(methods(fn, Tuple{typeof(comp),Any}))

"""
Is `fn` declared *for this component* in the arity `extra` names, as against
matching a framework fallback? `hasmethod` cannot tell the two apart, so the
matched method's own signature is what answers: a fallback carries `Any` in the
component position.
"""
_declares(fn, @nospecialize(comp), extra...) =
    hasmethod(fn, Tuple{typeof(comp),extra...}) &&
    Base.unwrap_unionall(which(fn, Tuple{typeof(comp),extra...}).sig).parameters[2] !== Any

# --- tiers (§8.2) -------------------------------------------------------------
# A tier is never spelled in a signature; the store every leaf declares names it
# (D-263). The enum is the build's internal answer, not an authoring surface.

@enum Tier CONTINUOUS DISCRETE

tier_word(tier::Tier) = tier === CONTINUOUS ? "continuous" : "discrete"

"""
A contract declaration `fn` as the tier reads it (D-263), in its declared shape:
on the continuous tier walked at `S`, a `Pinned` entry yielding its type
(D-265); on the discrete tier as written. A `NoFeedthrough` entry is its
entry's on both tiers, the mark read by `withheld_faces` (§8.2). `S` is `Float64` for every reader but
the structure step's wire pass, which also reads it at the marker. A bare
contract stays its one type, so `is_bare` reads the shape off it (D-437).
"""
function contract_at(fn, @nospecialize(comp), tier::Tier, ::Type{S} = Float64) where {S}
    _declares(fn, comp) || return NamedTuple()
    decl = invoke_declaration(fn, comp)
    entry_at(P) = tier === CONTINUOUS ? retype_entry(S, P) : _unmarked(P)
    decl isa NamedTuple ? map(entry_at, decl) : entry_at(decl)
end

"""
`contract_at` in the keyed form, a bare contract as its one entry under the
default face `u` or `y` (D-437): what the bookkeeping past the structure step
reads by name.
"""
declared_at(fn, @nospecialize(comp), tier::Tier, ::Type{S} = Float64) where {S} =
    _keyed(contract_at(fn, comp, tier, S), default_name(fn))

# Design: §7.1, §7.3, §8.2, D-437, D-438.
# The name a bare declaration's one entry takes, the declaration's letter.
default_name(::typeof(x_init)) = :x  # COV_EXCL_LINE
default_name(::typeof(s_init)) = :s  # COV_EXCL_LINE
default_name(::typeof(m_init)) = :m  # COV_EXCL_LINE
default_name(::typeof(u_types)) = :u  # COV_EXCL_LINE
default_name(::typeof(y_types)) = :y  # COV_EXCL_LINE

# A declaration's value in the keyed form (§8.2): a `NamedTuple` as declared,
# `nothing` as no entry, a bare value or type as its one entry under `letter`.
_keyed(@nospecialize(declared::NamedTuple), ::Symbol) = declared
_keyed(::Nothing, ::Symbol) = NamedTuple()
_keyed(@nospecialize(declared), letter::Symbol) = NamedTuple{(letter,)}((declared,))

"""
Is a declaration's value bare (D-437, D-438): a store neither a `NamedTuple`
nor `nothing`, or a contract declared as one type? The shape is read off the
declared value, never off the keyed form, whose one name a named declaration
may also spell.
"""
is_bare(@nospecialize(declared)) = !(declared isa Union{Nothing,NamedTuple})

# The tier's own update law (D-195). Everything downstream asks for it
# *through* the tier, so no code path ever holds a name that serves both; the
# output stages are one pair of names shared by both tiers (D-220), so every
# caller names them directly instead.
update_of(tier::Tier) = tier === CONTINUOUS ? x_deriv : s_update

# --- the bundle law (§5.2) ----------------------------------------------------
# A name appears in a component's bundle iff the corresponding store or fact
# exists for that component. Undeclared stores are *absent*, never
# `nothing`-filled, so a body destructuring what it does not own fails at the
# destructuring rather than reading a filler.

"""
Bundle field names for `fn` on component `comp` at tier `tier`, given its discovered
stage-1 ports.

The by-type declarations are asked at nominal `Float64`: presence is a property
of the declaration's key set, which is fixed by the declaration and cannot vary
with the activation scalar, so the bundle shape is the same at every activation.

The per-function, per-tier name sets are closed, and so are the state letters:
`x`/`y_x` with `m` on the continuous tier, `s`/`y_s` with `Δt` on the discrete
(D-195).
"""
function bundle_names(fn, @nospecialize(comp), tier::Tier, stage1_ports::Tuple)
    update = update_of(tier)
    bundle_fields = Symbol[]
    if tier === CONTINUOUS
        invoke_declaration(x_init, comp) !== nothing && push!(bundle_fields, :x)
        invoke_declaration(m_init, comp) !== nothing && push!(bundle_fields, :m)
    else
        invoke_declaration(s_init, comp) !== nothing && push!(bundle_fields, :s)
    end
    if fn === y_feedthrough
        !isempty(feedthrough_faces(comp, tier)) && push!(bundle_fields, :u)
    elseif fn === update
        !isempty(declared_at(u_types, comp, tier)) && push!(bundle_fields, :u)
    end
    if fn === y_feedthrough
        !isempty(stage1_ports) && push!(bundle_fields, tier === CONTINUOUS ? :y_x : :y_s)
    elseif fn === update
        !isempty(declared_at(y_types, comp, tier)) && push!(bundle_fields, :y)
    end
    _declares_workspace(comp) && push!(bundle_fields, :ws)
    push!(bundle_fields, :t)
    tier === DISCRETE && push!(bundle_fields, :Δt)
    tuple(bundle_fields...)
end

_declares_workspace(@nospecialize(comp)) = _declares(ws_init, comp, Type{Float64})

"""
The input faces `y_feedthrough`'s bundle withholds (§5.2, §8.2): the `u_types`
entries wrapped in `NoFeedthrough`, a marked bare contract's face `u`, in
declaration order. Read on the declaration as written, since the contract
readers strip the mark.
"""
function withheld_faces(@nospecialize(comp))
    _declares(u_types, comp) || return Symbol[]
    Symbol[face for (face, P) in pairs(_keyed(invoke_declaration(u_types, comp), default_name(u_types)))
           if _withholds(P)]
end

"""
The input faces `y_feedthrough` receives, the declared ones less the withheld,
in declaration order (§5.2, §8.2). Stage 2 depends on exactly these.
"""
feedthrough_faces(@nospecialize(comp), tier::Tier) =
    filter(∉(withheld_faces(comp)), collect(keys(declared_at(u_types, comp, tier))))

"""
Bundle field names for a guard or handler (§5.2): the update law's view of the
world — `x, m, y, u, t [, ws]` — one closed set shared by both halves, on the
continuous tier only. The same iff rule as `bundle_names`, without a stage-1
distinction: guards and handlers run against the complete fresh table.
"""
function event_bundle_names(@nospecialize(comp))
    bundle_fields = Symbol[]
    invoke_declaration(x_init, comp) !== nothing && push!(bundle_fields, :x)
    invoke_declaration(m_init, comp) !== nothing && push!(bundle_fields, :m)
    !isempty(declared_at(u_types, comp, CONTINUOUS)) && push!(bundle_fields, :u)
    !isempty(declared_at(y_types, comp, CONTINUOUS)) && push!(bundle_fields, :y)
    _declares_workspace(comp) && push!(bundle_fields, :ws)
    push!(bundle_fields, :t)
    tuple(bundle_fields...)
end

# The maximal legal sets (§5.2, Appendix B), keyed by family and tier. A
# component's bundle narrows one of these to declared reality.
const LEGAL_BUNDLE = Dict(
    (:y_state, CONTINUOUS)     => (:x, :m, :t, :ws),
    (:y_feedthrough, CONTINUOUS)    => (:x, :m, :u, :y_x, :t, :ws),
    (:x_deriv, CONTINUOUS) => (:x, :m, :y, :u, :t, :ws),
    (:y_state, DISCRETE)       => (:s, :t, :Δt, :ws),
    (:y_feedthrough, DISCRETE)      => (:s, :u, :y_s, :t, :Δt, :ws),
    (:s_update, DISCRETE)       => (:s, :y, :u, :t, :Δt, :ws),
    (:guard, CONTINUOUS)            => (:x, :m, :y, :u, :t, :ws),
    (:handler, CONTINUOUS)          => (:x, :m, :y, :u, :t, :ws))

# Every name any family may carry at a tier: the wrong-tier test's universe.
_tier_names(tier::Tier) =
    union((fields for ((_, set_tier), fields) in LEGAL_BUNDLE if set_tier === tier)...)

"""
§5.2's three classes for a bundle field the component's bundle lacks: a name
this family may carry that the component did not declare; a name this tier
never carries but the other does (the state letters included, D-195); or a
name illegal for this family, which is also every name from nowhere.
"""
function classify_bundle_field(family::Symbol, tier::Tier, field::Symbol)
    field in get(LEGAL_BUNDLE, (family, tier), ()) && return :undeclared
    field in _tier_names(tier) && return :illegal_for_family
    field in _tier_names(tier === CONTINUOUS ? DISCRETE : CONTINUOUS) && return :wrong_tier
    :illegal_for_family
end

"""
A bundle field read the bundle lacks, classified: `:no_feedthrough` where
`y_feedthrough` reads `u` and the marks, the `withheld` faces, withhold every
input (§8.2), and
`classify_bundle_field`'s class otherwise. The probe and the runtime catch
site share it.
"""
bundle_read_reason(family::Symbol, tier::Tier, withheld::Vector{Symbol}, field::Symbol) =
    family === :y_feedthrough && field === :u && !isempty(withheld) ?
        :no_feedthrough : classify_bundle_field(family, tier, field)

# --- probe values (§9.3, D-501, D-503, D-505) ---------------------------------
# Root inputs are the one terminal with no producer; the build synthesizes their
# values here, at the declared type. The chain has the leaf walk's four arms, and
# each part is reached through `synthesize_probe_value`, so an author's method on
# any type wins at any depth. A miss throws `ProbeValueMiss` naming the type it
# failed on; `cell_layout` turns it into `MissingProbeValue` with the face.

# The chain's miss, private to the build: `:refused`, a throw out of `inner`'s
# `zero` or constructor (`cause`); `:wrong_type`, a value of type `observed`.
struct ProbeValueMiss <: Exception
    reason::Symbol
    inner::Any
    cause::Union{Nothing,Exception}
    observed::Any
end

# What passes the chain's catches unframed: a miss raised at any depth, beside
# what passes every frame. Local, so that a miss escaping an author's
# declaration through `invoke_declaration` is still framed there.
_passes_chain(err) = err isa ProbeValueMiss || _passes_frame(err)

# A real is an atom: `zero`, never `P()`.
probe_value(::Type{P}) where {P<:Real} = _refusing(() -> zero(P), P)
probe_value(::Type{E}) where {E<:Enum} = first(instances(E))
# Element-wise: a static array type has a `P()` that throws for every size but zero.
probe_value(::Type{P}) where {P<:StaticArray} =
    _construct(P, Any[synthesize_probe_value(eltype(P)) for _ in 1:length(P)])
# A struct, a `Tuple` or a `NamedTuple`: the author's `P()` where one states a
# default, else its unparameterized name's where that returns a `P` (D-503), else its
# fields' probe values. The value's type decides, since Base's `NamedTuple()`
# returns `(;)` at every `NamedTuple` type.
function probe_value(::Type{P}) where {P}
    _states_default(P) && return _call_default(P, P)
    unparameterized = P.name.wrapper
    if unparameterized !== P && _states_default(unparameterized)
        value = _call_default(unparameterized, P)
        value isa P && return value
    end
    _construct(P, Any[synthesize_probe_value(F) for F in fieldtypes(P)])
end

# A zero-argument call on `callee` reaches a method that states a default: one
# that is no vararg method, which takes any count and may recurse at none, as
# `V(xs::Real...) = V(promote(xs...)...)` does. A keyword or optional-argument
# method counts, so `@kwdef` serves (D-505).
_states_default(callee) = hasmethod(callee, Tuple{}) && !which(callee, Tuple{}).isva

# An author's zero-argument method, `P`'s own or its unparameterized name's
# (`callee`): a throw is framed at `P` (§13.2).
function _call_default(callee, ::Type{P}) where {P}
    try
        callee()
    catch err
        _passes_chain(err) && rethrow()
        throw(DiagnosticError(UserCodeFraming(fn = String(nameof(P)), inner = P, cause = err)))
    end
end

# The chain's one call of `probe_value`, at the root and at every part. A throw
# out of it is an author's method failing, framed (§13.2): the chain's own arms
# raise only misses and diagnostics. A value of another type is a miss.
function synthesize_probe_value(::Type{P}) where {P}
    value = try
        probe_value(P)
    catch err
        _passes_chain(err) && rethrow()
        throw(DiagnosticError(UserCodeFraming(fn = "probe_value", inner = P, cause = err)))
    end
    value isa P || throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))
    value
end

# `P` from its parts' values, through the constructor expressions the walk's
# `reconstruct` emits.
_construct(::Type{P}, parts::Vector{Any}) where {P} =
    _refusing(() -> reconstruct(P, Any[l for part in parts for l in _leaf_values(part)], 0), P)

# A call into `P`'s own code, `zero` or a constructor: its throw is a miss on `P`.
function _refusing(call, ::Type{P}) where {P}
    try
        call()
    catch err
        _passes_chain(err) && rethrow()
        throw(ProbeValueMiss(:refused, P, err, nothing))
    end
end

# --- the user-code frame (§13.2, D-248) ---------------------------------------
# Every user-authored method the framework invokes is reached through one of the
# two accessors below, and every per-component body that reads declarations
# without a path in hand runs under `at_component`, which fills the path in.

# What passes through a frame unwrapped: none of these is user code failing.
_passes_frame(err) =
    err isa DiagnosticError || err isa InternalInvariant || err isa InterruptException

"""
The framing accessor for a declaration (§13.2, D-248): `fn(comp, args...)`, a
throw out of it framed as `UserCodeFraming` naming the method. The path is
not known here; `at_component` fills it.

A few reads stay bare because the build already invoked the same declaration
through this accessor and it returned: `conditions.jl`'s `_resolve_entries`,
`_store_bases` and `_declared_workspace`, readers.jl's `get_mode` resolution
(`_read_shape` and `_resolve_selector`), build.jl's `establish_defaults!`, and
`children` reaching `assembly.jl`'s `_children`.
"""
function invoke_declaration(fn, @nospecialize(comp), args...)
    try
        fn(comp, args...)
    catch err
        _passes_frame(err) && rethrow()
        throw(DiagnosticError(UserCodeFraming(fn = String(nameof(fn)), cause = err)))
    end
end

"""
The framing accessor for a probed bundle-taking function (§13.2, D-248):
`fn(comp, bundle)`. A `FieldError` matched against the bundle's own type is the
bundle-law diagnostic, classified (§5.2); any other throw is the plain frame,
carrying the bundle's names and the synthesized inputs as a spelling.
"""
function invoke_probed(fn, family::Symbol, path::String, @nospecialize(comp), tier::Tier,
                       @nospecialize(bundle::NamedTuple))
    try
        fn(comp, bundle)
    catch err
        _passes_frame(err) && rethrow()
        if err isa FieldError && err.type === typeof(bundle)
            throw(DiagnosticError(BundleFieldError(path = path, family = String(family),
                tier = tier === CONTINUOUS ? :continuous : :discrete, field = err.field,
                legal = collect(keys(bundle)),
                reason = bundle_read_reason(family, tier, withheld_faces(comp), err.field))))
        end
        # A withheld face read off a `u` that carries the rest, matched against
        # the bundle's own `u` (§5.2, §8.2).
        if err isa FieldError && family === :y_feedthrough && haskey(bundle, :u) &&
           err.type === typeof(bundle.u) && err.field in withheld_faces(comp)
            throw(DiagnosticError(BundleFieldError(path = path, family = String(family),
                tier = tier === CONTINUOUS ? :continuous : :discrete, field = err.field,
                legal = collect(keys(bundle.u)), reason = :no_feedthrough)))
        end
        throw(DiagnosticError(UserCodeFraming(path = path, fn = String(family),
            bundle = collect(keys(bundle)), inputs = _inputs_spelling(bundle), cause = err)))
    end
end

_inputs_spelling(bundle::NamedTuple) = haskey(bundle, :u) ? _value_spelling(bundle.u) : ""

# One line, never empty, whatever the author's `show` does: a lift's frame is
# told apart by its spelling. A `show` that throws must not replace the throw
# the frame is already carrying.
function _value_spelling(value)
    spelling = try replace(sprint(show, value; context = :compact => true), '\n' => ' ')
    catch err; err isa InterruptException ? rethrow() : "<unshowable>" end
    isempty(spelling) ? "<shows nothing>" : spelling
end

"""
The path of the component whose frame is running (§13.2): `at_component` binds
it around its thunk, so a helper called inside a declaration body can name a
child by its full path. The root's path, `""`, outside any frame.
"""
const COMPONENT_PATH = ScopedValue{String}("")

"""
The component frame (§13.2, D-248): runs `thunk()` for the component at `path`
with `COMPONENT_PATH` bound to it, and fills the path into a `UserCodeFraming`
an accessor raised without one. Every other throw passes.
"""
function at_component(thunk, path::String)
    try
        with(thunk, COMPONENT_PATH => path)
    catch err
        if err isa DiagnosticError{UserCodeFraming} && isempty(err.carried.path)
            framing = err.carried
            throw(DiagnosticError(UserCodeFraming(path = path, fn = framing.fn,
                                                  bundle = framing.bundle,
                                                  inputs = framing.inputs,
                                                  face = framing.face, inner = framing.inner,
                                                  cause = framing.cause)))
        end
        rethrow()
    end
end
