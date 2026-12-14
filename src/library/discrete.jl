# The library's discrete tier (§13.7): the unit delay, the delay line, the two
# discrete integrators, the rate limiter and the backlash. The discrete linear
# systems are in `linear.jl`.

# --- the discrete tier (§6.3, §7.3, D-313) --------------------------------------

# Design: §5.5, §10.6, D-231, D-312, D-437, D-518.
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
share one type, the parameter `V`, the type of `s0`, an isbits type, as the store
and the ports require.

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
