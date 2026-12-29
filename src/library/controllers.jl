# The library's controllers (§13.7): the anti-windup parent, the PID and the LQR
# tracker, each with its discrete twin.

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

# Design: D-500, D-554.
"""
    AbstractAntiWindupController{Fixed}

The abstract parent of the controller
[library components](@ref g-library-component), which carries their
anti-windup law.

`AbstractAntiWindupController` subtypes `AbstractComponent`, and the two
controller families, [`AbstractPID`](@ref) and [`AbstractLQRTracker`](@ref),
subtype it. `Fixed` is the `NamedTuple` type of the parameters given as values.

Three parameters at the controller's output shape carry the anti-windup, each a
value or an input [port](@ref g-port) as every other parameter is.

- `saturation` is the `Int8` code of the path downstream, `0` by default.
- `engaged` tells whether the controller is in command, `true` by default.
- `v` is the reference to follow, `nothing` by default for none.

Each controller's law moves its integral term through two slots. `ε` is the
error `e` as the conditions pass it, `r - y` in a PID and `K_int (z_ref - z)` in
a tracker. `ref` is the correction's reference. This table fills them channel by
channel, by the channel's case.

| case        | `ε`       | `ref` without `v` | `ref` with `v` |
|:----------- |:--------- |:----------------- |:-------------- |
| free        | `e`       | `u`               | `u`, or `v`    |
| limited     | `gate(e)` | `u`               | `v`            |
| not engaged | `0`       | `u`               | `v`            |

A channel is free with a zero code while engaged, limited with a nonzero code
while engaged, and not engaged while its `engaged` is false, which takes
precedence over the code. `gate(e) = saturation == sign(e) ? 0 : e`. A free
channel follows its own `u` if `saturation` or `engaged` is a port. With neither
a port, nothing tells the controller when to follow `v`, so it follows `v`
always.
"""
abstract type AbstractAntiWindupController{Fixed} <: AbstractComponent end

"""The parameters only an integral law reads, whose ports are `NoFeedthrough`."""
const INTEGRAL_PARAMETERS = (:saturation, :engaged, :v, :Ki, :K_int, :Tt)

# A law reads its parameters off `merge(c.fixed, u)`, so no signal shares a
# parameter's name. In `y_feedthrough` the bundle lacks the integral law's ports.
function u_types(c::AbstractAntiWindupController)
    types = parameter_types(typeof(c))
    port_names = filter(!in(keys(c.fixed)), keys(types))
    merge(signal_types(c), NamedTuple{port_names}(map(name ->
        name in INTEGRAL_PARAMETERS ? NoFeedthrough{types[name]} : types[name], port_names)))
end

# The `.!= 0` leaves a free channel's zero error ungated, so the derivative at
# an equilibrium does not depend on how `sign` orders a zero-valued `Dual`.
gated_error(p, e) = ifelse.(p.engaged .&& .!(p.saturation .!= 0 .&& p.saturation .== sign.(e)), e, zero(e))
function correction_reference(p, u, y)
    p.v === nothing && return y.u
    haskey(u, :saturation) || haskey(u, :engaged) || return p.v
    # A `v` given as a value is `Float64` where `y.u` is a `Dual`.
    ifelse.(p.engaged .&& p.saturation .== 0, y.u, convert(typeof(y.u), p.v))
end

"""The parameters `given` as values, checked, each broadcast to its type in `types`."""
function fixed_parameters(given::NamedTuple{names}, types; zero_legal::Bool) where {names}
    for name in names
        given[name] === nothing && name !== :v &&
            throw(ArgumentError("`$name` needs a value or `AsPort()`, and only `v` may be `nothing`"))
    end
    (; Tt, v, u_min, u_max) = given
    haskey(given, :τd) && check_time_constant(:τd, given.τd; zero_legal)
    check_time_constant(:Tt, Tt; zero_legal)
    v !== nothing && Tt !== AsPort() && any(isinf, Tt) && throw(ArgumentError(
        "`v` is followed at rate `1/Tt`, which an infinite `Tt` switches off; " *
        "give `Tt` finite in every channel, or as `AsPort()`"))
    u_min === AsPort() || u_max === AsPort() || all(u_min .<= u_max) ||
        throw(ArgumentError("`u_min` must not exceed `u_max`, not $u_min and $u_max"))
    # A `filter` and a `map` over the names would compile for each mix of ports.
    fixed_names, fixed_values = Symbol[], Any[]
    for name in names
        given[name] === AsPort() && continue
        push!(fixed_names, name)
        push!(fixed_values, fixed_value(types[name], given[name]))
    end
    NamedTuple{(fixed_names...,)}((fixed_values...,))
end
fixed_value(::Type{T}, value) where {T} = T(value .+ zero(T))
# Broadcasting an `Array` with an `SArray` compiles for 30 to 150 ms per shape.
fixed_value(::Type{T}, value::Array) where {T} = fixed_value(T, as_static(value))
fixed_value(::Type, ::Nothing) = nothing

"""
    AbstractPID{V, Fixed}

The abstract parent of the two PID
[library components](@ref g-library-component), which carries their shared
[ports](@ref g-port), outputs and parameters.

The two controllers are [`PID`](@ref) on the continuous [tier](@ref g-tier) and
[`DiscretePID`](@ref) on the discrete one. `AbstractPID` is an
[`AbstractAntiWindupController`](@ref).

`V` is the type of the signals and of every parameter but `saturation` and
`engaged`, `Float64` or an `SArray` of `Float64`. `Fixed` is the `NamedTuple`
type of the parameters given as values, in the order `saturation`, `engaged`,
`v`, `Kp`, `Ki`, `Kd`, `τd`, `Tt`, `u_min`, `u_max`, `b`, `c`.
"""
abstract type AbstractPID{V, Fixed} <: AbstractAntiWindupController{Fixed} end

signal_types(::AbstractPID{V}) where {V} = (r = V, y = V)
parameter_types(::Type{<:AbstractPID{V}}) where {V} =
    (saturation = saturation_type(V), engaged = channel_type(V, Bool), v = V,
     Kp = V, Ki = V, Kd = V, τd = V, Tt = V, u_min = V, u_max = V, b = V, c = V)
y_types(::AbstractPID{V}) where {V} = (u = V, u_raw = V)

"""The PID's shape type, the one the keywords given as values broadcast to."""
shape_type(given) = typeof(shape_zero(filter(value -> !(value isa Union{AsPort, Nothing}), Tuple(given))))

# Design: §5.4, §8.2, `pid_anti_windup.md`.
"""
    PID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf,
          b = 1.0, c = 0.0, saturation = 0, engaged = true, v = nothing) -> PID

A continuous [primitive](@ref g-primitive) that runs a PID controller with
anti-windup.

The inputs are the reference `r` and the measurement `y`, with the error
`e = r - y`. The outputs are `u_raw` and `u`, its clamp to `[u_min, u_max]`:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / τd

The [library component](@ref g-library-component) holds two continuous states.
`u_int` is the integral term, in the units of `u`, so a change of `Ki` makes no
jump in the command. `yf` is the weighted measurement `w = y - c r` through a
lag, `ẏf = (w - yf) / τd`. Both start at zero, so with a `Kd` a run that starts at a
nonzero `w` opens with a kick. To start at a trim, set `yf` to `w` in the
[condition](@ref g-condition), and `u_int` so that `u` is the trim's command.

The defaults give a P controller without limits. The setpoint weights `b` and `c`
multiply `r` alone. With the default `c = 0` a step in `r` makes no kick in the
derivative, and `c = 1` puts the derivative on the error.

Give a finite `Tt` with the limits. While `u` is clamped, the integral term is then
pulled back with that time constant. The default `Tt = Inf` switches the correction
off, and the integral term winds up. One law moves it:

    u̇_int = Ki e + (u - u_raw) / Tt

Three keywords change this law. [`AbstractAntiWindupController`](@ref) has the table
of the cases, with `ε` in the place of `e` and `ref` in that of `u`.

- `saturation` is the code of the path downstream, `1` where a larger `u` has no more
  effect, `-1` where a smaller one has none and `0` otherwise. A
  [`LimitedIntegrator`](@ref) and the discrete controllers publish such a code. While
  the code has the sign of `e`, the term `Ki e` is zero. This suits a positive `Ki`, so
  negate the code under a negative one.
- `engaged` is `true` while the controller is in command. While it is `false`, the term
  `Ki e` is zero. Without `v`, only the correction then moves the integral term.
- `v` is a value to follow, which takes the place of `u` in the law. If `saturation` or
  `engaged` is an input, it does so only while the code is nonzero or `engaged` is
  `false`. If neither is, it does so always.

To engage the controller without a bump, give `engaged` and `v` as
[`AsPort()`](@ref Redstone.Library.AsPort) and a short `Tt`. Wire to `v` the
command in force, such as the output of a [`Switch`](@ref) between this controller
and another. While not engaged, `u_raw` follows `v` with lag `Tt`, so it is already
there when the controller takes over.

Any parameter may be an input [port](@ref g-port) in place of a value. A gain
schedule wires the port `Kp` that `Kp = AsPort()` adds.
[`linearize`](@ref Redstone.linearize) sees the coupling through such a port, unless
a [`Freeze`](@ref) on the wire drops it. No port's value is checked, so keep a wired
`Tt` positive, and finite beside a `v`.

The ports `saturation`, `engaged`, `v`, `Ki` and `Tt` act on the integral term
alone, so each may be computed from the controller's own `u`. Any other input
computed from `u` with no state between closes an
[algebraic loop](@ref g-algebraic-loop) and is refused as an `AlgebraicCycle`.

The signals and the parameters are a `Float64`, or an `SArray` of `Float64` where a
keyword is an array. The keywords given as values broadcast to one shape, so one array,
as in `Kp = fill(2.0, 3)`, makes a vector controller. It works element by element, with
one `Int8` code and one `Bool` flag each.

A `u_min` above `u_max`, a `τd` or a `Tt` that is not positive, and a `v` with an
infinite `Tt`, the default included, are each refused as an `ArgumentError`, in any
channel.

# Keywords

- `Kp`: the proportional gain, negative with `Ki` and `Kd` where a larger `u` lowers
  `y`.
- `Ki`: the integral gain, in the units of `Kp` per second.
- `Kd`: the derivative gain, in the units of `Kp` times seconds.
- `τd`: the time constant of the derivative's lag, in seconds, positive.
- `Tt`: the time constant of the correction, in seconds, positive, `Inf` to switch
  it off.
- `u_min`: the lower limit of `u`.
- `u_max`: the upper limit of `u`.
- `b`: the setpoint weight in the proportional term.
- `c`: the setpoint weight in the derivative's weighted measurement.
- `saturation`: the code of the path downstream, `0` where it is free.
- `engaged`: `true` while the controller is in command.
- `v`: the value to follow, `nothing` for none.

See also [`DiscretePID`](@ref), [`AbstractPID`](@ref), [`LQRTracker`](@ref).
"""
struct PID{V <: Union{Float64, SArray{<:Tuple, Float64}}, Fixed} <: AbstractPID{V, Fixed}
    fixed::Fixed      # the parameters that are not ports, in roster order
end
function PID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf, b = 1.0, c = 0.0,
             saturation = 0, engaged = true, v = nothing)
    given = (; saturation, engaged, v, Kp, Ki, Kd, τd, Tt, u_min, u_max, b, c)
    V = shape_type(given)
    fixed = fixed_parameters(given, parameter_types(PID{V}); zero_legal = false)
    PID{V, typeof(fixed)}(fixed)
end

x_init(::PID{V}) where {V} = (u_int = zero(V), yf = zero(V))
function y_feedthrough(c::PID, (; x, u))
    p = merge(c.fixed, u)
    w = u.y - p.c .* u.r
    u_raw = p.Kp .* (p.b .* u.r - u.y) + x.u_int - p.Kd .* (w - x.yf) ./ p.τd
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function x_deriv(c::PID, (; x, u, y))
    p = merge(c.fixed, u)
    (u_int = p.Ki .* gated_error(p, u.r - u.y) + (correction_reference(p, u, y) - y.u_raw) ./ p.Tt,
     yf    = (u.y - p.c .* u.r - x.yf) ./ p.τd)
end

# Design: §6.3, §8.7, §13.8, D-515, `pid_anti_windup.md`.
# The component never reads its own published code, since its own windup is
# the correction's.
"""
    DiscretePID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf,
                  b = 1.0, c = 0.0, saturation = 0, engaged = true, v = nothing) -> DiscretePID

A discrete [primitive](@ref g-primitive) that runs a PID controller with
anti-windup.

This is [`PID`](@ref) on the discrete [tier](@ref g-tier), with the same inputs,
parameters and defaults. See `PID` for the anti-windup keywords, for how to engage
without a bump, and for parameters given as [ports](@ref g-port) by
[`AsPort`](@ref).

The inputs are the reference `r` and the measurement `y`, with the error
`e = r - y`. The outputs are `u_raw`, `u`, its clamp to `[u_min, u_max]`, and
`saturated`, the code of that clamp:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / (τd + Δt)

`Δt` is the [component](@ref g-component)'s own period. The discrete state has two
fields, the integral term `u_int` and `yf`, the weighted measurement `w = y - c r`
through a lag. Both start at zero, so a [condition](@ref g-condition) sets them at a
start away from zero, as in `PID`.
Each [tick](@ref g-tick) moves them:

    u_int⁺ = u_int + Δt Ki ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)
    yf⁺    = yf + Δt (w - yf) / (τd + Δt)

`ε` is `e` and `ref` is `u`, unless `saturation`, `engaged` or `v` changes them by the
table of [`AbstractAntiWindupController`](@ref). Give a finite `Tt` with the limits,
since the default `Tt = Inf` switches the correction off and the integral term winds up.

The lag and the correction are stable at every period. Unlike in `PID`, `τd` and `Tt`
may be zero. `τd = 0` makes the derivative the backward difference, and `Tt = 0`
makes the whole correction in one tick.

`saturated` is an `Int8`, `1` with `u_raw` at or above `u_max`, `-1` at or below
`u_min` and `0` between. In a cascade, wire it to the input `saturation` of the
outer controller, whose integral term then stops pushing this one further into its
limit. At a tick the two share, the outer controller takes the code of that same
tick. Negate the code where this controller's gains are negative, since a larger `r`
then lowers `u`.

An input computed from `u`, `u_raw` or `saturated` with no state between closes an
[algebraic loop](@ref g-algebraic-loop) and is refused as an `AlgebraicCycle`. The
ports `saturation`, `engaged`, `v`, `Ki` and `Tt` are exempt, as in `PID`. A
[`UnitDelay`](@ref) on the wire breaks such a loop, at one tick of delay.

The keywords given as values broadcast to one type as in `PID`, `Float64` or an
`SArray` of `Float64`. Over an `SArray` the law is componentwise, and `saturated`
holds one code per channel.

A `u_min` above `u_max`, a negative `τd` or `Tt`, and a `v` with an infinite `Tt`,
the default included, are each refused as an `ArgumentError`, in any channel.

# Keywords

- `Kp`: the proportional gain, negative with `Ki` and `Kd` where a larger `u` lowers
  `y`.
- `Ki`: the integral gain, in the units of `Kp` per second.
- `Kd`: the derivative gain, in the units of `Kp` times seconds.
- `τd`: the time constant of the derivative's lag, in seconds, `0` for the backward
  difference.
- `Tt`: the time constant of the correction, in seconds, `Inf` to switch it off and
  `0` to correct within one tick.
- `u_min`: the lower limit of `u`.
- `u_max`: the upper limit of `u`.
- `b`: the setpoint weight in the proportional term.
- `c`: the setpoint weight in the derivative's weighted measurement.
- `saturation`: the code of the path downstream, `1` at its upper limit, `-1` at
  its lower one and `0` free.
- `engaged`: `true` while the component is in command.
- `v`: the reference to follow, `nothing` for none.

See also [`AbstractPID`](@ref), [`DiscreteLQRTracker`](@ref).
"""
struct DiscretePID{V <: Union{Float64, SArray{<:Tuple, Float64}}, Fixed} <: AbstractPID{V, Fixed}
    fixed::Fixed      # the parameters that are not ports, in roster order
end
function DiscretePID(; Kp, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = Inf, u_min = -Inf, u_max = Inf, b = 1.0, c = 0.0,
                     saturation = 0, engaged = true, v = nothing)
    given = (; saturation, engaged, v, Kp, Ki, Kd, τd, Tt, u_min, u_max, b, c)
    V = shape_type(given)
    fixed = fixed_parameters(given, parameter_types(DiscretePID{V}); zero_legal = true)
    DiscretePID{V, typeof(fixed)}(fixed)
end

s_init(::DiscretePID{V}) where {V} = (u_int = zero(V), yf = zero(V))
y_types(::DiscretePID{V}) where {V} = (u = V, u_raw = V, saturated = saturation_type(V))
function y_feedthrough(c::DiscretePID, (; s, u, Δt))
    p = merge(c.fixed, u)
    deriv = (u.y - p.c .* u.r - s.yf) ./ (p.τd .+ Δt)
    u_raw = p.Kp .* (p.b .* u.r - u.y) + s.u_int - p.Kd .* deriv
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw, saturated = saturation_code.(u_raw, p.u_min, p.u_max))
end
function s_update(c::DiscretePID, (; s, u, y, Δt))
    p = merge(c.fixed, u)
    β = -expm1.(-Δt ./ p.Tt)
    (u_int = s.u_int + Δt .* p.Ki .* gated_error(p, u.r - u.y) + β .* (correction_reference(p, u, y) - y.u_raw),
     yf    = s.yf + Δt .* (u.y - p.c .* u.r - s.yf) ./ (p.τd .+ Δt))
end

# --- the LQR tracker (§13.7, §5.4, D-383) ---------------------------------------

"""
    AbstractLQRTracker{NX, NU, NZ, Fixed}

The abstract parent of the two LQR trackers, which carries their shared
[ports](@ref g-port), outputs and parameters.

The two trackers are [`LQRTracker`](@ref) on the continuous [tier](@ref g-tier)
and [`DiscreteLQRTracker`](@ref) on the discrete one. `AbstractLQRTracker` is an
[`AbstractAntiWindupController`](@ref).

`NX`, `NU` and `NZ` are the sizes of the plant state, the control input and the
command variables. `Fixed` is the `NamedTuple` type of the parameters given as
values, in the order `saturation`, `engaged`, `v`, `K_fbk`, `K_fwd`, `K_int`,
`x_trim`, `u_trim`, `z_trim`, `Tt`, `u_min`, `u_max`.
"""
abstract type AbstractLQRTracker{NX, NU, NZ, Fixed} <: AbstractAntiWindupController{Fixed} end

signal_types(::AbstractLQRTracker{NX, NU, NZ}) where {NX, NU, NZ} =
    (x = SVector{NX, Float64}, z = NoFeedthrough{SVector{NZ, Float64}}, z_ref = SVector{NZ, Float64})
parameter_types(::Type{<:AbstractLQRTracker{NX, NU, NZ}}) where {NX, NU, NZ} =
    (saturation = SVector{NU, Int8}, engaged = SVector{NU, Bool}, v = SVector{NU, Float64},
     K_fbk = SMatrix{NU, NX, Float64, NU * NX}, K_fwd = SMatrix{NU, NZ, Float64, NU * NZ},
     K_int = SMatrix{NU, NZ, Float64, NU * NZ},
     x_trim = SVector{NX, Float64}, u_trim = SVector{NU, Float64}, z_trim = SVector{NZ, Float64},
     Tt = SVector{NU, Float64}, u_min = SVector{NU, Float64}, u_max = SVector{NU, Float64})
"""The tracker's parameters a real gives, one value for every channel."""
const CHANNEL_PARAMETERS = (:saturation, :engaged, :v, :Tt, :u_min, :u_max)
y_types(::AbstractLQRTracker{NX, NU}) where {NX, NU} = (u = SVector{NU, Float64}, u_raw = SVector{NU, Float64})

"""The sizes `(NX, NU, NZ)` the values given carry, or throw an `ArgumentError`."""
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

"""
Throw an `ArgumentError` for a value whose size is not its type's in `types`; a
real passes for the `CHANNEL_PARAMETERS`.
"""
function check_shapes(types, given)
    for name in keys(types)
        value, shape = given[name], invokelatest(size, types[name])::Dims    # (see `_as_type`)
        value === AsPort() || name === :v && value === nothing || value isa Real && name in CHANNEL_PARAMETERS ||
            value isa AbstractArray && size(value) == shape || throw(ArgumentError(
                "`$name` is $(value isa AbstractArray ? join(size(value), '×') : "a scalar") " *
                "where $(join(shape, '×')) is needed"))
    end
    nothing
end

# Design: D-438, `lqr_tracker.md`.
"""
    LQRTracker(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
               x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
               z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
               saturation = 0, engaged = true, v = nothing) -> LQRTracker
    LQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                           x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                           z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                           saturation = 0, engaged = true, v = nothing) -> LQRTracker{NX, NU, NZ}

A continuous [primitive](@ref g-primitive) that runs an LQR tracker about a trim
point, with anti-windup.

The inputs are `x`, the plant state, `z`, the command variables, and `z_ref`,
their reference. The outputs are `u_raw` and `u`, its clamp to `[u_min, u_max]`
per channel:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

Design the gains outside, from [`trim!`](@ref Redstone.trim!) and
[`linearize`](@ref Redstone.linearize).

The [library component](@ref g-library-component) holds one continuous state, the
integral term `u_int`, stored as the field `x`. It is in the units of `u`, with
one channel per control input, and starts at zero. One law moves it:

    u̇_int = ε + (ref - u_raw) / Tt

By default `ε` is `e = K_int (z_ref - z)` and `ref` is `u`. Give a finite `Tt` with
the limits, so that the correction pulls the integral term back while `u` is clamped.
The default `Tt = Inf` switches it off, and the integral term winds up.

Three keywords change `ε` and `ref` in each channel, as in [`PID`](@ref). A channel
whose `saturation` code has the sign of its `e` takes a zero `ε`, and so does one not
`engaged`. Since `e` holds the gain `K_int`, a negative gain needs no negated code here,
unlike in `PID`. `v` is a value for `ref` to take in place of `u`. If `saturation`
or `engaged` is an input, `ref` is `v` only in a channel limited or not engaged. If
neither is, `ref` is `v` always.

To engage the tracker without a bump, give `engaged` and `v` as
[`AsPort()`](@ref Redstone.Library.AsPort) and a short `Tt`, and wire to `v` the
command in force. While not engaged, `u_raw` follows `v` with lag `Tt`.

Any parameter may be an input [port](@ref g-port) in place of a value, as a gain
schedule needs. `K_fbk = AsPort()` adds the input `K_fbk`, an
`SMatrix{NU, NX, Float64, NU * NX}`. `linearize` sees the coupling through such a
port, unless a [`Freeze`](@ref) on the wire drops it. No port's value is checked, so
keep a wired `Tt` positive, and finite beside a `v`.

Every signal is an `SVector`, one of length 1 included. `x` has length `NX`, `z` and
`z_ref` have `NZ`, and `u`, `u_raw`, `v`, `saturation` and `engaged` have `NU`. The
codes are `Int8`, the flags `Bool` and the rest `Float64`.

The first form reads the three sizes off the matrices and the trims given as values.
Where none carries a size, as when the gains are ports, use the second form. The
first is refused there as an `ArgumentError`.

The input `z` and the ports `saturation`, `engaged`, `v`, `K_int` and `Tt` act on the
integral term alone, so each may be computed from the tracker's own `u`. Any other
input computed from `u` with no state between closes an
[algebraic loop](@ref g-algebraic-loop) and is refused as an `AlgebraicCycle`.

A matrix or a vector of the wrong size, a `u_min` above `u_max`, a `Tt` that is not
positive, and a `v` with an infinite `Tt`, the default included, are each refused as
an `ArgumentError`, in any channel.

This tracker publishes no code of its own clamp, and [`DiscreteLQRTracker`](@ref)
does.

# Keywords

- `K_fbk`: the `NU × NX` feedback gain, any `AbstractMatrix` of reals.
- `K_fwd`: the `NU × NZ` feedforward gain, likewise.
- `K_int`: the `NU × NZ` integral gain, likewise, zero for no integral action.
- `x_trim`: the plant state at trim, a vector of length `NX`.
- `u_trim`: the control input at trim, a vector of length `NU`.
- `z_trim`: the command variables at trim, a vector of length `NZ`.
- `Tt`: the time constant of the correction, in seconds, positive, `Inf` to switch it
  off, a real or one per channel.
- `u_min`: the lower limit of `u`, a real or one per channel.
- `u_max`: the upper limit of `u`, a real or one per channel.
- `saturation`: the code of the path downstream, `1` at its upper limit, `-1` at its
  lower one and `0` free, a real or one per channel.
- `engaged`: `true` while the component is in command, one `Bool` or one per channel.
- `v`: the reference to follow, a real or one per channel, `nothing` for none.

See also [`DiscreteLQRTracker`](@ref), [`AbstractLQRTracker`](@ref).
"""
struct LQRTracker{NX, NU, NZ, Fixed} <: AbstractLQRTracker{NX, NU, NZ, Fixed}
    fixed::Fixed      # the parameters that are not ports, each at its type, in roster order
end
function LQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                saturation = 0, engaged = true, v = nothing) where {NX, NU, NZ}
    types = parameter_types(LQRTracker{NX, NU, NZ})
    given = (; saturation, engaged, v, K_fbk, K_fwd, K_int, x_trim, u_trim, z_trim, Tt, u_min, u_max)
    check_shapes(types, given)
    fixed = fixed_parameters(given, types; zero_legal = false)
    LQRTracker{NX, NU, NZ, typeof(fixed)}(fixed)
end
LQRTracker(; K_fbk, K_fwd, kw...) =
    LQRTracker{tracker_sizes("LQRTracker", (; K_fbk, K_fwd, kw...))...}(; K_fbk, K_fwd, kw...)

x_init(::LQRTracker{NX, NU}) where {NX, NU} = zero(SVector{NU, Float64})
function y_feedthrough(c::LQRTracker, (; x, u))
    p = merge(c.fixed, u)
    u_raw = p.u_trim + p.K_fwd * (u.z_ref - p.z_trim) - p.K_fbk * (u.x - p.x_trim) + x
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw)
end
function x_deriv(c::LQRTracker, (; x, u, y))
    p = merge(c.fixed, u)
    gated_error(p, p.K_int * (u.z_ref - u.z)) + (correction_reference(p, u, y) - y.u_raw) ./ p.Tt
end

# Design: §6.3, §13.8, D-515, `lqr_tracker.md`.
# The code of the tick's own `u_raw` is published and never read (see
# `DiscretePID`).
"""
    DiscreteLQRTracker(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                       x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                       z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                       saturation = 0, engaged = true, v = nothing) -> DiscreteLQRTracker
    DiscreteLQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                   x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                   z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                   saturation = 0, engaged = true, v = nothing) -> DiscreteLQRTracker{NX, NU, NZ}

A discrete [primitive](@ref g-primitive) that runs an LQR tracker about a trim
point, with anti-windup.

This is [`LQRTracker`](@ref) on the discrete [tier](@ref g-tier), with the same
inputs, parameters, defaults and two forms. See `LQRTracker` for the types and the
sizes, for how to engage without a bump, and for parameters given as
[ports](@ref g-port) by [`AsPort`](@ref).

The inputs are `x`, the plant state, `z`, the command variables, and `z_ref`,
their reference. The outputs are `u_raw`, `u`, its clamp to `[u_min, u_max]` per
channel, and `saturated`, the code of that clamp:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

The discrete state is the integral term `u_int`, stored as the field `s`. It has
one channel per control input and starts at zero. Each [tick](@ref g-tick) moves it,
with `Δt` the [component](@ref g-component)'s own period:

    u_int⁺ = u_int + Δt ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)

`ε` is `e = K_int (z_ref - z)` and `ref` is `u`, unless `saturation`, `engaged` or
`v` changes them in a channel, as in `LQRTracker`. Give a finite `Tt` with the
limits, since the default `Tt = Inf` switches the correction off and the integral
term winds up. The correction is stable at every period. Unlike in `LQRTracker`, `Tt`
may be zero, which makes the whole correction in one tick.

`saturated` is an `SVector{NU, Int8}`. Its code is `1` with `u_raw` at or above
`u_max`, `-1` at or below `u_min` and `0` between. In a cascade, wire it to the input
`saturation` of the outer controller, whose integral term then stops pushing this one
further into its limit. A scalar controller takes its channel through
[`Unpack`](@ref)`{Int8, NU}`. At a tick the two share, the outer controller takes the
code of that same tick. Negate the code of a channel whose `u` falls as the outer
controller's command rises.

An input computed from `u`, `u_raw` or `saturated` with no state between closes an
[algebraic loop](@ref g-algebraic-loop) and is refused as an `AlgebraicCycle`. The
input `z` and the ports `saturation`, `engaged`, `v`, `K_int` and `Tt` are exempt, as
in `LQRTracker`. A [`UnitDelay`](@ref) on the wire breaks such a loop, at one tick of
delay.

The refusals are those of `LQRTracker`, save that `Tt` is refused only when negative.

# Keywords

- `K_fbk`: the `NU × NX` feedback gain.
- `K_fwd`: the `NU × NZ` feedforward gain.
- `K_int`: the `NU × NZ` integral gain, zero for no integral action.
- `x_trim`: the plant state at trim.
- `u_trim`: the control input at trim.
- `z_trim`: the command variables at trim.
- `Tt`: the time constant of the correction per channel, in seconds, `Inf` to switch
  it off and `0` to correct within one tick.
- `u_min`: the lower limit of `u` per channel.
- `u_max`: the upper limit of `u` per channel.
- `saturation`: the code of the path downstream per channel, `1` at its
  upper limit, `-1` at its lower one and `0` free.
- `engaged`: `true` while the component is in command, per channel.
- `v`: the reference to follow per channel, `nothing` for none.

See also [`AbstractLQRTracker`](@ref), [`DiscretePID`](@ref).
"""
struct DiscreteLQRTracker{NX, NU, NZ, Fixed} <: AbstractLQRTracker{NX, NU, NZ, Fixed}
    fixed::Fixed      # the parameters that are not ports, each at its type, in roster order
end
function DiscreteLQRTracker{NX, NU, NZ}(; K_fbk, K_fwd, K_int = zero(SMatrix{NU, NZ, Float64}),
                                        x_trim = zero(SVector{NX, Float64}), u_trim = zero(SVector{NU, Float64}),
                                        z_trim = zero(SVector{NZ, Float64}), Tt = Inf, u_min = -Inf, u_max = Inf,
                                        saturation = 0, engaged = true, v = nothing) where {NX, NU, NZ}
    types = parameter_types(DiscreteLQRTracker{NX, NU, NZ})
    given = (; saturation, engaged, v, K_fbk, K_fwd, K_int, x_trim, u_trim, z_trim, Tt, u_min, u_max)
    check_shapes(types, given)
    fixed = fixed_parameters(given, types; zero_legal = true)
    DiscreteLQRTracker{NX, NU, NZ, typeof(fixed)}(fixed)
end
DiscreteLQRTracker(; K_fbk, K_fwd, kw...) =
    DiscreteLQRTracker{tracker_sizes("DiscreteLQRTracker", (; K_fbk, K_fwd, kw...))...}(; K_fbk, K_fwd, kw...)

s_init(::DiscreteLQRTracker{NX, NU}) where {NX, NU} = zero(SVector{NU, Float64})
y_types(::DiscreteLQRTracker{NX, NU}) where {NX, NU} =
    (u = SVector{NU, Float64}, u_raw = SVector{NU, Float64}, saturated = SVector{NU, Int8})
function y_feedthrough(c::DiscreteLQRTracker, (; s, u))
    p = merge(c.fixed, u)
    u_raw = p.u_trim + p.K_fwd * (u.z_ref - p.z_trim) - p.K_fbk * (u.x - p.x_trim) + s
    (u = clamp.(u_raw, p.u_min, p.u_max), u_raw = u_raw, saturated = saturation_code.(u_raw, p.u_min, p.u_max))
end
function s_update(c::DiscreteLQRTracker, (; s, u, y, Δt))
    p = merge(c.fixed, u)
    β = -expm1.(-Δt ./ p.Tt)
    s + Δt .* gated_error(p, p.K_int * (u.z_ref - u.z)) + β .* (correction_reference(p, u, y) - y.u_raw)
end
