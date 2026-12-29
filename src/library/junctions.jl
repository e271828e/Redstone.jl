# The library's junctions group (§13.7): the junction with its aliases, `Fn`,
# the unpack, `Fields`, the switch, the select, the freeze and the stop request.

# --- the junction (§13.7, D-311) -------------------------------------------------

# Design: D-504.
# Generated, so a stage body reads a constant tuple. Names built in the body
# allocate at every sweep.
"""The names `P` stands for, a count's numbered under `prefix`."""
@generated resolve_names(::Val{prefix}, ::Val{P}) where {prefix, P} =
    QuoteNode(P isa Int ? ntuple(i -> Symbol(prefix::Symbol, i), P) : P)

"""Throw an `ArgumentError` unless `ports` is a positive count or distinct names."""
check_ports(owner, kind, n::Int) = n ≥ 1 ||
    throw(ArgumentError("$owner takes at least one $kind; got the count $n."))
check_ports(owner, kind, port_names::Tuple{Symbol, Vararg{Symbol}}) = allunique(port_names) ||
    throw(ArgumentError("$owner takes distinct $kind names; got $port_names."))
check_ports(owner, kind, ports) = throw(ArgumentError(
    "$owner takes a count or at least one $kind name; got $(repr(ports))."))

# Design: §2.3, §6.2, D-437.
"""
    Junction{In, Out, P}(f) -> Junction{In, Out, P}

A continuous [primitive](@ref g-primitive) that publishes a fold of its inputs
as its one output.

The parameter `P` names the inputs. A count `N` gives `in1` to `inN`, and a tuple
of names, such as `(:aero, :thrust)`, gives those names. Each input is typed `In`,
and the one output, `y`, is typed `Out`.

`f` takes the inputs as separate arguments, in the order `P` gives them. A weighted
blend is `Junction{Float64, Float64, 2}((a, b) -> 0.7a + 0.3b)`. `f` returns an
`Out`. Nothing converts, so a value of another type is refused as
`ConformanceFailure`.

A count below one, an empty tuple, a repeated name and a parameter that is
neither, such as a bare `:name`, are each refused as an `ArgumentError`.

An `f` that jumps where a continuous input passes a value does so inside a
[step](@ref g-step), which can cost accuracy with no warning. A clamp is fine. So is
a branch on an input that changes only at a [boundary](@ref g-boundary), such as a
saturation code or a discrete [component](@ref g-component)'s output. For a jump on
a continuous quantity, use a component that declares an
[event](@ref g-state-event), such as [`Comparator`](@ref) or [`Relay`](@ref).

See also [`SumJunction`](@ref), [`Or`](@ref), [`And`](@ref) and [`Pack`](@ref), which
hold the common folds.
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

# Examples

```jldoctest
julia> import Redstone: Simulation, init!, set, signal

julia> import Redstone.Library: SumJunction

julia> junction = SumJunction{Float64, (:aero, :thrust)}();

julia> sim = Simulation(junction; h_max = 1//10);

julia> init!(sim, set(u = (aero = 1.0, thrust = 2.5)));

julia> signal(sim, "")
3.5
```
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
# The fold is the named `pack`, not `SVector`, a `UnionAll` that fixes no
# method, so the sweep would dispatch on it at every call and allocate.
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
# A `P` that is neither passes through to the junction's check.
(::Type{Pack{V, P}})() where {V, P} = Pack{V, P, P isa Tuple ? length(P) : P}(pack)

x_init(::Junction) = nothing
function u_types(::Junction{In, Out, P}) where {In, Out, P}
    port_names = resolve_names(Val(:in), Val(P))
    NamedTuple{port_names}(ntuple(_ -> In, length(port_names)))
end
y_types(::Junction{In, Out}) where {In, Out} = Out
y_feedthrough(j::Junction, (; u)) = j.f(u...)

# Design: §9.7, §13.7, D-033, D-266, D-312, D-437.
"""
    Fn{U, Y}(f) -> Fn{U, Y}
    Fn{U}(f) -> Fn{U, U}

A continuous [primitive](@ref g-primitive) that publishes a function of its one
input as its one output.

The one input, `u`, is typed `U`, and the one output, `y`, is typed `Y`. Use it to
convert a value between two children, as `Fn{Float64}(deg2rad)` does for a unit or
`Fn{Float64}(-)` for a sign. Where you write the consumer, put the expression in its
own [stage](@ref g-stage-function) instead, which costs less than a separate
[component](@ref g-component).

`f` returns a `Y`. Nothing converts, so a value of another type is refused as
`ConformanceFailure`, at build for the value the build reads and as a `StepError`
carrying it for a later one.

[`linearize`](@ref Redstone.linearize), [`trim!`](@ref Redstone.trim!) and the method
[`Rodas5P`](@ref Redstone.Rodas5P) call `f` with a `Dual`. An `f` that accepts a
`Float64` alone, such as a table of another package, drops the partials and pins the
output, as in `Fn{Float64, Pinned{Float64}}(u -> table(drop_partials(u)))` with
[`Pinned`](@ref) and [`drop_partials`](@ref). No derivative then passes through it. An
`f` that keeps its partials under a `Pinned` output is refused as
`ConformanceFailure` once the model runs at a `Dual`.

An `f` that jumps where a continuous input passes a value does so inside a
[step](@ref g-step), which can cost accuracy with no warning, as
[`Junction`](@ref) explains.

# Examples

```jldoctest
julia> import Redstone: Simulation, init!, set, signal

julia> import Redstone.Library: Fn

julia> sim = Simulation(Fn{Float64, Bool}(>(0.0)); h_max = 1//10);

julia> init!(sim, set(u = 1.5));

julia> signal(sim, "")
true
```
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

# Design: D-437.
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
# `V` is the nominal type. Under a `Dual` activation `u` is the walked type and
# its fields the walked fields.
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

# Design: §2.3, §5.3, D-365, D-437.
"""
    Switch{V}() -> Switch{V}

A continuous [primitive](@ref g-primitive) that publishes one of its two inputs,
picked by a `Bool` input.

The inputs `in1` and `in2` are typed `V` and `select` is a `Bool`. The one
output, `y`, is typed `V`. It is `in1` while `select` holds and `in2` otherwise.
The [library component](@ref g-library-component) is stateless.

Take `select` from an output that changes only at a [boundary](@ref g-boundary), such
as a [`Comparator`](@ref)'s or a discrete [component](@ref g-component)'s. One
computed from a continuous quantity in a [stage](@ref g-stage-function) flips inside
a [step](@ref g-step), which can cost accuracy with no warning.

The output reads all three inputs. A `select` wired from a memoryless function
of the output therefore closes an [algebraic loop](@ref g-algebraic-loop), which
the build refuses as `AlgebraicCycle`.
"""
struct Switch{V} <: AbstractComponent end
x_init(::Switch) = nothing
u_types(::Switch{V}) where {V} = (in1 = V, in2 = V, select = Bool)
y_types(::Switch{V}) where {V} = V
y_feedthrough(::Switch, (; u)) = ifelse(u.select, u.in1, u.in2)

# Generated over the instances as a type parameter. A `Symbol` or a string of an
# instance allocates, and a generator cannot call the enum's own methods.
@generated function selected_input(u::NamedTuple, select, ::Val{instance_values}) where {instance_values}
    chain = :(getfield(u, $(length(instance_values))))
    for i in length(instance_values)-1:-1:1
        chain = :(select === $(instance_values[i]) ? getfield(u, $i) : $chain)
    end
    chain
end

# Design: §2.3, §4.3, §5.3, §14.10, D-308, D-365, D-437.
# The data inputs come first in `instances(K)` order, `select` last, so the
# data input of instance `i` is the bundle's field `i`.
"""
    Select{V, K}() -> Select{V, K}

A continuous [primitive](@ref g-primitive) that publishes one of its inputs,
picked by an enum input.

`K` is an enum type. The [component](@ref g-component) has one input per instance
of `K`, named after the instance and typed `V`, and the input `select`, a `K`. The
one output, `y`, is typed `V`. It is the input that `select` names, so over
`@enum Leg CLIMB CRUISE` a wire reads `"sel/CRUISE"`. The
[library component](@ref g-library-component) is stateless.

Take `select` from an output that changes only at a [boundary](@ref g-boundary), such
as one that publishes a mode or a discrete component's. One computed from a
continuous quantity in a [stage](@ref g-stage-function) changes inside a
[step](@ref g-step), which can cost accuracy with no warning.

The output reads every input. A `select` wired from a memoryless function of the
output therefore closes an [algebraic loop](@ref g-algebraic-loop), which the
build refuses as `AlgebraicCycle`. A linearization takes no partials through
`select`, and the picked input's partials pass through.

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
function u_types(::Select{V, K}) where {V, K}
    port_names = Symbol[Symbol(mode) for mode in instances(K)]
    NamedTuple{(port_names..., :select)}((fill(V, length(port_names))..., K))
end
y_types(::Select{V}) where {V} = V
y_feedthrough(::Select{V, K}, (; u)) where {V, K} = selected_input(u, u.select, Val(instances(K)))

# --- the stop-gradient (§13.7, D-312) ------------------------------------------

# Design: §10.2, §13.7, D-437, D-598, D-599.
"""
    Freeze{V}() -> Freeze{V}

A continuous [primitive](@ref g-primitive) that publishes its input with its
partials dropped, so no derivative passes through it.

The input `u` and the output `y` are typed `V`, a `Float64` or an `SArray` of
`Float64`. In a simulation `y` equals `u`. Use the component to feed a
[`Pinned`](@ref) input from an output that carries partials, which the build refuses
to wire directly.

[`linearize`](@ref Redstone.linearize) then reads no coupling along that path.
[`trim!`](@ref Redstone.trim!) still balances the true equations, but its search does not
see how a decision acts through the component, so it can stall. The method
[`Rodas5P`](@ref Redstone.Rodas5P) can shorten its steps or lose accuracy, and the
deployment warns `FrozenOutput`. Freeze a value only where that coupling may be ignored.

Any other `V` is refused as a `TypeError` where `Freeze{V}` is written.
"""
struct Freeze{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent end
x_init(::Freeze) = nothing
u_types(::Freeze{V}) where {V} = V
y_types(::Freeze{V}) where {V} = Pinned{V}
y_feedthrough(::Freeze, (; u)) = drop_partials.(u)

# --- the stop request (§13.5, §13.7, D-316) -------------------------------------

# Design: §13.5, D-316, D-437.
"""
    StopRequest(; reason = "") -> StopRequest

A continuous [primitive](@ref g-primitive) that publishes a
[stop request](@ref g-stop-request) while its `Bool` input holds.

A request ends the run at the [boundary](@ref g-boundary) that publishes it, unless
[`run!`](@ref Redstone.run!) is told to ignore it. The [component](@ref g-component)
works anywhere in the tree, and its output needs no wire.

Its one input, `u`, is a `Bool`. Its one output, `y`, is a [`StopFlag`](@ref),
`STOP_REQUESTED` while `u` holds and `NO_STOP` otherwise. Any component of your own
may publish a request too, on an output [port](@ref g-port) of that type.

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
