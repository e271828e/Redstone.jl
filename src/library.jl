module Library

import ..Redstone: AbstractComponent, NoFeedthrough, Pinned, StateEvent, StopFlag, NO_STOP, STOP_REQUESTED,
    x_init, s_init, m_init, u_types, y_types, y_feedthrough, y_state, x_deriv, s_update,
    state_events, stop_reason
using StaticArrays: StaticArray, SArray, SMatrix, SVector, SOneTo, SUnitRange, similar_type
using LinearAlgebra: I
import ForwardDiff

# The standard component library (§13.7, D-313). Written as a user's component
# file is: the import list above is its whole reach into the parent, so every
# library component here is an ordinary one the framework knows nothing of.

# --- the junction (§13.7, D-311) -------------------------------------------------

# The names a port parameter stands for, a count's numbered under the prefix
# and a tuple of names itself. Generated, so a stage body reads a constant
# tuple, where names built in the body would allocate at every sweep.
@generated resolve_names(::Val{prefix}, ::Val{P}) where {prefix, P} =
    QuoteNode(P isa Int ? ntuple(i -> Symbol(prefix, i), P) : P)

# A port parameter is a count of one or more, or one or more distinct names.
check_ports(owner, kind, n::Int) = n ≥ 1 ||
    throw(ArgumentError("$owner takes at least one $kind; got the count $n."))
check_ports(owner, kind, port_names::Tuple{Symbol, Vararg{Symbol}}) = allunique(port_names) ||
    throw(ArgumentError("$owner takes distinct $kind names; got $port_names."))
check_ports(owner, kind, ports) = throw(ArgumentError(
    "$owner takes a count or at least one $kind name; got $(repr(ports))."))

# Design: §2.3, §6.2, D-437.
# `F` is the fold's type, inferred by the constructor.
# The fold `f` is instance data.
# `P` is the inputs' count or their names, checked by the inner constructor,
# which every other constructor and every alias reaches.
"""
    Junction{In, Out, P}(f) -> Junction{In, Out, P}

A continuous [primitive](@ref g-primitive) that publishes a fold of its inputs
as its one output.

The inputs are typed `In`, and the parameter `P` names them. A count `N` gives
`in1` to `inN`, and a tuple of names, such as `(:aero, :thrust)`, gives those
names. The one output, `y`, is typed `Out`, and a wire names it as in
`"sum/y"`. It publishes the fold `f` of the inputs, taken in the order `P`
gives them.

A count below one, an empty tuple, a repeated name and a parameter that is
neither, such as a bare `:name`, are each refused as an `ArgumentError`.

The [library component](@ref g-library-component) is stateless. A user writes a
custom fold, such as a weighted blend or a mass-properties composition, at the
site.

The fold holds no state and declares no [events](@ref g-state-event). A
discontinuity written into it therefore lands wherever it falls inside a step. A
clamp is fine, since its kink is second-order downstream. So is a branch on a
`Bool` that flips at a [boundary](@ref g-boundary), as a saturation code does. A
branch on a continuous quantity makes a mode silently. The components with
modes, such as [`Relay`](@ref), declare one.

See also [`SumJunction`](@ref), [`Or`](@ref), [`And`](@ref), [`Pack`](@ref).
"""
struct Junction{In, Out, P, F} <: AbstractComponent
    f::F
    function Junction{In, Out, P, F}(f) where {In, Out, P, F}
        check_ports("Junction", "input", P)
        new{In, Out, P, F}(f)
    end
end
(::Type{Junction{In, Out, P}})(f) where {In, Out, P} = Junction{In, Out, P, typeof(f)}(f)
# A type as the fold, `Junction{Int, Float64, 1}(Float64)`, is held as `Type{T}`
# and not as `DataType`, which fixes no method and would dispatch at every call.
(::Type{Junction{In, Out, P}})(f::Type{T}) where {In, Out, P, T} = Junction{In, Out, P, Type{T}}(f)

# Design: §6.2, D-437.
"""
    SumJunction{V, P}() -> SumJunction{V, P}

A continuous [primitive](@ref g-primitive) that publishes the sum of its
inputs.

It is the [`Junction`](@ref) at `+`, with the inputs and the output `y` all
typed `V`. `P` is the inputs' count or their names, as there, so
`SumJunction{Float64, (:aero, :thrust)}()` takes the wires `"sum/aero"` and
`"sum/thrust"`.
"""
const SumJunction{V, P} = Junction{V, V, P, typeof(+)}

# Design: §13.7, D-437.
"""
    Or{P}() -> Or{P}

A continuous [primitive](@ref g-primitive) that publishes the logical or of its
`Bool` inputs.

It is the [`Junction`](@ref) at `|`, with the inputs and the output `y` all
`Bool`, and `P` the inputs' count or their names. It gives one consolidated
`Bool` to a consumer that wants one.

See also [`And`](@ref).
"""
const Or{P}  = Junction{Bool, Bool, P, typeof(|)}

# Design: §13.7, D-437.
"""
    And{P}() -> And{P}

A continuous [primitive](@ref g-primitive) that publishes the logical and of its
`Bool` inputs.

It is the [`Junction`](@ref) at `&`, with the inputs and the output `y` all
`Bool`, and `P` the inputs' count or their names.

See also [`Or`](@ref).
"""
const And{P} = Junction{Bool, Bool, P, typeof(&)}

pack(args...) = SVector(args)

# Design: §13.7, D-437.
# The fold is the named function `pack` and not `SVector`, whose type is a
# `UnionAll` that fixes no method, so the sweep would dispatch on it at every
# call and allocate.
# The alias carries the vector's length `N` after the inputs' count or names
# `P`, since an alias cannot compute the length of the names. `Pack{V, P}` is
# therefore a `UnionAll` over `N`, which the constructor fills.
"""
    Pack{V, P}() -> Pack{V, P}

A continuous [primitive](@ref g-primitive) that publishes its inputs packed
into one `SVector`.

It is a [`Junction`](@ref) with the inputs typed `V`, and `P` their count or
their names. The output `y` is an `SVector` of `V` that holds the inputs in the
order `P` gives them, so `Pack{Float64, (:h, :V)}()` publishes `(h, V)`.

See also [`Unpack`](@ref).
"""
const Pack{V, P, N} = Junction{V, SVector{N, V}, P, typeof(pack)}

(::Type{SumJunction{V, P}})() where {V, P} = SumJunction{V, P}(+)
(::Type{Or{P}})() where {P} = Or{P}(|)
(::Type{And{P}})() where {P} = And{P}(&)
# The vector's length is the names' count, or the count itself. A `P` that is
# neither passes through to the junction's check, which refuses it.
(::Type{Pack{V, P}})() where {V, P} = Pack{V, P, P isa Tuple ? length(P) : P}(pack)

x_init(::Junction) = nothing
function u_types(::Junction{In, Out, P}) where {In, Out, P}
    port_names = resolve_names(Val(:in), Val(P))
    NamedTuple{port_names}(ntuple(_ -> In, length(port_names)))
end
y_types(::Junction{In, Out}) where {In, Out} = Out
y_feedthrough(j::Junction, (; u)) = j.f(u...)

# Design: §9.7, §13.7, D-033, D-312, D-437.
# `F` is the function's type, inferred by the constructor, as `Junction`'s fold.
# The port types are the spelled parameters and are never read off `f` (D-033).
# A pinned `Y` is the hand-spelled `Freeze` for a struct (§13.7): `f` must
# strip, and an `f` that does not is refused at the build's `Dual` probe.
"""
    Fn{U, Y}(f) -> Fn{U, Y}
    Fn{U}(f) -> Fn{U, U}

A continuous [primitive](@ref g-primitive) that publishes a function of its one
input as its one output.

The one input, `u`, is typed `U`, and the one output, `y`, is typed `Y`, the
two parameters as written. It publishes `y = f(u)`, and a wire names its
[ports](@ref g-port) as in `"fn/u"` and `"fn/y"`. `Fn{U}(f)` is `Fn{U, U}(f)`.
The port types are never read off `f`, so `f` returns a `Y`. Nothing converts
at nominal, so a value of another type is refused as `ConformanceFailure`, at
build for the value the build reads and as a `StepError` carrying it on a later
[frame](@ref g-frame).

The [library component](@ref g-library-component) is the one-input
[`Junction`](@ref) with its input bare. It spells a step between two children
that wires cannot, such as a unit conversion or a sign flip. It is not a gain.
Each instance is a separate [component](@ref g-component) and costs a build
entry, a cell, a gather and a scatter, so a one-line expression is cheaper
inside the consumer's own stage.

`f` runs under every [activation](@ref g-activation) of the build, a `Dual` one
included. A `Y` wrapped in [`Pinned`](@ref) declares an output that carries no
partials. `f` must then drop them itself, as [`Freeze`](@ref) does for a
`Float64` or an `SArray`. An `f` that passes them on is refused as
`ConformanceFailure` by the first build, linearization or trim that runs it
under a `Dual` activation.

The function holds no state and declares no [events](@ref g-state-event), so a
discontinuity written into it lands wherever it falls inside a step, as in a
`Junction`.
"""
struct Fn{U, Y, F} <: AbstractComponent
    f::F
end
(::Type{Fn{U, Y}})(f) where {U, Y} = Fn{U, Y, typeof(f)}(f)
# A type as `f`, `Fn{Int, Float64}(Float64)`, is held as `Type{T}` and not as
# `DataType`, which fixes no method and would dispatch at every call.
(::Type{Fn{U, Y}})(f::Type{T}) where {U, Y, T} = Fn{U, Y, Type{T}}(f)
(::Type{Fn{U}})(f) where {U} = Fn{U, U}(f)
x_init(::Fn) = nothing
u_types(::Fn{U}) where {U} = U
y_types(::Fn{U, Y}) where {U, Y} = Y
y_feedthrough(c::Fn, (; u)) = c.f(u)

# --- the structure components (§13.7, D-313) ------------------------------------

# Design: D-437. The output names come from the generated `resolve_names`,
# which hands the body a constant tuple, where names built in the body would
# allocate at every sweep. `P` is the outputs' count or their names, checked
# by the inner constructor.
"""
    Unpack{V, P}() -> Unpack{V, P}

A continuous [primitive](@ref g-primitive) that publishes the elements of its
`SVector` input as outputs of their own.

The one input, `u`, is an `SVector` of `V`. The parameter `P` names the
outputs, each typed `V`, and sets the vector's length. A count `N` gives `out1`
to `outN`, and a tuple of names gives those names, each output the element at
its name's position. A wire names the input as in `"unpack/u"`. The
[library component](@ref g-library-component) is stateless, and the inverse of
[`Pack`](@ref).

A count below one, an empty tuple, a repeated name and a parameter that is
neither, such as a bare `:name`, are each refused as an `ArgumentError`.
"""
struct Unpack{V, P} <: AbstractComponent
    function Unpack{V, P}() where {V, P}
        check_ports("Unpack", "output", P)
        new{V, P}()
    end
end
x_init(::Unpack) = nothing
u_types(::Unpack{V, P}) where {V, P} = SVector{length(resolve_names(Val(:out), Val(P))), V}
function y_types(::Unpack{V, P}) where {V, P}
    port_names = resolve_names(Val(:out), Val(P))
    NamedTuple{port_names}(ntuple(_ -> V, length(port_names)))
end
y_feedthrough(::Unpack{V, P}, (; u)) where {V, P} = NamedTuple{resolve_names(Val(:out), Val(P))}(Tuple(u))

# Design: §4.3, §8.2, D-276, D-437.
# `fieldnames(V)` folds to a constant tuple in the body, so no generated helper
# is needed where `Unpack` needs `resolve_names`. `V` is the nominal type; the
# leaf walk substitutes the scalar in the field types, so under a `Dual`
# activation `u` is the walked type and its fields the walked fields.
"""
    Fields{V}() -> Fields{V}

A continuous [primitive](@ref g-primitive) that publishes each field of its
struct input as an output of its own.

The one input, `u`, is typed `V`, a struct or `NamedTuple` type with at least
one field. The outputs take the field names of `V`, each typed as its field
and publishing that field of `u`. A wire names the input as in `"fields/u"` and
an output as in `"fields/pose"`. The
[library component](@ref g-library-component) is stateless and unbundles one
level only, so a field that is itself a struct is one output.

A wire takes a [port](@ref g-port) whole, so the component is how a wired
consumer takes less than a struct-valued port. A read takes a field directly
through the [leaf address](@ref g-leaf-address) and needs no component.

Any other `V` is refused as an `ArgumentError`. A `Float64` and an `SArray` are
among them, and [`Unpack`](@ref) splits an `SVector`.
"""
struct Fields{V} <: AbstractComponent
    function Fields{V}() where {V}
        isconcretetype(V) && !(V <: Union{Real, StaticArray, Tuple}) && fieldcount(V) > 0 ||
            throw(ArgumentError(
                "Fields takes a struct or NamedTuple type with at least one field; got $V."))
        new{V}()
    end
end
x_init(::Fields) = nothing
u_types(::Fields{V}) where {V} = V
y_types(::Fields{V}) where {V} = NamedTuple{fieldnames(V)}(fieldtypes(V))
y_feedthrough(::Fields{V}, (; u)) where {V} =
    NamedTuple{fieldnames(V)}(ntuple(i -> getfield(u, i), Val(fieldcount(V))))

# Design: §2.3, §5.3, D-179, D-437.
"""
    Switch{V}() -> Switch{V}

A continuous [primitive](@ref g-primitive) that publishes one of its two inputs,
picked by a `Bool` input.

The inputs `in1` and `in2` are typed `V` and `select` is a `Bool`. The one
output, `y`, is typed `V`. It is `in1` while `select` holds and `in2` otherwise.
The [library component](@ref g-library-component) is stateless.

The output reads all three inputs. A `select` wired from a memoryless function
of the output therefore closes an [algebraic loop](@ref g-algebraic-loop), which
the build refuses as `AlgebraicCycle`.

The component declares no [event](@ref g-state-event), so the jump in the output
lands where `select` flips. A `select` published from a mode, or held between
[ticks](@ref g-tick), flips on a [boundary](@ref g-boundary) and the jump is
clean. One computed from a continuous quantity inside a
[stage body](@ref g-stage-function) flips inside a step and smears that step.
That is a mode made silently. A [`Comparator`](@ref) on the quantity is the
declared way to produce `select`. A [`Relay`](@ref) publishes a value rather
than a `Bool`, so it reaches `select` through a [`Junction`](@ref).
"""
struct Switch{V} <: AbstractComponent end
x_init(::Switch) = nothing
u_types(::Switch{V}) where {V} = (in1 = V, in2 = V, select = Bool)
y_types(::Switch{V}) where {V} = V
y_feedthrough(::Switch, (; u)) = ifelse(u.select, u.in1, u.in2)

# The chain `select === K1 ? u[1] : … : u[n]`, generated over the instances as a
# type parameter. Neither `Symbol` of an instance nor a string is formed, either
# of which allocates, and a generator cannot call the enum's own methods.
@generated function selected_input(u::NamedTuple, select, ::Val{instance_values}) where {instance_values}
    chain = :(getfield(u, $(length(instance_values))))
    for i in length(instance_values)-1:-1:1
        chain = :(select === $(instance_values[i]) ? getfield(u, $i) : $chain)
    end
    chain
end

# Design: §2.3, §4.3, §5.3, §14.10, D-179, D-308, D-437.
# The data inputs come first in `instances(K)` order, `select` last, so the
# data input of instance `i` is the bundle's field `i`. The selector is an enum,
# held under every `Dual` activation, so a linearization has no column for it.
"""
    Select{V, K}() -> Select{V, K}

A continuous [primitive](@ref g-primitive) that publishes one of its inputs,
picked by an enum input.

`K` is an enum type. The component has one input per instance of `K`, named
after the instance and typed `V`, and the input `select`, a `K`. The one output,
`y`, is typed `V`. It is the input that `select` names, so over
`@enum Leg CLIMB CRUISE` a wire reads `"sel/CRUISE"`. The
[library component](@ref g-library-component) is stateless.

The output reads every input. A `select` wired from a memoryless function of the
output therefore closes an [algebraic loop](@ref g-algebraic-loop), which the
build refuses as `AlgebraicCycle`. A linearization takes no partials through
`select`, and the picked input's partials pass through.

The component declares no [event](@ref g-state-event), so the jump in the output
lands where `select` changes. A `select` published from a mode, or held between
[ticks](@ref g-tick), changes on a [boundary](@ref g-boundary) and the jump is
clean. One computed from a continuous quantity inside a
[stage body](@ref g-stage-function) changes inside a step and smears that step.

An abstract `K`, or an enum with an instance named `select`, is refused as an
`ArgumentError`.

See also [`Switch`](@ref).
"""
struct Select{V, K <: Enum} <: AbstractComponent
    function Select{V, K}() where {V, K <: Enum}
        isconcretetype(K) || throw(ArgumentError("Select takes a concrete enum type; got $K."))
        any(==(:select), map(Symbol, instances(K))) && throw(ArgumentError(
            "Select over $K: an instance named `select` collides with the selector input."))
        new{V, K}()
    end
end
x_init(::Select) = nothing
u_types(::Select{V, K}) where {V, K} =
    NamedTuple{(map(Symbol, instances(K))..., :select)}((ntuple(_ -> V, length(instances(K)))..., K))
y_types(::Select{V}) where {V} = V
y_feedthrough(::Select{V, K}, (; u)) where {V, K} = selected_input(u, u.select, Val(instances(K)))

# --- the leaf components (§13.7, D-312) -----------------------------------------

# Design: §11.3, §13.7, D-437.
# A constant is never seeded, which is why it carries zero partials.
"""
    Constant(value) -> Constant

A continuous [primitive](@ref g-primitive) that publishes a fixed value, with no
inputs and no state.

Its one output, `y`, publishes `value` from [stage 1](@ref g-stage-function).
The [library component](@ref g-library-component) is stateless, so discrete
consumers read it as well.

The output is [pinned](@ref g-walked) at the parameter `V`, the type of `value`.
It carries zero partials under every `Dual` [activation](@ref g-activation). A
consumer input declared plain `Float64`, which admits a value with or without
partials, accepts it as a value that never carries partials.

The value is a field, not an overridable default. A source set from outside is a
[root input](@ref g-root-input).

See also [`Source`](@ref), [`Step`](@ref).
"""
struct Constant{V} <: AbstractComponent
    value::V
end
x_init(::Constant) = nothing
y_types(::Constant{V}) where {V} = Pinned{V}
y_state(c::Constant, _) = c.value

# Design: §5.5, §10.6, D-231, D-437.
"""
    UnitDelay(s0) -> UnitDelay

A discrete [primitive](@ref g-primitive) that publishes its input from the
previous [tick](@ref g-tick).

The [library component](@ref g-library-component) is the native `z⁻¹` of the
discrete [tier](@ref g-tier). A wire names its input `u` and its output `y` by
[face](@ref g-face), `"delay/u"` and `"delay/y"`.

The output publishes the stored value `s` from [stage 1](@ref g-stage-function),
`y = s`, and `s0` at the first publication. Each tick stores the input for the
next one, `s⁺ = u`. The [store](@ref g-store) and both [ports](@ref g-port)
share one type, the parameter `V`, the type of `s0`, an isbits type or a
`Symbol`, as the store requires.

It breaks an [algebraic loop](@ref g-algebraic-loop), and that is a modelling
decision. Placed in a continuous loop, it moves the signal onto the discrete
tier and inserts a zero-order hold over the [component](@ref g-component)'s own
period, a multiple of [`Δt_base`](@ref g-dt_base).

See also [`Delay`](@ref).
"""
struct UnitDelay{V} <: AbstractComponent
    s0::V
end
s_init(delay::UnitDelay) = delay.s0
u_types(::UnitDelay{V}) where {V} = V
y_types(::UnitDelay{V}) where {V} = V
y_state(::UnitDelay, (; s)) = s
s_update(::UnitDelay, (; u)) = u

# Design: §13.7, D-437.
"""
    Freeze{V}() -> Freeze{V}

A continuous [primitive](@ref g-primitive) that publishes its input with its
partials dropped, so no derivative passes through it.

The [library component](@ref g-library-component) is the declared stop-gradient.
Its output `y` is its input `u` with its partials dropped,
[pinned](@ref g-walked) at the parameter `V`, a `Float64` or an `SArray` of
`Float64`. A producer that walks may therefore feed a [`Pinned`](@ref) input
[entry](@ref g-entry) through it. At [nominal](@ref g-nominal) it is the
identity. Every Jacobian along the path then reads a zero coupling, which is the
modelling decision the component states.

Any other `V` is refused as a `TypeError` where `Freeze{V}` is written. The
component drops one `Dual` layer, so at a nested `Dual` an input that carries
partials is refused at build as `ConformanceFailure`.
"""
struct Freeze{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent end
x_init(::Freeze) = nothing
u_types(::Freeze{V}) where {V} = V
y_types(::Freeze{V}) where {V} = Pinned{V}
y_feedthrough(::Freeze, (; u)) = ForwardDiff.value.(u)

# --- the stop request (§13.5, §13.7, D-316) -------------------------------------

# Design: §13.5, D-316, D-437.
# The component holds no privilege. `reason` is instance data.
"""
    StopRequest(; reason = "") -> StopRequest

A continuous [primitive](@ref g-primitive) that publishes a
[stop request](@ref g-stop-request) while its `Bool` input holds.

Its one output, `y`, is a [`StopFlag`](@ref). It publishes `STOP_REQUESTED`
while its one input, the `Bool` `u`, holds and `NO_STOP` otherwise. The
[library component](@ref g-library-component) is stateless, so it refreshes at
every [boundary](@ref g-boundary) and sits anywhere in the tree.

Any [component](@ref g-component) may publish a request, since the request is
the [port](@ref g-port)'s type.

# Keywords

- `reason`: the reason the component's requests report, read by
  [`stop_reason`](@ref).
"""
struct StopRequest <: AbstractComponent
    reason::String
end
StopRequest(; reason = "") = StopRequest(reason)
x_init(::StopRequest) = nothing
u_types(::StopRequest) = Bool
y_types(::StopRequest) = StopFlag
y_feedthrough(::StopRequest, (; u)) = u ? STOP_REQUESTED : NO_STOP
stop_reason(c::StopRequest) = c.reason

# --- the reset form (§5.3, D-141, D-437) ----------------------------------------

# A component's reset form, `R = true`, names its input side `(u, reset)` and
# keeps the data port's face `u` (D-437); the plain form is bare. `data_input` reads
# the data port under either form, and `reset_guard` is the continuous
# components' guard.
reset_ports(::Type{V}, ::Val{false}) where {V} = V
reset_ports(::Type{V}, ::Val{true}) where {V} = (u = V, reset = Bool)
data_input(u) = u
data_input(u::NamedTuple) = u.u
reset_guard(_, (; u)) = u.reset

# --- the keyword shape (§13.7, D-313) -------------------------------------------

# The element count past which an array keyword's `SArray` compiles slowly in
# every stage that touches it and gains nothing over a plain array; §8.2's
# "few KB comfortable" at `Float64`.
const STATIC_WARN_LENGTH = 512

# A keyword given as any array becomes the `SArray` of its size, so a plain
# `Vector`, an `MVector` or a `Diagonal` qualify; a scalar keeps its kind.
function as_static(v::AbstractArray)
    length(v) > STATIC_WARN_LENGTH && @warn "an array keyword of $(length(v)) elements becomes an " *
        "`SArray`, which compiles slowly past $STATIC_WARN_LENGTH and runs no faster than a plain array " *
        "(§8.2)" maxlog = 1
    SArray{Tuple{size(v)...}}(v)
end
as_static(v) = v

# The zero of the shape a set of values broadcast to, the sum of their zeros as
# `Float64`, so a scalar pairs with a static array; two lengths are Julia's
# `DimensionMismatch`. `promote` cannot serve, since `promote(1.0, SVector(1.0, 2.0))`
# throws, and the PID's scalar defaults must sit beside a vector `Kp`.
shape_zero(given) = Float64.(reduce((a, b) -> a .+ b, map(zero ∘ as_static, given); init = 0.0))

# The keywords of one `V`, each broadcast to their one shape and made `Float64`,
# so integer values and plain arrays qualify; `V` is the shape's type.
function broadcast_keywords(given)
    shape = shape_zero(given)
    map(v -> Float64.(as_static(v) .+ shape), given)
end

# --- the discrete tier (§6.3, §7.3, D-313) --------------------------------------

# Design: §5.5, §6.3, D-437.
# `Taps` is the `taps` keyword as a type parameter, so the output side stays
# bare without it.
# The slot under the cursor holds the value from `K` ticks ago. Each tick
# overwrites it with `u` and advances, with no shift of the other slots. The
# taps read the ring backwards from the slot before the cursor.
"""
    Delay(; K::Int, v0 = 0.0, taps::Bool = false) -> Delay

A discrete [primitive](@ref g-primitive) that publishes its input from `K`
[ticks](@ref g-tick) before.

The [library component](@ref g-library-component) is the delay line, the `z⁻ᴷ`
of the discrete [tier](@ref g-tier). The output `y` publishes the input `u` from
`K` ticks ago, and `v0` at the first `K` publications.
It publishes from [stage 1](@ref g-stage-function). The [store](@ref g-store) is
a ring of `K` values and a cursor.

It breaks an [algebraic loop](@ref g-algebraic-loop) as [`UnitDelay`](@ref)
does in either form, and that is a modelling decision. Placed in a continuous
loop, it moves the signal onto the discrete tier and inserts a zero-order hold
over the [component](@ref g-component)'s own period, a multiple of
[`Δt_base`](@ref g-dt_base).

`K` counts ticks of the component's own period, so the user picks it from the
rate the component declares. `K = 1` is `UnitDelay` in keyword spelling. A
smaller `K` is refused as an `ArgumentError`.

`v0` is a value of the signal, copied into every slot of the ring. It is not the
initial store, so it is not `UnitDelay`'s `s0`. The ring's values, the input
`u` and the output `y` share one type, the parameter `V`, `Float64` or an
`SArray` of `Float64`, taken from `Float64.(v0)`, an array converted to an
`SArray`, so an integer, a `Float32` or a plain array `v0` qualifies.

`taps = true` adds a second output, `taps`, so the outputs `y` and `taps` are
named. It publishes the last `K` inputs as an `SVector{K, V}`, newest first,
with `v0` in the slots no tick has filled yet. `taps[1]` is the input from one
tick ago and `taps[K]` the one from `K` ticks ago, which is `y`. It serves a
law over the window written in a stage body, a moving median or a minimum over
the last `K` samples. A FIR filter is a [`DiscreteTransferFunction`](@ref)
instead. The taps publish from stage 1 as `y` does.

# Keywords

- `K`: the delay in ticks, at least 1.
- `v0`: the value published before `K` ticks have passed.
- `taps`: `true` to add the output `taps`.
"""
struct Delay{V <: Union{Float64, SArray{<:Tuple, Float64}}, K, Taps} <: AbstractComponent
    v0::V
end
function Delay(; K::Int, v0 = 0.0, taps::Bool = false)
    K >= 1 || throw(ArgumentError("Delay takes `K >= 1`; `K = 1` is `UnitDelay`."))
    v0 = Float64.(as_static(v0))
    Delay{typeof(v0), K, taps}(v0)
end
s_init(c::Delay{V, K}) where {V, K} = (ring = SVector{K, V}(ntuple(_ -> c.v0, K)), cursor = 1)
u_types(::Delay{V}) where {V} = V
y_types(::Delay{V, K, false}) where {V, K} = V
y_types(::Delay{V, K, true}) where {V, K} = (y = V, taps = SVector{K, V})
y_state(::Delay{V, K, false}, (; s)) where {V, K} = s.ring[s.cursor]
y_state(::Delay{V, K, true}, (; s)) where {V, K} =
    (y = s.ring[s.cursor], taps = SVector{K, V}(ntuple(i -> s.ring[mod1(s.cursor - i, K)], Val(K))))
s_update(::Delay{V, K}, (; s, u)) where {V, K} =
    (ring = Base.setindex(s.ring, u, s.cursor), cursor = s.cursor == K ? 1 : s.cursor + 1)

# Design: §5.5, §6.3, §9.4, D-263, D-437, D-438.
# `R` is the `reset` keyword as a type parameter.
# A same-tick reset would read the flag in an output stage, which makes every
# input a feedthrough edge and costs the loop break, so it is not offered.
"""
    DiscreteIntegrator(; s0 = 0.0, reset::Bool = false) -> DiscreteIntegrator

A discrete [primitive](@ref g-primitive) that publishes the forward-Euler
integral of its input.

The [library component](@ref g-library-component) holds one
[store](@ref g-store) value from `s0`, the field `s`. Its input is `u` and its
output `y`.

Each [tick](@ref g-tick) advances the store by forward Euler,
`s⁺ = s + Δt u`, and the output publishes `y = s` from
[stage 1](@ref g-stage-function). The component therefore breaks an
[algebraic loop](@ref g-algebraic-loop) as [`UnitDelay`](@ref) does. `Δt` is the
[component](@ref g-component)'s own period, so the integral is per second at any
rate.

`reset = true` adds the `Bool` input `reset`, so the inputs `u` and `reset` are
named. The reset is a level. At every tick where `reset` reads true, the update
writes `s0` in place of the sum. The output at the reset tick still publishes
the integral before it, and the next tick's output publishes `s0`. The
continuous [`Integrator`](@ref) resets on the flag's rising edge instead, as an
[event](@ref g-state-event).

The discrete [tier](@ref g-tier) never follows the scalar of an
[activation](@ref g-activation), so under a `Dual` activation the component
holds its last value.

The state, the input `u` and the output `y` share one type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, taken from `Float64.(s0)`, an array
converted to an `SArray`, so an integer, a `Float32` or a plain array `s0`
qualifies.

# Keywords

- `s0`: the initial value of `s`, and the value a reset writes.
- `reset`: `true` to add the input `reset`.

See also [`DiscreteLimitedIntegrator`](@ref), [`Integrator`](@ref).
"""
struct DiscreteIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, R} <: AbstractComponent
    s0::V
end
function DiscreteIntegrator(; s0 = 0.0, reset::Bool = false)
    s0 = Float64.(as_static(s0))
    DiscreteIntegrator{typeof(s0), reset}(s0)
end
s_init(c::DiscreteIntegrator) = c.s0
u_types(::DiscreteIntegrator{V, R}) where {V, R} = reset_ports(V, Val(R))
y_types(::DiscreteIntegrator{V}) where {V} = V
y_state(::DiscreteIntegrator, (; s)) = s
s_update(::DiscreteIntegrator{V, false}, (; s, u, Δt)) where {V} = s + Δt * u
s_update(c::DiscreteIntegrator{V, true}, (; s, u, Δt)) where {V} = ifelse(u.reset, c.s0, s + Δt * data_input(u))

# Design: D-437, D-438.
# `R` is the `reset` keyword as a type parameter.
# This one `clamp` does the work of the mode and four events of the continuous
# `LimitedIntegrator`, with no mode store and no localization.
"""
    DiscreteLimitedIntegrator(; lower, upper, s0 = zero(lower), reset::Bool = false) -> DiscreteLimitedIntegrator

A discrete [primitive](@ref g-primitive) that publishes the forward-Euler
integral of its input, held between two limits.

Its input is `u`. Each [tick](@ref g-tick) advances the one
[store](@ref g-store) value, the field `s`, from `s0` as
`s⁺ = clamp(s + Δt u, lower, upper)`. The output `out` publishes `s` from
[stage 1](@ref g-stage-function).

A second output, `saturation`, publishes the `Int8` code of
`LimitedIntegrator`, read off the state, also from stage 1. The code is `1` at
`upper`, `-1` at `lower` and `0` between. At a limit with the input already
pointing inward, the code reads saturated until the next tick moves the state
off.

Over an `SArray`, the limits and the codes are componentwise, and `saturation`
publishes an `SArray` of `Int8` of the same shape.

`reset = true` adds the `Bool` input `reset`, so the inputs
`u` and `reset` are named. It is the level reset of
[`DiscreteIntegrator`](@ref). The update writes `s0`, clamped, at every tick
where the flag reads true.

`s0`, `lower` and `upper` broadcast to one shape and type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, so a scalar limit pairs with a vector and
integer values qualify. A `lower` not below `upper`, componentwise over an
`SArray`, is refused as an `ArgumentError`.

# Keywords

- `lower`: the lower limit, below `upper`.
- `upper`: the upper limit.
- `s0`: the initial value of `s`, and the value a reset writes, clamped.
- `reset`: `true` to add the input `reset`.

See also [`DiscreteIntegrator`](@ref).
"""
struct DiscreteLimitedIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, R} <: AbstractComponent
    s0::V
    lower::V
    upper::V
end
function DiscreteLimitedIntegrator(; lower, upper, s0 = zero(lower), reset::Bool = false)
    s0, lower, upper = broadcast_keywords((; s0, lower, upper))
    check_limits(lower, upper)
    DiscreteLimitedIntegrator{typeof(s0), reset}(s0, lower, upper)
end
saturation_code(q, lower, upper) = q >= upper ? Int8(1) : q <= lower ? Int8(-1) : Int8(0)
s_init(c::DiscreteLimitedIntegrator) = clamp.(c.s0, c.lower, c.upper)
u_types(::DiscreteLimitedIntegrator{V, R}) where {V, R} = reset_ports(V, Val(R))
y_types(::DiscreteLimitedIntegrator{V}) where {V} = (out = V, saturation = saturation_type(V))
y_state(c::DiscreteLimitedIntegrator, (; s)) =
    (out = s, saturation = saturation_code.(s, c.lower, c.upper))
s_update(c::DiscreteLimitedIntegrator{V, false}, (; s, u, Δt)) where {V} = clamp.(s + Δt * u, c.lower, c.upper)
s_update(c::DiscreteLimitedIntegrator{V, true}, (; s, u, Δt)) where {V} =
    clamp.(ifelse(u.reset, c.s0, s + Δt * data_input(u)), c.lower, c.upper)

# Design: §5.3, §5.5, §6.3, D-437, D-438.
# A form publishing the stored value from stage 1 would break that loop, but it
# lags its input by one tick at every rate. That form is this component followed
# by a `UnitDelay`, a modelling decision the model makes by placing the delay.
"""
    RateLimiter(; rising, falling = rising, s0 = 0.0) -> RateLimiter

A discrete [primitive](@ref g-primitive) that publishes its input with its rate
of change bounded per [tick](@ref g-tick).

The output `y` follows the input `u`, moving at most `rising Δt` up and
`falling Δt` down per tick. `Δt` is the [component](@ref g-component)'s own
period. One [store](@ref g-store) value, the field `s`, holds the previous
output, and each tick stores `y`:

    y = s + clamp(u - s, -falling Δt, rising Δt)

Over an `SArray` the slew is componentwise.

`y` reads `u`, so the [library component](@ref g-library-component) has
[feedthrough](@ref g-feedthrough). A loop closed on it through a memoryless path
is refused as `AlgebraicCycle`. A [`UnitDelay`](@ref) after the component breaks
that loop, and lags the input by one tick at every rate.

The rates, the state and both [ports](@ref g-port) share one type, the parameter
`V`, `Float64` or an `SArray` of `Float64`, the broadcast of `rising`, `falling`
and `s0` to one shape, so a scalar rate pairs with a vector `s0` and integer
values qualify. Over an `SArray` each component slews at its own rates. A
`rising` or a `falling` that is not positive in every component is refused as an
`ArgumentError`. The rates stay at `Float64` whatever scalar the model runs at.

# Keywords

- `rising`: the largest rise per second, positive.
- `falling`: the largest fall per second, positive.
- `s0`: the previous output at the first tick, so the output at `t₀` is already
  one slew step from it.
"""
struct RateLimiter{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    rising::V
    falling::V
    s0::V
end
function RateLimiter(; rising, falling = rising, s0 = 0.0)
    all(rising .> 0) && all(falling .> 0) || throw(ArgumentError(
        "the rate limiter's `rising` and `falling` must be positive, not $rising and $falling"))
    rising, falling, s0 = broadcast_keywords((; rising, falling, s0))
    RateLimiter{typeof(s0)}(rising, falling, s0)
end
s_init(c::RateLimiter) = c.s0
u_types(::RateLimiter{V}) where {V} = V
y_types(::RateLimiter{V}) where {V} = V
y_feedthrough(c::RateLimiter, (; s, u, Δt)) = s + clamp.(u - s, -c.falling * Δt, c.rising * Δt)
s_update(::RateLimiter, (; y)) = y

# Design: §5.3, §5.5, §6.3, D-437, D-438.
# The continuous backlash needs the sign of the input's rate, which no stage
# sees, so the component lives on the discrete tier alone.
"""
    Backlash(; width, s0 = 0.0) -> Backlash

A discrete [primitive](@ref g-primitive) that holds its output inside a deadband
about it and moves it with the input outside.

The output `y` holds while the input `u` stays within half of `width` of it,
and follows `u` at that offset once `u` moves further. One [store](@ref g-store)
value, the field `s`, holds the previous output, and each [tick](@ref g-tick)
stores `y`:

    y = clamp(s, u - width / 2, u + width / 2)

Over an `SArray` the deadband is componentwise.

`y` reads `u`, so the [library component](@ref g-library-component) has
[feedthrough](@ref g-feedthrough). A loop closed on it through a memoryless path
is refused as `AlgebraicCycle`. A [`UnitDelay`](@ref) after the component breaks
that loop, and lags the output by one tick at every rate.

The width, the state and both [ports](@ref g-port) share one type, the parameter
`V`, `Float64` or an `SArray` of `Float64`, the broadcast of `width` and `s0` to
one shape, so a scalar width pairs with a vector `s0` and integer values
qualify. A `width` that is not positive in every component is refused as an
`ArgumentError`. The width stays at `Float64` whatever scalar the model runs at.

# Keywords

- `width`: the full width of the deadband, positive.
- `s0`: the previous output at the first tick, so the output at `t₀` already
  sits within half a width of the input.

See also [`RateLimiter`](@ref).
"""
struct Backlash{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    width::V
    s0::V
end
function Backlash(; width, s0 = 0.0)
    all(width .> 0) || throw(ArgumentError("the backlash's `width` must be positive, not $width"))
    width, s0 = broadcast_keywords((; width, s0))
    Backlash{typeof(s0)}(width, s0)
end
s_init(c::Backlash) = c.s0
u_types(::Backlash{V}) where {V} = V
y_types(::Backlash{V}) where {V} = V
y_feedthrough(c::Backlash, (; s, u)) = clamp.(s, u - c.width / 2, u + c.width / 2)
s_update(::Backlash, (; y)) = y

# --- the noise source (§7.3, §2.5, D-231, D-313) --------------------------------

# Design: §2.4, §2.5, §6.3, D-231, D-437, D-438.
# The stage draws with no generator and no workspace. `seed` is held as instance
# data.
"""
    GaussianWhiteNoise(; seed, μ = nothing, σ = nothing, psd = nothing) -> GaussianWhiteNoise

A discrete [primitive](@ref g-primitive) that publishes a seeded Gaussian white
noise sample at each [tick](@ref g-tick).

The [library component](@ref g-library-component) is a discrete Gaussian white
noise process. At each tick, its one output, `y`, publishes an independent
sample of mean `μ` and standard deviation `σ`. It publishes from
[stage 1](@ref g-stage-function).

The sample is a pure function of `seed` and the tick count. The tick count is
the one [store](@ref g-store) value, the field `s`, written `k` below.
[Replay](@ref g-replay) therefore reproduces the stream. After a tick the store
holds the next sample's index, so `k` reads `N + 1` once the component has
ticked `N` times past `t₀`.

Two components with one seed publish one stream, so independent sources take
distinct seeds.

`μ` and the scale are broadcast to one type, the parameter `V` and the
output's, `Float64` or an `SArray` of `Float64`, so a scalar pairs with an
array. Over an `SArray` the components are independent.

Exactly one of `σ` and `psd` is given. Neither or both is refused as an
`ArgumentError`. Halve a one-sided density before passing it as `psd`.

# Keywords

- `seed`: the non-negative integer the stream is drawn from.
- `μ`: the mean, zero in the scale's shape when left at `nothing`.
- `σ`: the standard deviation per sample, at any period.
- `psd`: the two-sided intensity `Q` of the white noise the samples stand for,
  with `σ² = Q/Δt` at the [component](@ref g-component)'s own period `Δt`.
"""
struct GaussianWhiteNoise{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    seed::UInt64
    μ::V
    σ::V              # per sample, or `sqrt(psd)` with `density` set
    density::Bool     # whether `σ` scales by `1/sqrt(Δt)`
end
function GaussianWhiteNoise(; seed, μ = nothing, σ = nothing, psd = nothing)
    (σ === nothing) == (psd === nothing) &&
        throw(ArgumentError("GaussianWhiteNoise takes exactly one of `σ` and `psd`."))
    scale = psd === nothing ? σ : sqrt.(psd)
    μ, scale = broadcast_keywords((; μ = something(μ, 0.0), scale))
    GaussianWhiteNoise(UInt64(seed), μ, scale, psd !== nothing)
end

# SplitMix64's output on the state after `k + 1` advances from `seed`: the
# stream's `k`-th word, reached without the `k` words before it.
function splitmix(seed, k)
    z = UInt64(seed) + (UInt64(k) + 1) * 0x9e3779b97f4a7c15
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    z ⊻ (z >> 31)
end
# The `k`-th standard normal sample, by Box–Muller over the words `2k` and
# `2k + 1`. `u1` lies in `(0, 1]`, so the logarithm never sees zero.
function gaussian(seed, k)
    u1 = 1 - (splitmix(seed, 2k) >> 11) * 0x1p-53
    u2 = (splitmix(seed, 2k + 1) >> 11) * 0x1p-53
    sqrt(-2 * log(u1)) * cospi(2 * u2)
end
gaussian(seed, k, ::Type{Float64}) = gaussian(seed, k)
# Over an array of `N` components, component `i` in column-major order reads the
# sub-counter `k N + i - 1`.
gaussian(seed, k, ::Type{V}) where {V <: SArray} =
    V(ntuple(i -> gaussian(seed, k * length(V) + i - 1), Val(length(V))))

s_init(::GaussianWhiteNoise) = UInt64(0)
y_types(::GaussianWhiteNoise{V}) where {V} = V
function y_state(c::GaussianWhiteNoise{V}, (; s, Δt)) where {V}
    scale = c.density ? c.σ ./ sqrt(Δt) : c.σ
    c.μ .+ scale .* gaussian(c.seed, s, V)
end
s_update(::GaussianWhiteNoise, (; s)) = s + 1

# --- the time source (§13.7, D-313) ---------------------------------------------

# Design: §11.3, D-312, D-437.
# The output depends on neither state nor an input that follows the scalar,
# which is why it carries zero partials.
"""
    Source{V}(f) -> Source{V}
    Source(f) -> Source{Float64}

A continuous [primitive](@ref g-primitive) that publishes a function of time,
with no inputs and no state.

Its one output, `y`, publishes `f(t)` from [stage 1](@ref g-stage-function).
`Source(f)` is `Source{Float64}(f)`. `f` receives the plain `Float64` time under
`Float64` and a one-layer `Dual` [activation](@ref g-activation), so it need not
be generic there. It returns a `V`. Nothing converts, so a value of another type
is refused as `ConformanceFailure`, at build for the value the build reads and
as a `StepError` carrying it on a later [frame](@ref g-frame).

The output is [pinned](@ref g-walked) at `V` and carries zero partials under
every activation. The time loses one `Dual` layer before `f` sees it. At a
nested `Dual`, an `f` that returns the inner `Dual` is refused at build as
`ConformanceFailure`.

A source set from outside is a [root input](@ref g-root-input).

See also [`Constant`](@ref), [`Step`](@ref).
"""
struct Source{V, F} <: AbstractComponent
    f::F
end
(::Type{Source{V}})(f) where {V} = Source{V, typeof(f)}(f)
Source(f) = Source{Float64}(f)
x_init(::Source) = nothing
y_types(::Source{V}) where {V} = Pinned{V}
y_state(c::Source, (; t)) = c.f(ForwardDiff.value(t))

# --- the continuous dynamics (§13.7, D-313) -------------------------------------

# Design: §2.3, §3.1, §5.3, §7.2, §10.6, D-082, D-141, D-437.
# The reset event's guard is `reset` itself, a `Bool` predicate, which is why it
# is non-localized. An event fires only when its predicate turns from
# not-holding to holding.
# Boundary zero sets every prior to not-holding, so a `reset` already holding at
# `t₀` fires there.
"""
    Integrator(; x0 = 0.0, reset::Bool = false) -> Integrator

A continuous [primitive](@ref g-primitive) that publishes the time integral of
its input.

The [library component](@ref g-library-component) holds one continuous state
`x`, starting at `x0`, with `ẋ = u` and `y = x`, published from
[stage 1](@ref g-stage-function). The component therefore has no
[feedthrough](@ref g-feedthrough). A `Float64` state follows the scalar of a
`Dual` [activation](@ref g-activation), so the component linearizes as it
integrates.

A wire names its input `u` and its output `y` by [face](@ref g-face), as in
`"integrator/u"`.

With `reset`, the component gains a second input, the `Bool` `reset`, and its
data input keeps the face `u`, as in `"integrator/u"` and `"integrator/reset"`.
A rising edge of `reset` writes `x0` into `x`, through one
[state event](@ref g-state-event), `reset`. The event is
[non-localized](@ref g-non-localized), so the reset lands on the
[boundary](@ref g-boundary) where `reset` rises. Under
[edge semantics](@ref g-edge-semantics), holding `reset` resets once, and a
second rising edge resets again.

A `reset` published from a mode rises only on a boundary, so no reset is late. A
reset driven by a continuous quantity takes it through a [`Comparator`](@ref),
which localizes the crossing. A `reset` already holding at `t₀` fires at
[boundary zero](@ref g-boundary-zero).

The state, the input `u` and the output `y` share one type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, taken from `Float64.(x0)`, an array
converted to an `SArray`, so an integer, a `Float32` or a plain array `x0`
qualifies.

# Keywords

- `x0`: the initial value of `x`, and the value a reset writes.
- `reset`: `true` for the form with the `reset` input.

See also [`LimitedIntegrator`](@ref), [`DiscreteIntegrator`](@ref).
"""
struct Integrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, R} <: AbstractComponent
    x0::V
end
function Integrator(; x0 = 0.0, reset::Bool = false)
    x0 = Float64.(as_static(x0))
    Integrator{typeof(x0), reset}(x0)
end
x_init(c::Integrator) = c.x0
u_types(::Integrator{V, R}) where {V, R} = reset_ports(V, Val(R))
y_types(::Integrator{V}) where {V} = V
y_state(::Integrator, (; x)) = x
x_deriv(::Integrator, (; u)) = data_input(u)
reset_handler(c::Integrator, _) = (x = c.x0,)
state_events(::Integrator{V, true}) where {V} = (reset = StateEvent(reset_guard, reset_handler),)

# Design: §7.2, D-313, commit `9c75324`, D-437.
# The sentence on the scalar case is the user's ruling of 2026-10-27, which
# landed as the inventory's `FirstOrderLag` row in `9c75324`.
# Under a `Dual` activation a hand-written lag whose scratch is kept at
# `Float64` fails, where this component linearizes.
"""
    FirstOrderLag(; τ, x0 = 0.0) -> FirstOrderLag

A continuous [primitive](@ref g-primitive) that publishes its input through a
first-order lag of time constant `τ`.

The [library component](@ref g-library-component) holds one continuous state `x`
from `x0`. Its input is `u` and its output `y`, with `ẋ = (u - x) / τ` and
`y = x`, published from [stage 1](@ref g-stage-function). The state follows the
scalar of a `Dual` [activation](@ref g-activation), so the lag linearizes to
`A = -1/τ` and `B = 1/τ`.

For a scalar signal the component is
[`TransferFunction`](@ref)`(num = (1,), den = (τ, 1), u0 = x0)`. The component
stays for `SArray` signals, for `x0` in the signal's own coordinates and for
the spelling.

The state, the input `u`, the output `y` and `τ` share one type, the parameter
`V`, `Float64` or an `SArray` of `Float64`, the broadcast of `τ` and `x0` to one
shape, so a scalar `τ` pairs with a vector `x0` and integer values qualify. Over
an `SArray` the lag is componentwise, each component at its own `τ`. A `τ` that
is not positive in every component is refused as an `ArgumentError`. `τ` stays
at `Float64` whatever scalar the model runs at.

# Keywords

- `τ`: the time constant, positive.
- `x0`: the initial value of `x`.
"""
struct FirstOrderLag{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    x0::V
    τ::V
end
function FirstOrderLag(; τ, x0 = 0.0)
    check_time_constant(:τ, τ)
    τ, x0 = broadcast_keywords((; τ, x0))
    FirstOrderLag{typeof(x0)}(x0, τ)
end
x_init(c::FirstOrderLag) = c.x0
u_types(::FirstOrderLag{V}) where {V} = V
y_types(::FirstOrderLag{V}) where {V} = V
y_state(::FirstOrderLag, (; x)) = x
x_deriv(c::FirstOrderLag, (; x, u)) = (u - x) ./ c.τ

# --- the linear systems (§13.7, §5.3, D-313) ------------------------------------

# Design: §5.3, D-437.
# Every stage is defined here, once, over the system's `realization`.
# No linear system declares a stage of its own.
"""
    AbstractLinearSystem{FT}

The abstract parent of the continuous linear
[library components](@ref g-library-component), which carries their
[stages](@ref g-stage-function) and their [feedthrough](@ref g-feedthrough)
class.

`FT` is the feedthrough class, whether the system has feedthrough. It is `false`
when the direct term is zero and the output comes from stage 1. It is `true`
when the direct term is nonzero and the output comes from stage 2. Every linear
system has the input `u` and the output `y`.

See also [`StateSpace`](@ref), [`TransferFunction`](@ref),
[`AbstractDiscreteLinearSystem`](@ref).
"""
abstract type AbstractLinearSystem{FT} <: AbstractComponent end

# The port edges. A port one wide is a `Float64` and a wider one an `SVector`,
# while the bodies always take matrix products over vectors.
port_type(width) = width == 1 ? Float64 : SVector{width, Float64}
as_vector(v::Real) = SVector(v)
as_vector(v::SVector) = v
as_port(v::SVector{1}) = v[1]
as_port(v::SVector) = v

x_init(c::AbstractLinearSystem) = realization(c).x0
u_types(c::AbstractLinearSystem) = port_type(size(realization(c).B, 2))
y_types(c::AbstractLinearSystem) = port_type(size(realization(c).C, 1))
function x_deriv(c::AbstractLinearSystem, (; x, u))
    (; A, B) = realization(c)
    A * x + B * as_vector(u)
end
y_state(c::AbstractLinearSystem{false}, (; x)) = as_port(realization(c).C * x)
function y_feedthrough(c::AbstractLinearSystem{true}, (; x, u))
    (; C, D) = realization(c)
    as_port(C * x + D * as_vector(u))
end

# Design: §5.3, §5.5, §7.2, D-437.
# `FT` is the feedthrough class, the parent's parameter.
# `linear_systems.md` gives the reasoning: the storage, the realization a
# transfer function goes through, and why the name is the one
# ControlSystemsBase exports. The positional method over static matrices is
# the struct's own, which `TransferFunction` calls.
"""
    StateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
               D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
               x0 = zeros(size(A, 1))) -> StateSpace

A continuous [primitive](@ref g-primitive) that runs a linear system given in
state-space form.

The [library component](@ref g-library-component) holds one continuous state `x`
from `x0`, and its input is `u` and its output `y`:

    ẋ = A x + B u
    y = C x + D u

The state is an `SVector` at every size. `u` is a `Float64` when `n_u` is one
and an `SVector{n_u, Float64}` otherwise, and `y` likewise by `n_y`.

`D` picks the component's [feedthrough](@ref g-feedthrough) class, which
[`AbstractLinearSystem`](@ref) explains. A zero `D` publishes `y` from
[stage 1](@ref g-stage-function). The component then breaks an
[algebraic loop](@ref g-algebraic-loop) as [`FirstOrderLag`](@ref) does. A
nonzero `D` publishes it from stage 2, so a loop closed on the component through
a memoryless path is refused as `AlgebraicCycle`.

The matrices are kept at `Float64`. The state and the [ports](@ref g-port)
follow the scalar of a `Dual` [activation](@ref g-activation), so the component
linearizes to its own matrices.

Each matrix is any `AbstractMatrix` of reals, stored at full shape as an
`SMatrix` of `Float64`, so integer entries qualify. A matrix that does not fit
the others is refused as an `ArgumentError`, and so is an `x0` of the wrong
length. An `A` of size zero is refused likewise, since a component with no state
is a gain.

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `x0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.

See also [`TransferFunction`](@ref), [`DiscretizedStateSpace`](@ref).
"""
struct StateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractLinearSystem{FT}
    A::SMatrix{NX, NX, Float64, LA}
    B::SMatrix{NX, NU, Float64, LB}
    C::SMatrix{NY, NX, Float64, LC}
    D::SMatrix{NY, NU, Float64, LD}
    x0::SVector{NX, Float64}
end
StateSpace(A::SMatrix{NX, NX, Float64}, B::SMatrix{NX, NU, Float64}, C::SMatrix{NY, NX, Float64},
           D::SMatrix{NY, NU, Float64}, x0::SVector{NX, Float64}) where {NX, NU, NY} =
    StateSpace{NX, NU, NY, !iszero(D), NX * NX, NX * NU, NY * NX, NY * NU}(A, B, C, D, x0)
StateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
           D::AbstractMatrix = zeros(size(C, 1), size(B, 2)), x0 = zeros(size(A, 1))) =
    StateSpace(static_system(A, B, C, D, x0)...)

# The keyword constructors' matrices and initial state, checked against each
# other and made static. `DiscreteStateSpace` shares it, its initial state
# keyword `s0`.
function static_system(A, B, C, D, x0, initial_keyword = "x0")
    size(A, 1) == 0 && throw(ArgumentError(
        "a state space with no state is a gain, which is written in a stage body, not a library component"))
    n_x, n_u, n_y = size(A, 1), size(B, 2), size(C, 1)
    for (name, matrix, shape) in (("A", A, (n_x, n_x)), ("B", B, (n_x, n_u)),
                                  ("C", C, (n_y, n_x)), ("D", D, (n_y, n_u)))
        size(matrix) == shape ||
            throw(ArgumentError("`$name` is $(join(size(matrix), '×')) where $(join(shape, '×')) is needed"))
    end
    x0 isa Real && n_x == 1 || x0 isa AbstractVector && length(x0) == n_x ||
        throw(ArgumentError("`$initial_keyword` has length $(length(x0)) where `A` asks for $n_x"))
    (SMatrix{n_x, n_x, Float64}(A), SMatrix{n_x, n_u, Float64}(B), SMatrix{n_y, n_x, Float64}(C),
     SMatrix{n_y, n_u, Float64}(D), SVector{n_x, Float64}(x0...))
end
realization(c::StateSpace) = c

"""
    realize(num, den)

The controllable canonical form of the transfer function `num / den`, its
coefficients highest power first and `num` no longer than `den`:
`(; A, B, C, D)`, each an `SMatrix` of `Float64`, the denominator made monic
and the direct term split off. `linear_systems.md`, section 2, derives it.
"""
function realize(num, den)
    order = length(den) - 1
    padded = [zeros(order + 1 - length(num)); collect(num)] ./ den[1]
    monic = collect(den) ./ den[1]
    direct = padded[1]
    num_tail = padded[2:end] .- direct .* monic[2:end]    # b̃_{n-1} … b̃_0, the direct term subtracted
    den_tail = monic[2:end]                                # a_{n-1} … a_0
    A = SMatrix{order, order, Float64}([zeros(order - 1) I(order - 1); -reverse(den_tail)'])
    B = SMatrix{order, 1, Float64}([zeros(order - 1); 1])
    C = SMatrix{1, order, Float64}(reverse(num_tail)')
    D = SMatrix{1, 1, Float64}(direct)
    (; A, B, C, D)
end

# The coefficients, highest power first, of the monic polynomial with the given
# roots. Each complex root is paired with its conjugate before the expansion,
# by a tolerance relative to the root, and one with no partner is refused. A
# check on the expanded coefficients' imaginary parts instead misreads the
# rounding of a long product: discrete poles spread around a circle sum to
# small coefficients, and exact conjugate sets of ten pairs were refused.
function coefficients_from_roots(roots, name)
    unpaired = collect(Complex{Float64}, roots)
    while !isempty(unpaired)
        root = pop!(unpaired)
        abs(imag(root)) <= 1e-12 * abs(root) && continue
        partner = findfirst(other -> abs(other - conj(root)) <= 1e-12 * abs(root), unpaired)
        partner === nothing && throw(ArgumentError(
            "`$name` are not real or in conjugate pairs: $root has no conjugate"))
        deleteat!(unpaired, partner)
    end
    coefficients = [1.0 + 0.0im]
    for root in roots
        coefficients = [coefficients; 0.0] .- root .* [0.0; coefficients]
    end
    real.(coefficients)
end

# The two spellings of a transfer function, `num` and `den` or `zeros`, `poles`
# and `gain`, resolved to the coefficients. Each refusal names the spelling it
# saw, and the counting refusals follow on the coefficients. The constructors'
# keyword `zeros` is a public spelling, outside the naming rule, and shadows
# `Base.zeros` in bodies that never call it; this helper's parameters take
# other names.
function transfer_coefficients(num, den, zero_roots, pole_roots, gain)
    by_coefficients = num !== nothing || den !== nothing
    by_roots = zero_roots !== nothing || pole_roots !== nothing || gain !== nothing
    by_coefficients && by_roots && throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`, not both spellings"))
    by_roots || (num !== nothing && den !== nothing) || throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`"))
    by_roots || return num, den
    pole_roots === nothing && throw(ArgumentError("`zeros` or `gain` is given without `poles`"))
    gain === nothing || gain isa Real || throw(ArgumentError("`gain` is $gain where a real number is needed"))
    zero_roots = something(zero_roots, ())
    length(zero_roots) <= length(pole_roots) || throw(ArgumentError(
        "$(length(zero_roots)) zeros over $(length(pole_roots)) poles, an improper transfer function"))
    something(gain, 1.0) .* coefficients_from_roots(zero_roots, "zeros"), coefficients_from_roots(pole_roots, "poles")
end

# Design: §5.3, D-437.
# `FT` is the feedthrough class, the parent's parameter.
# `linear_systems.md` gives the realization in section 2 and the initial
# condition in section 5.
# There is no `x0` because a realization's state means nothing to a user who
# knows only `G(s)`. The component shares the stages of its `StateSpace`.
# The sentinel defaults tell the two spellings apart; `gain` is `1.0` in the
# root spelling.
"""
    TransferFunction(; num, den, u0 = 0.0) -> TransferFunction
    TransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> TransferFunction

A continuous [primitive](@ref g-primitive) that runs a single-input,
single-output linear system given by its transfer function in `s`.

The transfer function is

    G(s) = (num[1] sᵐ + … + num[end]) / (den[1] sⁿ + … + den[end])

from the input `u` to the output `y`, both `Float64`. The
[library component](@ref g-library-component) keeps the coefficients and holds
their realization in controllable canonical form, a [`StateSpace`](@ref).

The second spelling gives the roots in place of the coefficients,

    G(s) = gain (s - zeros[1]) … (s - zeros[end]) / ((s - poles[1]) … (s - poles[end]))

with `zeros` empty by default. A root is real or complex, and the complex ones
come in conjugate pairs, so that the coefficients are real. The component keeps
the coefficients the roots expand to. Mixing the two spellings is refused as an
`ArgumentError`, as is a set of roots that is not closed under conjugation, and
more zeros than poles.

There is no `x0`. The component starts at rest, or, with `u0` given, at the
steady state for the constant input `u0`, where `y` is `G(0) u0`.

The degrees pick the component's [feedthrough](@ref g-feedthrough) class, which
[`AbstractLinearSystem`](@ref) explains. A numerator of lower degree than
the denominator publishes `y` from [stage 1](@ref g-stage-function). The
component then breaks an [algebraic loop](@ref g-algebraic-loop). One of equal
degree publishes it from stage 2.

Four spellings are refused as an `ArgumentError`. A denominator of fewer than
two coefficients has order zero, which makes a gain. A numerator longer than the
denominator is improper. The third is a leading denominator coefficient of zero.
The fourth is a nonzero `u0` over a denominator whose constant coefficient is
zero, a pole at the origin, which has no steady state.

# Keywords

- `num`: the numerator's coefficients, highest power first, as a tuple or a
  vector of reals.
- `den`: the denominator's coefficients, highest power first, likewise.
- `zeros`: the zeros, real or complex, as a tuple or a vector; none by default.
- `poles`: the poles, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.

See also [`DiscreteTransferFunction`](@ref),
[`DiscretizedTransferFunction`](@ref).
"""
struct TransferFunction{N, FT, M, K, LA} <: AbstractLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::StateSpace{N, 1, 1, FT, LA, N, N, 1}
end
TransferFunction(num::NTuple{M, Float64}, den::NTuple{K, Float64},
                 realization::StateSpace{N, 1, 1, FT, LA}) where {M, K, N, FT, LA} =
    TransferFunction{N, FT, M, K, LA}(num, den, realization)
function TransferFunction(; num = nothing, den = nothing, zeros = nothing, poles = nothing,
                            gain = nothing, u0 = 0.0)
    num, den = transfer_coefficients(num, den, zeros, poles, gain)
    length(den) < 2 && throw(ArgumentError(
        "a transfer function of order zero is a gain, which is written in a stage body, not a library component"))
    length(num) <= length(den) || throw(ArgumentError(
        "`num` has $(length(num)) coefficients where `den` has $(length(den)), an improper transfer function"))
    iszero(first(den)) && throw(ArgumentError("the leading coefficient of `den` is zero"))
    iszero(u0) || !iszero(last(den)) ||
        throw(ArgumentError("`u0` is $u0 where `den` has a pole at the origin, which has no steady state"))
    (; A, B, C, D) = realize(num, den)
    forced = B * SVector(float(u0))
    x0 = iszero(u0) ? zero(forced) : -(A \ forced)
    TransferFunction(Float64.(Tuple(num)), Float64.(Tuple(den)), StateSpace(A, B, C, D, x0))
end
realization(c::TransferFunction) = c.realization

# --- the discrete linear systems (§13.7, §5.3, D-313) ---------------------------

# Design: §5.3, D-437.
# Two accessors serve every stage, defined here once: `held(c)` returns the
# stored system, whose shapes, `C`, `D` and initial state do not depend on the
# period, and `realization(c, Δt)` returns the update matrices at the period `Δt`. Only
# the update discretizes, so the declarations and the output read `held` alone.
# No discrete linear system declares a stage of its own, and only the state
# update depends on the period.
"""
    AbstractDiscreteLinearSystem{FT}

The abstract parent of the discrete linear
[library components](@ref g-library-component), which carries their
[stages](@ref g-stage-function) and their [feedthrough](@ref g-feedthrough)
class.

The discrete linear systems are the twins of the [`AbstractLinearSystem`](@ref)
family on the discrete [tier](@ref g-tier). `FT` is the feedthrough class, as on
`AbstractLinearSystem`, whether the system has feedthrough. It is `false` when
the direct term is zero and the output comes from stage 1. It is `true` when the
direct term is nonzero and the output comes from stage 2.

Every discrete linear system has the input `u` and the output `y`.

See also [`DiscreteStateSpace`](@ref), [`DiscreteTransferFunction`](@ref),
[`DiscretizedStateSpace`](@ref), [`DiscretizedTransferFunction`](@ref).
"""
abstract type AbstractDiscreteLinearSystem{FT} <: AbstractComponent end

s_init(c::AbstractDiscreteLinearSystem)  = initial_state(held(c))
u_types(c::AbstractDiscreteLinearSystem) = port_type(size(held(c).B, 2))
y_types(c::AbstractDiscreteLinearSystem) = port_type(size(held(c).C, 1))
function s_update(c::AbstractDiscreteLinearSystem, (; s, u, Δt))
    (; A, B) = realization(c, Δt)
    A * s + B * as_vector(u)
end
y_state(c::AbstractDiscreteLinearSystem{false}, (; s)) = as_port(held(c).C * s)
function y_feedthrough(c::AbstractDiscreteLinearSystem{true}, (; s, u))
    (; C, D) = held(c)
    as_port(C * s + D * as_vector(u))
end

# Design: §5.3, §5.5, §8.7, §9.4, D-263, D-437, D-438.
# `linear_systems.md`, section 9, gives the reasoning.
"""
    DiscreteStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                       D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
                       s0 = zeros(size(A, 1))) -> DiscreteStateSpace

A discrete [primitive](@ref g-primitive) that runs a linear system given in
discrete state-space form.

The [library component](@ref g-library-component) holds one
[store](@ref g-store) value from `s0`, the field `s`, advanced once per
[tick](@ref g-tick), and its input is `u` and its output `y`:

    s⁺ = A s + B u
    y  = C s + D u

The keywords, the shapes, the storage, the [ports](@ref g-port) and the refusals
are those of [`StateSpace`](@ref), with `s0` in place of its `x0`.

The [feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) is also that of `StateSpace`. A zero `D`
publishes `y` from [stage 1](@ref g-stage-function). The component then breaks
an [algebraic loop](@ref g-algebraic-loop). A nonzero `D` publishes it from
stage 2.

The discrete [tier](@ref g-tier) never follows the scalar of an
[activation](@ref g-activation), so under a `Dual` activation the component
holds its last value.

The matrices presuppose the period they were designed at. That period is the
one the component's [rate scope](@ref g-rate-scope) gives it, bound at
deployment after the component is built, so the component cannot check it. A
system that should follow its period is a [`DiscretizedStateSpace`](@ref).

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `s0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.
"""
struct DiscreteStateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractDiscreteLinearSystem{FT}
    A::SMatrix{NX, NX, Float64, LA}
    B::SMatrix{NX, NU, Float64, LB}
    C::SMatrix{NY, NX, Float64, LC}
    D::SMatrix{NY, NU, Float64, LD}
    s0::SVector{NX, Float64}
end
DiscreteStateSpace(A::SMatrix{NX, NX, Float64}, B::SMatrix{NX, NU, Float64}, C::SMatrix{NY, NX, Float64},
                   D::SMatrix{NY, NU, Float64}, s0::SVector{NX, Float64}) where {NX, NU, NY} =
    DiscreteStateSpace{NX, NU, NY, !iszero(D), NX * NX, NX * NU, NY * NX, NY * NU}(A, B, C, D, s0)
DiscreteStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                   D::AbstractMatrix = zeros(size(C, 1), size(B, 2)), s0 = zeros(size(A, 1))) =
    DiscreteStateSpace(static_system(A, B, C, D, s0, "s0")...)

# The initial state of a held system, under each tier's keyword.
initial_state(system::DiscreteStateSpace) = system.s0
initial_state(system::StateSpace) = system.x0
held(c::DiscreteStateSpace) = c
realization(c::DiscreteStateSpace, _) = c

# Design: The component shares the stages of its `DiscreteStateSpace`. The
# steady state for `u0` solves `(I - A) s = B u0`.
"""
    DiscreteTransferFunction(; num, den, u0 = 0.0) -> DiscreteTransferFunction
    DiscreteTransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> DiscreteTransferFunction

A discrete [primitive](@ref g-primitive) that runs a single-input, single-output
linear system given by its transfer function in `z`.

The transfer function is

    G(z) = (num[1] zᵐ + … + num[end]) / (den[1] zⁿ + … + den[end])

with the coefficients highest power of `z` first, as [`TransferFunction`](@ref)
takes them in `s`. This is not the `z⁻¹` convention of `filter(b, a)`, which
agrees with it only when the degrees are equal.

The [library component](@ref g-library-component) keeps the coefficients and
holds their realization in controllable canonical form, a
[`DiscreteStateSpace`](@ref). The degrees pick the
[feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) as for `TransferFunction`.

The component starts at rest, or, with `u0` given, at the steady state for the
constant input `u0`, where `y` is `G(1) u0`.

The keywords, the two spellings and the refusals are those of
`TransferFunction`, the roots in `z`, save that the pole with no steady state is
at `z = 1`. A nonzero `u0` is refused as an
`ArgumentError` over a denominator whose coefficients sum to zero within `1e-12`
of the sum of their magnitudes. A designed denominator such as `(1, -0.7, -0.3)`
misses an exact zero by rounding.

The coefficients presuppose the period they were designed at, which the
component cannot check, as for `DiscreteStateSpace`.

# Keywords

- `num`: the numerator's coefficients, highest power of `z` first, as a tuple or
  a vector of reals.
- `den`: the denominator's coefficients, highest power of `z` first, likewise.
- `zeros`: the zeros in `z`, real or complex, as a tuple or a vector; none by
  default.
- `poles`: the poles in `z`, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.

See also [`DiscretizedTransferFunction`](@ref).
"""
struct DiscreteTransferFunction{N, FT, M, K, LA} <: AbstractDiscreteLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::DiscreteStateSpace{N, 1, 1, FT, LA, N, N, 1}
end
function DiscreteTransferFunction(; num = nothing, den = nothing, zeros = nothing, poles = nothing,
                                    gain = nothing, u0 = 0.0)
    num, den = transfer_coefficients(num, den, zeros, poles, gain)
    length(den) < 2 && throw(ArgumentError(
        "a transfer function of order zero is a gain, which is written in a stage body, not a library component"))
    length(num) <= length(den) || throw(ArgumentError(
        "`num` has $(length(num)) coefficients where `den` has $(length(den)), an improper transfer function"))
    iszero(first(den)) && throw(ArgumentError("the leading coefficient of `den` is zero"))
    monic = collect(den) ./ first(den)
    iszero(u0) || abs(sum(monic)) > 1e-12 * sum(abs, monic) ||
        throw(ArgumentError("`u0` is $u0 where `den` has a pole at `z = 1`, which has no steady state"))
    (; A, B, C, D) = realize(num, den)
    forced = B * SVector(float(u0))
    s0 = iszero(u0) ? zero(forced) : (I - A) \ forced
    DiscreteTransferFunction(Float64.(Tuple(num)), Float64.(Tuple(den)), DiscreteStateSpace(A, B, C, D, s0))
end
held(c::DiscreteTransferFunction) = c.realization
realization(c::DiscreteTransferFunction, _) = c.realization

# Design: §6.3, §8.7, §9.4, D-263.
# `linear_systems.md`, section 9.2, gives the reasoning.
# `A_d` and `B_d` are the top row of one exponential of the augmented matrix
# `[A B; 0 0] Δt`.
"""
    DiscretizedStateSpace(continuous::StateSpace) -> DiscretizedStateSpace
    DiscretizedStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                          D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
                          x0 = zeros(size(A, 1))) -> DiscretizedStateSpace

A discrete [primitive](@ref g-primitive) that runs a continuous state-space
system through a zero-order hold at each [tick](@ref g-tick).

The [library component](@ref g-library-component) runs the [`StateSpace`](@ref)
`continuous`, or the one its keywords build, on the discrete
[tier](@ref g-tier). At each tick it takes the zero-order hold

    A_d = e^{A Δt}        B_d = (∫₀^Δt e^{Aτ} dτ) B

with `C` and `D` unchanged. The hold is exact for an input held constant over
each period, so the samples are the continuous system's own.

`Δt` is the [component](@ref g-component)'s own period, so the component follows
the rate its [rate scope](@ref g-rate-scope) gives it. It carries no period of
its own, where a [`DiscreteStateSpace`](@ref) presupposes one.

The keywords and their refusals are those of `StateSpace`. The
[feedthrough](@ref g-feedthrough) class, the [ports](@ref g-port) and `x0` are
the continuous component's, `x0` in its coordinates.

The discrete tier never follows the scalar of an
[activation](@ref g-activation), so under a `Dual` activation the component
holds its last value.

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `x0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.

See also [`DiscretizedTransferFunction`](@ref),
[`AbstractDiscreteLinearSystem`](@ref).
"""
struct DiscretizedStateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractDiscreteLinearSystem{FT}
    continuous::StateSpace{NX, NU, NY, FT, LA, LB, LC, LD}
end
DiscretizedStateSpace(; kwargs...) = DiscretizedStateSpace(StateSpace(; kwargs...))
held(c::DiscretizedStateSpace) = c.continuous
# Assembled by `vcat` and `hcat`: the bracket spelling goes through a static
# `hvcat` that allocates on every call.
function realization(c::DiscretizedStateSpace{NX, NU}, Δt) where {NX, NU}
    (; A, B, C, D) = c.continuous
    augmented = vcat(hcat(A, B), hcat(zeros(SMatrix{NU, NX, Float64}), zeros(SMatrix{NU, NU, Float64})))
    exponential = exp(augmented * Δt)
    (; A = exponential[SOneTo(NX), SOneTo(NX)], B = exponential[SOneTo(NX), SUnitRange(NX + 1, NX + NU)], C, D)
end

# Design: §6.3.
# `linear_systems.md`, section 9.2, gives the reasoning.
# The component keeps the coefficients and holds the realization wrapped for the
# hold. Tustin's method would give every component feedthrough.
"""
    DiscretizedTransferFunction(; num, den, u0 = 0.0) -> DiscretizedTransferFunction
    DiscretizedTransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> DiscretizedTransferFunction

A discrete [primitive](@ref g-primitive) that runs a continuous transfer
function through a zero-order hold at each [tick](@ref g-tick).

The [library component](@ref g-library-component) takes the transfer function in
`s` of [`TransferFunction`](@ref), with its keywords in either spelling, its
refusals and its start at rest or at `G(0) u0`. It runs it on the discrete
[tier](@ref g-tier) through the zero-order hold of
[`DiscretizedStateSpace`](@ref). The hold is taken at each
tick. It spans `Δt`, the [component](@ref g-component)'s own period. The degrees
pick the [feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) as for `TransferFunction`.

The hold keeps the feedthrough class and matches the step response at the
samples. A design that wants Tustin's frequency response discretizes externally
and uses [`DiscreteTransferFunction`](@ref).

# Keywords

- `num`: the numerator's coefficients, highest power of `s` first, as a tuple or
  a vector of reals.
- `den`: the denominator's coefficients, highest power of `s` first, likewise.
- `zeros`: the zeros in `s`, real or complex, as a tuple or a vector; none by
  default.
- `poles`: the poles in `s`, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.
"""
struct DiscretizedTransferFunction{N, FT, M, K, LA} <: AbstractDiscreteLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::DiscretizedStateSpace{N, 1, 1, FT, LA, N, N, 1}
end
function DiscretizedTransferFunction(; kw...)
    continuous = TransferFunction(; kw...)
    DiscretizedTransferFunction(continuous.num, continuous.den, DiscretizedStateSpace(continuous.realization))
end
held(c::DiscretizedTransferFunction) = held(c.realization)
realization(c::DiscretizedTransferFunction, Δt) = realization(c.realization, Δt)

# --- the step (§2.3, §10.4, D-313) ----------------------------------------------

# Design: §2.3, §10.6, D-179, D-312, D-437, D-438.
# `L` is the `localized` keyword as a type parameter.
# Localized, the guard is the sign form `t - t_step`. Non-localized, it is the
# `Bool` `t ≥ t_step`. The policy is the type parameter `L` rather than a
# field because the build reads it off the guard's return type.
# The field `m` is written `fired` in the code. The value depends on neither
# state nor an input that follows the scalar. Boundary zero sets every prior to
# not-holding, which is why a `t_step` at or before `t₀` fires there.
"""
    Step(; t_step, before = 0.0, after = 1.0, localized::Bool = true) -> Step

A continuous [primitive](@ref g-primitive) that publishes one value before a
given time and another from then on.

Its one output, `y`, publishes `before` until `t_step` and `after` from then on.
The [library component](@ref g-library-component) has no inputs and no
continuous state. Its one mode, the field `m`, picks the value. One
[state event](@ref g-state-event), `fire`, sets it once `t` reaches `t_step`.

`before` and `after` broadcast to one shape and type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, so a scalar pairs with a vector and
integer values qualify. The output is [pinned](@ref g-walked) at `V`. It carries
zero partials under every [activation](@ref g-activation), as a
[`Constant`](@ref)'s does.

`localized` picks the detection policy.
[Localized](@ref g-localized), the step ends at the crossing and the jump lands
there. [Non-localized](@ref g-non-localized), the event fires at the end of the
step in which it was first observed. The jump then lands on the first
[boundary](@ref g-boundary) at or after `t_step`, never inside a step.

A `t_step` at or before `t₀` fires at [boundary zero](@ref g-boundary-zero), and
the output publishes `after` from the start.

# Keywords

- `t_step`: the time of the step, any time.
- `before`: the value before `t_step`.
- `after`: the value from `t_step` on.
- `localized`: `true` for a localized step, `false` for a non-localized one.
"""
struct Step{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    before::V
    after::V
    t_step::Float64
end
function Step(; t_step, before = 0.0, after = 1.0, localized::Bool = true)
    before, after = broadcast_keywords((; before, after))
    Step{typeof(before), localized}(before, after, t_step)
end
x_init(::Step) = nothing
m_init(::Step) = false                                           # fired  # COV_EXCL_LINE
y_types(::Step{V}) where {V} = Pinned{V}
y_state(c::Step, (; m)) = m ? c.after : c.before
step_guard(c::Step{V, true}, (; t)) where {V} = t - c.t_step     # sign form: localized
step_guard(c::Step{V, false}, (; t)) where {V} = t >= c.t_step   # Bool form: non-localized
step_handler(::Step, _) = (m = true,)
state_events(::Step) = (fire = StateEvent(step_guard, step_handler),)

# Design: §2.3, §10.4, §10.6, D-179, D-312, D-362, D-437, D-438.
# `L` is the `localized` keyword as a type parameter.
# The handler counts every breakpoint at or before `t` rather than adding one.
# Two breakpoints observed at one boundary, inside one non-localized step or at
# or before `t₀`, would otherwise strand the count: the first firing leaves
# the guard holding on the next breakpoint, so the next round sees no fresh edge
# and the prior is written holding.
# Localized, the guard is the sign form `t - times[passed + 1]`.
# Non-localized, it is the `Bool` `t ≥ times[passed + 1]`. The policy is the
# type parameter `L` rather than a field because the build reads it off the
# guard's return type.
# The field `m` is written `passed` in the code. Boundary zero sets every prior
# to not-holding, which is why the breakpoints at or before `t₀` are passed
# there.
"""
    Sequence(; times, values, localized::Bool = true) -> Sequence

A continuous [primitive](@ref g-primitive) that publishes a schedule of values,
switching at each of its breakpoints.

Its one output, `y`, publishes `values[1]` before `times[1]`, `values[k + 1]`
from `times[k]` until `times[k + 1]`, and the last value from the last
breakpoint on. The [library component](@ref g-library-component) has no inputs
and no continuous state, and is a [`Step`](@ref) at one breakpoint.

Its one mode, the field `m`, counts the breakpoints passed. One
[state event](@ref g-state-event), `advance`, fires when `t` reaches the next
breakpoint and sets the count to every breakpoint at or before `t`.

`values` broadcast to one shape and type, the parameter `V`, `Float64` or an
`SArray` of `Float64`, so a scalar pairs with a vector and integer values
qualify. The output is [pinned](@ref g-walked) at `V`, so it carries zero
partials under every [activation](@ref g-activation).

`localized` picks the detection policy.
[Localized](@ref g-localized), each breakpoint ends the step at its crossing, so
two breakpoints inside one step each land at their own time.
[Non-localized](@ref g-non-localized), each jump lands on the first
[boundary](@ref g-boundary) at or after its breakpoint, and breakpoints passed
inside one step advance together there.

The breakpoints at or before `t₀` are passed at
[boundary zero](@ref g-boundary-zero), and the output starts at the value that
follows them.

`times` that do not ascend strictly, or a count of `values` other than `N + 1`,
are refused as an `ArgumentError`.

# Keywords

- `times`: the `N` breakpoints, strictly ascending, any times.
- `values`: the `N + 1` values.
- `localized`: `true` for localized breakpoints, `false` for non-localized
  ones.
"""
struct Sequence{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    times::Vector{Float64}
    values::Vector{V}
end
# The schedule's length is data, so the fields are plain vectors: indexing
# allocates nothing, and a long schedule compiles no stage of its own.
function Sequence(; times, values, localized::Bool = true)
    N = length(times)
    length(values) == N + 1 ||
        throw(ArgumentError("a sequence over $N breakpoints takes $(N + 1) values, not $(length(values))"))
    all(k -> times[k] < times[k + 1], 1:N - 1) ||
        throw(ArgumentError("the sequence's `times` must ascend strictly"))
    shaped = broadcast_keywords(values)
    Sequence{eltype(shaped), localized}(collect(Float64, times), collect(shaped))
end
x_init(::Sequence) = nothing
m_init(::Sequence) = 0                                           # passed  # COV_EXCL_LINE
y_types(::Sequence{V}) where {V} = Pinned{V}
y_state(c::Sequence, (; m)) = c.values[m + 1]
advance_guard(c::Sequence{V, true}, (; t, m)) where {V} = m < length(c.times) ? t - c.times[m + 1] : -one(t)
advance_guard(c::Sequence{V, false}, (; t, m)) where {V} = m < length(c.times) && t >= c.times[m + 1]
advance_handler(c::Sequence, (; t)) = (m = searchsortedlast(c.times, t),)
state_events(::Sequence) = (advance = StateEvent(advance_guard, advance_handler),)

# --- the moded components (§10.4, §10.6, D-313) ---------------------------------

# The port type of a per-channel value of type `T` over `V`: one `T` per
# component. A saturation code is one `Int8` per component.
channel_type(::Type{V}, ::Type{T}) where {V <: Real, T} = T
channel_type(::Type{V}, ::Type{T}) where {V <: StaticArray, T} = similar_type(V, T)
saturation_type(::Type{V}) where {V} = channel_type(V, Int8)

# A hit guard reads the leading term of the motion against the limit: the first
# nonzero of `q - limit`, then its time derivatives.
first_nonzero(a, b) = a != 0 ? a : b
first_nonzero(a, b, c) = first_nonzero(a, first_nonzero(b, c))

# A limited integrator needs a range to move in, so equal limits are refused.
check_limits(lower, upper) =
    all(lower .< upper) || throw(ArgumentError("`lower` must be below `upper`, not $lower and $upper"))

# Design: §2.3, §10.4, §10.6, D-179, D-437, D-438.
# `limited_integrator_variants.md` gives the reasoning.
# The bare mode is read by the derivative. The hit guards read the sign of the
# position error to leading order, `x - limit` when it is nonzero, else `u`, the
# first terms of the error's expansion a moment ahead. A component freed on a
# limit therefore does not hold its hit predicate, and an outward input presents
# a fresh edge. Localized leave guards are sign forms gated by the mode;
# non-localized ones are the `Bool` predicates. A localized departure pays
# about 22 trial sweeps and a boundary. The policy is the type parameter `L`
# rather than a field because the build reads it off the guard's return type;
# `R` is the reset form. Boundary zero sets every prior to not-holding, which is
# why an out-of-limits `x0` is clamped there. `V` is the keywords' broadcast type.
# Each guard reads its one component and each handler writes it.
"""
    LimitedIntegrator(; lower, upper, x0 = zero(lower), localized::Bool = true, reset::Bool = false) -> LimitedIntegrator

A continuous [primitive](@ref g-primitive) that publishes the time integral of
its input, held between two limits.

The [library component](@ref g-library-component) integrates its input `u` into
one continuous state `x`, with `ẋ = u` while free and `ẋ = 0` while saturated.
It stops integrating at a limit rather than clamping its output. The output
`out` publishes `x` from [stage 1](@ref g-stage-function).

Four [state events](@ref g-state-event) move the mode, the field `m`, a signed
`Int8` code with the sign of the limit in force. The code is `-1` at `lower`,
`0` free and `+1` at `upper`.

- `hit_upper` and `hit_lower` fire when `x` reaches a limit. They are
  [localized](@ref g-localized). They write `x` to the limit exactly and
  saturate.
- `leave_upper` and `leave_lower` fire when `u` turns strictly back into the
  range, and they free the component. An input of exactly zero at a limit keeps
  it saturated.

An input that turns outward again after a leave, even within the same step,
stops the component on the limit.

The output `saturation` publishes the code from stage 1, so it has no
[feedthrough](@ref g-feedthrough). It serves an anti-windup consumer, such as a
controller that gates its integrator on the code. The code changes only when an
event fires, and so only on a declared [boundary](@ref g-boundary).

`localized` picks how the leave events fire. With `true`, a departure ends the
step at the input's zero crossing, at the cost of root-finding and a split step.
With `false`, the leave events are
[non-localized](@ref g-non-localized), and a departure costs neither. It fires
at the first boundary after `u` points back into the range, at the latest the
end of that step. `x` stays on the limit until then. It then carries an
offset of about `a h² / 2` at most, to leading order in `h`, with `a` the
input's slope at its zero crossing and `h` the step.

Over an `SArray`, the limits and the codes are componentwise, and `saturation`
publishes an `SArray` of `Int8` of the same shape. The integrator declares one
copy of each event per component, named `hit_upper_1` to `hit_upper_N`, then
`hit_lower_i`, `leave_upper_i` and `leave_lower_i`. Each copy acts on its own
component.

An `x0` outside the limits is clamped at [boundary zero](@ref g-boundary-zero),
and the initial mode agrees with the initial input.

`reset = true` adds the `Bool` input `reset`, so the inputs `u` and `reset` are
named. It also adds one `reset` event, however wide the component is. As on the
[`Integrator`](@ref), the event is non-localized on the flag, so it fires
once per rising edge. Its handler writes `x0`, clamped to the limits, and the
code that value earns. A reset onto a limit therefore lands saturated, and frees
at that boundary if `u` points back into the range. A reset inside lands free,
whatever the mode was.

`x0`, `lower` and `upper` broadcast to one shape and type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, so a scalar limit pairs with a vector and
integer values qualify. A `lower` not below `upper`, componentwise over an
`SArray`, is refused as an `ArgumentError`.

# Keywords

- `lower`: the lower limit, below `upper`.
- `upper`: the upper limit.
- `x0`: the initial value of `x`, and the value a reset writes.
- `localized`: `true` for localized leave events, `false` for non-localized
  ones.
- `reset`: `true` to add the input `reset` and its event.

See also [`LimitedDoubleIntegrator`](@ref), [`DiscreteLimitedIntegrator`](@ref),
[`Integrator`](@ref).
"""
struct LimitedIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, L, R} <: AbstractComponent
    x0::V
    lower::V
    upper::V
end
function LimitedIntegrator(; lower, upper, x0 = zero(lower), localized::Bool = true, reset::Bool = false)
    x0, lower, upper = broadcast_keywords((; x0, lower, upper))
    check_limits(lower, upper)
    LimitedIntegrator{typeof(x0), localized, reset}(x0, lower, upper)
end
x_init(c::LimitedIntegrator) = c.x0
m_init(c::LimitedIntegrator) = Int8.(zero(c.x0))    # the saturation: -1 lower, 0 free, +1 upper
u_types(::LimitedIntegrator{V, L, R}) where {V, L, R} = reset_ports(V, Val(R))
y_types(::LimitedIntegrator{V}) where {V} = (out = V, saturation = saturation_type(V))
y_state(::LimitedIntegrator, (; x, m)) = (out = x, saturation = m)
x_deriv(::LimitedIntegrator, (; u, m)) = (v = data_input(u); ifelse.(m .== 0, v, zero(v)))
# The hit guards are not gated by the free code on purpose. Gated, one on
# `x - limit` alone would read `0` the instant a leave handler frees the mode,
# present a fresh edge and saturate the component again. On the limit they read
# `u`. Reading `x - limit` alone, a component freed on the limit holds at `0`,
# so a return within one step shows no edge and it runs past the stop.
hit_upper_guard(c::LimitedIntegrator, (; x, u)) = first_nonzero(x - c.upper, data_input(u))
hit_lower_guard(c::LimitedIntegrator, (; x, u)) = first_nonzero(c.lower - x, -data_input(u))
# The leave guards gate on strictly inward input. Gated on the mode alone, an
# input of exactly zero reads `-0.0`, which holds, and frees the mode with `x`
# on the limit. The gate `u < 0` reads a wired signal, so §10.4's argument
# that gates stay fixed through a localization does not cover it: σ jumps from
# `-1` to a small positive value at the input's zero crossing. The bracket still
# converges on that crossing, since only the sign drives it, but ITP falls back
# to about bisection's count, some 15 extra interior sweeps per leave.
leave_upper_guard(::LimitedIntegrator{V, true}, (; m, u)) where {V} =
    (v = data_input(u); m == 1 && v < 0 ? -v : -one(v))
leave_lower_guard(::LimitedIntegrator{V, true}, (; m, u)) where {V} =
    (v = data_input(u); m == -1 && v > 0 ? v : -one(v))
# The `Bool` forms are the same predicates, non-localized and strict by
# construction.
leave_upper_guard(::LimitedIntegrator{V, false}, (; m, u)) where {V} =
    m == 1 && data_input(u) < 0
leave_lower_guard(::LimitedIntegrator{V, false}, (; m, u)) where {V} =
    m == -1 && data_input(u) > 0
hit_upper_handler(c::LimitedIntegrator, _) = (x = c.upper, m = Int8(1))
hit_lower_handler(c::LimitedIntegrator, _) = (x = c.lower, m = Int8(-1))
leave_handler(::LimitedIntegrator, _) = (m = Int8(0),)
# The reset lands `x0` clamped, with the code it earns: a reset onto a limit
# whose hit guard already holds would otherwise leave `x` beyond it, free.
reset_handler(c::LimitedIntegrator, _) =
    (x = clamp.(c.x0, c.lower, c.upper), m = saturation_code.(c.x0, c.lower, c.upper))
state_events(c::LimitedIntegrator{V, L, false}) where {V, L} = limit_events(c)
state_events(c::LimitedIntegrator{V, L, true}) where {V, L} =
    (limit_events(c)..., reset = StateEvent(reset_guard, reset_handler))
limit_events(::LimitedIntegrator{V}) where {V <: Real} =
    (hit_upper = StateEvent(hit_upper_guard, hit_upper_handler),
     hit_lower = StateEvent(hit_lower_guard, hit_lower_handler),
     leave_upper = StateEvent(leave_upper_guard, leave_handler),
     leave_lower = StateEvent(leave_lower_guard, leave_handler))
# The events are per component, not reductions over the vector, so the scalar
# reasoning holds component by component. A reduced hit guard holds for good
# once one component sits clamped on its limit, so a second arrival makes no
# edge, and gating it by the mode brings back the re-saturation above.
function limit_events(::LimitedIntegrator{V, L}) where {V <: StaticArray, L}
    N = length(V)
    hit_upper = ntuple(N) do i
        StateEvent((c, (; x, u)) -> first_nonzero(x[i] - c.upper[i], data_input(u)[i]),
                   (c, (; x, m)) -> (x = Base.setindex(x, c.upper[i], i),
                                     m = Base.setindex(m, Int8(1), i)))
    end
    hit_lower = ntuple(N) do i
        StateEvent((c, (; x, u)) -> first_nonzero(c.lower[i] - x[i], -data_input(u)[i]),
                   (c, (; x, m)) -> (x = Base.setindex(x, c.lower[i], i),
                                     m = Base.setindex(m, Int8(-1), i)))
    end
    leave_upper = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> (v = data_input(u)[i]; m[i] == 1 && v < 0 ? -v : -one(v))) :
                    ((c, (; m, u)) -> m[i] == 1 && data_input(u)[i] < 0)
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    leave_lower = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> (v = data_input(u)[i]; m[i] == -1 && v > 0 ? v : -one(v))) :
                    ((c, (; m, u)) -> m[i] == -1 && data_input(u)[i] > 0)
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    names = (ntuple(i -> Symbol(:hit_upper_, i), N)..., ntuple(i -> Symbol(:hit_lower_, i), N)...,
             ntuple(i -> Symbol(:leave_upper_, i), N)..., ntuple(i -> Symbol(:leave_lower_, i), N)...)
    NamedTuple{names}((hit_upper..., hit_lower..., leave_upper..., leave_lower...))
end

# Design: §2.3, §10.4, §10.6, D-179, D-437, D-438.
# `limited_integrator_variants.md` gives the reasoning, which carries over
# from the single integrator.
# The bare mode is read by the derivative. The hit guards read the sign of the
# position error to leading order, `q - limit` when it is nonzero, else `v`, else
# `u`, the first terms of the error's expansion a moment ahead. A component
# freed on a limit therefore does not hold its hit predicate, and an outward
# input presents a fresh edge. Localized leave guards are sign forms gated by
# the mode; non-localized ones are the `Bool` predicates. The policy is the type
# parameter `L` rather than a field because the build reads it off the guard's
# return type. Boundary zero sets every prior to not-holding, which is why an
# out-of-limits `q0` is clamped there. `V` is the keywords' broadcast type.
# Each guard reads its one component, each hit handler writes its one component
# of `q`, `v` and the code, and each leave handler its one code.
"""
    LimitedDoubleIntegrator(; lower, upper, q0 = zero(lower), v0 = zero(lower), localized::Bool = true) -> LimitedDoubleIntegrator

A continuous [primitive](@ref g-primitive) that publishes the double time
integral of its input, its position held between two limits.

The [library component](@ref g-library-component) is a mechanical stop. It holds
a named continuous state of two leaves, the position `q` and the velocity `v`.
Its one input `u` is the acceleration, with `q̇ = v` and `v̇ = u` while free and
both zero while saturated. The outputs `out` and `velocity` publish `q` and `v`
from [stage 1](@ref g-stage-function).

Four [state events](@ref g-state-event) move the mode, the field `m`, a signed
`Int8` code with the sign of the limit in force. The code is `-1` at `lower`,
`0` free and `+1` at `upper`.

- `hit_upper` and `hit_lower` fire when `q` reaches a limit. They are
  [localized](@ref g-localized). They write `q` to the limit exactly, zero `v`
  and saturate, so the stop absorbs the impact.
- `leave_upper` and `leave_lower` fire when `u` turns strictly back into the
  range, and they free the component from rest. An input of exactly zero at a
  limit keeps it saturated.

A component that reaches a limit while `u` already points back into the range
saturates and frees at the same [boundary](@ref g-boundary), so it leaves the
limit from rest. An input that turns outward again after a leave, even within
the same step, stops the component on the limit.

The output `saturation` publishes the code from stage 1, so it has no
[feedthrough](@ref g-feedthrough). It serves an anti-windup consumer. The code
changes only when an event fires, and so only on a declared boundary.

`localized` picks how the leave events fire. With `true`, a departure ends the
step at the input's zero crossing, at the cost of root-finding and a split step.
With `false`, the leave events are
[non-localized](@ref g-non-localized), and a departure costs neither. It fires
at the first boundary after `u` points back into the range, at the latest the
end of that step. `q` and `v` stay on the limit until then. From then on `v`
carries an offset of about `a h² / 2` at most, to leading order in `h`, with `a`
the input's slope at its zero crossing and `h` the step. `q` carries an offset
that grows by as much per unit time. The next limit removes both.

Over an `SArray`, the limits, the leaves and the codes are componentwise,
`velocity` publishes an `SArray` of the same shape and `saturation` one of
`Int8`. The integrator declares one copy of each event per component, named
`hit_upper_1` to `hit_upper_N`, then `hit_lower_i`, `leave_upper_i` and
`leave_lower_i`. Each copy acts on its own component.

A `q0` outside the limits is clamped at [boundary zero](@ref g-boundary-zero)
with `v` zeroed. A `q0` on a limit with `v0` pointing back into the range starts
free and keeps `v0`. At rest there, the initial mode agrees with the initial
input.

`q0`, `v0`, `lower` and `upper` broadcast to one shape and type, the parameter
`V`, `Float64` or an `SArray` of `Float64`, so a scalar limit pairs with a
vector and integer values qualify. A `lower` not below `upper`, componentwise
over an `SArray`, is refused as an `ArgumentError`.

# Keywords

- `lower`: the lower limit on `q`, below `upper`.
- `upper`: the upper limit on `q`.
- `q0`: the initial value of `q`.
- `v0`: the initial value of `v`.
- `localized`: `true` for localized leave events, `false` for non-localized
  ones.

See also [`LimitedIntegrator`](@ref), [`Integrator`](@ref).
"""
struct LimitedDoubleIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    q0::V
    v0::V
    lower::V
    upper::V
end
function LimitedDoubleIntegrator(; lower, upper, q0 = zero(lower), v0 = zero(lower), localized::Bool = true)
    q0, v0, lower, upper = broadcast_keywords((; q0, v0, lower, upper))
    check_limits(lower, upper)
    LimitedDoubleIntegrator{typeof(q0), localized}(q0, v0, lower, upper)
end
x_init(c::LimitedDoubleIntegrator) = (q = c.q0, v = c.v0)
m_init(c::LimitedDoubleIntegrator) = Int8.(zero(c.q0))    # the saturation: -1 lower, 0 free, +1 upper
u_types(::LimitedDoubleIntegrator{V}) where {V} = V
y_types(::LimitedDoubleIntegrator{V}) where {V} = (out = V, velocity = V, saturation = saturation_type(V))
y_state(::LimitedDoubleIntegrator, (; x, m)) = (out = x.q, velocity = x.v, saturation = m)
# Saturated, `v` is already zero, so the mode on `q̇` shows only in the Jacobian.
function x_deriv(::LimitedDoubleIntegrator, (; x, u, m))
    free = m .== 0
    (q = ifelse.(free, x.v, zero(x.v)), v = ifelse.(free, u, zero(u)))
end
# The guards are `LimitedIntegrator`'s on `q`, ungated, and on `u`, strict, for
# its reasons. The hit handlers zero `v`: the stop is inelastic.
# On the limit a hit guard also reads `v` before `u`. Reading `u` at rest alone, a
# slow departure whose `q` rounds back onto the limit holds at `0` with `v` nonzero,
# and the hit re-fires each step, erasing `v`.
hit_upper_guard(c::LimitedDoubleIntegrator, (; x, u)) = first_nonzero(x.q - c.upper, x.v, u)
hit_lower_guard(c::LimitedDoubleIntegrator, (; x, u)) = first_nonzero(c.lower - x.q, -x.v, -u)
leave_upper_guard(::LimitedDoubleIntegrator{V, true}, (; m, u)) where {V} =
    m == 1 && u < 0 ? -u : -one(u)
leave_lower_guard(::LimitedDoubleIntegrator{V, true}, (; m, u)) where {V} =
    m == -1 && u > 0 ? u : -one(u)
leave_upper_guard(::LimitedDoubleIntegrator{V, false}, (; m, u)) where {V} =
    m == 1 && u < 0
leave_lower_guard(::LimitedDoubleIntegrator{V, false}, (; m, u)) where {V} =
    m == -1 && u > 0
hit_upper_handler(c::LimitedDoubleIntegrator, _) = (x = (q = c.upper, v = zero(c.upper)), m = Int8(1))
hit_lower_handler(c::LimitedDoubleIntegrator, _) = (x = (q = c.lower, v = zero(c.lower)), m = Int8(-1))
leave_handler(::LimitedDoubleIntegrator, _) = (m = Int8(0),)
state_events(c::LimitedDoubleIntegrator) = limit_events(c)
limit_events(::LimitedDoubleIntegrator{V}) where {V <: Real} =
    (hit_upper = StateEvent(hit_upper_guard, hit_upper_handler),
     hit_lower = StateEvent(hit_lower_guard, hit_lower_handler),
     leave_upper = StateEvent(leave_upper_guard, leave_handler),
     leave_lower = StateEvent(leave_lower_guard, leave_handler))
# Per component, as `LimitedIntegrator`'s, for the same reasons.
function limit_events(::LimitedDoubleIntegrator{V, L}) where {V <: StaticArray, L}
    N = length(V)
    hit_upper = ntuple(N) do i
        StateEvent((c, (; x, u)) -> first_nonzero(x.q[i] - c.upper[i], x.v[i], u[i]),
                   (c, (; x, m)) -> (x = (q = Base.setindex(x.q, c.upper[i], i),
                                          v = Base.setindex(x.v, zero(eltype(V)), i)),
                                     m = Base.setindex(m, Int8(1), i)))
    end
    hit_lower = ntuple(N) do i
        StateEvent((c, (; x, u)) -> first_nonzero(c.lower[i] - x.q[i], -x.v[i], -u[i]),
                   (c, (; x, m)) -> (x = (q = Base.setindex(x.q, c.lower[i], i),
                                          v = Base.setindex(x.v, zero(eltype(V)), i)),
                                     m = Base.setindex(m, Int8(-1), i)))
    end
    leave_upper = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> m[i] == 1 && u[i] < 0 ? -u[i] : -one(u[i])) :
                    ((c, (; m, u)) -> m[i] == 1 && u[i] < 0)
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    leave_lower = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> m[i] == -1 && u[i] > 0 ? u[i] : -one(u[i])) :
                    ((c, (; m, u)) -> m[i] == -1 && u[i] > 0)
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    names = (ntuple(i -> Symbol(:hit_upper_, i), N)..., ntuple(i -> Symbol(:hit_lower_, i), N)...,
             ntuple(i -> Symbol(:leave_upper_, i), N)..., ntuple(i -> Symbol(:leave_lower_, i), N)...)
    NamedTuple{names}((hit_upper..., hit_lower..., leave_upper..., leave_lower...))
end

# Design: §5.3, §10.4, §10.6, D-312, D-437, D-438.
# Both guards are sign forms gated by the mode, which makes both events
# localized. The component is the library's reference mode-switching primitive.
# The field `m` is written `state` in the code. The fall is strict, since at
# `lower == upper` an input on the threshold would otherwise switch back and
# forth until the firing budget runs out. `y` depends on the mode and the
# instance alone, which is why it carries zero partials. Each guard reads its
# one component and each handler writes it. Boundary zero sets every prior to
# not-holding, which is why an input already at or above `upper` at `t₀` turns
# the relay on there.
"""
    Relay(; lower, upper, off = zero(lower), on = one.(lower)) -> Relay

A continuous [primitive](@ref g-primitive) that publishes one of two values,
switched by its input with hysteresis.

Its input is `u` and its output `y`. The output publishes `off` or `on` by the
mode, the field `m`, from [stage 1](@ref g-stage-function). The mode is an
`Int8` code, `0` off and `1` on.

Two [state events](@ref g-state-event) move the mode. `switch_on` fires when `u`
rises to `upper` while off, and `switch_off` when `u` falls strictly below
`lower` while on. At `lower == upper` an input exactly on the threshold therefore
reads on. Both are [localized](@ref g-localized).

`y` reads no input, so the [library component](@ref g-library-component) has no
[feedthrough](@ref g-feedthrough). A relay closing a feedback loop therefore
makes no [algebraic loop](@ref g-algebraic-loop).

The four values and both [ports](@ref g-port) share one type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, the four keywords' broadcast to one
shape, so a scalar pairs with a vector and integer values qualify. `y` is
[pinned](@ref g-walked) at `V`. It carries zero partials under every
[activation](@ref g-activation).

Over an `SArray`, the thresholds, the values and the codes are componentwise.
The relay declares `N` copies of the two events, one per component, named
`switch_on_1` to `switch_on_N`, then `switch_off_i`. Each copy acts on its own
component.

The relay starts off. An input already at or above `upper` at `t₀` turns the
relay on at [boundary zero](@ref g-boundary-zero), and an input between the
thresholds leaves it off, which is the hysteresis itself.

A `lower` above `upper` is refused as an `ArgumentError`.

# Keywords

- `lower`: the threshold `u` falls below for the relay to switch off, at most
  `upper`.
- `upper`: the threshold `u` rises to for the relay to switch on.
- `off`: the value `y` publishes while off.
- `on`: the value `y` publishes while on.
"""
struct Relay{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    lower::V      # switch off when `u` falls below it
    upper::V      # switch on when `u` rises to it
    off::V        # `y` while off
    on::V         # `y` while on
end
function Relay(; lower, upper, off = zero(lower), on = one.(lower))
    all(lower .<= upper) || throw(ArgumentError("the relay's `lower` must not exceed its `upper`"))
    lower, upper, off, on = broadcast_keywords((; lower, upper, off, on))
    Relay{typeof(lower)}(lower, upper, off, on)
end
x_init(::Relay) = nothing
m_init(c::Relay) = Int8.(zero(c.lower))    # the state: 0 off, 1 on
u_types(::Relay{V}) where {V} = V
y_types(::Relay{V}) where {V} = Pinned{V}
y_state(c::Relay, (; m)) = ifelse.(m .== 1, c.on, c.off)
switch_on_guard(c::Relay, (; m, u)) = m == 0 ? u - c.upper : -one(u)
switch_off_guard(c::Relay, (; m, u)) = m == 1 ? prevfloat(c.lower) - u : -one(u)    # `u < lower`, as the comparator's
switch_on_handler(::Relay, _) = (m = Int8(1),)
switch_off_handler(::Relay, _) = (m = Int8(0),)
state_events(::Relay{V}) where {V <: Real} =
    (switch_on = StateEvent(switch_on_guard, switch_on_handler),
     switch_off = StateEvent(switch_off_guard, switch_off_handler))
function state_events(::Relay{V}) where {V <: StaticArray}
    N = length(V)
    switch_on = ntuple(N) do i
        StateEvent((c, (; m, u)) -> m[i] == 0 ? u[i] - c.upper[i] : -one(u[i]),
                   (c, (; m)) -> (m = Base.setindex(m, Int8(1), i),))
    end
    switch_off = ntuple(N) do i
        StateEvent((c, (; m, u)) -> m[i] == 1 ? prevfloat(c.lower[i]) - u[i] : -one(u[i]),
                   (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    names = (ntuple(i -> Symbol(:switch_on_, i), N)..., ntuple(i -> Symbol(:switch_off_, i), N)...)
    NamedTuple{names}((switch_on..., switch_off...))
end

# Design: §2.3, §3.1, §10.4, §10.6, D-179, D-312, D-437, D-438.
# `L` is the `localized` keyword as a type parameter.
# Localized, the guards are sign forms gated by the mode. Non-localized,
# they are the `Bool` predicates. The policy is the type parameter `L` rather
# than a field because the build reads it off the guard's return type.
# The field `m` is written `state` in the code. Each guard reads its one
# component and each handler writes it. Boundary zero sets every prior to
# not-holding, which is why an input already at or above `upper` at `t₀`
# switches the component on there.
"""
    Comparator(; threshold = nothing, lower = nothing, upper = nothing,
               localized::Bool = true) -> Comparator

A continuous [primitive](@ref g-primitive) that publishes whether its input has
risen past a threshold, with optional hysteresis.

Its input is `u`, and its one output, `y`, is a `Bool` published from
[stage 1](@ref g-stage-function) by the mode, the field `m`. The mode is an
`Int8` code, `0` below and `1` above. Two [state events](@ref g-state-event)
move it. `switch_on` fires when `u` rises to `upper` while below, and
`switch_off` when `u` falls strictly below `lower` while above. At
`lower == upper` the [library component](@ref g-library-component) is a plain
threshold and publishes `u ≥ threshold`. Between them it holds its last value,
which is the hysteresis.

The output is [pinned](@ref g-walked) at `Bool`, and it changes only when an
event fires, so only on a [boundary](@ref g-boundary). It is the declared way to
feed a [`Switch`](@ref)'s `select` from a continuous quantity, and the switch's
jump then lands where the comparator's event lands. `y` reads no input, so the
component has no [feedthrough](@ref g-feedthrough).

`localized` picks the detection policy.
[Localized](@ref g-localized), each switch ends the step at the crossing.
[Non-localized](@ref g-non-localized), each switch lands on the first
boundary that observes it.

Over an `SArray`, the thresholds and the codes are componentwise, and `y` is an
`SArray` of `Bool` of the same shape. The comparator declares `N` copies of the
two events, one per component, named `switch_on_1` to `switch_on_N`, then
`switch_off_i`. Each copy acts on its own component.

The component starts below. An input already at or above `upper` at `t₀`
switches the component on at [boundary zero](@ref g-boundary-zero).

A plain comparator takes `threshold` alone. Hysteresis takes `lower` and `upper`
together and without `threshold`. Any other combination of the three keywords,
or a `lower` above `upper`, is refused as an `ArgumentError`.

`lower` and `upper` broadcast to one shape and type, the parameter `V`, which
the input `u` shares, `Float64` or an `SArray` of `Float64`, so a scalar pairs
with a vector and integer values qualify.

# Keywords

- `threshold`: the threshold of a plain comparator, which sets both `lower` and
  `upper`.
- `lower`: the threshold `u` falls below for the output to turn `false`, at most
  `upper`, componentwise over an `SArray`.
- `upper`: the threshold `u` rises to for the output to turn `true`.
- `localized`: `true` for localized switches, `false` for non-localized
  ones.

See also [`Relay`](@ref), [`Switch`](@ref).
"""
struct Comparator{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    lower::V      # turn `false` when `u` falls below it
    upper::V      # turn `true` when `u` rises to it
end
function Comparator(; threshold = nothing, lower = nothing, upper = nothing, localized::Bool = true)
    if threshold !== nothing && lower === nothing && upper === nothing
        lower = upper = threshold
    elseif threshold !== nothing || lower === nothing || upper === nothing
        throw(ArgumentError("a comparator takes `threshold` alone, or `lower` and `upper` together"))
    end
    lower, upper = broadcast_keywords((; lower, upper))
    all(lower .<= upper) || throw(ArgumentError("the comparator's `lower` must not exceed its `upper`"))
    Comparator{typeof(lower), localized}(lower, upper)
end
x_init(::Comparator) = nothing
m_init(c::Comparator) = Int8.(zero(c.lower))    # the state: 0 below, 1 above
u_types(::Comparator{V}) where {V} = V
y_types(::Comparator{V}) where {V} = Pinned{channel_type(V, Bool)}
y_state(::Comparator, (; m)) = m .== 1
# The fall is strict. At `lower == upper` both non-strict predicates hold at an
# input exactly on the threshold, and each switch would re-enable the other
# until the firing budget runs out. `prevfloat(lower) - u ≥ 0` is `u < lower`
# in sign form, continuous in `u`, so the bracket converges as on any crossing.
switch_on_guard(c::Comparator{V, true}, (; m, u)) where {V} = m == 0 ? u - c.upper : -one(u)
switch_off_guard(c::Comparator{V, true}, (; m, u)) where {V} = m == 1 ? prevfloat(c.lower) - u : -one(u)
switch_on_guard(c::Comparator{V, false}, (; m, u)) where {V} = m == 0 && u >= c.upper
switch_off_guard(c::Comparator{V, false}, (; m, u)) where {V} = m == 1 && u < c.lower
switch_on_handler(::Comparator, _) = (m = Int8(1),)
switch_off_handler(::Comparator, _) = (m = Int8(0),)
state_events(::Comparator{V}) where {V <: Real} =
    (switch_on = StateEvent(switch_on_guard, switch_on_handler),
     switch_off = StateEvent(switch_off_guard, switch_off_handler))
function state_events(::Comparator{V, L}) where {V <: StaticArray, L}
    N = length(V)
    switch_on = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> m[i] == 0 ? u[i] - c.upper[i] : -one(u[i])) :
                    ((c, (; m, u)) -> m[i] == 0 && u[i] >= c.upper[i])
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(1), i),))
    end
    switch_off = ntuple(N) do i
        guard = L ? ((c, (; m, u)) -> m[i] == 1 ? prevfloat(c.lower[i]) - u[i] : -one(u[i])) :
                    ((c, (; m, u)) -> m[i] == 1 && u[i] < c.lower[i])
        StateEvent(guard, (c, (; m)) -> (m = Base.setindex(m, Int8(0), i),))
    end
    names = (ntuple(i -> Symbol(:switch_on_, i), N)..., ntuple(i -> Symbol(:switch_off_, i), N)...)
    NamedTuple{names}((switch_on..., switch_off...))
end

# --- the controller (§13.7, §5.4, D-313) ----------------------------------------

"""
    AsPort() -> AsPort

The marker that makes a controller's parameter an input [port](@ref g-port) of
the [library component](@ref g-library-component) in place of a field.

A controller keyword takes it as its value, as in
`PID(Kp = AsPort(), Ki = 0.5)`. The port is named for the parameter and typed as
the field would be. It takes no part in the keywords' shape or sizes.

See also [`PID`](@ref), [`DiscretePID`](@ref), [`LQRTracker`](@ref),
[`DiscreteLQRTracker`](@ref).
"""
struct AsPort end

# The PID's parameters, in the order `Fixed` and `parameters` lay them out.
const PID_PARAMETERS = (:Kp, :Ki, :Kd, :τd, :Tt, :u_min, :u_max, :b, :c)
# Those only the integral law reads, whose ports are `NoFeedthrough`, and the
# rest, which `y_feedthrough` fetches.
const PID_INTEGRAL_PARAMETERS = (:Ki, :Tt)
const PID_DIRECT_PARAMETERS = filter(∉(PID_INTEGRAL_PARAMETERS), PID_PARAMETERS)

# Design: The parent carries what reads the axes alone. That is the axis ports,
# the gate on the integrator's input and the correction's reference. Each family
# carries its data ports, its parameters and its controllers' stages.
"""
    AbstractAntiWindupController{Hold, Track}

The abstract parent of the controller
[library components](@ref g-library-component), which carries their two
anti-windup axes.

`AbstractAntiWindupController` subtypes `AbstractComponent`, and the two
controller families, [`AbstractPID`](@ref) and [`AbstractLQRTracker`](@ref),
subtype it.

Its two parameters are the anti-windup axes, each adding inputs at the
controller's output shape. `Hold` adds the code `saturation` and the flag
`engaged`. `Track` adds the reference `v`.

Each controller's law moves its integral term through two slots. `ε` is its
integrator's input `e` as the axes pass it, and `ref` is the correction's
reference. This table fills them channel by channel, by the channel's case.

| case           | `ε`       | `ref`, `Track = false` | `ref`, `Track = true` |
|:-------------- |:--------- |:---------------------- |:--------------------- |
| `Hold = false` | `e`       | `u`                    | `v`                   |
| free           | `e`       | `u`                    | `u`                   |
| limited        | `gate(e)` | `u`                    | `v`                   |
| not engaged    | `0`       | `u`                    | `v`                   |

A channel is free with a zero code while engaged, limited with a nonzero code
while engaged, and not engaged while its `engaged` is false, which takes
precedence over the code. `gate(e) = saturation == sign(e) ? 0 : e`.
"""
abstract type AbstractAntiWindupController{Hold, Track} <: AbstractComponent end

# The axis ports in the order `saturation`, `engaged`, `v`, at the code's type,
# the flag's and the tracking input's. Only the integral law reads them, so each
# is `NoFeedthrough`.
axis_ports(::AbstractAntiWindupController{Hold, Track}, code_type, flag_type, value_type) where {Hold, Track} =
    merge(Hold ? (saturation = NoFeedthrough{code_type}, engaged = NoFeedthrough{flag_type}) : (;),
          Track ? (v = NoFeedthrough{value_type},) : (;))
# The gate tests the sign, not `saturation != 0`: integration resumes once the
# error points back into the range, while the path still reports saturation.
# The `.!= 0` in front leaves a free channel's zero error ungated, so the
# derivative at an equilibrium does not depend on how `sign` orders a
# zero-valued `Dual`. Not engaged, the error is gated off whatever the code. A
# broadcast `ifelse` selects per channel, over a scalar flag or a vector one.
gated_error(::AbstractAntiWindupController{false}, e, u) = e
gated_error(::AbstractAntiWindupController{true}, e, u) =
    ifelse.(u.engaged .&& .!(u.saturation .!= 0 .&& u.saturation .== sign.(e)), e, zero(e))
# With a hold, `v` is the reference only while the channel is not free. Tracking
# is what to converge to while the path cannot follow or another controller
# flies the plant; on a free path it would only couple the integrator to the
# transients downstream.
correction_reference(::AbstractAntiWindupController{Hold, false}, u, y) where {Hold} = y.u
correction_reference(::AbstractAntiWindupController{false, true}, u, y) = u.v
correction_reference(::AbstractAntiWindupController{true, true}, u, y) =
    ifelse.(u.engaged .&& u.saturation .== 0, y.u, u.v)

# Design: The parameter order is the roster `PID_PARAMETERS`.
# The parent carries what the PIDs' law shares past the gate and the
# reference. That is the ports picked by the axes and by the scheduled
# parameters, the outputs and the parameters' fetch. Each PID carries its
# field `fixed`, its store and its stages.
"""
    AbstractPID{V, Hold, Track, Fixed}

The abstract parent of the two PID
[library components](@ref g-library-component), which carries their shared
[ports](@ref g-port), outputs and parameters.

The two controllers are [`PID`](@ref) on the continuous [tier](@ref g-tier) and
[`DiscretePID`](@ref) on the discrete one. `AbstractPID` is an
[`AbstractAntiWindupController`](@ref) over the two anti-windup axes.

`V` is the type of the parameters and the signals, `Float64` or an `SArray` of
`Float64`. `Fixed` is the `NamedTuple` type of the parameters given as values,
in the order `Kp`, `Ki`, `Kd`, `τd`, `Tt`, `u_min`, `u_max`, `b`, `c`.
"""
abstract type AbstractPID{V, Hold, Track, Fixed} <: AbstractAntiWindupController{Hold, Track}
end

# The methods both PIDs share live here: `data_ports`, `u_types`, `y_types`
# and the parameters' fetch. `DiscretePID` adds its code to `y_types`.
data_ports(c::AbstractPID{V}) where {V} =
    merge((r = V, y = V), axis_ports(c, saturation_type(V), channel_type(V, Bool), V))
function u_types(c::AbstractPID{V, Hold, Track, Fixed}) where {V, Hold, Track, Fixed}
    scheduled = filter(∉(fieldnames(Fixed)), PID_PARAMETERS)
    merge(data_ports(c), NamedTuple{scheduled}(map(name -> name in PID_INTEGRAL_PARAMETERS ?
                                                           NoFeedthrough{V} : V, scheduled)))
end
y_types(::AbstractPID{V}) where {V} = (u = V, u_raw = V)
# The nine parameters in roster order, each from the field or from its port,
# and the direct law's alone for `y_feedthrough`, whose bundle lacks the
# integral law's ports. No port name is a parameter name, so the whole input
# bundle merges. The roster is a constant in each body, never an argument, so
# the selection stays static.
parameters(c::AbstractPID, u) = NamedTuple{PID_PARAMETERS}(merge(c.fixed, u))
direct_parameters(c::AbstractPID, u) = NamedTuple{PID_DIRECT_PARAMETERS}(merge(c.fixed, u))

# The type of the PID's shape, the keywords given as values broadcast to one;
# `AsPort()` keywords take no part.
function shape_type(given)
    fixed_names = filter(name -> given[name] !== AsPort(), keys(given))
    typeof(shape_zero(given[fixed_names]))
end

# The keywords given as values, each broadcast against the zero of its type in
# `types` and made one, in roster order; `AsPort()` keywords are left out. Every
# PID parameter's type is the shape's, and the tracker's follow its sizes.
function fixed_parameters(given::NamedTuple{names}, types::NamedTuple{names}) where {names}
    fixed_names = filter(name -> given[name] !== AsPort(), names)
    NamedTuple{fixed_names}(map(name -> types[name](given[name] .+ zero(types[name])), fixed_names))
end

# A time constant given as a value is positive in every channel, or, where the
# tier makes zero a legal limit, not negative; `Inf` passes either. One given as
# `AsPort()` is the model's to keep so. A zero `τ`, `τd` or `Tt` divides the
# continuous law by zero at the first step, and a negative one diverges silently.
function check_time_constant(name, value; zero_legal::Bool = false)
    value === AsPort() || all(zero_legal ? value .>= 0 : value .> 0) || throw(ArgumentError(
        "`$name` must be $(zero_legal ? "non-negative" : "positive") in every channel, not $value"))
    nothing
end

# Tracking follows `v` at rate `1/Tt`, so a `Tt` given infinite in any channel
# would follow nothing; a scheduled `Tt` is the model's to keep finite.
function check_tracking(tracking, Tt)
    tracking && Tt !== AsPort() && any(isinf, Tt) && throw(ArgumentError(
        "`tracking = true` follows `v` at rate `1/Tt`, which an infinite `Tt` switches off; " *
        "give `Tt` finite in every channel, or as `AsPort()`"))
    nothing
end

# A limit given as `AsPort()` is the model's to keep ordered. Equal limits fix
# the output, which `clamp` computes without trouble.
function check_output_limits(u_min, u_max)
    u_min === AsPort() || u_max === AsPort() || all(u_min .<= u_max) ||
        throw(ArgumentError("`u_min` must not exceed `u_max`, not $u_min and $u_max"))
    nothing
end

# Design: §5.4, §8.2.
# `pid_anti_windup.md` gives the reasoning, its section 4 the two axes and its
# section 11 standby.
# `hold` is the parameter `Hold` and `tracking` the parameter `Track`, two
# independent type parameters. The error gate is
# `gate(e) = saturation == sign(e) ? 0 : e`. The shape of the broadcast `V` is
# the sum of the keywords' `zero`s. The limits live inside the component: the
# variant without tracking needs them, and the integral-law inputs are
# `NoFeedthrough`, so a clamp of `u` wired to `v` closes no cycle.
"""
    PID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf,
          b = 1.0, c = 0.0, hold::Bool = false, tracking::Bool = false) -> PID

A continuous [primitive](@ref g-primitive) that runs a PID controller with
anti-windup.

The inputs are `r` and `y`, with the error `e = r - y`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]`:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / τd

The [library component](@ref g-library-component) holds two continuous states.
`u_int` is the integral term. `yf` is the weighted measurement `w = y - c r`
through a lag, `ẏf = (w - yf) / τd`. One law moves the integral term:

    u̇_int = Ki ε + (ref - u_raw) / Tt

Two independent keywords, `hold` and `tracking`, each adding inputs, fill the
slots `ε` and `ref` over the error `e` by the table of
[`AbstractAntiWindupController`](@ref).

`hold = true` adds two inputs. `saturation` is an `Int8` code such as a
[`LimitedIntegrator`](@ref) publishes for the path downstream. It gates the
error by sign. `engaged` is a `Bool` that reads true while the component is in
command. Not engaged, the error is gated to zero whatever the code. Without
tracking, a component not engaged freezes. `u_int` then holds while the own
clamp is free and back-calculates against it otherwise.

`tracking = true` adds the input `v`, a value the path delivered or the selected
command. It takes the place of the own `u` as the correction's reference. With
the hold, `v` is the reference only while the component is limited or not
engaged, and `u` while it is free. A component not in command therefore follows
the selected command at rate `1/Tt` and engages without a bump. It chases a
moving `v` with lag `Tt`, so a component out of command wants a short `Tt`.

The default `Tt = Inf` follows nothing. `tracking = true` with a `Tt` given as a
value and infinite in any channel is therefore refused as an `ArgumentError`.
Tracking needs `Tt` spelled, or given as `AsPort()`, which leaves it to the
component tree to keep finite.

A `u_min` above `u_max`, both given as values, is refused as an `ArgumentError`.
So is a `τd` or a `Tt` given as a value and not positive in every channel. The
default `Tt = Inf` passes.

`u_int` holds the integral term in output units, with `Ki` inside the integral,
so a change in `Ki` alters only future accumulation.

The setpoint weights `b` and `c` multiply `r` alone, and the integral's error
stays `e`. `b` acts in the proportional term and `c` in the derivative's
weighted measurement. Their defaults, `b = 1` and `c = 0`, put the derivative on
the measurement, so a step in `r` makes no kick. `c = 1` puts it on the error.

The defaults make the plain spelling a P controller, with `Ki = Kd = 0` and
infinite limits. They also set `Tt = Inf`, which switches the correction off.

The parameters, the inputs `r`, `y` and `v`, the outputs `u` and `u_raw` and
the states share one type, the parameter `V`, `Float64` or an `SArray` of
`Float64`, the broadcast of the nine keywords given as values. Over an `SArray`
the law is componentwise, and `saturation` is an `SArray` of `Int8` of `V`'s
shape and `engaged` one of `Bool`.

The nine keywords given as values broadcast to one `V`, so a scalar pairs with a
vector and integer values qualify. A vector PID with uniform gains spells at
least one keyword as a vector, `Kp = @SVector fill(2.0, 3)`.

Any of the nine parameters may be an input [port](@ref g-port) in place of a
field, spelled `Kp = AsPort()` with [`AsPort`](@ref). The port is named for the
parameter and typed `V`. It takes no part in the shape, so when every
value-carrying keyword is a port, `V` is `Float64`. Under a `Dual`
[activation](@ref g-activation), a parameter given as a port carries partials,
so a linearization sees the coupling through the port. A component tree that
wants it frozen at its plain `Float64` value routes the port through
[`Freeze`](@ref).

The inputs only the integral term reads, `saturation`, `engaged`, `v` and the
ports `Ki` and `Tt`, are declared [`NoFeedthrough`](@ref).
They make no [feedthrough](@ref g-feedthrough) edge, so `v` may be wired from a
memoryless function of the component's own `u`, such as a switch that selects
it. Every other input makes one. A port among `Kp`, `Kd`, `τd`, `u_min`,
`u_max`, `b` and `c` computed memorylessly from `u` is refused as an
`AlgebraicCycle`. One read from a state is fine.

# Keywords

- `Kp`: the proportional gain.
- `Ki`: the integral gain, inside the integral.
- `Kd`: the derivative gain.
- `τd`: the time constant of the derivative's lag, positive.
- `Tt`: the time constant of the correction, `Inf` to switch it off.
- `u_min`: the lower limit of `u`.
- `u_max`: the upper limit of `u`.
- `b`: the setpoint weight in the proportional term.
- `c`: the setpoint weight in the derivative's weighted measurement.
- `hold`: `true` to add the inputs `saturation` and `engaged`.
- `tracking`: `true` to add the input `v`.

See also [`DiscretePID`](@ref), [`AbstractPID`](@ref), [`LQRTracker`](@ref).
"""
struct PID{V <: Union{Float64, SArray{<:Tuple, Float64}}, Hold, Track, Fixed} <:
       AbstractPID{V, Hold, Track, Fixed}
    fixed::Fixed      # the parameters that are not ports, each a `V`, in roster order
end
function PID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf, b = 1.0, c = 0.0,
             hold::Bool = false, tracking::Bool = false)
    check_tracking(tracking, Tt)
    check_time_constant(:τd, τd)
    check_time_constant(:Tt, Tt)
    given = (; Kp, Ki, Kd, τd, Tt, u_min, u_max, b, c)
    V = shape_type(given)
    check_output_limits(u_min, u_max)
    fixed = fixed_parameters(given, map(_ -> V, given))
    PID{V, hold, tracking, typeof(fixed)}(fixed)
end

x_init(::PID{V}) where {V} = (u_int = zero(V), yf = zero(V))
function y_feedthrough(c::PID, (; x, u))
    p = direct_parameters(c, u)
    w = u.y - p.c .* u.r
    u_raw = p.Kp .* (p.b .* u.r - u.y) + x.u_int - p.Kd .* (w - x.yf) ./ p.τd
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function x_deriv(c::PID, (; x, u, y))
    p = parameters(c, u)
    (u_int = p.Ki .* gated_error(c, u.r - u.y, u) + (correction_reference(c, u, y) - y.u_raw) ./ p.Tt,
     yf    = (u.y - p.c .* u.r - x.yf) ./ p.τd)
end

# Design: §6.3, §8.7, §13.8.
# `pid_anti_windup.md`, sections 9 to 11, gives the reasoning.
# `PID` publishes no code, since a continuous one would need a mode and events.
# `hold` is the parameter `Hold` and `tracking` the parameter `Track`. The shape
# of the broadcast `V` is the sum of the keywords' `zero`s. `s_update` writes
# the code to the store from `u_raw` at the tick, and `y_state` publishes it
# from stage 1 at the next. The component never reads its own code, since its
# own windup is the correction's.
"""
    DiscretePID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf,
                  b = 1.0, c = 0.0, hold::Bool = false, tracking::Bool = false) -> DiscretePID

A discrete [primitive](@ref g-primitive) that runs a PID controller with
anti-windup.

The [library component](@ref g-library-component) takes the parameters,
defaults, [ports](@ref g-port) and law of [`PID`](@ref) to the discrete
[tier](@ref g-tier). Two [store](@ref g-store) fields stand in for its
continuous states. `u_int` is the integral term, and `yf` is the weighted
measurement `w = y - c r` through a lag. A third, `saturated`, holds its code.
`Δt` is the [component](@ref g-component)'s own period.

The inputs are `r` and `y`, with the error `e = r - y`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]`:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / (τd + Δt)

Each [tick](@ref g-tick) moves the lag by backward Euler,
`yf⁺ = yf + Δt (w - yf) / (τd + Δt)`. It moves the integral term by forward
Euler and the correction's exact step:

    u_int⁺ = u_int + Δt Ki ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)

The two anti-windup axes fill the slots `ε` and `ref` by the table of
[`AbstractAntiWindupController`](@ref).

`hold` adds the inputs `saturation` and `engaged`. A component not engaged
without tracking freezes. `tracking` adds the input `v`. With the hold, the
reference falls back to `u` while the component is free. All of this is as in
`PID`. The setpoint weights `b` and `c` multiply `r` alone, as in `PID`, and the
integral's error stays `e`.

`tracking = true` with a `Tt` given infinite in any channel is refused as an
`ArgumentError`, as in `PID`. So is a `u_min` above `u_max`, both given as
values, and so is a `τd` or a `Tt` given as a value and negative in any channel.
Either may be zero.

The parameters, the inputs `r`, `y` and `v`, the outputs `u` and `u_raw` and the
store fields `u_int` and `yf` share one type, the parameter `V`, `Float64` or an
`SArray` of `Float64`. Over an `SArray` the law is componentwise, as in `PID`.
The nine keywords given as values broadcast to one `V` by the rule of `PID`. A
scalar therefore pairs with a vector, and a uniform vector gain spells one
keyword as a vector, `Kp = @SVector fill(2.0, 3)`.

Any parameter may be an input port, spelled `Kp = AsPort()` with
[`AsPort`](@ref), typed `V` and outside the shape. Under a `Dual`
[activation](@ref g-activation) the discrete tier does not run and holds its
`Float64` values, so a linearization sees no coupling through the port and a
[`Freeze`](@ref) on it changes nothing.

The backward Euler lag is stable at every period, and `τd = 0` is legal. `yf` is
then the previous weighted measurement, and the D term the backward difference
`(w - yf) / Δt`.

`β` is the exact step of the correction's relaxation over one period, so every
`Tt` is stable. `Tt = Inf` switches the correction off. `Tt = 0` is legal and
brings `u_raw` to the reference plus the tick's integral step `Δt Ki ε` by the
next tick, the clamping scheme as the limit of tracking. Not engaged with
tracking, `Tt = 0` lands `u_raw` on the tick's `v` one tick later, exact for a
constant `v` while `r` and `y` hold.

A third output, `saturated`, publishes the `Int8` code of the component's own
clamp, an `SArray` of `Int8` of `V`'s shape over an array. The code is `1` with
`u_raw` at or above `u_max`, `-1` at or below `u_min` and `0` between. The
component stores the code from `u_raw` at the tick and publishes it from stage 1
at the next. It is therefore one tick stale, and flips only on a tick
[boundary](@ref g-boundary).

The code serves the hold of an outer controller in a cascade, wired to its input
`saturation`. The outer controller's integrator takes one extra step before the
hold engages. As a stage-1 port the code closes no cycle through the outer
controller's `u`.

The inputs only the integral term reads are declared
[`NoFeedthrough`](@ref), as in `PID`, so `v` may be wired
from a memoryless function of the component's own `u`. A port the direct law
reads, computed memorylessly from `u`, is refused as an `AlgebraicCycle`.

# Keywords

- `Kp`: the proportional gain.
- `Ki`: the integral gain, inside the integral.
- `Kd`: the derivative gain.
- `τd`: the time constant of the derivative's lag, `0` for the backward
  difference.
- `Tt`: the time constant of the correction, `Inf` to switch it off and `0` to
  correct within one tick.
- `u_min`: the lower limit of `u`.
- `u_max`: the upper limit of `u`.
- `b`: the setpoint weight in the proportional term.
- `c`: the setpoint weight in the derivative's weighted measurement.
- `hold`: `true` to add the inputs `saturation` and `engaged`.
- `tracking`: `true` to add the input `v`.

See also [`AbstractPID`](@ref), [`DiscreteLQRTracker`](@ref).
"""
struct DiscretePID{V <: Union{Float64, SArray{<:Tuple, Float64}}, Hold, Track, Fixed} <:
       AbstractPID{V, Hold, Track, Fixed}
    fixed::Fixed      # the parameters that are not ports, each a `V`, in roster order
end
function DiscretePID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf, b = 1.0, c = 0.0,
                     hold::Bool = false, tracking::Bool = false)
    check_tracking(tracking, Tt)
    check_time_constant(:τd, τd; zero_legal = true)
    check_time_constant(:Tt, Tt; zero_legal = true)
    given = (; Kp, Ki, Kd, τd, Tt, u_min, u_max, b, c)
    V = shape_type(given)
    check_output_limits(u_min, u_max)
    fixed = fixed_parameters(given, map(_ -> V, given))
    DiscretePID{V, hold, tracking, typeof(fixed)}(fixed)
end

s_init(::DiscretePID{V}) where {V} = (u_int = zero(V), yf = zero(V), saturated = zero(saturation_type(V)))
y_types(::DiscretePID{V}) where {V} = (u = V, u_raw = V, saturated = saturation_type(V))
y_state(::DiscretePID, (; s)) = (saturated = s.saturated,)
function y_feedthrough(c::DiscretePID, (; s, u, Δt))
    p = direct_parameters(c, u)
    deriv = (u.y - p.c .* u.r - s.yf) ./ (p.τd .+ Δt)
    u_raw = p.Kp .* (p.b .* u.r - u.y) + s.u_int - p.Kd .* deriv
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function s_update(c::DiscretePID, (; s, u, y, Δt))
    p = parameters(c, u)
    β = -expm1.(-Δt ./ p.Tt)
    (u_int = s.u_int + Δt .* p.Ki .* gated_error(c, u.r - u.y, u) + β .* (correction_reference(c, u, y) - y.u_raw),
     yf    = s.yf + Δt .* (u.y - p.c .* u.r - s.yf) ./ (p.τd .+ Δt),
     saturated = saturation_code.(y.u_raw, p.u_min, p.u_max))
end

# --- the LQR tracker (§13.7, §5.4, D-383) ---------------------------------------

# The tracker's parameters, in the order `Fixed` and `parameters` lay them out.
const LQR_PARAMETERS = (:K_fbk, :K_fwd, :K_int, :x_trim, :u_trim, :z_trim, :Tt, :u_min, :u_max)
# Those only the integral law reads, whose ports are `NoFeedthrough`, and the
# rest, which `y_feedthrough` fetches.
const LQR_INTEGRAL_PARAMETERS = (:K_int, :Tt)
const LQR_DIRECT_PARAMETERS = filter(∉(LQR_INTEGRAL_PARAMETERS), LQR_PARAMETERS)

# Design: The parameter order is the roster `LQR_PARAMETERS`.
# The parent carries what the trackers' law shares past the gate and the
# reference. That is the ports picked by the axes and by the scheduled
# parameters, the outputs and the parameters' fetch. Each tracker carries its
# field `fixed`, its store and its stages.
"""
    AbstractLQRTracker{NX, NU, NZ, Hold, Track, Fixed}

The abstract parent of the two LQR trackers, which carries their shared
[ports](@ref g-port), outputs and parameters.

The two trackers are [`LQRTracker`](@ref) on the continuous [tier](@ref g-tier)
and [`DiscreteLQRTracker`](@ref) on the discrete one. `AbstractLQRTracker` is an
[`AbstractAntiWindupController`](@ref) over the two anti-windup axes.

`NX`, `NU` and `NZ` are the sizes of the plant state, the control input and the
command variables. `Fixed` is the `NamedTuple` type of the parameters given as
values, in the order `K_fbk`, `K_fwd`, `K_int`, `x_trim`, `u_trim`, `z_trim`,
`Tt`, `u_min`, `u_max`.
"""
abstract type AbstractLQRTracker{NX, NU, NZ, Hold, Track, Fixed} <: AbstractAntiWindupController{Hold, Track} end

# The nine parameters' types at the sizes, in roster order, each matrix with its
# length.
parameter_types(NX, NU, NZ) =
    NamedTuple{LQR_PARAMETERS}((SMatrix{NU, NX, Float64, NU * NX}, SMatrix{NU, NZ, Float64, NU * NZ},
                                SMatrix{NU, NZ, Float64, NU * NZ},
                                SVector{NX, Float64}, SVector{NU, Float64}, SVector{NZ, Float64},
                                SVector{NU, Float64}, SVector{NU, Float64}, SVector{NU, Float64}))

# The methods both trackers share live here: `data_ports`, `u_types`,
# `y_types` and the parameters' fetch. `DiscreteLQRTracker` adds its code to
# `y_types`. Only the integral law reads `z`, so it is `NoFeedthrough`.
data_ports(c::AbstractLQRTracker{NX, NU, NZ}) where {NX, NU, NZ} =
    merge((x = SVector{NX, Float64}, z = NoFeedthrough{SVector{NZ, Float64}}, z_ref = SVector{NZ, Float64}),
          axis_ports(c, SVector{NU, Int8}, SVector{NU, Bool}, SVector{NU, Float64}))
function u_types(c::AbstractLQRTracker{NX, NU, NZ}) where {NX, NU, NZ}
    scheduled = filter(∉(keys(c.fixed)), LQR_PARAMETERS)
    types = parameter_types(NX, NU, NZ)
    merge(data_ports(c), NamedTuple{scheduled}(map(name -> name in LQR_INTEGRAL_PARAMETERS ?
                                                           NoFeedthrough{types[name]} : types[name],
                                                   scheduled)))
end
y_types(::AbstractLQRTracker{NX, NU}) where {NX, NU} = (u = SVector{NU, Float64}, u_raw = SVector{NU, Float64})
# The nine parameters in roster order, each from the field or from its port,
# and the direct law's alone for `y_feedthrough`, as for the PID.
parameters(c::AbstractLQRTracker, u) = NamedTuple{LQR_PARAMETERS}(merge(c.fixed, u))
direct_parameters(c::AbstractLQRTracker, u) = NamedTuple{LQR_DIRECT_PARAMETERS}(merge(c.fixed, u))

# The sizes the values given carry, read off `K_fbk` first, then `K_fwd`,
# `K_int` and the trims; a keyword given as `AsPort()` or left out carries none.
function tracker_sizes(type_name, given)
    function extent(name, axis)
        value = get(given, name, AsPort())
        value isa AbstractArray ? size(value, axis) : nothing
    end
    sizes = (NX = something(extent(:K_fbk, 2), extent(:x_trim, 1), Some(nothing)),
             NU = something(extent(:K_fbk, 1), extent(:K_fwd, 1), extent(:K_int, 1), extent(:u_trim, 1),
                            Some(nothing)),
             NZ = something(extent(:K_fwd, 2), extent(:K_int, 2), extent(:z_trim, 1), Some(nothing)))
    for size_name in keys(sizes)
        sizes[size_name] === nothing && throw(ArgumentError(
            "no keyword given as a value carries `$size_name`; " *
            "spell the sizes as `$type_name{NX, NU, NZ}(; …)`"))
    end
    Tuple(sizes)
end

# Each value given against its type at the sizes: a matrix or a vector of that
# size, or a real for the three per-channel parameters, as `static_system` checks.
function check_shapes(types, given)
    for name in LQR_PARAMETERS
        value, shape = given[name], size(types[name])
        value === AsPort() || value isa Real && name in (:Tt, :u_min, :u_max) ||
            value isa AbstractArray && size(value) == shape || throw(ArgumentError(
                "`$name` is $(value isa AbstractArray ? join(size(value), '×') : "a scalar") " *
                "where $(join(shape, '×')) is needed"))
    end
    nothing
end

# Design: D-438. `lqr_tracker.md` gives the derivation and the reasoning. The
# keyword order is the roster `LQR_PARAMETERS`. The sizeless method forwards
# `kw...`, so its line shows the sized method's keywords. The component
# publishes no saturation code because a continuous one would need a mode and
# events per channel for a consumer that does not exist.
# `hold` is the parameter `Hold` and `tracking` the parameter `Track`. The error
# gate is `gate(e) = saturation == sign(e) ? 0 : e`. The first form passes every
# keyword on to the second. The limits live inside the component, which the
# variant without tracking needs. The keyword list gives the nine parameters in
# roster order.
"""
    LQRTracker(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
               x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
               z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
               hold::Bool = false, tracking::Bool = false) -> LQRTracker
    LQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                           x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                           z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                           hold::Bool = false, tracking::Bool = false) -> LQRTracker{NX, NU, NZ}

A continuous [primitive](@ref g-primitive) that runs an LQR tracker about a trim
point, with anti-windup.

The inputs are `x`, the plant state, `z`, the command variables, and `z_ref`,
their reference. Two outputs come from [stage 2](@ref g-stage-function), `u_raw`
and `u`, its clamp to `[u_min, u_max]` per channel:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

The [library component](@ref g-library-component) holds one continuous state,
the field `x`, written `u_int` below. It is the integral term in output units,
one channel per control input. One law moves it:

    u̇_int = ε + (ref - u_raw) / Tt

The two anti-windup axes of [`PID`](@ref), each adding inputs, fill the slots
`ε` and `ref` over the integrator input `e = K_int (z_ref - z)`. They fill them
channel by channel, by the table of [`AbstractAntiWindupController`](@ref).

`hold = true` adds two inputs. `saturation`, a code per channel from the path
downstream, gates each channel whose code agrees with the sign of its integrator
input. `engaged`, a flag per channel that reads true in command, zeroes the
integrator input of a channel not engaged whatever its code. Without tracking, a
channel not engaged freezes, its own clamp's correction alone moving it.

`tracking = true` adds the input `v` as the correction's reference in place of
the own `u`. With the hold, `v` is the reference in a channel only while it is
limited or not engaged. A channel not engaged therefore converges to `v` at rate
`1/Tt` and engagement is bumpless. The own clamp is the correction's, and
`Tt = Inf` switches it off.

Tracking with a `Tt` given as a value and infinite in any channel is refused as
an `ArgumentError`, as for `PID`. A `u_min` above `u_max`, both given as values,
is refused as an `ArgumentError`, and so is a `Tt` given as a value and not
positive in every channel. The default `Tt = Inf` passes.

The [ports](@ref g-port) are each an `SVector` at every size. `x` is an
`SVector{NX, Float64}`, `z` and `z_ref` are `SVector{NZ, Float64}`, and `u`,
`u_raw` and `v` are `SVector{NU, Float64}`. `saturation` is an
`SVector{NU, Int8}` and `engaged` an `SVector{NU, Bool}`.

Any of the nine parameters may be an input port in place of a field, spelled
`K_fbk = AsPort()` with [`AsPort`](@ref) and typed as the field would be, an
`SMatrix{NU, NX, Float64, NU * NX}` for `K_fbk`. That is how a gain schedule
reaches the component. Under a `Dual` [activation](@ref g-activation), the port
carries partials. A component tree that wants it frozen at its plain `Float64`
value routes it through [`Freeze`](@ref).

The first form reads `NX`, `NU` and `NZ` off the values given, `K_fbk` first,
then `K_fwd`, `K_int` and the trims. The second, the explicit spelling, takes
the sizes and the same keywords. A matrix or a vector that does not fit the
sizes read is refused as an `ArgumentError`. A size no value carries, every
carrier a port or left at its default, is refused likewise, naming the explicit
spelling.

The inputs only the integral term reads, `z`, `saturation`, `engaged`, `v` and
the ports `K_int` and `Tt`, are declared
[`NoFeedthrough`](@ref). They make no
[feedthrough](@ref g-feedthrough) edge, so `v` may be wired from a memoryless
function of the component's own `u`. Every other input makes one. An `x`
assembled from what the plant publishes from state closes no loop. A `z_ref`,
or a port the direct law reads, computed memorylessly from `u` is refused as an
`AlgebraicCycle`.

The component publishes no saturation code. The gains are designed outside, from
[`trim!`](@ref Redstone.trim!) and [`linearize`](@ref Redstone.linearize).

`K_int` and the trims default to zero. `Tt`, `u_min` and `u_max` are each a real
broadcast to an `SVector{NU, Float64}`, or a vector of length `NU`. Integer
entries qualify.

# Keywords

- `K_fbk`: the `NU × NX` feedback gain, any `AbstractMatrix` of reals stored as
  an `SMatrix{NU, NX, Float64}`.
- `K_fwd`: the `NU × NZ` feedforward gain, stored likewise.
- `K_int`: the `NU × NZ` integral gain, stored likewise, zero for the tracker
  without integral action.
- `x_trim`: the plant state at trim, a vector of length `NX`.
- `u_trim`: the control input at trim, a vector of length `NU`.
- `z_trim`: the command variables at trim, a vector of length `NZ`.
- `Tt`: the time constant of the correction per channel, `Inf` to switch it off.
- `u_min`: the lower limit of `u` per channel.
- `u_max`: the upper limit of `u` per channel.
- `hold`: `true` to add the inputs `saturation` and `engaged`.
- `tracking`: `true` to add the input `v`.

See also [`DiscreteLQRTracker`](@ref), [`AbstractLQRTracker`](@ref).
"""
struct LQRTracker{NX, NU, NZ, Hold, Track, Fixed} <: AbstractLQRTracker{NX, NU, NZ, Hold, Track, Fixed}
    fixed::Fixed      # the parameters that are not ports, each at its type, in roster order
end
function LQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                hold::Bool = false, tracking::Bool = false) where {NX, NU, NZ}
    check_tracking(tracking, Tt)
    check_time_constant(:Tt, Tt)
    types, given = parameter_types(NX, NU, NZ), (; K_fbk, K_fwd, K_int, x_trim, u_trim, z_trim, Tt, u_min, u_max)
    check_shapes(types, given)
    check_output_limits(u_min, u_max)
    fixed = fixed_parameters(given, types)
    LQRTracker{NX, NU, NZ, hold, tracking, typeof(fixed)}(fixed)
end
LQRTracker(; K_fbk, K_fwd, kw...) =
    LQRTracker{tracker_sizes("LQRTracker", (; K_fbk, K_fwd, kw...))...}(; K_fbk, K_fwd, kw...)

x_init(::LQRTracker{NX, NU}) where {NX, NU} = zero(SVector{NU, Float64})
function y_feedthrough(c::LQRTracker, (; x, u))
    p = direct_parameters(c, u)
    u_raw = p.u_trim + p.K_fwd * (u.z_ref - p.z_trim) - p.K_fbk * (u.x - p.x_trim) + x
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function x_deriv(c::LQRTracker, (; x, u, y))
    p = parameters(c, u)
    gated_error(c, p.K_int * (u.z_ref - u.z), u) + (correction_reference(c, u, y) - y.u_raw) ./ p.Tt
end

# Design: §6.3, §13.8.
# `lqr_tracker.md`, sections 4, 6 and 7, gives the reasoning. The sizeless
# method forwards `kw...`, so its line shows the sized method's keywords.
# `hold` is the parameter `Hold` and `tracking` the parameter `Track`.
# `s_update` writes the code to the store from `u_raw` at the tick, and
# `y_state` publishes it from stage 1 at the next. The component never reads its
# own code, since its own windup is the correction's. The keywords are those
# of `LQRTracker`, with the same meanings and defaults.
"""
    DiscreteLQRTracker(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                       x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                       z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                       hold::Bool = false, tracking::Bool = false) -> DiscreteLQRTracker
    DiscreteLQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                   x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                   z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                   hold::Bool = false, tracking::Bool = false) -> DiscreteLQRTracker{NX, NU, NZ}

A discrete [primitive](@ref g-primitive) that runs an LQR tracker about a trim
point, with anti-windup.

The [library component](@ref g-library-component) takes the parameters,
defaults, [ports](@ref g-port), outputs and law of [`LQRTracker`](@ref) to the
discrete [tier](@ref g-tier). A [store](@ref g-store) field `u_int` stands in
for its continuous state, and a second, `saturated`, holds its code. `Δt` is
the [component](@ref g-component)'s own period.

The inputs are `x`, `z` and `z_ref`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]` per channel:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

Each [tick](@ref g-tick) moves the integral term by forward Euler and the
correction's exact step:

    u_int⁺ = u_int + Δt ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)

The two anti-windup axes fill the slots `ε` and `ref` over the integrator input
`e = K_int (z_ref - z)`. They fill them channel by channel, by the table of
[`AbstractAntiWindupController`](@ref).

`hold` adds the inputs `saturation` and `engaged`. A channel not engaged without
tracking freezes. `tracking` adds the input `v`. With the hold, the reference
falls back to `u` in each channel that is free. All of this is as in
`LQRTracker`.

`tracking = true` with a `Tt` given infinite in any channel is refused as an
`ArgumentError`, as in `LQRTracker`. So is a `u_min` above `u_max`, both given
as values, and so is a `Tt` given as a value and negative in any channel.

Every `Tt` is stable. `Tt = Inf` switches the correction off. `Tt = 0` is legal
and brings `u_raw` to the reference plus the tick's integral step `Δt ε` by the
next tick. A channel not engaged with tracking lands `u_raw` on the tick's `v`
one tick later, exact for a constant `v` while the direct terms hold.

The ports, the nine parameters and their types, the [`AsPort`](@ref) spelling,
the size inference and the explicit spelling, the second form, are those of
`LQRTracker`, and so are the refusals.

A third output, `saturated`, publishes the `Int8` code of the component's own
clamp per channel at `SVector{NU, Int8}`. The code is `1` with `u_raw` at or
above `u_max`, `-1` at or below `u_min` and `0` between. The component stores
the code from `u_raw` at the tick and publishes it from stage 1 at the next. It
is therefore one tick stale, and flips only on a tick
[boundary](@ref g-boundary).

The code serves the hold of an outer controller in a cascade, wired to its input
`saturation`, each channel reaching a scalar consumer through
[`Unpack`](@ref)`{Int8, NU}`. The outer integrator takes one extra step before
the hold engages. As a stage-1 port the code closes no cycle through the outer
component's `u`.

The inputs only the integral term reads are declared
[`NoFeedthrough`](@ref), as in `LQRTracker`. A `z_ref`,
or a port the direct law reads, computed memorylessly from the component's own
`u` is refused as an `AlgebraicCycle`, and `v` so wired is not.

# Keywords

- `K_fbk`: the `NU × NX` feedback gain.
- `K_fwd`: the `NU × NZ` feedforward gain.
- `K_int`: the `NU × NZ` integral gain.
- `x_trim`: the plant state at trim.
- `u_trim`: the control input at trim.
- `z_trim`: the command variables at trim.
- `Tt`: the time constant of the correction per channel, `Inf` to switch it off
  and `0` to correct within one tick.
- `u_min`: the lower limit of `u` per channel.
- `u_max`: the upper limit of `u` per channel.
- `hold`: `true` to add the inputs `saturation` and `engaged`.
- `tracking`: `true` to add the input `v`.

See also [`AbstractLQRTracker`](@ref), [`DiscretePID`](@ref).
"""
struct DiscreteLQRTracker{NX, NU, NZ, Hold, Track, Fixed} <: AbstractLQRTracker{NX, NU, NZ, Hold, Track, Fixed}
    fixed::Fixed      # the parameters that are not ports, each at its type, in roster order
end
function DiscreteLQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                        x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                        z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                        hold::Bool = false, tracking::Bool = false) where {NX, NU, NZ}
    check_tracking(tracking, Tt)
    check_time_constant(:Tt, Tt; zero_legal = true)
    types, given = parameter_types(NX, NU, NZ), (; K_fbk, K_fwd, K_int, x_trim, u_trim, z_trim, Tt, u_min, u_max)
    check_shapes(types, given)
    check_output_limits(u_min, u_max)
    fixed = fixed_parameters(given, types)
    DiscreteLQRTracker{NX, NU, NZ, hold, tracking, typeof(fixed)}(fixed)
end
DiscreteLQRTracker(; K_fbk, K_fwd, kw...) =
    DiscreteLQRTracker{tracker_sizes("DiscreteLQRTracker", (; K_fbk, K_fwd, kw...))...}(; K_fbk, K_fwd, kw...)

s_init(::DiscreteLQRTracker{NX, NU}) where {NX, NU} =
    (u_int = zero(SVector{NU, Float64}), saturated = zero(SVector{NU, Int8}))
y_types(::DiscreteLQRTracker{NX, NU}) where {NX, NU} =
    (u = SVector{NU, Float64}, u_raw = SVector{NU, Float64}, saturated = SVector{NU, Int8})
y_state(::DiscreteLQRTracker, (; s)) = (saturated = s.saturated,)
function y_feedthrough(c::DiscreteLQRTracker, (; s, u))
    p = direct_parameters(c, u)
    u_raw = p.u_trim + p.K_fwd * (u.z_ref - p.z_trim) - p.K_fbk * (u.x - p.x_trim) + s.u_int
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function s_update(c::DiscreteLQRTracker, (; s, u, y, Δt))
    p = parameters(c, u)
    β = -expm1.(-Δt ./ p.Tt)
    (u_int = s.u_int + Δt .* gated_error(c, p.K_int * (u.z_ref - u.z), u) + β .* (correction_reference(c, u, y) - y.u_raw),
     saturated = saturation_code.(y.u_raw, p.u_min, p.u_max))
end

end # module Library
