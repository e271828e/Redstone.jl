# The library's sources (§13.7): the constant, the time source, the step, the
# sequence and the Gaussian white noise.

# --- the constant (§13.7, D-312) -----------------------------------------------

# Design: §4.3, §11.3, §13.7, D-437, D-518.
"""
    Constant(value) -> Constant

A continuous [primitive](@ref g-primitive) that publishes a fixed value, with no
inputs and no state.

Its one output, `y`, publishes `value`, for continuous and discrete consumers alike.
It is [pinned](@ref g-walked) at the type of `value` and carries no partials, so it
also feeds a [`Pinned`](@ref) input.

The value is fixed at construction. A source set from outside is a
[root input](@ref g-root-input).

`value` is isbits and admitted where a port value is, so an array is an `SArray`. The
build refuses any other, such as a `Vector`, a `Symbol` or a `Char`, as
`IllegalPortType`.

See also [`Source`](@ref), [`Step`](@ref).
"""
struct Constant{V} <: AbstractComponent
    value::V
end
x_init(::Constant) = nothing
y_types(::Constant{V}) where {V} = Pinned{V}
y_state(c::Constant, _) = c.value

# --- the time source (§13.7, D-313) ---------------------------------------------

# Design: §11.3, D-312, D-437, D-600.
"""
    Source{V}(f) -> Source{V}
    Source(f) -> Source{Float64}

A continuous [primitive](@ref g-primitive) that publishes a function of time,
with no inputs and no state.

Its one output, `y`, publishes `f(t)`, as in `Source(t -> 2 * sin(t))`. `f` returns a
`V` for a `Float64` time. Nothing converts, so a value of another type is refused as
`ConformanceFailure`, at build for the value the build reads and as a `StepError`
carrying it for a later one.

An `f` that jumps does so inside a [step](@ref g-step), which can cost accuracy with
no warning. Use [`Step`](@ref) or [`Sequence`](@ref) for a jump.

[`linearize`](@ref Redstone.linearize), [`trim!`](@ref Redstone.trim!) and the method
[`Rodas5P`](@ref Redstone.Rodas5P) call `f` with a `Dual` time. An `f` that accepts a
`Float64` alone, such as a table of another package, drops the partials first, as
`t -> table(drop_partials(t))` with [`drop_partials`](@ref). The output
[walks](@ref g-walked), so it feeds a [`Pinned`](@ref) input only through a
[`Freeze`](@ref).

A source set from outside is a [root input](@ref g-root-input).

See also [`Constant`](@ref), [`Step`](@ref).
"""
struct Source{V, F} <: AbstractComponent
    f::F
end
(::Type{Source{V}})(f) where {V} = Source{V, typeof(f)}(f)
Source(f) = Source{Float64}(f)
x_init(::Source) = nothing
y_types(::Source{V}) where {V} = V
y_state(c::Source, (; t)) = c.f(t)

# --- the step (§2.3, §10.4, D-313) ----------------------------------------------

# Design: §2.3, §10.6, D-312, D-437, D-438, D-566.
"""
    Step(; t_step, before = 0.0, after = 1.0, localized::Bool = true) -> Step

A continuous [primitive](@ref g-primitive) that publishes one value before a
given time and another from then on.

Its one output, `y`, publishes `before` until `t_step` and `after` from then on. A
`t_step` at or before `t₀` gives `after` from [boundary zero](@ref g-boundary-zero)
on. A `NaN` one is refused as an `ArgumentError`.

By default the jump is [localized](@ref g-localized). It lands at `t_step` and
divides the [step](@ref g-step) there. With `localized = false` it is
[non-localized](@ref g-non-localized) and lands on the first
[boundary](@ref g-boundary) at or after `t_step`.

`before` and `after` broadcast to one shape and type, `Float64` or an `SArray` of
`Float64`, so a scalar pairs with a vector and integer values qualify. The output is
[pinned](@ref g-walked) at that type and carries no partials.

The [state event](@ref g-state-event) `fire` makes the jump, and sets the mode, the
field `m`, to `true`.

# Keywords

- `t_step`: the time of the step, any time.
- `before`: the value before `t_step`.
- `after`: the value from `t_step` on.
- `localized`: `true` for a localized step, `false` for a non-localized one.
"""
struct Step{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    t_step::Float64
    before::V
    after::V
end
function Step(; t_step, before = 0.0, after = 1.0, localized::Bool = true)
    isnan(t_step) && throw(ArgumentError("`t_step` is `NaN`, a time the step never reaches"))
    before, after = broadcast_keywords((; before, after))
    Step{typeof(before), localized}(t_step, before, after)
end
x_init(::Step) = nothing
m_init(::Step) = false                                           # fired  # COV_EXCL_LINE
y_types(::Step{V}) where {V} = Pinned{V}
y_state(c::Step, (; m)) = m ? c.after : c.before
step_guard(c::Step{V, true}, (; t)) where {V} = t - c.t_step     # sign form: localized
step_guard(c::Step{V, false}, (; t)) where {V} = t >= c.t_step   # Bool form: non-localized
step_handler(::Step, _) = (m = true,)
state_events(::Step{V, L}) where {V, L} = (fire = StateEvent(step_guard, step_handler; localized = L),)

# Design: §2.3, §10.4, §10.6, D-312, D-362, D-437, D-438, D-566.
"""
    Sequence(; times, values, localized::Bool = true) -> Sequence

A continuous [primitive](@ref g-primitive) that publishes a schedule of values,
switching at each of its breakpoints.

Its one output, `y`, publishes `values[1]` before `times[1]`, `values[k + 1]`
from `times[k]` until `times[k + 1]`, and the last value from the last
breakpoint on. The breakpoints at or before `t₀` are passed at
[boundary zero](@ref g-boundary-zero), and the output starts at the value that
follows them.

By default the jumps are [localized](@ref g-localized). Each lands at its breakpoint
and divides the [step](@ref g-step) there, two inside one step included. With
`localized = false` they are [non-localized](@ref g-non-localized). Each lands on the
first [boundary](@ref g-boundary) at or after its breakpoint, and breakpoints passed
inside one step advance together there.

`values` broadcast to one shape and type, `Float64` or an `SArray` of `Float64`, so a
scalar pairs with a vector and integer values qualify. The output is
[pinned](@ref g-walked) at that type and carries no partials.

`times` that do not ascend strictly or hold a `NaN`, or a count of `values`
other than `N + 1`, are refused as an `ArgumentError`.

The [state event](@ref g-state-event) `advance` makes each jump, and the mode, the
field `m`, counts the breakpoints passed.

# Keywords

- `times`: the `N` breakpoints, strictly ascending, any times.
- `values`: the `N + 1` values.
- `localized`: `true` for localized breakpoints, `false` for non-localized
  ones.
"""
struct Sequence{V <: Union{Float64, SArray{<:Tuple, Float64}}, L} <: AbstractComponent
    times::Vector{Float64}
    values::Vector{V}
end
# The schedule's length is data, so the fields are plain vectors: indexing
# allocates nothing, and a long schedule compiles no stage of its own.
function Sequence(; times, values, localized::Bool = true)
    N = length(times)
    length(values) == N + 1 ||
        throw(ArgumentError("a sequence over $N breakpoints takes $(N + 1) values, not $(length(values))"))
    all(k -> times[k] < times[k + 1], 1:N - 1) && !any(isnan, times) ||
        throw(ArgumentError("the sequence's `times` must ascend strictly, with no `NaN`"))
    shaped = broadcast_keywords(values)
    Sequence{eltype(shaped), localized}(collect(Float64, times), collect(shaped))
end
x_init(::Sequence) = nothing
m_init(::Sequence) = 0                                           # passed  # COV_EXCL_LINE
y_types(::Sequence{V}) where {V} = Pinned{V}
y_state(c::Sequence, (; m)) = c.values[m + 1]
advance_guard(c::Sequence{V, true}, (; t, m)) where {V} = m < length(c.times) ? t - c.times[m + 1] : -one(t)
advance_guard(c::Sequence{V, false}, (; t, m)) where {V} = m < length(c.times) && t >= c.times[m + 1]
# Counts every breakpoint at or before `t`, never adds one. Two breakpoints seen
# at one boundary would strand the count: the guard keeps holding, so the next
# round shows no fresh edge.
advance_handler(c::Sequence, (; t)) = (m = searchsortedlast(c.times, t),)
state_events(::Sequence{V, L}) where {V, L} = (advance = StateEvent(advance_guard, advance_handler; localized = L),)

# --- the noise source (§7.3, §2.5, D-231, D-313) --------------------------------

# Design: §2.4, §2.5, §6.3, D-231, D-437, D-438.
"""
    GaussianWhiteNoise(; seed, μ = nothing, σ = nothing, psd = nothing) -> GaussianWhiteNoise

A discrete [primitive](@ref g-primitive) that publishes a seeded Gaussian white
noise sample at each [tick](@ref g-tick).

Its one output, `y`, takes an independent sample of mean `μ` and standard deviation
`σ` at each tick, and holds it until the next.

The sample depends on `seed` and the tick count alone, so every run from `t₀`, a
[replay](@ref g-replay) included, repeats the stream. Two components with one seed
publish one stream, so independent sources take distinct seeds.

Give exactly one of `σ` and `psd`. `σ` is the same at any period, and `psd` scales the
samples to the period of the [component](@ref g-component). Halve a one-sided density
before passing it as `psd`. Neither or both is refused as an `ArgumentError`, as is a
scale that is negative or `NaN` in any component.

`μ` and the scale broadcast to one shape and type, `Float64` or an `SArray` of
`Float64`, so a scalar pairs with an array. Over an `SArray` the output's components
are independent.

The one [store](@ref g-store) value, the field `s`, is the index of the next sample.

# Keywords

- `seed`: the non-negative integer the stream is drawn from.
- `μ`: the mean, zero in the scale's shape when left at `nothing`.
- `σ`: the standard deviation per sample, at any period.
- `psd`: the two-sided intensity `Q` of the white noise the samples stand for,
  with `σ² = Q/Δt` at the component's own period `Δt`.
"""
struct GaussianWhiteNoise{V <: Union{Float64, SArray{<:Tuple, Float64}}} <: AbstractComponent
    seed::UInt64
    μ::V
    σ::V              # per sample, or `sqrt(psd)` with `density` set
    density::Bool     # whether `σ` scales by `1/sqrt(Δt)`
end
function GaussianWhiteNoise(; seed, μ = nothing, σ = nothing, psd = nothing)
    (σ === nothing) == (psd === nothing) &&
        throw(ArgumentError("GaussianWhiteNoise takes exactly one of `σ` and `psd`."))
    psd === nothing ? check_time_constant(:σ, σ; zero_legal = true) :
                      check_time_constant(:psd, psd; zero_legal = true)
    scale = psd === nothing ? σ : sqrt.(psd)
    μ, scale = broadcast_keywords((; μ = something(μ, 0.0), scale))
    GaussianWhiteNoise(UInt64(seed), μ, scale, psd !== nothing)
end

"""The `k`-th word of the SplitMix64 stream from `seed`, with no walk to it."""
function splitmix(seed, k)
    z = UInt64(seed) + (UInt64(k) + 1) * 0x9e3779b97f4a7c15
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    z ⊻ (z >> 31)
end
# `1 - …` keeps `u1` in `(0, 1]`, so the logarithm never sees zero.
"""The `k`-th standard normal sample, by Box–Muller over the words `2k` and `2k + 1`."""
function gaussian(seed, k)
    u1 = 1 - (splitmix(seed, 2k) >> 11) * 0x1p-53
    u2 = (splitmix(seed, 2k + 1) >> 11) * 0x1p-53
    sqrt(-2 * log(u1)) * cospi(2 * u2)
end
gaussian(seed, k, ::Type{Float64}) = gaussian(seed, k)
gaussian(seed, k, ::Type{V}) where {V <: SArray} =
    V(ntuple(i -> gaussian(seed, k * length(V) + i - 1), Val(length(V))))

s_init(::GaussianWhiteNoise) = UInt64(0)
y_types(::GaussianWhiteNoise{V}) where {V} = V
function y_state(c::GaussianWhiteNoise{V}, (; s, Δt)) where {V}
    scale = c.density ? c.σ ./ sqrt(Δt) : c.σ
    c.μ .+ scale .* gaussian(c.seed, s, V)
end
s_update(::GaussianWhiteNoise, (; s)) = s + 1
