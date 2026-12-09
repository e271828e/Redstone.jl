# The library's junctions group (§13.7): the junction with its aliases, `Fn`,
# the unpack, `Fields`, the switch, the select, the freeze and the stop request.

# --- the junction (§13.7, D-311) -------------------------------------------------

# The names a port parameter stands for, a count's numbered under the prefix
# and a tuple of names itself (D-504). Generated, so a stage body reads a
# constant tuple, where names built in the body would allocate at every sweep.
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

# Design: §9.7, §13.7, D-033, D-266, D-312, D-437.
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

# --- the splitting and selecting components (§13.7, D-313) ---------------------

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

# --- the stop-gradient (§13.7, D-312) ------------------------------------------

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
