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
