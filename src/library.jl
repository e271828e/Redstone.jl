module Library

import ..Redstone: AbstractComponent, NoFeedthrough, Pinned, StateEvent, StopFlag, NO_STOP, STOP_REQUESTED,
    x_init, s_init, m_init, u_types, y_types, y_feedthrough, y_state, x_deriv, s_update,
    state_events, stop_reason
using StaticArrays: StaticArray, SArray, SMatrix, SVector, SOneTo, SUnitRange, similar_type
using LinearAlgebra: I
import ForwardDiff

# The standard component library (§13.7, D-313). Written as a user's component
# file is: the import list above is its whole reach into the parent, so every
# library component here is an ordinary one the framework knows nothing of.

# The components are in the files under `library/`, grouped as the inventory
# groups them. The helpers that more than one file calls are here, ahead of the
# includes.

# Every component here declares a lone state field or mode bare, and a
# stateless one `nothing` (§8.2, D-438). A side with one port declares it bare,
# its face `u` or `y` (§13.5, §13.7, D-437). A side with two or more ports stays
# named. So do the outputs of `Fields` at any count, since its fields name them,
# and the inputs of `Junction` and the outputs of `Unpack`, `in1` and `out1` at one.

# --- the reset form (§5.3, D-141, D-437) ----------------------------------------

# A component's reset form, `R = true`, names its input side `(u, reset)` and
# keeps the data port's face `u` (D-437); the plain form is bare. `data_input` reads
# the data port under either form, and `reset_guard` is the continuous
# components' guard.
reset_ports(::Type{V}, ::Val{false}) where {V} = V
reset_ports(::Type{V}, ::Val{true}) where {V} = (u = V, reset = Bool)
data_input(u) = u
data_input(u::NamedTuple) = u.u
reset_guard(_, (; u)) = u.reset

# --- the keyword shape (§13.7, D-313) -------------------------------------------

# The element count past which an array keyword's `SArray` compiles slowly in
# every stage that touches it and gains nothing over a plain array; §8.2's
# "few KB comfortable" at `Float64`.
const STATIC_WARN_LENGTH = 512

# A keyword given as any array becomes the `SArray` of its size, so a plain
# `Vector`, an `MVector` or a `Diagonal` qualify; a scalar keeps its kind.
function as_static(v::AbstractArray)
    length(v) > STATIC_WARN_LENGTH && @warn "an array keyword of $(length(v)) elements becomes an " *
        "`SArray`, which compiles slowly past $STATIC_WARN_LENGTH and runs no faster than a plain array " *
        "(§8.2)" maxlog = 1
    SArray{Tuple{size(v)...}}(v)
end
as_static(v) = v

# The zero of the shape a set of values broadcast to, the sum of their zeros as
# `Float64`, so a scalar pairs with a static array; two lengths are Julia's
# `DimensionMismatch`. `promote` cannot serve, since `promote(1.0, SVector(1.0, 2.0))`
# throws, and the PID's scalar defaults must sit beside a vector `Kp`.
shape_zero(given) = Float64.(reduce((a, b) -> a .+ b, map(zero ∘ as_static, given); init = 0.0))

# The keywords of one `V`, each broadcast to their one shape and made `Float64`,
# so integer values and plain arrays qualify; `V` is the shape's type.
function broadcast_keywords(given)
    shape = shape_zero(given)
    map(v -> Float64.(as_static(v) .+ shape), given)
end

# --- the keyword checks and the saturation code (§13.7, D-313) -----------------

# The port type of a per-channel value of type `T` over `V`: one `T` per
# component. A saturation code is one `Int8` per component.
channel_type(::Type{V}, ::Type{T}) where {V <: Real, T} = T
channel_type(::Type{V}, ::Type{T}) where {V <: StaticArray, T} = similar_type(V, T)
saturation_type(::Type{V}) where {V} = channel_type(V, Int8)

saturation_code(q, lower, upper) = q >= upper ? Int8(1) : q <= lower ? Int8(-1) : Int8(0)

# A limited integrator needs a range to move in, so equal limits are refused.
check_limits(lower, upper) =
    all(lower .< upper) || throw(ArgumentError("`lower` must be below `upper`, not $lower and $upper"))

# A time constant given as a value is positive in every channel, or, where the
# tier makes zero a legal limit, not negative; `Inf` passes either. One given as
# `AsPort()` is the model's to keep so. A zero `τ`, `τd` or `Tt` divides the
# continuous law by zero at the first step, and a negative one diverges silently.
function check_time_constant(name, value; zero_legal::Bool = false)
    value === AsPort() || all(zero_legal ? value .>= 0 : value .> 0) || throw(ArgumentError(
        "`$name` must be $(zero_legal ? "non-negative" : "positive") in every channel, not $value"))
    nothing
end

include("library/junctions.jl")
include("library/sources.jl")
include("library/continuous.jl")
include("library/linear.jl")
include("library/discontinuities.jl")
include("library/discrete.jl")
include("library/controllers.jl")

end # module Library
