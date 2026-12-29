# The library's sources (§13.7): the constant, the time source, the step, the
# sequence and the Gaussian white noise.

# --- the constant (§13.7, D-312) -----------------------------------------------

# Design: §4.3, §11.3, §13.7, D-437, D-518.
"""
    Constant(value) -> Constant

A continuous [primitive](@ref g-primitive) that publishes a fixed value, with no
inputs and no state.

Its one output, `y`, publishes `value` from [stage 1](@ref g-stage-function).
The [library component](@ref g-library-component) is stateless, so discrete
consumers read it as well.

The output is [pinned](@ref g-walked) at the parameter `V`, the type of `value`.
It carries zero partials under every `Dual` [activation](@ref g-activation). A
consumer input declared plain `Float64`, which admits a value with or without
partials, accepts it as a value that never carries partials.

The value is a field, not an overridable default. A source set from outside is a
[root input](@ref g-root-input).

The value is isbits and admitted where a port value is. The build refuses any
other, such as an array, a `Symbol` or a `Char`, as `IllegalPortType`.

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

Its one output, `y`, publishes `f(t)` from [stage 1](@ref g-stage-function).
`Source(f)` is `Source{Float64}(f)`. `f` returns a `V` for a `Float64` time. Nothing
converts, so a value of another type is refused as `ConformanceFailure`, at build for the
value the build reads and as a `StepError` carrying it on a later step.

The output [walks](@ref g-walked), so it carries the partials of the time. Under a `Dual`
[activation](@ref g-activation), `f` receives a `Dual` time and returns a `V` at that
scalar. [`linearize`](@ref Redstone.linearize), [`trim!`](@ref Redstone.trim!) and the
method [`Rodas5P`](@ref Redstone.Rodas5P) run the model at one. An `f` that accepts a
`Float64` alone, such as a table of another package, drops the partials first, as
`t -> table(drop_partials(t))` with [`drop_partials`](@ref). A walking output does not
feed a [`Pinned`](@ref) input, which takes it through a [`Freeze`](@ref).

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

Its one output, `y`, publishes `before` until `t_step` and `after` from then on.
The [library component](@ref g-library-component) has no inputs and no
continuous state. Its one mode, the field `m`, picks the value. One
[state event](@ref g-state-event), `fire`, sets it once `t` reaches `t_step`.

`before` and `after` broadcast to one shape and type, the parameter `V`,
`Float64` or an `SArray` of `Float64`, so a scalar pairs with a vector and
integer values qualify. The output is [pinned](@ref g-walked) at `V`. It carries
zero partials under every [activation](@ref g-activation), as a
[`Constant`](@ref)'s does.

`localized` picks the detection policy.
[Localized](@ref g-localized), the step ends at the crossing and the jump lands
there. [Non-localized](@ref g-non-localized), the event fires at the end of the
step in which it was first observed. The jump then lands on the first
[boundary](@ref g-boundary) at or after `t_step`, never inside a step.

A `t_step` at or before `t₀` fires at [boundary zero](@ref g-boundary-zero), and
the output publishes `after` from the start. A `NaN` one is refused as an
`ArgumentError`.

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
breakpoint on. The [library component](@ref g-library-component) has no inputs
and no continuous state, and is a [`Step`](@ref) at one breakpoint.

Its one mode, the field `m`, counts the breakpoints passed. One
[state event](@ref g-state-event), `advance`, fires when `t` reaches the next
breakpoint and sets the count to every breakpoint at or before `t`.

`values` broadcast to one shape and type, the parameter `V`, `Float64` or an
`SArray` of `Float64`, so a scalar pairs with a vector and integer values
qualify. The output is [pinned](@ref g-walked) at `V`, so it carries zero
partials under every [activation](@ref g-activation).

`localized` picks the detection policy.
[Localized](@ref g-localized), each breakpoint divides the step at its crossing, so
two breakpoints inside one step each land at their own time.
[Non-localized](@ref g-non-localized), each jump lands on the first
[boundary](@ref g-boundary) at or after its breakpoint, and breakpoints passed
inside one step advance together there.

The breakpoints at or before `t₀` are passed at
[boundary zero](@ref g-boundary-zero), and the output starts at the value that
follows them.

`times` that do not ascend strictly or hold a `NaN`, or a count of `values`
other than `N + 1`, are refused as an `ArgumentError`.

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

The [library component](@ref g-library-component) is a discrete Gaussian white
noise process. At each tick, its one output, `y`, publishes an independent
sample of mean `μ` and standard deviation `σ`. It publishes from
[stage 1](@ref g-stage-function).

The sample is a pure function of `seed` and the tick count. The tick count is
the one [store](@ref g-store) value, the field `s`, written `k` below.
[Replay](@ref g-replay) therefore reproduces the stream. After a tick the store
holds the next sample's index, so `k` reads `N + 1` once the component has
ticked `N` times past `t₀`.

Two components with one seed publish one stream, so independent sources take
distinct seeds.

`μ` and the scale are broadcast to one type, the parameter `V` and the
output's, `Float64` or an `SArray` of `Float64`, so a scalar pairs with an
array. Over an `SArray` the components are independent.

Exactly one of `σ` and `psd` is given. Neither or both is refused as an
`ArgumentError`, as is a scale that is negative or `NaN` in any component. Halve
a one-sided density before passing it as `psd`.

# Keywords

- `seed`: the non-negative integer the stream is drawn from.
- `μ`: the mean, zero in the scale's shape when left at `nothing`.
- `σ`: the standard deviation per sample, at any period.
- `psd`: the two-sided intensity `Q` of the white noise the samples stand for,
  with `σ² = Q/Δt` at the [component](@ref g-component)'s own period `Δt`.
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
