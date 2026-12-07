# The library's linear systems (§13.7): the state space and the transfer
# function, and their four discrete twins, which the inventory lists under the
# discrete tier.

# --- the linear systems (§13.7, §5.3, D-313) ------------------------------------

# Design: §5.3, D-437.
# Every stage is defined here, once, over the system's `realization`.
# No linear system declares a stage of its own.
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

# The port edges. A port one wide is a `Float64` and a wider one an `SVector`,
# while the bodies always take matrix products over vectors.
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

# Design: §5.3, §5.5, §7.2, D-437.
# `FT` is the feedthrough class, the parent's parameter.
# `linear_systems.md` gives the reasoning: the storage, the realization a
# transfer function goes through, and why the name is the one
# ControlSystemsBase exports. The positional method over static matrices is
# the struct's own, which `TransferFunction` calls.
"""
    StateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
               D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
               x0 = zeros(size(A, 1))) -> StateSpace

A continuous [primitive](@ref g-primitive) that runs a linear system given in
state-space form.

The [library component](@ref g-library-component) holds one continuous state `x`
from `x0`, and its input is `u` and its output `y`:

    ẋ = A x + B u
    y = C x + D u

The state is an `SVector` at every size. `u` is a `Float64` when `n_u` is one
and an `SVector{n_u, Float64}` otherwise, and `y` likewise by `n_y`.

`D` picks the component's [feedthrough](@ref g-feedthrough) class, which
[`AbstractLinearSystem`](@ref) explains. A zero `D` publishes `y` from
[stage 1](@ref g-stage-function). The component then breaks an
[algebraic loop](@ref g-algebraic-loop) as [`FirstOrderLag`](@ref) does. A
nonzero `D` publishes it from stage 2, so a loop closed on the component through
a memoryless path is refused as `AlgebraicCycle`.

The matrices are kept at `Float64`. The state and the [ports](@ref g-port)
follow the scalar of a `Dual` [activation](@ref g-activation), so the component
linearizes to its own matrices.

Each matrix is any `AbstractMatrix` of reals, stored at full shape as an
`SMatrix` of `Float64`, so integer entries qualify. A matrix that does not fit
the others is refused as an `ArgumentError`, and so is an `x0` of the wrong
length. An `A` of size zero is refused likewise, since a component with no state
is a gain.

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `x0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.

See also [`TransferFunction`](@ref), [`DiscretizedStateSpace`](@ref).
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
    StateSpace(static_system(A, B, C, D, x0)...)

# The keyword constructors' matrices and initial state, checked against each
# other and made static. `DiscreteStateSpace` shares it, its initial state
# keyword `s0`.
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

"""
    realize(num, den)

The controllable canonical form of the transfer function `num / den`, its
coefficients highest power first and `num` no longer than `den`:
`(; A, B, C, D)`, each an `SMatrix` of `Float64`, the denominator made monic
and the direct term split off. `linear_systems.md`, section 2, derives it.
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

# The coefficients, highest power first, of the monic polynomial with the given
# roots. Each complex root is paired with its conjugate before the expansion,
# by a tolerance relative to the root, and one with no partner is refused. A
# check on the expanded coefficients' imaginary parts instead misreads the
# rounding of a long product: discrete poles spread around a circle sum to
# small coefficients, and exact conjugate sets of ten pairs were refused.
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

# The two spellings of a transfer function, `num` and `den` or `zeros`, `poles`
# and `gain`, resolved to the coefficients. Each refusal names the spelling it
# saw, and the counting refusals follow on the coefficients. The constructors'
# keyword `zeros` is a public spelling, outside the naming rule, and shadows
# `Base.zeros` in bodies that never call it; this helper's parameters take
# other names.
function transfer_coefficients(num, den, zero_roots, pole_roots, gain)
    by_coefficients = num !== nothing || den !== nothing
    by_roots = zero_roots !== nothing || pole_roots !== nothing || gain !== nothing
    by_coefficients && by_roots && throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`, not both spellings"))
    by_roots || (num !== nothing && den !== nothing) || throw(ArgumentError(
        "give `num` and `den`, or `zeros`, `poles` and `gain`"))
    by_roots || return num, den
    pole_roots === nothing && throw(ArgumentError("`zeros` or `gain` is given without `poles`"))
    gain === nothing || gain isa Real || throw(ArgumentError("`gain` is $gain where a real number is needed"))
    zero_roots = something(zero_roots, ())
    length(zero_roots) <= length(pole_roots) || throw(ArgumentError(
        "$(length(zero_roots)) zeros over $(length(pole_roots)) poles, an improper transfer function"))
    something(gain, 1.0) .* coefficients_from_roots(zero_roots, "zeros"), coefficients_from_roots(pole_roots, "poles")
end

# Design: §5.3, D-437.
# `FT` is the feedthrough class, the parent's parameter.
# `linear_systems.md` gives the realization in section 2 and the initial
# condition in section 5.
# There is no `x0` because a realization's state means nothing to a user who
# knows only `G(s)`. The component shares the stages of its `StateSpace`.
# The sentinel defaults tell the two spellings apart; `gain` is `1.0` in the
# root spelling.
"""
    TransferFunction(; num, den, u0 = 0.0) -> TransferFunction
    TransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> TransferFunction

A continuous [primitive](@ref g-primitive) that runs a single-input,
single-output linear system given by its transfer function in `s`.

The transfer function is

    G(s) = (num[1] sᵐ + … + num[end]) / (den[1] sⁿ + … + den[end])

from the input `u` to the output `y`, both `Float64`. The
[library component](@ref g-library-component) keeps the coefficients and holds
their realization in controllable canonical form, a [`StateSpace`](@ref).

The second spelling gives the roots in place of the coefficients,

    G(s) = gain (s - zeros[1]) … (s - zeros[end]) / ((s - poles[1]) … (s - poles[end]))

with `zeros` empty by default. A root is real or complex, and the complex ones
come in conjugate pairs, so that the coefficients are real. The component keeps
the coefficients the roots expand to. Mixing the two spellings is refused as an
`ArgumentError`, as is a set of roots that is not closed under conjugation, and
more zeros than poles.

There is no `x0`. The component starts at rest, or, with `u0` given, at the
steady state for the constant input `u0`, where `y` is `G(0) u0`.

The degrees pick the component's [feedthrough](@ref g-feedthrough) class, which
[`AbstractLinearSystem`](@ref) explains. A numerator of lower degree than
the denominator publishes `y` from [stage 1](@ref g-stage-function). The
component then breaks an [algebraic loop](@ref g-algebraic-loop). One of equal
degree publishes it from stage 2.

Four spellings are refused as an `ArgumentError`. A denominator of fewer than
two coefficients has order zero, which makes a gain. A numerator longer than the
denominator is improper. The third is a leading denominator coefficient of zero.
The fourth is a nonzero `u0` over a denominator whose constant coefficient is
zero, a pole at the origin, which has no steady state.

# Keywords

- `num`: the numerator's coefficients, highest power first, as a tuple or a
  vector of reals.
- `den`: the denominator's coefficients, highest power first, likewise.
- `zeros`: the zeros, real or complex, as a tuple or a vector; none by default.
- `poles`: the poles, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.

See also [`DiscreteTransferFunction`](@ref),
[`DiscretizedTransferFunction`](@ref).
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
    length(den) < 2 && throw(ArgumentError(
        "a transfer function of order zero is a gain, which is written in a stage body, not a library component"))
    length(num) <= length(den) || throw(ArgumentError(
        "`num` has $(length(num)) coefficients where `den` has $(length(den)), an improper transfer function"))
    iszero(first(den)) && throw(ArgumentError("the leading coefficient of `den` is zero"))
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
# Two accessors serve every stage, defined here once: `held(c)` returns the
# stored system, whose shapes, `C`, `D` and initial state do not depend on the
# period, and `realization(c, Δt)` returns the update matrices at the period `Δt`. Only
# the update discretizes, so the declarations and the output read `held` alone.
# No discrete linear system declares a stage of its own, and only the state
# update depends on the period.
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
[`DiscretizedStateSpace`](@ref), [`DiscretizedTransferFunction`](@ref).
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

# Design: §5.3, §5.5, §8.7, §9.4, D-263, D-437, D-438.
# `linear_systems.md`, section 9, gives the reasoning.
"""
    DiscreteStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                       D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
                       s0 = zeros(size(A, 1))) -> DiscreteStateSpace

A discrete [primitive](@ref g-primitive) that runs a linear system given in
discrete state-space form.

The [library component](@ref g-library-component) holds one
[store](@ref g-store) value from `s0`, the field `s`, advanced once per
[tick](@ref g-tick), and its input is `u` and its output `y`:

    s⁺ = A s + B u
    y  = C s + D u

The keywords, the shapes, the storage, the [ports](@ref g-port) and the refusals
are those of [`StateSpace`](@ref), with `s0` in place of its `x0`.

The [feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) is also that of `StateSpace`. A zero `D`
publishes `y` from [stage 1](@ref g-stage-function). The component then breaks
an [algebraic loop](@ref g-algebraic-loop). A nonzero `D` publishes it from
stage 2.

The discrete [tier](@ref g-tier) never follows the scalar of an
[activation](@ref g-activation), so under a `Dual` activation the component
holds its last value.

The matrices presuppose the period they were designed at. That period is the
one the component's [rate scope](@ref g-rate-scope) gives it, bound at
deployment after the component is built, so the component cannot check it. A
system that should follow its period is a [`DiscretizedStateSpace`](@ref).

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

# The initial state of a held system, under each tier's keyword.
initial_state(system::DiscreteStateSpace) = system.s0
initial_state(system::StateSpace) = system.x0
held(c::DiscreteStateSpace) = c
realization(c::DiscreteStateSpace, _) = c

# Design: The component shares the stages of its `DiscreteStateSpace`. The
# steady state for `u0` solves `(I - A) s = B u0`.
"""
    DiscreteTransferFunction(; num, den, u0 = 0.0) -> DiscreteTransferFunction
    DiscreteTransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> DiscreteTransferFunction

A discrete [primitive](@ref g-primitive) that runs a single-input, single-output
linear system given by its transfer function in `z`.

The transfer function is

    G(z) = (num[1] zᵐ + … + num[end]) / (den[1] zⁿ + … + den[end])

with the coefficients highest power of `z` first, as [`TransferFunction`](@ref)
takes them in `s`. This is not the `z⁻¹` convention of `filter(b, a)`, which
agrees with it only when the degrees are equal.

The [library component](@ref g-library-component) keeps the coefficients and
holds their realization in controllable canonical form, a
[`DiscreteStateSpace`](@ref). The degrees pick the
[feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) as for `TransferFunction`.

The component starts at rest, or, with `u0` given, at the steady state for the
constant input `u0`, where `y` is `G(1) u0`.

The keywords, the two spellings and the refusals are those of
`TransferFunction`, the roots in `z`, save that the pole with no steady state is
at `z = 1`. A nonzero `u0` is refused as an
`ArgumentError` over a denominator whose coefficients sum to zero within `1e-12`
of the sum of their magnitudes. A designed denominator such as `(1, -0.7, -0.3)`
misses an exact zero by rounding.

The coefficients presuppose the period they were designed at, which the
component cannot check, as for `DiscreteStateSpace`.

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

See also [`DiscretizedTransferFunction`](@ref).
"""
struct DiscreteTransferFunction{N, FT, M, K, LA} <: AbstractDiscreteLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::DiscreteStateSpace{N, 1, 1, FT, LA, N, N, 1}
end
function DiscreteTransferFunction(; num = nothing, den = nothing, zeros = nothing, poles = nothing,
                                    gain = nothing, u0 = 0.0)
    num, den = transfer_coefficients(num, den, zeros, poles, gain)
    length(den) < 2 && throw(ArgumentError(
        "a transfer function of order zero is a gain, which is written in a stage body, not a library component"))
    length(num) <= length(den) || throw(ArgumentError(
        "`num` has $(length(num)) coefficients where `den` has $(length(den)), an improper transfer function"))
    iszero(first(den)) && throw(ArgumentError("the leading coefficient of `den` is zero"))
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

# Design: §6.3, §8.7, §9.4, D-263.
# `linear_systems.md`, section 9.2, gives the reasoning.
# `A_d` and `B_d` are the top row of one exponential of the augmented matrix
# `[A B; 0 0] Δt`.
"""
    DiscretizedStateSpace(continuous::StateSpace) -> DiscretizedStateSpace
    DiscretizedStateSpace(; A::AbstractMatrix, B::AbstractMatrix, C::AbstractMatrix,
                          D::AbstractMatrix = zeros(size(C, 1), size(B, 2)),
                          x0 = zeros(size(A, 1))) -> DiscretizedStateSpace

A discrete [primitive](@ref g-primitive) that runs a continuous state-space
system through a zero-order hold at each [tick](@ref g-tick).

The [library component](@ref g-library-component) runs the [`StateSpace`](@ref)
`continuous`, or the one its keywords build, on the discrete
[tier](@ref g-tier). At each tick it takes the zero-order hold

    A_d = e^{A Δt}        B_d = (∫₀^Δt e^{Aτ} dτ) B

with `C` and `D` unchanged. The hold is exact for an input held constant over
each period, so the samples are the continuous system's own.

`Δt` is the [component](@ref g-component)'s own period, so the component follows
the rate its [rate scope](@ref g-rate-scope) gives it. It carries no period of
its own, where a [`DiscreteStateSpace`](@ref) presupposes one.

The keywords and their refusals are those of `StateSpace`. The
[feedthrough](@ref g-feedthrough) class, the [ports](@ref g-port) and `x0` are
the continuous component's, `x0` in its coordinates.

The discrete tier never follows the scalar of an
[activation](@ref g-activation), so under a `Dual` activation the component
holds its last value.

# Keywords

- `A`: the `n_x × n_x` state matrix.
- `B`: the `n_x × n_u` input matrix.
- `C`: the `n_y × n_x` output matrix.
- `D`: the `n_y × n_u` direct matrix, zero by default.
- `x0`: the initial state, in the coordinates of `A`, a vector of length `n_x`,
  or a real when `n_x` is one.

See also [`DiscretizedTransferFunction`](@ref),
[`AbstractDiscreteLinearSystem`](@ref).
"""
struct DiscretizedStateSpace{NX, NU, NY, FT, LA, LB, LC, LD} <: AbstractDiscreteLinearSystem{FT}
    continuous::StateSpace{NX, NU, NY, FT, LA, LB, LC, LD}
end
DiscretizedStateSpace(; kwargs...) = DiscretizedStateSpace(StateSpace(; kwargs...))
held(c::DiscretizedStateSpace) = c.continuous
# Assembled by `vcat` and `hcat`: the bracket spelling goes through a static
# `hvcat` that allocates on every call.
function realization(c::DiscretizedStateSpace{NX, NU}, Δt) where {NX, NU}
    (; A, B, C, D) = c.continuous
    augmented = vcat(hcat(A, B), hcat(zeros(SMatrix{NU, NX, Float64}), zeros(SMatrix{NU, NU, Float64})))
    exponential = exp(augmented * Δt)
    (; A = exponential[SOneTo(NX), SOneTo(NX)], B = exponential[SOneTo(NX), SUnitRange(NX + 1, NX + NU)], C, D)
end

# Design: §6.3.
# `linear_systems.md`, section 9.2, gives the reasoning.
# The component keeps the coefficients and holds the realization wrapped for the
# hold. Tustin's method would give every component feedthrough.
"""
    DiscretizedTransferFunction(; num, den, u0 = 0.0) -> DiscretizedTransferFunction
    DiscretizedTransferFunction(; zeros = (), poles, gain = 1.0, u0 = 0.0) -> DiscretizedTransferFunction

A discrete [primitive](@ref g-primitive) that runs a continuous transfer
function through a zero-order hold at each [tick](@ref g-tick).

The [library component](@ref g-library-component) takes the transfer function in
`s` of [`TransferFunction`](@ref), with its keywords in either spelling, its
refusals and its start at rest or at `G(0) u0`. It runs it on the discrete
[tier](@ref g-tier) through the zero-order hold of
[`DiscretizedStateSpace`](@ref). The hold is taken at each
tick. It spans `Δt`, the [component](@ref g-component)'s own period. The degrees
pick the [feedthrough](@ref g-feedthrough) class of
[`AbstractDiscreteLinearSystem`](@ref) as for `TransferFunction`.

The hold keeps the feedthrough class and matches the step response at the
samples. A design that wants Tustin's frequency response discretizes externally
and uses [`DiscreteTransferFunction`](@ref).

# Keywords

- `num`: the numerator's coefficients, highest power of `s` first, as a tuple or
  a vector of reals.
- `den`: the denominator's coefficients, highest power of `s` first, likewise.
- `zeros`: the zeros in `s`, real or complex, as a tuple or a vector; none by
  default.
- `poles`: the poles in `s`, likewise.
- `gain`: the factor on the numerator, `1.0` by default.
- `u0`: the constant input whose steady state the component starts at, `0.0` for
  rest.
"""
struct DiscretizedTransferFunction{N, FT, M, K, LA} <: AbstractDiscreteLinearSystem{FT}
    num::NTuple{M, Float64}
    den::NTuple{K, Float64}
    realization::DiscretizedStateSpace{N, 1, 1, FT, LA, N, N, 1}
end
function DiscretizedTransferFunction(; kw...)
    continuous = TransferFunction(; kw...)
    DiscretizedTransferFunction(continuous.num, continuous.den, DiscretizedStateSpace(continuous.realization))
end
held(c::DiscretizedTransferFunction) = held(c.realization)
realization(c::DiscretizedTransferFunction, Δt) = realization(c.realization, Δt)
