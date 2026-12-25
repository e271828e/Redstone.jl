module Library

import ..Redstone: AbstractComponent, NoFeedthrough, Pinned, StateEvent, StopFlag, NO_STOP, STOP_REQUESTED,
    x_init, s_init, m_init, u_types, y_types, y_feedthrough, y_state, x_deriv, s_update,
    state_events, stop_reason
using StaticArrays: StaticArray, SArray, SMatrix, SVector, SOneTo, SUnitRange, similar_type
using LinearAlgebra: I
import ForwardDiff

# The standard component library (§8.2, §13.5, §13.7, D-313, D-437, D-438),
# written as a user's component file is. The import list above is its whole
# reach into the parent.

# --- the reset form (§5.3, D-141, D-437) ----------------------------------------

reset_ports(::Type{V}, ::Val{false}) where {V} = V
reset_ports(::Type{V}, ::Val{true}) where {V} = (u = V, reset = Bool)
data_input(u) = u
data_input(u::NamedTuple) = u.u
reset_guard(_, (; u)) = u.reset

# --- the keyword shape (§13.7, D-313) -------------------------------------------

# Design: §8.2.
"""The element count past which an array keyword's `SArray` compiles slowly for no gain."""
const STATIC_WARN_LENGTH = 512

function as_static(v::AbstractArray)
    length(v) > STATIC_WARN_LENGTH && @warn "an array keyword of $(length(v)) elements becomes an " *
        "`SArray`, which compiles slowly past $STATIC_WARN_LENGTH and runs no faster than a plain array " *
        "(§8.2)" maxlog = 1
    SArray{Tuple{size(v)...}}(v)
end
as_static(v) = v

# Not `promote`, which throws on `(1.0, SVector(1.0, 2.0))`, and the PID's
# scalar defaults sit beside a vector `Kp`.
"""
The `Float64` zero of the shape the values of `given` broadcast to, or a
`DimensionMismatch`.
"""
shape_zero(given) = Float64.(reduce((a, b) -> a .+ b, map(zero ∘ as_static, given); init = 0.0))

"""The values of `given`, each broadcast to their common shape and made `Float64`."""
function broadcast_keywords(given)
    shape = shape_zero(given)
    map(v -> Float64.(as_static(v) .+ shape), given)
end

# --- the keyword checks and the saturation code (§13.7, D-313) -----------------

"""The port type of a per-channel `T` over `V`, one `T` per component."""
channel_type(::Type{V}, ::Type{T}) where {V <: Real, T} = T
channel_type(::Type{V}, ::Type{T}) where {V <: StaticArray, T} = similar_type(V, T)
saturation_type(::Type{V}) where {V} = channel_type(V, Int8)

saturation_code(q, lower, upper) = q >= upper ? Int8(1) : q <= lower ? Int8(-1) : Int8(0)

"""Throw an `ArgumentError` unless `lower` is below `upper` in every channel."""
check_limits(lower, upper) =
    all(lower .< upper) || throw(ArgumentError("`lower` must be below `upper`, not $lower and $upper"))

"""
Throw an `ArgumentError` unless `value` is `AsPort()` or positive in every
channel, non-negative under `zero_legal`.
"""
function check_time_constant(name, value; zero_legal::Bool = false)
    value === AsPort() || all(zero_legal ? value .>= 0 : value .> 0) || throw(ArgumentError(
        "`$name` must be $(zero_legal ? "non-negative" : "positive") in every channel, not $value"))
    nothing
end

# --- the events of a channel (§5.2, §10.4) --------------------------------------

# `x[1]` reads a scalar as its own one channel, and only the write needs both
# methods.
set_channel(x::Real, value, _) = oftype(x, value)
set_channel(x::StaticArray, value, i) = Base.setindex(x, value, i)

"""
The state events of the `(guard, handler, localized)` triples `laws`, one per
channel of `V` passed as each half's last argument, their names ending in it over an array.
"""
channel_events(::Type{V}, laws) where {V <: Real} = map(law -> channel_event(law, 1), laws)
channel_events(::Type{V}, laws) where {V <: StaticArray} =
    (; (Symbol(name, :_, i) => channel_event(law, i) for (name, law) in pairs(laws) for i in 1:length(V))...)
function channel_event((guard, handler, localized), i)
    form = guard_form(guard, localized)
    StateEvent((c, bundle) -> form(c, bundle, i), (c, bundle) -> handler(c, bundle, i); localized)
end

"""The sign-form `guard`, or its `Bool` form for an event that is not `localized`."""
guard_form(guard, localized) = localized ? guard : (c, bundle, i) -> guard(c, bundle, i) >= 0

include("library/junctions.jl")
include("library/sources.jl")
include("library/continuous.jl")
include("library/linear.jl")
include("library/discontinuities.jl")
include("library/discrete.jl")
include("library/controllers.jl")

end # module Library
