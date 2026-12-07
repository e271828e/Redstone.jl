# The library's discontinuities (§13.7, §10.4, §10.6, D-313): the relay and the
# comparator.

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
