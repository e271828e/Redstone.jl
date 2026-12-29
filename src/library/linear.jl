# The library's linear systems (§13.7): the state space and the transfer
# function, their discrete twins and the discretized form of either, which the
# inventory lists under the discrete tier.

# --- the linear systems (§13.7, §5.3, D-313) ------------------------------------

# Design: §5.3, D-437.
"""
    AbstractLinearSystem{FT}

The abstract parent of the continuous linear
[library components](@ref g-library-component), which carries their
[stages](@ref g-stage-function) and their [feedthrough](@ref g-feedthrough)
class.

`FT` is the feedthrough class, whether the system has feedthrough. It is `false`
when the direct term is zero and the output comes from stage 1. It is `true`
when the direct term is nonzero and the output comes from stage 2. Every linear
system has the input `u` and the output `y`.

See also [`StateSpace`](@ref), [`TransferFunction`](@ref),
[`AbstractDiscreteLinearSystem`](@ref).
"""
abstract type AbstractLinearSystem{FT} <: AbstractComponent end

port_type(width) = width == 1 ? Float64 : SVector{width, Float64}
as_vector(v::Real) = SVector(v)
as_vector(v::SVector) = v
as_port(v::SVector{1}) = v[1]
as_port(v::SVector) = v

x_init(c::AbstractLinearSystem) = realization(c).x0
u_types(c::AbstractLinearSystem) = port_type(size(realization(c).B, 2))
y_types(c::AbstractLinearSystem) = port_type(size(realization(c).C, 1))
function x_deriv(c::AbstractLinearSystem, (; x, u))
    (; A, B) = realization(c)
    A * x + B * as_vector(u)
end
y_state(c::AbstractLinearSystem{false}, (; x)) = as_port(realization(c).C * x)
function y_feedthrough(c::AbstractLinearSystem{true}, (; x, u))
    (; C, D) = realization(c)
    as_port(C * x + D * as_vector(u))
end

# Design: §5.3, §5.5, §7.2, D-437, `linear_systems.md`.
"""
    StateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
               D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
               x0 = zeros(size(A, 1))) -> StateSpace

A continuous [primitive](@ref g-primitive) that runs a linear system given in
state-space form.

The input is `u` and the output `y`. The one continuous state `x` starts at `x0`:

    ẋ = A x + B u
    y = C x + D u

`u` is a `Float64` when `n_u` is one and an `SVector{n_u, Float64}` otherwise, and
`y` likewise by `n_y`. The state is an `SVector` at every size.

With `D` zero, the default, the component has no
[feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop). With a nonzero `D` it has feedthrough,
and a loop closed on it through a memoryless path is refused as `AlgebraicCycle`.

A matrix can be any `AbstractMatrix` of reals, and is converted to a static one of
`Float64`. A matrix that does not fit the others is refused as an `ArgumentError`.
So are an `x0` of the wrong length and an `A` of size zero, which makes a gain.

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `x0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.

See also [`TransferFunction`](@ref), [`Discretized`](@ref).
"""
struct StateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractLinearSystem{FT}
    A::SMatrix{NX, NX, Float64, LA}
    B::SMatrix{NX, NU, Float64, LB}
    C::SMatrix{NY, NX, Float64, LC}
    D::SMatrix{NY, NU, Float64, LD}
    x0::SVector{NX, Float64}
end
StateSpace(A::SMatrix{NX, NX, Float64}, B::SMatrix{NX, NU, Float64}, C::SMatrix{NY, NX, Float64},
           D::SMatrix{NY, NU, Float64}, x0::SVector{NX, Float64}) where {NX, NU, NY} =
    StateSpace{NX, NU, NY, !iszero(D), NX * NX, NX * NU, NY * NX, NY * NU}(A, B, C, D, x0)
StateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
           D::AbstractMatrix = zeros(size(C, 1), size(B, 2)), x0 = zeros(size(A, 1))) =
    invokelatest(StateSpace, static_system(A, B, C, D, x0)...)::StateSpace    # (see `_as_type`)

"""
Check the matrices and the initial state against each other and return them
static, or throw an `ArgumentError`.
"""
function static_system(A, B, C, D, x0, initial_keyword = "x0")
    size(A, 1) == 0 && throw(ArgumentError(
        "a state space with no state is a gain, which is written in a stage body, not a library component"))
    n_x, n_u, n_y = size(A, 1), size(B, 2), size(C, 1)
    for (name, matrix, shape) in (("A", A, (n_x, n_x)), ("B", B, (n_x, n_u)),
                                  ("C", C, (n_y, n_x)), ("D", D, (n_y, n_u)))
        size(matrix) == shape ||
            throw(ArgumentError("`$name` is $(join(size(matrix), '×')) where $(join(shape, '×')) is needed"))
    end
    x0 isa Real && n_x == 1 || x0 isa AbstractVector && length(x0) == n_x ||
        throw(ArgumentError("`$initial_keyword` has length $(length(x0)) where `A` asks for $n_x"))
    (SMatrix{n_x, n_x, Float64}(A), SMatrix{n_x, n_u, Float64}(B), SMatrix{n_y, n_x, Float64}(C),
     SMatrix{n_y, n_u, Float64}(D), SVector{n_x, Float64}(x0...))
end
realization(c::StateSpace) = c

# Design: `linear_systems.md`.
"""
The controllable canonical form `(; A, B, C, D)` of `num / den`, coefficients
highest power first.
"""
function realize(num, den)
    order = length(den) - 1
    padded = [zeros(order + 1 - length(num)); collect(num)] ./ den[1]
    monic = collect(den) ./ den[1]
    direct = padded[1]
    num_tail = padded[2:end] .- direct .* monic[2:end]    # b̃_{n-1} … b̃_0, the direct term subtracted
    den_tail = monic[2:end]                                # a_{n-1} … a_0
    A = SMatrix{order, order, Float64}([zeros(order - 1) I(order - 1); -reverse(den_tail)'])
    B = SMatrix{order, 1, Float64}([zeros(order - 1); 1])
    C = SMatrix{1, order, Float64}(reverse(num_tail)')
    D = SMatrix{1, 1, Float64}(direct)
    (; A, B, C, D)
end

# The pairing is by a tolerance relative to the root. A check on the expanded
# coefficients' imaginary parts misreads the rounding of a long product, and
# exact conjugate sets of ten pairs were refused.
"""
The coefficients, highest power first, of the monic polynomial with `roots`, or
throw an `ArgumentError` for a complex root with no conjugate.
"""
function coefficients_from_roots(roots, name)
    unpaired = collect(Complex{Float64}, roots)
    while !isempty(unpaired)
        root = pop!(unpaired)
        abs(imag(root)) <= 1e-12 * abs(root) && continue
        partner = findfirst(other -> abs(other - conj(root)) <= 1e-12 * abs(root), unpaired)
        partner === nothing && throw(ArgumentError(
            "`$name` are not real or in conjugate pairs: $root has no conjugate"))
        deleteat!(unpaired, partner)
    end
    coefficients = [1.0 + 0.0im]
    for root in roots
        coefficients = [coefficients; 0.0] .- root .* [0.0; coefficients]
    end
    real.(coefficients)
end

# The constructors' keyword `zeros` shadows `Base.zeros` in their bodies, so
# they never call it. This helper's parameters take other names.
"""
Resolve the two spellings of a transfer function to `(num, den)`, or throw an
`ArgumentError`.
"""
function transfer_coefficients(num, den, zero_roots, pole_roots, gain)
    by_coefficients = num !== nothing || den !== nothing
    by_roots = zero_roots !== nothing || pole_roots !== nothing || gain !== nothing
    by_coefficients && by_roots && throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`, not both spellings"))
    by_roots || (num !== nothing && den !== nothing) || throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`"))
    if by_roots
        num, den = root_coefficients(zero_roots, pole_roots, gain)
    end
    length(den) < 2 && throw(ArgumentError(
        "a transfer function of order zero is a gain, which is written in a stage body, not a library component"))
    length(num) <= length(den) || throw(ArgumentError(
        "`num` has $(length(num)) coefficients where `den` has $(length(den)), an improper transfer function"))
    iszero(first(den)) && throw(ArgumentError("the leading coefficient of `den` is zero"))
    num, den
end
function root_coefficients(zero_roots, pole_roots, gain)
    pole_roots === nothing && throw(ArgumentError("`zeros` or `gain` is given without `poles`"))
    gain === nothing || gain isa Real || throw(ArgumentError("`gain` is $gain where a real number is needed"))
    zero_roots = something(zero_roots, ())
    length(zero_roots) <= length(pole_roots) || throw(ArgumentError(
        "$(length(zero_roots)) zeros over $(length(pole_roots)) poles, an improper transfer function"))
    something(gain, 1.0) .* coefficients_from_roots(zero_roots, "zeros"), coefficients_from_roots(pole_roots, "poles")
end

# Design: §5.3, D-437, `linear_systems.md`.
# The `nothing` defaults tell the two spellings apart; the root spelling's
# `gain` is `1.0`.
"""
    TransferFunction(; num, den, u0 = 0.0) -> TransferFunction
    TransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> TransferFunction

A continuous [primitive](@ref g-primitive) that runs a single-input,
single-output linear system given by its transfer function in `s`.

The input `u` and the output `y` are both `Float64`. The first form takes the
coefficients, highest power first:

    G(s) = (num[1] sᵐ + … + num[end]) / (den[1] sⁿ + … + den[end])

The second takes the roots, real or complex:

    G(s) = gain (s - zeros[1]) … (s - zeros[end]) / ((s - poles[1]) … (s - poles[end]))

The component starts at rest, or, with `u0` given, at the steady state for the
constant input `u0`, where `y` is `G(0) u0`. There is no `x0`. The state `x` is
that of the controllable canonical form, not the output and its derivatives.

With a numerator of lower degree than the denominator, the component has no
[feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop). With one of equal degree it has
feedthrough, and a loop closed on it through a memoryless path is refused as
`AlgebraicCycle`.

These are refused as an `ArgumentError`.

- The two forms mixed.
- A complex root without its conjugate, since the coefficients are real.
- A `num` longer than `den`, or more zeros than poles, which is improper.
- A `den` of fewer than two coefficients, or no pole, which makes a gain.
- A `den` whose leading coefficient is zero.
- A nonzero `u0` with a pole at the origin, which has no steady state.

# Keywords

- `num`: the numerator's coefficients, highest power first, as a tuple or a
  vector of reals.
- `den`: the denominator's coefficients, highest power first, likewise.
- `zeros`: the zeros, real or complex, as a tuple or a vector; none by default.
- `poles`: the poles, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.

See also [`StateSpace`](@ref), [`DiscreteTransferFunction`](@ref),
[`Discretized`](@ref).
"""
struct TransferFunction{N, FT, M, K, LA} <: AbstractLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::StateSpace{N, 1, 1, FT, LA, N, N, 1}
end
TransferFunction(num::NTuple{M, Float64}, den::NTuple{K, Float64},
                 realization::StateSpace{N, 1, 1, FT, LA}) where {M, K, N, FT, LA} =
    TransferFunction{N, FT, M, K, LA}(num, den, realization)
function TransferFunction(; num = nothing, den = nothing, zeros = nothing, poles = nothing,
                            gain = nothing, u0 = 0.0)
    num, den = transfer_coefficients(num, den, zeros, poles, gain)
    iszero(u0) || !iszero(last(den)) ||
        throw(ArgumentError("`u0` is $u0 where `den` has a pole at the origin, which has no steady state"))
    (; A, B, C, D) = realize(num, den)
    forced = B * SVector(float(u0))
    x0 = iszero(u0) ? zero(forced) : -(A \ forced)
    TransferFunction(Float64.(Tuple(num)), Float64.(Tuple(den)), StateSpace(A, B, C, D, x0))
end
realization(c::TransferFunction) = c.realization

# --- the discrete linear systems (§13.7, §5.3, D-313) ---------------------------

# Design: §5.3, D-437.
# `held(c)` gives the shapes, `C`, `D` and the initial state, which no period
# changes; its `A` and `B` are continuous for a discretized system. Only the
# state update reads `realization(c, Δt)`.
"""
    AbstractDiscreteLinearSystem{FT}

The abstract parent of the discrete linear
[library components](@ref g-library-component), which carries their
[stages](@ref g-stage-function) and their [feedthrough](@ref g-feedthrough)
class.

The discrete linear systems are the twins of the [`AbstractLinearSystem`](@ref)
family on the discrete [tier](@ref g-tier). `FT` is the feedthrough class, as on
`AbstractLinearSystem`, whether the system has feedthrough. It is `false` when
the direct term is zero and the output comes from stage 1. It is `true` when the
direct term is nonzero and the output comes from stage 2.

Every discrete linear system has the input `u` and the output `y`.

See also [`DiscreteStateSpace`](@ref), [`DiscreteTransferFunction`](@ref),
[`Discretized`](@ref).
"""
abstract type AbstractDiscreteLinearSystem{FT} <: AbstractComponent end

s_init(c::AbstractDiscreteLinearSystem)  = initial_state(held(c))
u_types(c::AbstractDiscreteLinearSystem) = port_type(size(held(c).B, 2))
y_types(c::AbstractDiscreteLinearSystem) = port_type(size(held(c).C, 1))
function s_update(c::AbstractDiscreteLinearSystem, (; s, u, Δt))
    (; A, B) = realization(c, Δt)
    A * s + B * as_vector(u)
end
y_state(c::AbstractDiscreteLinearSystem{false}, (; s)) = as_port(held(c).C * s)
function y_feedthrough(c::AbstractDiscreteLinearSystem{true}, (; s, u))
    (; C, D) = held(c)
    as_port(C * s + D * as_vector(u))
end

# Design: §5.3, §5.5, §8.7, §9.4, D-263, D-437, D-438, `linear_systems.md`.
"""
    DiscreteStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                       D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
                       s0 = zeros(size(A, 1))) -> DiscreteStateSpace

A discrete [primitive](@ref g-primitive) that runs a linear system given in
discrete state-space form.

The input is `u` and the output `y`. The one [store](@ref g-store) value, `s`,
starts at `s0` and advances once per [tick](@ref g-tick):

    s⁺ = A s + B u
    y  = C s + D u

The matrices hold for the period they were designed at. The component runs at the
period its [rate scope](@ref g-rate-scope) gives it, and cannot check that the two
agree. For a system that follows its period, use [`Discretized`](@ref).

`u` is a `Float64` when `n_u` is one and an `SVector{n_u, Float64}` otherwise, and
`y` likewise by `n_y`.

With `D` zero, the default, the component has no
[feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop). With a nonzero `D` it has feedthrough.
The conversions and the refusals are those of [`StateSpace`](@ref).

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `s0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.
"""
struct DiscreteStateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractDiscreteLinearSystem{FT}
    A::SMatrix{NX, NX, Float64, LA}
    B::SMatrix{NX, NU, Float64, LB}
    C::SMatrix{NY, NX, Float64, LC}
    D::SMatrix{NY, NU, Float64, LD}
    s0::SVector{NX, Float64}
end
DiscreteStateSpace(A::SMatrix{NX, NX, Float64}, B::SMatrix{NX, NU, Float64}, C::SMatrix{NY, NX, Float64},
                   D::SMatrix{NY, NU, Float64}, s0::SVector{NX, Float64}) where {NX, NU, NY} =
    DiscreteStateSpace{NX, NU, NY, !iszero(D), NX * NX, NX * NU, NY * NX, NY * NU}(A, B, C, D, s0)
DiscreteStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                   D::AbstractMatrix = zeros(size(C, 1), size(B, 2)), s0 = zeros(size(A, 1))) =
    DiscreteStateSpace(static_system(A, B, C, D, s0, "s0")...)

initial_state(system::DiscreteStateSpace) = system.s0
initial_state(system::StateSpace) = system.x0
held(c::DiscreteStateSpace) = c
realization(c::DiscreteStateSpace, _) = c

"""
    DiscreteTransferFunction(; num, den, u0 = 0.0) -> DiscreteTransferFunction
    DiscreteTransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> DiscreteTransferFunction

A discrete [primitive](@ref g-primitive) that runs a single-input, single-output
linear system given by its transfer function in `z`.

The input `u` and the output `y` are both `Float64`. The first form takes the
coefficients, highest power of `z` first:

    G(z) = (num[1] zᵐ + … + num[end]) / (den[1] zⁿ + … + den[end])

The second takes the roots in `z`, real or complex, as [`TransferFunction`](@ref)
does in `s`.

`filter(b, a)` takes coefficients in powers of `z⁻¹` instead. The two conventions
agree only when `num` and `den` have the same length, so pad the shorter of `b`
and `a` with zeros at its end.

The coefficients hold for the period they were designed at. The component runs at
the period its [rate scope](@ref g-rate-scope) gives it, and cannot check that the
two agree. For a system that follows its period, use [`Discretized`](@ref).

The component starts at rest, or, with `u0` given, at the steady state for the
constant input `u0`, where `y` is `G(1) u0`.

With a numerator of lower degree than the denominator, the component has no
[feedthrough](@ref g-feedthrough), so it breaks an
[algebraic loop](@ref g-algebraic-loop). With one of equal degree it has
feedthrough.

The refusals are those of `TransferFunction`, except that a nonzero `u0` is
refused with a pole at `z = 1`, to within rounding, and not at the origin.

# Keywords

- `num`: the numerator's coefficients, highest power of `z` first, as a tuple or
  a vector of reals.
- `den`: the denominator's coefficients, highest power of `z` first, likewise.
- `zeros`: the zeros in `z`, real or complex, as a tuple or a vector; none by
  default.
- `poles`: the poles in `z`, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.

See also [`DiscreteStateSpace`](@ref).
"""
struct DiscreteTransferFunction{N, FT, M, K, LA} <: AbstractDiscreteLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::DiscreteStateSpace{N, 1, 1, FT, LA, N, N, 1}
end
function DiscreteTransferFunction(; num = nothing, den = nothing, zeros = nothing, poles = nothing,
                                    gain = nothing, u0 = 0.0)
    num, den = transfer_coefficients(num, den, zeros, poles, gain)
    monic = collect(den) ./ first(den)
    iszero(u0) || abs(sum(monic)) > 1e-12 * sum(abs, monic) ||
        throw(ArgumentError("`u0` is $u0 where `den` has a pole at `z = 1`, which has no steady state"))
    (; A, B, C, D) = realize(num, den)
    forced = B * SVector(float(u0))
    s0 = iszero(u0) ? zero(forced) : (I - A) \ forced
    DiscreteTransferFunction(Float64.(Tuple(num)), Float64.(Tuple(den)), DiscreteStateSpace(A, B, C, D, s0))
end
held(c::DiscreteTransferFunction) = c.realization
realization(c::DiscreteTransferFunction, _) = c.realization

# Design: §6.3, §8.7, §9.4, D-263, `linear_systems.md`.
"""
    Discretized(continuous::AbstractLinearSystem) -> Discretized

A discrete [primitive](@ref g-primitive) that runs a continuous linear system
through a zero-order hold at each [tick](@ref g-tick).

The [library component](@ref g-library-component) runs `continuous`, a
[`StateSpace`](@ref) or a [`TransferFunction`](@ref), on the discrete
[tier](@ref g-tier), as in
`Discretized(TransferFunction(num = (1,), den = (0.5, 1)))`. At each tick it
takes the zero-order hold

    A_d = e^{A Δt}        B_d = (∫₀^Δt e^{Aτ} dτ) B

with `C` and `D` unchanged. The hold is exact for an input held constant over
each period, so the samples are the continuous system's own. A design that wants
Tustin's frequency response discretizes externally and uses
[`DiscreteTransferFunction`](@ref) or [`DiscreteStateSpace`](@ref).

`Δt` is the [component](@ref g-component)'s own period, so the component follows
the rate its [rate scope](@ref g-rate-scope) gives it. It carries no period of
its own, where a `DiscreteStateSpace` presupposes one.

The [feedthrough](@ref g-feedthrough) class, the [ports](@ref g-port) and the
initial state are the continuous system's, the state in its coordinates.

See also [`AbstractDiscreteLinearSystem`](@ref).
"""
struct Discretized{FT, S <: AbstractLinearSystem{FT}} <: AbstractDiscreteLinearSystem{FT}
    continuous::S
end
held(c::Discretized) = realization(c.continuous)
realization(c::Discretized, Δt) = zero_order_hold(held(c), Δt)
# Assembled by `vcat` and `hcat`: the bracket spelling goes through a static
# `hvcat` that allocates on every call.
function zero_order_hold((; A, B, C, D)::StateSpace{NX, NU}, Δt) where {NX, NU}
    augmented = vcat(hcat(A, B), hcat(zeros(SMatrix{NU, NX, Float64}), zeros(SMatrix{NU, NU, Float64})))
    exponential = exp(augmented * Δt)
    (; A = exponential[SOneTo(NX), SOneTo(NX)], B = exponential[SOneTo(NX), SUnitRange(NX + 1, NX + NU)], C, D)
end
