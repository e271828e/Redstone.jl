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
share one type, the parameter `V`, the type of `s0`, isbits and admitted where a
port value is.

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
"""
    Delay(; K::Int, v0 = 0.0, taps::Bool = false) -> Delay

A discrete [primitive](@ref g-primitive) that publishes its input from `K`
[ticks](@ref g-tick) before.

The output `y` publishes the input `u` from `K` ticks ago, and `v0` at the first
`K` ticks. `K` counts ticks of the [component](@ref g-component)'s own period, so
the delay in seconds follows the rate the component is given.

It breaks an [algebraic loop](@ref g-algebraic-loop) as [`UnitDelay`](@ref) does,
and that is a modelling decision. Placed in a continuous loop, it moves the signal
onto the discrete [tier](@ref g-tier) and inserts a zero-order hold over the
component's own period.

With `taps = true`, the component gains a second output, `taps`, the last `K`
inputs as an `SVector`, newest first. `taps[1]` is the input from one tick ago and
`taps[K]` is `y`. A slot no tick has filled yet holds `v0`. Use it for a law over
the window, such as a moving median or a minimum. For a FIR filter, use a
[`DiscreteTransferFunction`](@ref).

`u` and `y` are a `Float64`, or an `SArray` of `Float64` in the shape of an array
`v0`. Any other real or array `v0` is converted. `UnitDelay` takes a signal of
another type, at one tick. A `K` below 1 is refused as an `ArgumentError`.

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
"""
    DiscreteIntegrator(; s0 = 0.0, reset::Bool = false) -> DiscreteIntegrator

A discrete [primitive](@ref g-primitive) that publishes the forward-Euler
integral of its input.

The integral is the one [store](@ref g-store) value, `s`, which starts at `s0`.
Each [tick](@ref g-tick) publishes it as the output `y`, then adds the input `u`:

    y  = s
    s⁺ = s + Δt u

`Δt` is the [component](@ref g-component)'s own period, so the integral is over
seconds at any rate. The component has no [feedthrough](@ref g-feedthrough), so it
breaks an [algebraic loop](@ref g-algebraic-loop) as [`UnitDelay`](@ref) does.

With `reset = true`, the component gains a second input, the `Bool` `reset`. Every
tick that reads it true writes `s0` in place of the sum, so holding it true holds
the integral at `s0`. The output follows one tick later, and at the tick of the
reset it still publishes the old integral. The continuous [`Integrator`](@ref)
resets once, as its flag turns true.

`u` and `y` are a `Float64`, or an `SArray` of `Float64` in the shape of an array
`s0`. Any other real or array `s0` is converted.

# Keywords

- `s0`: the initial value of `s`, and the value a reset writes.
- `reset`: `true` to add the input `reset`.

See also [`DiscreteLimitedIntegrator`](@ref).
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
"""
    DiscreteLimitedIntegrator(; lower, upper, s0 = zero(lower),
                              reset::Bool = false) -> DiscreteLimitedIntegrator

A discrete [primitive](@ref g-primitive) that publishes the forward-Euler
integral of its input, held between two limits.

The integral is the one [store](@ref g-store) value, `s`, which starts at `s0`.
Each [tick](@ref g-tick) publishes it, then adds the input `u` over the
[component](@ref g-component)'s own period `Δt`:

    s⁺ = clamp(s + Δt u, lower, upper)

It has two outputs, neither with [feedthrough](@ref g-feedthrough).

- `out`: the integral `s`.
- `saturation`: an `Int8` code, `1` at `upper`, `-1` at `lower` and `0` between.
  An input that turns back into the range clears it one tick later.

With `reset = true`, the component gains a second input, the `Bool` `reset`. Every
tick that reads it true writes `s0`, clamped, in place of the sum, as in
[`DiscreteIntegrator`](@ref).

`u` and `out` are a `Float64`, or an `SArray` of `Float64` where `s0` or a limit
is an array, and `saturation` is then an `SArray` of `Int8`. The three keywords
broadcast to one shape, so a scalar limit serves a whole vector. Any other real or
array is converted. A `lower` not below `upper` in every element is refused as an
`ArgumentError`.

# Keywords

- `lower`: the lower limit, below `upper`.
- `upper`: the upper limit.
- `s0`: the initial value of `s`, and the value a reset writes, clamped.
- `reset`: `true` to add the input `reset`.

See also [`LimitedIntegrator`](@ref).
"""
struct DiscreteLimitedIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, R} <: AbstractComponent
    lower::V
    upper::V
    s0::V
end
function DiscreteLimitedIntegrator(; lower, upper, s0 = zero(lower), reset::Bool = false)
    s0, lower, upper = broadcast_keywords((; s0, lower, upper))
    check_limits(lower, upper)
    DiscreteLimitedIntegrator{typeof(s0), reset}(lower, upper, s0)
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
"""
    RateLimiter(; rising, falling = rising, s0 = 0.0) -> RateLimiter

A discrete [primitive](@ref g-primitive) that publishes its input with its rate
of change bounded per [tick](@ref g-tick).

At each tick the output `y` moves from its previous value `s` towards the input
`u`, by at most `rising Δt` up and `falling Δt` down:

    y = s + clamp(u - s, -falling Δt, rising Δt)

`Δt` is the [component](@ref g-component)'s own period.

The component has [feedthrough](@ref g-feedthrough). A loop closed on it through a
memoryless path is refused as `AlgebraicCycle`. A [`UnitDelay`](@ref) in the loop
breaks it, at one tick of lag.

`u` and `y` are a `Float64`, or an `SArray` of `Float64` where a keyword is an
array. The keywords broadcast to one shape, so a scalar rate serves a whole vector
and a vector rate gives each element its own. Any other real or array is converted.
A `rising` or a `falling` that is not positive in every element is refused as an
`ArgumentError`.

# Keywords

- `rising`: the largest rise per second, positive.
- `falling`: the largest fall per second, positive.
- `s0`: the previous output at the first tick, which already moves `y` towards
  `u`.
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
"""
    Backlash(; width, s0 = 0.0) -> Backlash

A discrete [primitive](@ref g-primitive) that moves its output only when its
input leaves a deadband about that output.

The output `y` holds while the input `u` stays within half of `width` of it, and
follows `u` at that distance once `u` moves further. At each
[tick](@ref g-tick), from the previous output `s`:

    y = clamp(s, u - width / 2, u + width / 2)

The component has [feedthrough](@ref g-feedthrough). A loop closed on it through a
memoryless path is refused as `AlgebraicCycle`. A [`UnitDelay`](@ref) in the loop
breaks it, at one tick of lag.

`u` and `y` are a `Float64`, or an `SArray` of `Float64` where a keyword is an
array. The keywords broadcast to one shape, so a scalar width serves a whole
vector and a vector width gives each element its own. Any other real or array is
converted. A `width` that is not positive in every element is refused as an
`ArgumentError`.

# Keywords

- `width`: the full width of the deadband, positive.
- `s0`: the previous output at the first tick, so that tick's output already sits
  within half a width of the input.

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
