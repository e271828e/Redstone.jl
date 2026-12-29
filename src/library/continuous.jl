# The library's continuous dynamics (§13.7): the integrator, the lag and the two
# limited integrators.

# --- the continuous dynamics (§13.7, D-313) -------------------------------------

# Design: §2.3, §3.1, §5.3, §7.2, §10.6, D-082, D-141, D-437.
"""
    Integrator(; x0 = 0.0, reset::Bool = false) -> Integrator

A continuous [primitive](@ref g-primitive) that publishes the time integral of
its input.

The integral is the continuous state `x`, which starts at `x0`, with `ẋ = u` and
`y = x`. The component has no [feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop). A wire names the input `u` and the
output `y` by [face](@ref g-face), as in `"integrator/u"`.

With `reset = true`, the component gains a second input, the `Bool` `reset`,
wired as `"integrator/reset"`. When `reset` turns true, `x` goes back to `x0`.
Holding it true resets once. A `reset` already true at
[boundary zero](@ref g-boundary-zero) resets there.

The component reads `reset` only at a [boundary](@ref g-boundary). A flag that a
stage computes from a continuous quantity can turn true inside a
[step](@ref g-step), and the reset then comes late, at the next boundary. Take
such a flag from a [`Comparator`](@ref), which
[localizes](@ref g-localized) the crossing by default.

`u` and `y` are a `Float64`, or an `SArray` of `Float64` in the shape of an array
`x0`. Any other real or array `x0` is converted.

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
state_events(::Integrator{V, true}) where {V} = (reset = StateEvent(reset_guard, reset_handler; localized = false),)

# Design: §7.2, D-313, D-437.
"""
    FirstOrderLag(; τ, x0 = 0.0) -> FirstOrderLag

A continuous [primitive](@ref g-primitive) that publishes its input through a
first-order lag of time constant `τ`.

The input is `u` and the output `y`. The one continuous state `x` starts at
`x0`:

    ẋ = (u - x) / τ
    y = x

The component has no [feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop).

`u` and `y` are a `Float64`, or an `SArray` of `Float64` where `τ` or `x0` is an
array. The two broadcast to one shape, so a scalar `τ` serves a whole vector and
a vector `τ` gives each element its own. Any other real or array is converted. A
`τ` that is not positive in every element is refused as an `ArgumentError`.

# Keywords

- `τ`: the time constant in seconds, positive.
- `x0`: the initial value of `x`.

See also [`TransferFunction`](@ref).
"""
struct FirstOrderLag{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    τ::V
    x0::V
end
function FirstOrderLag(; τ, x0 = 0.0)
    check_time_constant(:τ, τ)
    τ, x0 = broadcast_keywords((; τ, x0))
    FirstOrderLag{typeof(x0)}(τ, x0)
end
x_init(c::FirstOrderLag) = c.x0
u_types(::FirstOrderLag{V}) where {V} = V
y_types(::FirstOrderLag{V}) where {V} = V
y_state(::FirstOrderLag, (; x)) = x
x_deriv(c::FirstOrderLag, (; x, u)) = (u - x) ./ c.τ

# --- the limited integrators (§10.4, §10.6, D-313) -----------------------------

first_nonzero(a, b) = a != 0 ? a : b
first_nonzero(a, b, c) = first_nonzero(a, first_nonzero(b, c))

# `side` is the code of a limit, `1` at `upper` and `-1` at `lower`. A law never
# reads a reduction over the vector, whose hit guard would hold for good once one
# component sits on its limit.
limit(c, side) = side == 1 ? c.upper : c.lower
# The gate is on strictly inward input. Gated on the mode alone, an input of
# exactly zero reads `-0.0`, which holds, and frees the mode with `x` on the
# limit.
function leave_law(side, localized)
    guard(_, (; m, u), i) = (v = side * data_input(u)[i]; m[i] == side && v < 0 ? -v : -one(v))
    handler(_, (; m), i) = (m = set_channel(m, 0, i),)
    (guard, handler, localized)
end
limit_events(::Type{V}, hit_law, localized) where {V} =
    channel_events(V, (hit_upper = hit_law(1), hit_lower = hit_law(-1),
                       leave_upper = leave_law(1, localized), leave_lower = leave_law(-1, localized)))

# Design: §2.3, §10.4, §10.6, D-437, D-438, D-566,
# `limited_integrator_variants.md`.
"""
    LimitedIntegrator(; lower, upper, x0 = zero(lower), localized::Bool = true,
                      reset::Bool = false) -> LimitedIntegrator

A continuous [primitive](@ref g-primitive) that publishes the time integral of
its input, held between two limits.

The input is `u`. The integral is the continuous state `x`, which starts at `x0`,
with `ẋ = u` while free and `ẋ = 0` while held at a limit. The component stops
integrating there rather than clamping its output, so `x` moves again as soon as
`u` turns back. It has two outputs, neither with
[feedthrough](@ref g-feedthrough).

- `out`: the integral `x`.
- `saturation`: an `Int8` code, `1` while held at `upper`, `-1` while held at
  `lower` and `0` while free.

A controller can gate its own integrator on the code against windup. The mode `m`
holds the same code.

The component meets and leaves a limit by [state events](@ref g-state-event).

- When `x` reaches a limit, it is set to the limit exactly and held. The event is
  [localized](@ref g-localized), so it takes effect at the crossing.
- When `u` turns strictly back into the range, the component is free. A `u` of
  exactly zero keeps it held.

`localized` sets how it leaves. By default the [step](@ref g-step) is divided at
the instant `u` crosses zero, which takes root-finding. With `false` that cost
goes, and the component leaves at the next [boundary](@ref g-boundary), up to one
step late. With a smooth `u`, each such departure can leave an error in `x` of
second order in the step's length, which stays until the next limit or reset.

An `x0` outside the limits is clamped at [boundary zero](@ref g-boundary-zero). A
component that starts on a limit is held or free as the initial `u` points.

With `reset = true`, the component gains a second input, the `Bool` `reset`. When
it turns true, `x` goes back to `x0`, clamped to the limits, and the component is
held or free to match. Holding it true resets once. [`Integrator`](@ref) says how
to feed it.

`u` and `out` are a `Float64`, or an `SArray` of `Float64` where `x0` or a limit
is an array, and `saturation` is then an `SArray` of `Int8`. The three keywords
broadcast to one shape, so a scalar limit serves a whole vector. Each element
meets its limits by itself. Any other real or array is converted. A `lower` not
below `upper` in every element is refused as an `ArgumentError`.

# Keywords

- `lower`: the lower limit, below `upper`.
- `upper`: the upper limit.
- `x0`: the initial value of `x`, and the value a reset writes.
- `localized`: `true` to leave a limit at the instant `u` turns back, `false` to
  leave at the next boundary.
- `reset`: `true` to add the input `reset`.

See also [`LimitedDoubleIntegrator`](@ref), [`DiscreteLimitedIntegrator`](@ref).
"""
struct LimitedIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, L, R} <: AbstractComponent
    lower::V
    upper::V
    x0::V
end
function LimitedIntegrator(; lower, upper, x0 = zero(lower), localized::Bool = true, reset::Bool = false)
    x0, lower, upper = broadcast_keywords((; x0, lower, upper))
    check_limits(lower, upper)
    LimitedIntegrator{typeof(x0), localized, reset}(lower, upper, x0)
end
x_init(c::LimitedIntegrator) = c.x0
m_init(c::LimitedIntegrator) = Int8.(zero(c.x0))    # the saturation: -1 lower, 0 free, +1 upper
u_types(::LimitedIntegrator{V, L, R}) where {V, L, R} = reset_ports(V, Val(R))
y_types(::LimitedIntegrator{V}) where {V} = (out = V, saturation = saturation_type(V))
y_state(::LimitedIntegrator, (; x, m)) = (out = x, saturation = m)
x_deriv(::LimitedIntegrator, (; u, m)) = (v = data_input(u); ifelse.(m .== 0, v, zero(v)))
# Gating the hit guard by the mode would re-saturate the component once a leave
# handler frees it. It reads `u` on the limit, where `x - limit` alone holds at
# `0` and a return within one step runs past the stop.
function integrator_hit_law(side)
    guard(c, (; x, u), i) = first_nonzero(side * (x[i] - limit(c, side)[i]), side * data_input(u)[i])
    handler(c, (; x, m), i) = (x = set_channel(x, limit(c, side)[i], i), m = set_channel(m, side, i))
    (guard, handler, true)
end
# Clamped, with the code it earns: a reset onto a limit whose hit guard already
# holds would otherwise leave `x` beyond it, free.
reset_handler(c::LimitedIntegrator, _) =
    (x = clamp.(c.x0, c.lower, c.upper), m = saturation_code.(c.x0, c.lower, c.upper))
function state_events(::LimitedIntegrator{V, L, R}) where {V, L, R}
    events = limit_events(V, integrator_hit_law, L)
    R ? (; events..., reset = StateEvent(reset_guard, reset_handler; localized = false)) : events
end

# Design: §2.3, §10.4, §10.6, D-437, D-438, D-566,
# `limited_integrator_variants.md`.
"""
    LimitedDoubleIntegrator(; lower, upper, q0 = zero(lower), v0 = zero(lower),
                            localized::Bool = true) -> LimitedDoubleIntegrator

A continuous [primitive](@ref g-primitive) that publishes the double time
integral of its input, its position held between two limits.

The component is a mechanical stop. Its input `u` is an acceleration. Its
continuous state holds the position `q`, which starts at `q0`, and the velocity
`v`, which starts at `v0`, with `q̇ = v` and `v̇ = u` while free and both zero
while held at a limit. It has three outputs, none with
[feedthrough](@ref g-feedthrough).

- `out`: the position `q`.
- `velocity`: the velocity `v`.
- `saturation`: an `Int8` code, `1` while held at `upper`, `-1` while held at
  `lower` and `0` while free.

A controller can gate its own integrator on the code against windup. The mode `m`
holds the same code.

The component meets and leaves a limit by [state events](@ref g-state-event).

- When `q` reaches a limit, it is set to the limit exactly, `v` is set to zero and
  both are held. The stop absorbs the impact, with no rebound. The event is
  [localized](@ref g-localized), so it takes effect at the crossing.
- When `u` turns strictly back into the range, the component leaves from rest. It
  leaves at once where `u` already points back on arrival. A `u` of exactly zero
  keeps it held.

`localized` sets how it leaves. By default the [step](@ref g-step) is divided at
the instant `u` crosses zero, which takes root-finding. With `false` that cost
goes, and the component leaves at the next [boundary](@ref g-boundary), up to one
step late. With a smooth `u`, each such departure can leave an error in `v` of
second order in the step's length, and one in `q` that grows with time. Both stay
until the next limit.

A `q0` outside the limits is clamped at [boundary zero](@ref g-boundary-zero),
and `v` is set to zero. A `q0` on a limit with `v0` pointing back into the range
starts free and keeps `v0`.

`u`, `out` and `velocity` are a `Float64`, or an `SArray` of `Float64` where `q0`,
`v0` or a limit is an array, and `saturation` is then an `SArray` of `Int8`. The
four keywords broadcast to one shape, so a scalar limit serves a whole vector.
Each element meets its limits by itself. Any other real or array is converted. A
`lower` not below `upper` in every element is refused as an `ArgumentError`.

# Keywords

- `lower`: the lower limit on `q`, below `upper`.
- `upper`: the upper limit on `q`.
- `q0`: the initial value of `q`.
- `v0`: the initial value of `v`.
- `localized`: `true` to leave a limit at the instant `u` turns back, `false` to
  leave at the next boundary.

See also [`LimitedIntegrator`](@ref), [`Integrator`](@ref).
"""
struct LimitedDoubleIntegrator{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    lower::V
    upper::V
    q0::V
    v0::V
end
function LimitedDoubleIntegrator(; lower, upper, q0 = zero(lower), v0 = zero(lower), localized::Bool = true)
    q0, v0, lower, upper = broadcast_keywords((; q0, v0, lower, upper))
    check_limits(lower, upper)
    LimitedDoubleIntegrator{typeof(q0), localized}(lower, upper, q0, v0)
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
# Ungated (see `integrator_hit_law`), and `v` read before `u`. By `u` alone, a
# slow departure whose `q` rounds back onto the limit holds at `0`, and the hit
# re-fires each step, erasing `v`.
function double_integrator_hit_law(side)
    guard(c, (; x, u), i) = first_nonzero(side * (x.q[i] - limit(c, side)[i]), side * x.v[i], side * u[i])
    handler(c, (; x, m), i) = (x = (q = set_channel(x.q, limit(c, side)[i], i), v = set_channel(x.v, 0, i)),
                               m = set_channel(m, side, i))
    (guard, handler, true)
end
state_events(::LimitedDoubleIntegrator{V, L}) where {V, L} = limit_events(V, double_integrator_hit_law, L)
