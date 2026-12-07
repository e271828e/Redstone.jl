# The library's continuous dynamics (§13.7): the integrator, the lag and the two
# limited integrators.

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

# --- the limited integrators (§10.4, §10.6, D-313) -----------------------------

# A hit guard reads the leading term of the motion against the limit: the first
# nonzero of `q - limit`, then its time derivatives.
first_nonzero(a, b) = a != 0 ? a : b
first_nonzero(a, b, c) = first_nonzero(a, first_nonzero(b, c))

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
