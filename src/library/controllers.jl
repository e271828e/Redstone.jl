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

Each controller's law moves its integral term through two slots. `ε` is its
integrator's input `e` as the conditions pass it, and `ref` is the correction's
reference. This table fills them channel by channel, by the channel's case.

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

The inputs are `r` and `y`, with the error `e = r - y`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]`:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / τd

The [library component](@ref g-library-component) holds two continuous states.
`u_int` is the integral term. `yf` is the weighted measurement `w = y - c r`
through a lag, `ẏf = (w - yf) / τd`. One law moves the integral term:

    u̇_int = Ki ε + (ref - u_raw) / Tt

Three keywords, `saturation`, `engaged` and `v`, fill the slots `ε` and `ref`
over the error `e` by the table of [`AbstractAntiWindupController`](@ref). Each
is a value or, given as [`AsPort()`](@ref Redstone.Library.AsPort), an input.

`saturation` is an `Int8` code such as a [`LimitedIntegrator`](@ref) publishes
for the path downstream. It gates the error by sign. `engaged` is a `Bool` that
reads true while the component is in command. Not engaged, the error is gated to
zero whatever the code. Without `v`, a component not engaged freezes. `u_int`
then holds while the own clamp is free and back-calculates against it otherwise.

`v` is a value the path delivered or the selected command. It takes the place of
the own `u` as the correction's reference. If `saturation` or `engaged` is an
input, `v` is the reference only while the component is limited or not engaged,
and `u` while it is free. If neither is, `v` is the reference always. A component
not in command therefore follows the selected command at rate `1/Tt` and engages
without a bump. It chases a moving `v` with lag `Tt`, so a component out of
command wants a short `Tt`.

The default `Tt = Inf` follows nothing. A `v` with a `Tt` given as a value and
infinite in any channel is therefore refused as an `ArgumentError`. Following `v`
needs `Tt` spelled, or given as `AsPort()`, which leaves it to the component tree
to keep finite.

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
`Float64`, the broadcast of the keywords given as values. Over an `SArray`
the law is componentwise, and `saturation` is an `SArray` of `Int8` of `V`'s
shape and `engaged` one of `Bool`.

The keywords given as values broadcast to one `V`, so a scalar pairs with a
vector and integer values qualify. A vector PID with uniform gains spells at
least one keyword as a vector, `Kp = @SVector fill(2.0, 3)`.

Any parameter may be an input [port](@ref g-port) in place of a field, spelled
`Kp = AsPort()`. The port is named for the parameter and typed as the field would
be. It takes no part in the shape, so with no vector among the values, `V` is
`Float64`. Under a `Dual`
[activation](@ref g-activation), a parameter given as a port carries partials,
so a linearization sees the coupling through the port. A component tree that
wants it frozen at its plain `Float64` value routes the port through
[`Freeze`](@ref).

The ports only the integral term reads, `saturation`, `engaged`, `v`, `Ki` and
`Tt`, are declared [`NoFeedthrough`](@ref). They make no
[feedthrough](@ref g-feedthrough) edge, so `v` may be wired from a memoryless
function of the component's own `u`, such as a switch that selects it. Every
other input makes one. A port among `Kp`, `Kd`, `τd`, `u_min`,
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
- `saturation`: the code of the path downstream, `1` at its upper limit, `-1` at
  its lower one and `0` free.
- `engaged`: `true` while the component is in command.
- `v`: the reference to follow, `nothing` for none.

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

The [library component](@ref g-library-component) takes the parameters,
defaults, [ports](@ref g-port) and law of [`PID`](@ref) to the discrete
[tier](@ref g-tier). Two [store](@ref g-store) fields stand in for its
continuous states. `u_int` is the integral term, and `yf` is the weighted
measurement `w = y - c r` through a lag. `Δt` is the
[component](@ref g-component)'s own period.

The inputs are `r` and `y`, with the error `e = r - y`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]`:

    u_raw = Kp (b r - y) + u_int - Kd (w - yf) / (τd + Δt)

Each [tick](@ref g-tick) moves the lag by backward Euler,
`yf⁺ = yf + Δt (w - yf) / (τd + Δt)`. It moves the integral term by forward
Euler and the correction's exact step:

    u_int⁺ = u_int + Δt Ki ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)

`saturation`, `engaged` and `v`, each a value or an input, fill the slots `ε` and
`ref` by the table of [`AbstractAntiWindupController`](@ref).

A component not engaged freezes without `v` and follows it otherwise. If
`saturation` or `engaged` is an input, the reference falls back to `u` while the
component is free. If neither is, `v` is the reference always. All of this is as
in `PID`. The setpoint weights `b` and `c` multiply `r` alone, as in `PID`, and the
integral's error stays `e`.

A `v` with a `Tt` given infinite in any channel is refused as an
`ArgumentError`, as in `PID`. So is a `u_min` above `u_max`, both given as
values, and so is a `τd` or a `Tt` given as a value and negative in any channel.
Either may be zero.

The parameters, the inputs `r`, `y` and `v`, the outputs `u` and `u_raw` and the
store fields `u_int` and `yf` share one type, the parameter `V`, `Float64` or an
`SArray` of `Float64`. Over an `SArray` the law is componentwise, as in `PID`.
The keywords given as values broadcast to one `V` by the rule of `PID`. A
scalar therefore pairs with a vector, and a uniform vector gain spells one
keyword as a vector, `Kp = @SVector fill(2.0, 3)`.

Any parameter may be an input port, spelled `Kp = AsPort()` with
[`AsPort`](@ref), typed as the field would be and outside the shape. Under a `Dual`
[activation](@ref g-activation) the discrete tier does not run and holds its
`Float64` values, so a linearization sees no coupling through the port and a
[`Freeze`](@ref) on it changes nothing.

The backward Euler lag is stable at every period, and `τd = 0` is legal. `yf` is
then the previous weighted measurement, and the D term the backward difference
`(w - yf) / Δt`.

`β` is the exact step of the correction's relaxation over one period, so every
`Tt` is stable. `Tt = Inf` switches the correction off. `Tt = 0` is legal and
brings `u_raw` to the reference plus the tick's integral step `Δt Ki ε` by the
next tick, the clamping scheme as the limit of tracking. Not engaged with a `v`,
`Tt = 0` lands `u_raw` on the tick's `v` one tick later, exact for a
constant `v` while `r` and `y` hold.

A third output, `saturated`, publishes the `Int8` code of the component's own
clamp, an `SArray` of `Int8` of `V`'s shape over an array. The code is `1` with
`u_raw` at or above `u_max`, `-1` at or below `u_min` and `0` between. It comes
from stage 2 with `u_raw`, so it is the code of the tick's own command, and it
flips only on a tick [boundary](@ref g-boundary).

The code serves an outer controller in a cascade, wired to its input
`saturation`. At a tick the two share, the outer controller's update reads the
code of that tick's command. That input is `NoFeedthrough`, so the wire closes
no cycle through the outer controller's `u`.

The ports only the integral term reads are declared
[`NoFeedthrough`](@ref), as in `PID`, so `v` may be wired
from a memoryless function of the component's own `u`. A port the direct law
reads, computed memorylessly from `u`, `u_raw` or `saturated`, is refused as an
`AlgebraicCycle`. A [`UnitDelay`](@ref) on the code's wire breaks such a loop,
at one tick of delay.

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
their reference. Two outputs come from [stage 2](@ref g-stage-function), `u_raw`
and `u`, its clamp to `[u_min, u_max]` per channel:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

The [library component](@ref g-library-component) holds one continuous state,
the field `x`, written `u_int` below. It is the integral term in output units,
one channel per control input. One law moves it:

    u̇_int = ε + (ref - u_raw) / Tt

Three keywords, `saturation`, `engaged` and `v`, fill the slots `ε` and `ref`
over the integrator input `e = K_int (z_ref - z)`. They fill them channel by
channel, by the table of [`AbstractAntiWindupController`](@ref). Each is a value
or, given as [`AsPort()`](@ref Redstone.Library.AsPort), an input, as in [`PID`](@ref).

`saturation`, a code per channel from the path downstream, gates each channel
whose code agrees with the sign of its integrator input. `engaged`, a flag per
channel that reads true in command, zeroes the integrator input of a channel not
engaged whatever its code. Without `v`, a channel not engaged freezes, its own
clamp's correction alone moving it.

`v` is the correction's reference in place of the own `u`. If `saturation` or
`engaged` is an input, `v` is the reference in a channel only while it is limited
or not engaged. If neither is, `v` is the reference always. A channel not engaged
therefore converges to `v` at rate `1/Tt` and engagement is bumpless. The own
clamp is the correction's, and `Tt = Inf` switches it off.

A `v` with a `Tt` given as a value and infinite in any channel is refused as
an `ArgumentError`, as for `PID`. A `u_min` above `u_max`, both given as values,
is refused as an `ArgumentError`, and so is a `Tt` given as a value and not
positive in every channel. The default `Tt = Inf` passes.

The [ports](@ref g-port) are each an `SVector` at every size. `x` is an
`SVector{NX, Float64}`, `z` and `z_ref` are `SVector{NZ, Float64}`, and `u`,
`u_raw` and `v` are `SVector{NU, Float64}`. `saturation` is an
`SVector{NU, Int8}` and `engaged` an `SVector{NU, Bool}`.

Any parameter may be an input port in place of a field, spelled
`K_fbk = AsPort()` and typed as the field would be, an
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

The inputs only the integral term reads, `z` and the ports `saturation`,
`engaged`, `v`, `K_int` and `Tt`, are declared
[`NoFeedthrough`](@ref). They make no
[feedthrough](@ref g-feedthrough) edge, so `v` may be wired from a memoryless
function of the component's own `u`. Every other input makes one. An `x`
assembled from what the plant publishes from state closes no loop. A `z_ref`,
or a port the direct law reads, computed memorylessly from `u` is refused as an
`AlgebraicCycle`.

The component publishes no saturation code. The gains are designed outside, from
[`trim!`](@ref Redstone.trim!) and [`linearize`](@ref Redstone.linearize).

`K_int` and the trims default to zero. `saturation`, `engaged`, `v`, `Tt`,
`u_min` and `u_max` are each a real broadcast to the `NU` channels, or a vector
of length `NU`. Integer entries qualify.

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
- `saturation`: the code of the path downstream per channel, `1` at its
  upper limit, `-1` at its lower one and `0` free.
- `engaged`: `true` while the component is in command, per channel.
- `v`: the reference to follow per channel, `nothing` for none.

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

The [library component](@ref g-library-component) takes the parameters,
defaults, [ports](@ref g-port), outputs and law of [`LQRTracker`](@ref) to the
discrete [tier](@ref g-tier). One [store](@ref g-store) value, the field `s`,
stands in for its continuous state and is written `u_int` below. `Δt` is the
[component](@ref g-component)'s own period.

The inputs are `x`, `z` and `z_ref`. Two outputs come from
[stage 2](@ref g-stage-function), `u_raw` and `u`, its clamp to
`[u_min, u_max]` per channel:

    u_raw = u_trim + K_fwd (z_ref - z_trim) - K_fbk (x - x_trim) + u_int

Each [tick](@ref g-tick) moves the integral term by forward Euler and the
correction's exact step:

    u_int⁺ = u_int + Δt ε + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)

`saturation`, `engaged` and `v`, each a value or an input, fill the slots `ε`
and `ref` over the integrator input `e = K_int (z_ref - z)`. They fill them
channel by channel, by the table of [`AbstractAntiWindupController`](@ref).

A channel not engaged freezes without `v` and follows it otherwise. If
`saturation` or `engaged` is an input, the reference falls back to `u` in each
channel that is free. If neither is, `v` is the reference always. All of this is
as in `LQRTracker`.

A `v` with a `Tt` given infinite in any channel is refused as an
`ArgumentError`, as in `LQRTracker`. So is a `u_min` above `u_max`, both given
as values, and so is a `Tt` given as a value and negative in any channel.

Every `Tt` is stable. `Tt = Inf` switches the correction off. `Tt = 0` is legal
and brings `u_raw` to the reference plus the tick's integral step `Δt ε` by the
next tick. A channel not engaged with a `v` lands `u_raw` on the tick's `v`
one tick later, exact for a constant `v` while the direct terms hold.

The ports, the parameters and their types, the [`AsPort`](@ref) spelling,
the size inference and the explicit spelling, the second form, are those of
`LQRTracker`, and so are the refusals.

A third output, `saturated`, publishes the `Int8` code of the component's own
clamp per channel at `SVector{NU, Int8}`. The code is `1` with `u_raw` at or
above `u_max`, `-1` at or below `u_min` and `0` between. It comes from stage 2
with `u_raw`, so it is the code of the tick's own command, and it flips only on
a tick [boundary](@ref g-boundary).

The code serves an outer controller in a cascade, wired to its input
`saturation`, each channel reaching a scalar consumer through
[`Unpack`](@ref)`{Int8, NU}`. At a tick the two share, the outer controller's
update reads the code of that tick's command. That input is `NoFeedthrough`, so
the wire closes no cycle through the outer component's `u`.

The inputs only the integral term reads are declared
[`NoFeedthrough`](@ref), as in `LQRTracker`. A `z_ref`,
or a port the direct law reads, computed memorylessly from the component's own
`u`, `u_raw` or `saturated` is refused as an `AlgebraicCycle`, and `v` so wired
is not. A [`UnitDelay`](@ref) on the code's wire breaks such a loop, at one tick
of delay.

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
