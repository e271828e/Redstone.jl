# The declaration layer: the component root type, the declarations of both tiers
# and of an assembly, rate scopes, state events and the stages, then the readers
# the build asks them through and the user-code frame.
# Design: §2.3, §7.2, §8.1, §8.2.

# --- the one root type (§8.5) -------------------------------------------------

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

# Examples

```jldoctest
julia> import Redstone: AbstractComponent, Simulation, init!, set, signal, step!,
                        u_types, x_deriv, x_init, y_state, y_types

julia> struct Lag <: AbstractComponent
           τ::Float64
       end

julia> x_init(::Lag) = 0.0;

julia> u_types(::Lag) = Float64;

julia> y_types(::Lag) = Float64;

julia> y_state(::Lag, (; x)) = x;

julia> x_deriv(lag::Lag, (; x, u)) = (u - x) / lag.τ;

julia> sim = Simulation(Lag(0.5); h_max = 1//10);

julia> init!(sim, set(u = 1.0));

julia> step!(sim; steps = 10);

julia> round(signal(sim, ""); digits = 3)
0.865
```
"""
abstract type AbstractComponent end

# --- what an author declares --------------------------------------------------

# Design: §7.1, §8.2, §8.5, D-263.
# The classifier asks whether a method is declared, never what this fallback
# returns (see `_declares`).
"""
    x_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial continuous state, as a
`NamedTuple` of named values or as one [bare](@ref g-bare-store) value.

Every [primitive](@ref g-primitive) defines exactly one of `x_init` and
[`s_init`](@ref). The choice makes it continuous or discrete. A continuous one returns one
of these.

- A `NamedTuple`, as in `x_init(::Engine) = (ω = 0.0,)`. The component's functions read
  `x.ω`.
- One bare value, as in `x_init(c::Integrator) = c.x0`. The component's functions receive
  it as `x` itself, and its one field is named `x`.
- `nothing`, for a continuous primitive without state.

Each field, or the bare value, is one `Float64` or one `SArray` of `Float64`. Its numbers
follow the scalar of each [activation](@ref g-activation), such as the `Dual` of
[`linearize`](@ref). Integers, `Bool`s and enums belong in [`m_init`](@ref). A state needs
an [`x_deriv`](@ref) method.

The build refuses these.

- `EmptyStore`: the value `(;)`, in place of `nothing`.
- `IllegalStateLeaf`: a field or bare value of any other type.
- `IllegalName`: a field name that is no Julia identifier.
- `StoreWithoutUpdate`: a state with neither `x_deriv` nor `s_update`.
- `TierUnreadable`: a primitive that defines neither `x_init` nor `s_init`.
- `DeclarationOnWrongTier`: a primitive that defines both, or an update law of the other
  [tier](@ref g-tier).
"""
x_init(::Any) = nothing

# Design: §7.3, §8.2, D-195, D-231, D-263, D-518, D-519.
# The classifier asks whether a method is declared (see `_declares`).
"""
    s_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial discrete state, as a
`NamedTuple` of named values or as one [bare](@ref g-bare-store) value.

Every [primitive](@ref g-primitive) defines exactly one of [`x_init`](@ref) and `s_init`.
The choice makes it continuous or discrete. A discrete one returns one of these.

- A `NamedTuple`, as in `s_init(::Counter) = (n = 0,)`. The component's functions read
  `s.n`.
- One bare value, as in `s_init(::Counter) = 0`. The component's functions receive it as
  `s` itself, and its one field is named `s`.
- `nothing`, for a discrete primitive without state. It still runs at its
  [ticks](@ref g-tick) and holds its outputs between them.

Each value is isbits and built of real numbers, `Bool`s and enums, such as an `SArray`, a
tuple or a struct of them. Use an enum for a label, and keep text and bulk data on the
component instance. The value fixes the type at every [activation](@ref g-activation), so
`0` declares an `Int` state for good. A state needs an [`s_update`](@ref) method.

The build refuses these.

- `EmptyStore`: the value `(;)`, in place of `nothing`.
- `IllegalStoreField`: a field or bare value of any other type, such as a `String`, a
  `Symbol`, a `Char` or a `Vector`.
- `IllegalName`: a name that is no Julia identifier, of a field here or inside a value.
- `StoreWithoutUpdate`: a state with neither `s_update` nor `x_deriv`.
- `DeclarationOnWrongTier`: a primitive that also defines `x_init` or `x_deriv`.
"""
s_init(::Any) = nothing

# Design: §7.3, §8.2, D-231, D-518, D-519.
"""
    m_init(c) -> NamedTuple, value or nothing

Return the [component](@ref g-component)'s initial modes, as a `NamedTuple` of
named values or as one [bare](@ref g-bare-store) value.

A continuous [primitive](@ref g-primitive) declares its modes by value, as in
`m_init(::Engine) = (phase = off,)`, or `m_init(::Switch) = false` for the bare
form, whose one field is named `m`. The values are of the types [`s_init`](@ref) takes.
A primitive without modes defines no method.

Within a [step](@ref g-step), [event](@ref g-state-event) handlers alone write
the modes. A [condition](@ref g-condition) sets them at `init!` or `overlay!`. A
primitive may declare modes that no event of its own changes.

The build refuses these.

- `DeclarationOnWrongTier`: modes on a discrete primitive.
- `EmptyStore`: the value `(;)`.
- `IllegalStoreField`: a field or bare value of a type `s_init` does not take.
- `IllegalName`: a name that is no Julia identifier, of a field here or inside a value.
"""
m_init(::Any) = nothing

# Design: §8.2, D-077, D-263.
"""
    ws_init(c, ::Type{T}) -> Any

Allocate the [component](@ref g-component)'s [workspace](@ref g-workspace) at
the scalar type `T`.

A workspace holds the arrays that a heavy computation writes in place. The framework calls
`ws_init` ahead of a run and hands its result to the component's functions as the `ws`
field of their [bundle](@ref g-bundle). Sizes come from the instance and eltypes from `T`,
as in `ws_init(c::KF, ::Type{T}) where {T} = (P = Matrix{T}(undef, c.n, c.n),)`.

The method takes `T` on both [tiers](@ref g-tier). A continuous component receives the
scalar of each [activation](@ref g-activation), such as the `Dual` of
[`linearize`](@ref), and a discrete one always `Float64`.

Write the workspace before you read it in every call, since its contents at the start of a
call are unspecified. A value left there for the next call can give wrong results without
a warning, and belongs in the component's state. The framework never reads or writes a
workspace. A component that needs no [scratch](@ref g-scratch) defines no method.
"""
function ws_init end

# Design: §8.2, D-078, D-263, D-437, D-519.
"""
    u_types(c) -> NamedTuple or Type

Return the types the [component](@ref g-component) accepts on its inputs, as a
`NamedTuple` by input name or as one type.

Write one [entry](@ref g-entry) per input, at `Float64`, as in
`u_types(::Engine) = (throttle = Float64, starter = Bool)`. The component's functions read
`u.throttle`. The default declares no inputs.

A component with one input may return its type alone, as in
`u_types(::Integrator{V}) where {V} = V`. The functions then receive the value as `u`
itself. The [face](@ref g-face) of this [bare](@ref g-bare-contract) input is `u`, so a wire
names it `"integrator/u"`.

An entry is one of these.

- A concrete type that a [port](@ref g-port) may hold, as [`y_types`](@ref) states. The
  output wired to it has exactly that type, so an `Int` output does not feed a `Float64`
  input.
- An abstract type, which accepts an output of any concrete subtype.
- [`Pinned{P}`](@ref Pinned), for an input whose code cannot take a `Dual`.
- [`NoFeedthrough{P}`](@ref NoFeedthrough), for an input that [`y_feedthrough`](@ref) does
  not read.

On a continuous [primitive](@ref g-primitive), an input whose unpinned entry holds a
`Float64`, or is abstract, may arrive at the scalar of the
[activation](@ref g-activation), such as the `Dual` of [`linearize`](@ref), or stay a
`Float64`. Write the component's math for any `Real`. On a discrete primitive every entry
stays as written.

The build refuses these.

- `WireTypeMismatch`: a wire from an output whose type does not fit the entry.
- `WalkingFaceAtFrozenEntry`: a wire from an output that follows the scalar to an entry
  that does not admit it, such as a `Pinned` one.
- `AbstractAtRoot`: a [root input](@ref g-root-input) that feeds abstract entries alone,
  since nothing then fixes its type.
- `RootInputTypeConflict`: a root input that feeds entries of different concrete types.
- `MissingProbeValue`: a root input whose type is a struct with no `probe_value` method,
  which gives the build a value to call the component with. Define
  `probe_value(::Type{Wind}) = Wind(0.0)` for a type of your own.
- `IllegalPortType`: an entry that is no type, a concrete one that `y_types` would refuse, an
  abstract one that subtypes `Function`, or a marker below the top of an entry.
- `DeclarationOnWrongTier`: a `Pinned` entry on a discrete primitive.
- `IllegalName`: an input name that is no Julia identifier.
"""
u_types(::Any) = NamedTuple()

# Design: §4.3, §8.2, §9.3, D-263, D-437, D-518.
"""
    y_types(c) -> NamedTuple or Type

Return the types of the [component](@ref g-component)'s output
[ports](@ref g-port), as a `NamedTuple` by port name or as one type.

Write one [entry](@ref g-entry) per port, at `Float64`, as in
`y_types(::Engine) = (M_shaft = Float64, P = Float64)`. The output
[stages](@ref g-stage-function) [`y_state`](@ref) and [`y_feedthrough`](@ref) return the
values, each port from exactly one of them. The build finds out which.

A component with one output may return its type alone, as in
`y_types(::Integrator{V}) where {V} = V`. The stage then returns the value itself. The
[face](@ref g-face) of this [bare](@ref g-bare-contract) port is `y`. A wire names it
`"integrator/y"`, and a reader by the path `"integrator"` with that name or alone.

A port's type is isbits and built of real numbers, `Bool`s and enums, such as an `SArray`, a
tuple or a struct of them. Use an enum for a label, and keep text and bulk data on the
component instance.

A stage returns each value at exactly its declared type, so an `Int` such as `0` is refused
at a `Float64` port. On a continuous [primitive](@ref g-primitive), each `Float64` of an
entry, alone or as a type parameter, follows the scalar of the
[activation](@ref g-activation), such as the `Dual` of [`linearize`](@ref). A constant
`Float64` still passes there. An entry wrapped in [`Pinned`](@ref) keeps its type, and so
does every entry of a discrete primitive.

The build refuses these.

- `IllegalPortType`: an entry that no port may hold, such as a `Vector`, a `Symbol`, a
  `Char`, a function or a value that is no type. So is a [`NoFeedthrough`](@ref) entry, a
  `Pinned` below the top of an entry, and an unpinned entry of a continuous primitive with
  a parameter that no `Dual` fits, as under a bound `T <: AbstractFloat`.
- `DeclarationOnWrongTier`: a `Pinned` entry on a discrete primitive.
- `IllegalName`: a name that is no Julia identifier, of a port or of a field inside its type.
- `StatelessWithoutOutputs`: a primitive with an empty state and no `y_types`.
- `DeclaredNotProduced`: a port that no stage returns.

The stages' docstrings state the refusals of what they return.
"""
y_types(::Any) = NamedTuple()

# Design: §8.2, D-263, D-265.
# Defined in `leaves.jl`.
"""
    Pinned{P}

The marker that keeps one `u_types` or `y_types` [entry](@ref g-entry) at type
`P`, whatever scalar the model runs at.

Wrap a whole entry of [`u_types`](@ref) or [`y_types`](@ref), as in `Pinned{Float64}` or
`Pinned{SVector{3,Float64}}`. A `Float64` entry of a continuous
[primitive](@ref g-primitive) otherwise follows the scalar of each
[activation](@ref g-activation), and is a `Dual` where [`linearize`](@ref),
[`trim!`](@ref) or [`Rodas5P`](@ref) takes derivatives.

- On an input, use it where the component's code takes a `Float64` alone, as a call to a C
  library does. The build refuses a wire from an output that follows the scalar as
  `WalkingFaceAtFrozenEntry`. [`Freeze`](@ref Redstone.Library.Freeze) between the two
  drops the partials.
- On an output, use it for a value that changes at [events](@ref g-state-event) alone, or
  one the stage passed through [`drop_partials`](@ref). The stage returns a plain `P`. A
  `Dual` there is refused as `ConformanceFailure`, once the model is evaluated at one.

No derivative passes through a pinned entry. A real dependence hidden by one reads as zero
in `linearize`, and can stall the search of `trim!`, whose residuals still hold it.

A marker below the top of an entry, in a type parameter, is refused as `IllegalPortType`. A
discrete primitive's entries never follow the scalar, so a `Pinned` entry there is refused
as `DeclarationOnWrongTier`.
"""
Pinned

# Design: §5.2, §5.3, §8.2, D-500.
# Defined in `leaves.jl`. Each reader of `u_types` as written strips the mark or
# reads it, as `contract_at` and `withheld_faces` do.
"""
    NoFeedthrough{P}

The marker on a [`u_types`](@ref) [entry](@ref g-entry) that no output stage
reads, withheld from [`y_feedthrough`](@ref).

Mark an input that only the update law, a [guard](@ref g-guard) or a handler reads, as in
`u_types(::C) = (r = Float64, v = NoFeedthrough{Float64})`. The build adds no
[feedthrough](@ref g-feedthrough) edge for it, so a wire into it closes no
[algebraic loop](@ref g-algebraic-loop) through the component's outputs.

The [bundle](@ref g-bundle) of `y_feedthrough` carries the unmarked inputs
alone, and no `u` when every input is marked. [`x_deriv`](@ref),
[`s_update`](@ref), the guards and the handlers receive every input.

The marker wraps a whole entry, or a [bare](@ref g-bare-contract) declaration whole. Over
[`Pinned`](@ref) it stands outermost, as in `NoFeedthrough{Pinned{Float64}}`. The input is
otherwise an ordinary input of type `P`, on both [tiers](@ref g-tier).

A read of a marked input in `y_feedthrough` is refused as `BundleFieldError`, at
the build's probe or as the `StepError` of the first evaluation that takes the
branch. A marker below the top of an entry is refused as `IllegalPortType`, and
so is a `NoFeedthrough` entry of [`y_types`](@ref).
"""
NoFeedthrough

# Design: §8.2, §9.5, D-598.
"""
    drop_partials(x) -> Any

Return the number `x` without its partials, whatever the depth of its `Dual`.

Anything but a `ForwardDiff.Dual` is returned as it is, an array included, so an array
takes the broadcast `drop_partials.(v)`.

A [stage](@ref g-stage-function) that calls code which accepts a `Float64` alone passes it
`drop_partials(x)`, and writes the result to a [`Pinned`](@ref) output.
`ForwardDiff.value` drops one layer. That is too few where a model at a `Dual` runs under
[`Rodas5P`](@ref), whose Jacobian nests a second `Dual` in the first. No derivative
passes through such a value. Between two [components](@ref g-component),
[`Freeze`](@ref Redstone.Library.Freeze) does the same.
"""
drop_partials(x) = x
drop_partials(x::ForwardDiff.Dual) = drop_partials(ForwardDiff.value(x))

# --- what an assembly declares (§8.6) -----------------------------------------

# Design: §8.5, §8.6, D-170, D-477.
# No fallback, since defining it marks the assembly class.
"""
    local_wires(c) -> collection of Pair

Return the [assembly](@ref g-assembly)'s internal [wires](@ref g-local-wire), an
ordered collection of `"child/face" => "child/face"` pairs.

Every pair runs from a child's output [face](@ref g-face) to a child's input face, as in
`local_wires(::Loop) = ("plant/y" => "ctl/u", "ctl/y" => "plant/u")`. An endpoint names an
immediate child of the assembly and one of its faces. An element of a
[container field](@ref g-container-children) is such a child, as in `"aircraft/2/face"`.

Every input of a child is fed exactly once, here or through [`input_wires`](@ref). An
output may feed any number of inputs, or none. [`output_wires`](@ref) exposes a child's
output on the assembly's own boundary.

Defining `local_wires` is what makes a [component](@ref g-component) an
assembly, so an assembly defines it even with no wires, as
`local_wires(::A) = ()`.

The build refuses these.

- `IllegalWireEntry`: a value that is no collection of such pairs, a bare `Pair` included.
  Write a single wire as the one-entry tuple `("a/y" => "b/u",)`, here and in the two
  boundary declarations.
- `PathResolution`: an endpoint that names no immediate child.
- `UnknownPort`: an endpoint that names no [port](@ref g-port) of its child.
- `FaceDirectionConflict`: an endpoint whose port has the wrong direction.
- `TwoProducers`: an input fed twice.
- `UnconnectedInput`: an input that nothing feeds.
- `WireTypeMismatch`: an output whose type does not fit the input, as [`u_types`](@ref)
  states.
- `AlgebraicCycle`: a loop of wires through outputs that depend on their inputs, as
  [`y_feedthrough`](@ref) states.
- `ClassMixed`: a component that defines `local_wires` beside any
  [primitive](@ref g-primitive) declaration.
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

Face names are Julia identifiers, unique across `input_wires` and
[`output_wires`](@ref) together. The build refuses a face name that is no
identifier as `IllegalName`, a name declared twice as `FaceNameCollision`, an endpoint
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

The build refuses a face name that is no Julia identifier as `IllegalName`, a
name declared twice across the two boundary declarations as `FaceNameCollision`, a source
that resolves to an input as `FaceDirectionConflict`, and a value that is no
collection of pairs as `IllegalWireEntry`.
"""
output_wires(::Any) = ()

# Design: §8.5, D-211.
"""
    transparent_container(c) -> Symbol or nothing

Return the name of the one [container field](@ref g-container-children) whose
children go by bare key, or `nothing`.

The elements of a `NamedTuple` field are children of the [component](@ref g-component),
named `"field/key"`. Under `transparent_container(::Formation) = :aircraft`, the child
`"aircraft/red"` is named `"red"` instead, everywhere a child name appears. That is in
wiring endpoints, [`sample_times`](@ref) keys, read paths, [`at`](@ref) prefixes and
diagnostics. Nothing else changes.

The declaration is optional, and a component names at most one field. The default,
`nothing`, keeps every container's name. A `Tuple` field keeps its own always, since its
elements go by index, `"field/1"`, and an index is no name.

On an [assembly](@ref g-assembly), the build refuses these.

- `TransparentContainerUnknown`: a return that is neither `nothing` nor the name of a
  `NamedTuple` container field.
- `ChildNameCollision`: a bare key that equals a sibling child's name, its own field's name
  or the name of a sibling container field that holds children.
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
reason on its [`ModelRequestedStop`](@ref) source. A return that is no string is
refused as `ConformanceFailure`.
"""
stop_reason(::Any) = ""  # COV_EXCL_LINE

# --- rate scopes (§6.3, §8.7, D-185, D-459) -----------------------------------

"""`fn()`, or `nothing` where its exact arithmetic leaves `Int`."""
function _exact_or_nothing(fn)
    try
        fn()
    catch err
        err isa Union{InexactError,OverflowError,DivideError} || rethrow()
        nothing
    end
end

"""`to_exact(value)` where it holds finitely, else an `ArgumentInvalid` throw for `call`."""
function _declared_quantity(to_exact, call::Symbol, value)
    quantity = _exact_or_nothing(() -> to_exact(value))
    quantity !== nothing && isfinite(quantity) && return quantity
    refuse(ArgumentInvalid(call = call, reason = :range, value = value, text = "`$call` holds " *
        (call === :Relative ? "its counts in `Int`, and $(repr(value)) is past it" :
         "an exact `Rational{Int}`, and $(repr(value)) is past `Int` or not finite") * " (§8.7)"))
end

# Design: §6.3, §8.7, §9.1, D-459, D-478.
"""
    Relative(D::Integer, Φ::Integer = 0) -> Relative

A sample time in [ticks](@ref g-tick) of the enclosing
[scope](@ref g-rate-scope), every `D`-th tick starting from the `Φ`-th.

As a [`sample_times`](@ref) [entry](@ref g-entry), `Relative(5)` runs its child at every
fifth tick of the enclosing scope, and `Relative(5, 2)` at the ticks 2, 7, 12 and so on,
counted from 0. `D` is the child's [divisor](@ref g-divisor) and `Φ` its
[phase](@ref g-phase). Entries multiply down the tree, so a `Relative(2)` child of an
[assembly](@ref g-assembly) at `Relative(5)` runs at every tenth tick of the outer scope.

`D = 1` admits no offset. To stagger two siblings of the same rate, put them in an assembly
that ticks at twice that rate, and give them `Relative(2, 0)` and `Relative(2, 1)`.

A child that ticks faster than its scope, or at a period in seconds, takes
[`Absolute`](@ref).

A float, a rational or a count that `Int` cannot hold is refused as `ArgumentInvalid`. The
build refuses `D < 1`, a `Φ` outside `0 ≤ Φ < D`, and an entry whose count of
[base ticks](@ref g-tick), multiplied down the tree, does not fit in `Int`, each as
`RatesViolation`.
"""
struct Relative
    D::Int
    Φ::Int
    Relative(D::Integer, Φ::Integer = 0) =
        new(_declared_quantity(Int, :Relative, D), _declared_quantity(Int, :Relative, Φ))
    function Relative(D::Real, Φ::Real = 0)
        value = D isa Integer ? Φ : D
        refuse(ArgumentInvalid(call = :Relative, reason = :not_a_count, value = value, text =
            "`Relative` counts ticks of the enclosing scope, so `Dₛ` and `Φₛ` are integers — " *
            "got $(repr(value)). A child that ticks faster than its scope, or at a " *
            "period in seconds, takes `Absolute`, as in `Absolute(1//100)` (§8.7)"))
    end
end

# Design: §6.3, §8.7, §9.1, §9.2, D-186, D-469, D-478, D-479.
"""
    Absolute(Δt::Union{Integer,Rational{<:Integer}},
             τ::Union{Integer,Rational{<:Integer}} = 0) -> Absolute

A sample time in exact rational seconds, with [ticks](@ref g-tick) at `t₀ + τ`,
then every `Δt`.

`Δt` is the period and `τ` the offset from the clock's origin `t₀`, each in seconds. As a
[`sample_times`](@ref) [entry](@ref g-entry), `Absolute(1//50)` runs its child at 50 Hz, and
`Absolute(1//50, 1//500)` does so 2 ms later. `Absolute(50)` is a period of 50 s. Each number
is an integer or a `Rational` of any integer type.

The entry is an [anchor](@ref g-anchor). It detaches its child from the
enclosing [scope](@ref g-rate-scope)'s ticks, so the child may tick faster than
its scope. [`Relative`](@ref) entries inside the child count the child's own ticks.

Every `Absolute` period and offset in the tree is a whole number of
[base ticks](@ref g-tick), so together they bound the [`Δt_base`](@ref g-dt_base) of a
[`Deployment`](@ref). An offset of `Δt/1000` can make that grid 1000 times finer.

A float or any other inexact real is refused as `ArgumentInvalid`, and so is a value that is
not finite or that `Rational{Int}` cannot hold. The build refuses a period that is not
positive, an offset outside `0 ≤ τ < Δt`, and entries whose counts of common base ticks do
not fit in `Int`, each as `RatesViolation`.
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
        argument, value, spelled = exact ?
            (:τ, τ, "an offset is an exact Rational in seconds — write `Absolute(1//50, 1//500)`") :
            (:Δt, Δt, "a period is an exact Rational in seconds — write `Absolute(1//50)` for 50 Hz")
        refuse(ArgumentInvalid(call = :Absolute, reason = :inexact, argument = argument,
            value = value,
            text = "$spelled, not $(repr(value)): grid derivation is GCD arithmetic (§8.7)"))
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
[anchored](@ref g-anchor) children appear.

A [container field](@ref g-container-children)'s bare name keys one
[entry](@ref g-entry) for all its elements. The name of one element, as in
`var"loops/inner" = Relative(2)`, keys an entry for it alone, which wins over the field's.

To let the assembly's user choose a rate, make it a field of the assembly and read it here,
as in `sample_times(a::A) = (nav = Relative(a.ratio),)`.

The build refuses a value that is not such a `NamedTuple`, a bare number in
place of a wrapper, a key that names no immediate child, and a key on a
continuous child, each as `RatesViolation`. `Relative` and `Absolute` state the refusals of
an entry's own values.
"""
sample_times(::Any) = (;)

# --- state events (§2.3, §8.2) -------------------------------------------------

# Design: §5.2, §10.4, D-090, D-566.
"""
    StateEvent(guard, handler; localized) -> StateEvent

One [state event](@ref g-state-event) of a [`state_events`](@ref) declaration, a
[guard](@ref g-guard), its handler and a detection policy.

The guard states a condition, and the handler returns the change to make. The event fires
when the condition begins to hold, and not again while it keeps holding. One that already
holds at [`init!`](@ref) fires there. The opposite crossing takes a second event, with the
opposite condition.

The guard and the handler both take the [component](@ref g-component) and its
[bundle](@ref g-bundle), which may carry `x`, `m`, `y`, `u`, `t` and `ws`. The policy fixes
what the guard returns, at every call.

- The guard of a [localized](@ref g-localized) event returns a `Float64`, and the condition
  holds where the value is `≥ 0`.
- The guard of a [non-localized](@ref g-non-localized) event returns a `Bool`.

Under either policy, a condition that begins and ceases to hold within one
[step](@ref g-step) can pass unseen.

The handler returns a `NamedTuple` of the [stores](@ref g-store) it writes, one or both of
these.

- `x` replaces the whole continuous state, as in `(; x = (; x..., ω = 0.0))`.
- `m` merges into the modes, as in `(; m = (; phase = running))`. Against a
  [bare](@ref g-bare-store) mode store it is one value, which replaces the mode.

The build refuses these.

- `EventHalfMissing`: a guard or a handler with no method for the component.
- `BundleFieldError`: a read of a name the bundle lacks.
- `GuardForm`: a guard that returns another type than its policy asks for.
- `HandlerReturnKey`: a returned key that names no store of the component.
- `ConformanceFailure`: a handler's return that is no `NamedTuple`, an `x` that lacks a
  field, an `m` that names no mode, or a value of another type.

A later return that breaks one of the last three ends the run with the same diagnostic.

# Keywords

- `localized`: required, `true` to locate the crossing inside the step and divide the step
  there, `false` to check the guard at [boundaries](@ref g-boundary) only.
"""
struct StateEvent
    # Untyped, since a type per event compiles the constructor for each.
    guard::Any
    handler::Any
    localized::Bool
    StateEvent(@nospecialize(guard), @nospecialize(handler); localized::Bool) = new(guard, handler, localized)
end

# Design: §5.2, §8.2, §10.6.
"""
    state_events(c) -> NamedTuple

Return the [component](@ref g-component)'s [events](@ref g-state-event), a
`NamedTuple` of name => [`StateEvent`](@ref), in priority order.

A continuous [primitive](@ref g-primitive) declares its events as named entries,
`state_events(::Engine) = (start = StateEvent(start_guard, start_handler; localized = false),)`.
The default declares no events.

The order of the entries decides which event fires. At a
[boundary](@ref g-boundary) a component fires at most one event per round, the
first eligible one in declaration order. The rounds repeat until none fires, so
the [guards](@ref g-guard) are decided again after each firing.

The build refuses a non-empty `state_events` on a discrete
primitive as `DeclarationOnWrongTier`. It refuses an entry that is not a
`StateEvent`, and a value that is neither a `NamedTuple` nor `()`, as
`EventHalfMissing`.
"""
state_events(::Any) = (;)

# Design: §5.3, §8.2, §9.3.
"""
    x_projection(c, x) -> NamedTuple or value

Return the continuous state `x` [projected](@ref g-projection) back onto the
[component](@ref g-component)'s manifold.

`x_projection` takes the state alone, not a [bundle](@ref g-bundle). One
[store](@ref g-store) goes in and the same store comes out. An attitude model
might declare `x_projection(c::Attitude, x) = (; q = normalize(x.q))`.

It runs at the end of each [step](@ref g-step), at the instant of each
[localized](@ref g-localized) event inside one, after each of the component's event
handlers, and at `init!` and `overlay!`, so it also reshapes an authored state. In between,
the component's functions can receive a state that has drifted off the manifold.

The return replaces the whole continuous state, so it carries every state field at the
state's type, or for a [bare](@ref g-bare-store) state one value at its type.

The method is optional and continuous-only. The build refuses it on a discrete
[primitive](@ref g-primitive), or on one with an empty state, as
`DeclarationOnWrongTier`, and a return whose fields or types differ from the
state's as `ConformanceFailure`.
"""
function x_projection end

# Design: §2.3.
_holding(σ::Bool) = σ
_holding(σ) = σ ≥ 0

# --- what an author defines (§5.2, D-220) -------------------------------------

# Design: §5.2, §5.3, §6.3, §8.2, D-220, D-252.
"""
    y_state(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s
[stage-1 outputs](@ref g-stage-function), the ones that do not depend on its inputs.

Define it for the [ports](@ref g-port) that follow from the component's own state, as in
`y_state(::Engine, (; x)) = (; ω = x.ω)`. A component exposes a state or mode field by
returning it here. A port returned here never depends instantly on an input, so it closes no
[algebraic loop](@ref g-algebraic-loop).

The [bundle](@ref g-bundle) carries no inputs. It may carry these names, each only if the
component has it.

- On a continuous [primitive](@ref g-primitive), `x`, `m`, `t` and `ws`.
- On a discrete one, `s`, `t`, `Δt` and `ws`, where `Δt` is its [tick](@ref g-tick) period.

The stage returns a `NamedTuple` of port values at their [`y_types`](@ref) types, or the
value itself under a [bare](@ref g-bare-contract) `y_types`, as in
`y_state(::Integrator, (; x)) = x`. [`y_feedthrough`](@ref) receives the return as `y_x`, or
`y_s` on a discrete primitive, so a value both stages need is computed once.

Keep the stage free of side effects, since it can run several times per
[step](@ref g-step), and a discrete primitive's again at a tick where an
[event](@ref g-state-event) fires. A discrete primitive's stages run at `init!` and then
only at its ticks, and its ports hold their values in between.

The stage is optional. The build refuses these.

- `BundleFieldError`: a read of a name the bundle lacks, such as `u`.
- `ConformanceFailure`: a value of another type than its port's, such as an `Int` at a
  `Float64` port.
- `UndeclaredReturnField`: a returned name that `y_types` lacks.
- `DeadStage`: the return `(;)` under a named `y_types`.
"""
function y_state end

# Design: §5.2, §5.3, §8.2, D-006, D-220, D-252.
"""
    y_feedthrough(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s
[stage-2 outputs](@ref g-stage-function), the ones that may depend on its inputs.

Define it for the [ports](@ref g-port) that need an input at the same instant, as in
`y_feedthrough(eng::Engine, (; x, m, u)) = (; M_shaft = ..., P = ...)`. The build takes each
of them to depend on every wired input, whatever the code reads, except those marked
[`NoFeedthrough`](@ref). It refuses a cycle of such ports as `AlgebraicCycle`, so return a
port that needs no input from [`y_state`](@ref).

The [bundle](@ref g-bundle) may carry these names, each only if the component has it.

- On a continuous [primitive](@ref g-primitive), `x`, `m`, `u`, `y_x`, `t` and `ws`.
- On a discrete one, `s`, `u`, `y_s`, `t`, `Δt` and `ws`, where `Δt` is its
  [tick](@ref g-tick) period.

Here `y_x` or `y_s` is what `y_state` returned. Under a [bare](@ref g-bare-contract)
[`u_types`](@ref), `u` is the value of the one input.

The stage returns a `NamedTuple` of port values at their [`y_types`](@ref) types, or the
value itself under a bare `y_types`, as in `y_feedthrough(g::Gain, (; u)) = g.k * u`.

Keep the stage free of side effects, since it can run several times per
[step](@ref g-step), and a discrete primitive's again at a tick where an
[event](@ref g-state-event) fires.

The stage is optional. The build refuses these.

- `BundleFieldError`: a read of a name the bundle lacks.
- `ConformanceFailure`: a value of another type than its port's, such as an `Int` at a
  `Float64` port.
- `UndeclaredReturnField`: a returned name that `y_types` lacks.
- `ProducedByTwoStages`: a port that both stages return.
- `DeadStage`: the return `(;)` under a named `y_types`.
"""
function y_feedthrough end

# Design: §5.2, §5.3, §8.2, D-015, D-220.
"""
    x_deriv(c, bundle) -> NamedTuple or value

Return the time derivative of the [component](@ref g-component)'s continuous
state.

Every continuous [primitive](@ref g-primitive) with a state defines it, as in
`x_deriv(eng::Engine, (; x, y, u)) = (ω = (y.M_shaft - u.M_load) / eng.J,)`. It
runs after the output [stages](@ref g-stage-function), when every
[port](@ref g-port) is fresh, so it reads the component's own outputs `y`
instead of computing them again. Its [bundle](@ref g-bundle) may carry `x`, `m`,
`y`, `u`, `t` and `ws`, each only if the component has it.

The return has exactly the fields of [`x_init`](@ref), in any order, each at the state's
type. For a [bare](@ref g-bare-store) state it is one value, as in
`x_deriv(::Integrator, (; u)) = u`.

Keep it free of side effects, since it runs several times per [step](@ref g-step).

The build refuses these.

- `StoreWithoutUpdate`: a state with no update law.
- `ConformanceFailure`: a return whose fields or types differ from the state's, such as an
  `Int` for a `Float64`.
- `BundleFieldError`: a read of a name the bundle lacks.
- `DeclarationOnWrongTier`: a primitive that also defines [`s_update`](@ref) or
  [`s_init`](@ref).
"""
function x_deriv end

# Design: §5.2, §5.3, §6.3, §8.2, D-195, D-220.
"""
    s_update(c, bundle) -> NamedTuple or value

Return the [component](@ref g-component)'s discrete state after one
[tick](@ref g-tick).

Every discrete [primitive](@ref g-primitive) with a state defines it, as in
`s_update(::Counter, (; s)) = (n = s.n + 1,)`. It runs at each of the
component's ticks, once the [boundary](@ref g-boundary)'s outputs and
[events](@ref g-state-event) have settled. The outputs therefore show the new state from the
next tick on. Its [bundle](@ref g-bundle) may carry `s`, `y`, `u`, `t`, `Δt` and `ws`, each
only if the component has it. `Δt` is the component's own tick period.

The return replaces the whole state, so it has every field of [`s_init`](@ref), in any order
and each of exactly its type. For a [bare](@ref g-bare-store) state it is one value, as in
`s_update(::Counter, (; s)) = s + 1`.

The build refuses these.

- `StoreWithoutUpdate`: a state with no update law.
- `ConformanceFailure`: a return whose fields or types differ from the state's.
- `BundleFieldError`: a read of a name the bundle lacks.
- `DeclarationOnWrongTier`: a primitive that also defines [`x_deriv`](@ref) or
  [`x_init`](@ref).
"""
function s_update end

# --- the family, and the forgotten import (§8.1, D-246) -----------------------

# Every one is a generic function this module owns, which
# `foreign_declarations` compares against.
"""The stage functions, declared by any method on the component's type."""
const STAGE_FAMILY = Function[y_state, y_feedthrough, x_deriv, s_update, x_projection]
"""What makes a component a primitive, in the design document's import-list order."""
const LEAF_FAMILY = Function[x_init, s_init, m_init, ws_init, u_types, y_types, state_events,
                             STAGE_FAMILY...]
"""Every declaration, the primitive's first, in the design document's import-list order."""
const DECLARATION_FAMILY = Function[LEAF_FAMILY..., local_wires, input_wires, output_wires,
                                    sample_times, transparent_container, stop_reason]

# Design: §8.1, D-246.
"""
The family names `comp`'s parent module binds to something other than the
framework's function, in family order.
"""
function foreign_declarations(@nospecialize(comp))
    author_module = parentmodule(typeof(comp))
    Symbol[nameof(fn) for fn in DECLARATION_FAMILY
           if isdefined(author_module, nameof(fn)) &&
              getfield(author_module, nameof(fn)) !== fn]
end

# Design: §8.2, D-350.
# Any method on the component's type declares the stage, whatever its last
# argument's annotation.
has_stage(fn, @nospecialize(comp)) = !isempty(methods(fn, Tuple{typeof(comp),Any}))

# A framework fallback matches too, so the matched method's own signature
# answers: a fallback carries `Any` in the component position.
"""Whether `fn` is declared for `comp`'s type, with the argument types `extra` after it."""
_declares(fn, @nospecialize(comp), extra...) =
    any(method -> Base.unwrap_unionall(method.sig).parameters[2] !== Any,
        methods(fn, Tuple{typeof(comp),extra...}))

_declares_workspace(@nospecialize(comp)) = _declares(ws_init, comp, Type{Float64})

# A loop, because a comprehension's closure would capture `comp` (see `_walk!`).
"""The names of the functions of `family` that `comp` defines, in the family's order."""
function defined_names(family::Vector{Function}, @nospecialize(comp))
    found = Symbol[]
    for fn in family
        (fn in STAGE_FAMILY ? has_stage(fn, comp) :
         fn === ws_init ? _declares_workspace(comp) : _declares(fn, comp)) &&
            push!(found, nameof(fn))
    end
    found
end

# Design: §8.2, D-289, D-437, D-438.
# Vectors, so one compiled body serves every set of names. `bare` is kept, since
# a named declaration may spell the default name itself.
"""
A contract, a store or a stage's products by name, in order, a bare one's one
value under its default name.
"""
struct Keyed
    names::Vector{Symbol}
    values::Vector{Any}
    bare::Bool
end

Keyed() = Keyed(Symbol[], Any[], false)
Keyed(@nospecialize(named::NamedTuple)) = Keyed(_field_names(typeof(named)), _elements(named), false)
Keyed(@nospecialize(value), letter::Symbol) = Keyed([letter], Any[value], true)
"""The store or contract `written` by name, a bare one's under `letter`, and none for `nothing`."""
_keyed(@nospecialize(written), letter::Symbol) =
    written isa NamedTuple ? Keyed(written) : written === nothing ? Keyed() : Keyed(written, letter)

Base.keys(keyed::Keyed) = keyed.names
Base.pairs(keyed::Keyed) = zip(keyed.names, keyed.values)
Base.isempty(keyed::Keyed) = isempty(keyed.names)
Base.haskey(keyed::Keyed, name::Symbol) = name in keyed.names
Base.getindex(keyed::Keyed, name::Symbol) = keyed.values[findfirst(==(name), keyed.names)::Int]

"""The value `keyed` spells, its one value where it is bare and a `NamedTuple` otherwise."""
spelled_value(keyed::Keyed) =
    keyed.bare ? only(keyed.values) : _named_tuple(keyed.names, keyed.values)
_named_tuple(names, values::Vector{Any}) =
    _new(NamedTuple{(names...,),Tuple{Any[typeof(value) for value in values]...}}, values)

# Design: §8.2, D-437.
"""
The contract `fn` declares for `comp`, one of `nothing` bare and with no entry
to wire to, which `classify_tier` refuses.
"""
function _contract(fn, @nospecialize(comp))
    written = invoke_declaration(fn, comp)
    written === nothing ? Keyed(Symbol[], Any[], true) : _keyed(written, default_name(fn))
end

# Design: §8.2, D-215.
"""
The events `comp` declares, by name, none for `()`, and bare for any other value
that is no `NamedTuple`, which `_check_event_declarations` refuses.
"""
function _declared_events(@nospecialize(comp))
    written = invoke_declaration(state_events, comp)
    written === () ? Keyed() :
    written isa NamedTuple ? Keyed(written) : Keyed(written, :state_events)
end

# Design: §8.2, §9.3, D-195, D-437, D-438.
# The stores are `Any`, and the constructor takes the component unspecialized,
# so a new component type compiles nothing here (D-289).
"""A primitive's declarations but `ws_init`, each read once and held as its author wrote it."""
struct Declared
    names::Vector{Symbol}  # the `LEAF_FAMILY` names it defines, in family order
    x::Any                 # a store's initial value, `nothing` where there is none
    s::Any
    m::Any
    events::Keyed
    ins::Keyed             # `u_types`, its marks included
    outs::Keyed            # `y_types`, likewise
    Declared(names::Vector{Symbol}, @nospecialize(comp)) =
        new(names, invoke_declaration(x_init, comp), invoke_declaration(s_init, comp),
            invoke_declaration(m_init, comp), _declared_events(comp),
            _contract(u_types, comp), _contract(y_types, comp))
end
Declared(@nospecialize(comp)) = Declared(defined_names(LEAF_FAMILY, comp), comp)

"""Whether the component defines `fn`, a `LEAF_FAMILY` member."""
declares(declared::Declared, fn) = nameof(fn) in declared.names

# --- tiers (§8.2, D-263) ------------------------------------------------------

@enum Tier CONTINUOUS DISCRETE

tier_word(tier::Tier) = tier === CONTINUOUS ? "continuous" : "discrete"

# Design: §8.2, D-263, D-265, D-437.
"""
The declared `contract` with `NoFeedthrough` stripped, and walked at `S` on the
continuous tier.
"""
contract_at(contract::Keyed, tier::Tier, @nospecialize(S::Type) = Float64) =
    Keyed(contract.names,
          Any[tier === CONTINUOUS ? retype_entry(S, P) : _unmarked(P) for P in contract.values],
          contract.bare)

# Design: §7.1, §7.3, §8.2, D-437, D-438.
default_name(::typeof(u_types)) = :u  # COV_EXCL_LINE
default_name(::typeof(y_types)) = :y  # COV_EXCL_LINE

# Design: D-195, D-220.
update_of(tier::Tier) = tier === CONTINUOUS ? x_deriv : s_update

# --- the bundle law (§5.2) ----------------------------------------------------

# Design: D-195, D-437.
# An event reads what its component's update law reads, so its bundle is that
# law's (§5.2).
"""The bundle's field names for `fn`, a stage or an update law, given the stage-1 ports."""
function bundle_names(fn, declared::Declared, tier::Tier, @nospecialize(stage1_ports::Tuple))
    is_update = fn === update_of(tier)
    bundle_fields = Symbol[]
    tier === CONTINUOUS && declared.x !== nothing && push!(bundle_fields, :x)
    tier === CONTINUOUS && declared.m !== nothing && push!(bundle_fields, :m)
    tier === DISCRETE && declared.s !== nothing && push!(bundle_fields, :s)
    received = fn === y_feedthrough ? feedthrough_faces(declared) :
               is_update ? declared.ins.names : Symbol[]
    isempty(received) || push!(bundle_fields, :u)
    if fn === y_feedthrough
        !isempty(stage1_ports) && push!(bundle_fields, tier === CONTINUOUS ? :y_x : :y_s)
    elseif is_update
        !isempty(declared.outs) && push!(bundle_fields, :y)
    end
    declares(declared, ws_init) && push!(bundle_fields, :ws)
    push!(bundle_fields, :t)
    tier === DISCRETE && push!(bundle_fields, :Δt)
    tuple(bundle_fields...)
end

# Design: §5.2, §8.2.
"""The input faces `y_feedthrough`'s bundle withholds, in declaration order."""
withheld_faces(declared::Declared) =
    Symbol[face for (face, P) in pairs(declared.ins) if _withholds(P)]
"""The input faces `y_feedthrough` receives, in declaration order."""
feedthrough_faces(declared::Declared) =
    Symbol[face for (face, P) in pairs(declared.ins) if !_withholds(P)]

# Design: §5.2, Appendix B.
"""The largest bundle each family may carry at each tier."""
const LEGAL_BUNDLE = Dict(
    (:y_state, CONTINUOUS)     => (:x, :m, :t, :ws),
    (:y_feedthrough, CONTINUOUS)    => (:x, :m, :u, :y_x, :t, :ws),
    (:x_deriv, CONTINUOUS) => (:x, :m, :y, :u, :t, :ws),
    (:y_state, DISCRETE)       => (:s, :t, :Δt, :ws),
    (:y_feedthrough, DISCRETE)      => (:s, :u, :y_s, :t, :Δt, :ws),
    (:s_update, DISCRETE)       => (:s, :y, :u, :t, :Δt, :ws),
    (:guard, CONTINUOUS)            => (:x, :m, :y, :u, :t, :ws),
    (:handler, CONTINUOUS)          => (:x, :m, :y, :u, :t, :ws))

_tier_names(tier::Tier) =
    unique!(Symbol[name for ((_, set_tier), fields) in LEGAL_BUNDLE if set_tier === tier for name in fields])

# Design: §5.2, D-195.
"""The class of a bundle field the component's bundle lacks."""
function classify_bundle_field(family::Symbol, tier::Tier, field::Symbol)
    field in get(LEGAL_BUNDLE, (family, tier), ()) && return :undeclared
    field in _tier_names(tier) && return :illegal_for_family
    field in _tier_names(tier === CONTINUOUS ? DISCRETE : CONTINUOUS) && return :wrong_tier
    :illegal_for_family
end

# Design: §8.2.
"""
The class of a read of `field` the bundle lacks, `:no_feedthrough` where the
`withheld` faces leave `y_feedthrough` no `u`.
"""
bundle_read_reason(family::Symbol, tier::Tier, withheld::Vector{Symbol}, field::Symbol) =
    family === :y_feedthrough && field === :u && !isempty(withheld) ?
        :no_feedthrough : classify_bundle_field(family, tier, field)

# --- probe values (§9.3, D-501, D-507) ----------------------------------------

"""
The probe chain's miss on the type `inner`: `:no_method`, or `:wrong_type` with
the type `observed` of the value returned.
"""
struct ProbeValueMiss <: Exception
    reason::Symbol
    inner::Any
    observed::Any
end

# Local to the chain, so a miss escaping an author's declaration through
# `invoke_declaration` is still framed there.
_passes_chain(err) = err isa ProbeValueMiss || _passes_frame(err)

# Design: §13.2, D-507.
function probe_value(::Type{P}) where {P<:Number}
    try
        zero(P)
    catch err
        _passes_chain(err) && rethrow()
        refuse(UserCodeFraming(path = COMPONENT_PATH[], fn = "zero", inner = P, cause = err))
    end
end
probe_value(::Type{E}) where {E<:Enum} = first(instances(E))
probe_value(::Type{P}) where {P<:SArray} =
    P(ntuple(_ -> synthesize_probe_value(eltype(P)), Val(length(P))))
probe_value(::Type{P}) where {P<:Tuple} = map(synthesize_probe_value, fieldtypes(P))
probe_value(::Type{P}) where {P<:NamedTuple} = P(map(synthesize_probe_value, fieldtypes(P)))
# Design: D-508.
probe_value(::Type{P}) where {P} =
    Base.issingletontype(P) ? P.instance : throw(ProbeValueMiss(:no_method, P, nothing))

# Design: §13.2.
# The chain's one call of `probe_value`, at the root and at every part. The
# chain's own arms raise only misses and diagnostics, so any other throw is an
# author's method failing.
"""A probe value of type `P`, throwing `ProbeValueMiss` where the chain has none."""
function synthesize_probe_value(::Type{P}) where {P}
    value = try
        probe_value(P)
    catch err
        _passes_chain(err) && rethrow()
        refuse(UserCodeFraming(path = COMPONENT_PATH[], fn = "probe_value", inner = P,
                               cause = err))
    end
    value isa P || throw(ProbeValueMiss(:wrong_type, P, typeof(value)))
    value
end

# --- the user-code frame (§13.2, D-248) ---------------------------------------
# Every user-authored method the framework invokes goes through one of the two
# accessors below, and a body without a path in hand runs under `at_component`.

_passes_frame(err) =
    err isa DiagnosticError || err isa InternalInvariant || err isa InterruptException

# Design: §13.2, D-248.
# `invokelatest`, here and at a device's methods, leaves compiled code no edge
# to `fn`'s method table. A user's first `x_projection` or `init!` would
# otherwise invalidate the package image.
"""
`fn(comp, args...)`, a throw out of it framed as a `UserCodeFraming` at the path
`at_component` bound.
"""
function invoke_declaration(fn, @nospecialize(comp), @nospecialize(args...))
    try
        invokelatest(fn, comp, args...)
    catch err
        _passes_frame(err) && rethrow()
        refuse(UserCodeFraming(path = COMPONENT_PATH[], fn = String(nameof(fn)), cause = err))
    end
end

# Design: §5.2, §13.2, D-248.
"""
`fn(comp, bundle)` for `entry`'s component, throwing a read the bundle lacks as a
`BundleFieldError` and framing any other throw as a `UserCodeFraming`.
"""
function invoke_probed(fn, family::Symbol, entry, @nospecialize(bundle::NamedTuple))
    path, tier = entry.path, entry.tier
    try
        invokelatest(fn, entry.instance, bundle)    # (see `invoke_declaration`)
    catch err
        _passes_frame(err) && rethrow()
        withheld = withheld_faces(entry.declared)
        if err isa FieldError && err.type === typeof(bundle)
            refuse(BundleFieldError(path = path, family = String(family),
                                    tier = tier === CONTINUOUS ? :continuous : :discrete,
                                    field = err.field, legal = collect(keys(bundle)),
                                    reason = bundle_read_reason(family, tier, withheld, err.field)))
        end
        # A withheld face read off a `u` that carries the rest (§5.2, §8.2).
        if err isa FieldError && family === :y_feedthrough && haskey(bundle, :u) &&
           err.type === typeof(bundle.u) && err.field in withheld
            refuse(BundleFieldError(path = path, family = String(family),
                                    tier = tier === CONTINUOUS ? :continuous : :discrete,
                                    field = err.field, legal = collect(keys(bundle.u)),
                                    reason = :no_feedthrough))
        end
        refuse(UserCodeFraming(path = path, fn = String(family), bundle = collect(keys(bundle)),
                               inputs = _inputs_spelling(bundle), cause = err))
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

# Design: §13.2.
"""The path of the component whose frame is running, `""` outside any frame."""
const COMPONENT_PATH = ScopedValue{String}("")

"""Run `thunk()` with `COMPONENT_PATH` bound to `path`."""
at_component(thunk, path::String) = with(thunk, COMPONENT_PATH => path)
