# Conference probe 3, for the branch implicit-fable alone: the length of the difference that gives the
# flow's derivative in time, at tight tolerances. It redefines `_time_derivative!` in this session and
# edits no file. The model is the other side's lead: x' = -λ(x - cos 3t), z' = x - z|z|, 10 s, h_max = 1.
# A lead on one model, not a ruling.
using Redstone, ForwardDiff, Printf, Logging
const R = Redstone
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, Rodas5P,
    bind_stepper, propose, proposes, attempt!, start!, start_point, end_point, checkpoint_stepper,
    restore_stepper!, reset_stepper!, discontinuity!, dense!, x_init, y_types, y_state, x_deriv, Group,
    init!, step!, Deployment, Executor, evaluate!, RosenbrockStepper
quiet(f) = with_logger(f, NullLogger())
value(x) = R._seconds(x)

const VARIANT = Ref(:built)
length_of(t, h) = min(h, sqrt(h * eps(max(abs(t), h))))
function R._time_derivative!((; ẋ₀, ẋₜ)::RosenbrockStepper, model::Model, t, h::Float64)
    executor = model.executor
    t_start = value(t)
    v = VARIANT[]
    if v === :exact                                  # this model's own, for the floor of what a rule can reach
        fill!(ẋₜ, 0); ẋₜ[1] = -model_rate[] * 3 * sin(3t_start)
        return nothing
    end
    factor = v === :built ? 1.0 : v === :x10 ? 10.0 : v === :x100 ? 100.0 : v === :x1000 ? 1000.0 : 30.0
    δ = t_start + min(v === :second ? h / 2 : h, factor * length_of(t_start, h)) - t_start
    if δ > 0
        executor.clock.t = t + δ
        evaluate!(model)
        if v === :second                             # one-sided, of second order, over two evaluations
            ẋₜ .= executor.ẋbuf
            executor.clock.t = t + 2δ
            evaluate!(model)
            ẋₜ .= (4 .* ẋₜ .- 3 .* ẋ₀ .- executor.ẋbuf) ./ (t_start + 2δ - t_start)
        else
            ẋₜ .= (executor.ẋbuf .- ẋ₀) ./ δ
        end
    else
        fill!(ẋₜ, 0)
    end
    nothing
end
const model_rate = Ref(0.0)

struct Counted{A} <: AbstractAlgorithm; inner::A; end
mutable struct Wrapped{S} <: AbstractStepper; const inner::S; attempts::Int; end
bind_stepper(a::Counted, d::Deployment, e::Executor) = Wrapped(bind_stepper(a.inner, d, e), 0)
proposes(a::Counted) = proposes(a.inner)
propose(s::Wrapped) = propose(s.inner)
for f in (:checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point)
    @eval $f(s::Wrapped) = $f(s.inner)
end
start!(s::Wrapped, m, r, h) = start!(s.inner, m, r, h)
restore_stepper!(s::Wrapped, c) = restore_stepper!(s.inner, c)
dense!(s::Wrapped, x̂, ẋ₁, θ::Float64, h′) = dense!(s.inner, x̂, ẋ₁, θ, h′)
attempt!(s::Wrapped, m::Model, h) = (s.attempts += 1; attempt!(s.inner, m, h))

struct Lag <: AbstractComponent; λ::Float64; end
x_init(::Lag) = (x = 1.0, z = 0.5)
y_types(::Lag) = Float64
y_state(::Lag, (; x)) = x.x
x_deriv(c::Lag, (; x, t)) = (x = -c.λ * (x.x - cos(3t)), z = x.x - x.z * abs(x.z))
fly!(m, t_end) = (while value(m.executor.clock.t) < t_end - 1e-12; step!(m; land_at = t_end); end; m)
function run1(λ, tol, variant)
    VARIANT[] = variant; model_rate[] = λ
    m = quiet(() -> Model(Group((; p = Lag(λ))); h_max = 1, h_min = 1//10^12, algorithm = Counted(Rodas5P(reltol = tol, abstol = 1e-3tol))))
    quiet(() -> (init!(m); fly!(m, 10.0)))
    (attempts = m.stepper.attempts, x = value.(copy(m.executor.xbuf)))
end
println("attempts over 10 s, and the end error in tolerances, by the difference's length")
for λ in (1e2, 1e4, 1e6), tol in (1e-6, 1e-9, 1e-11)
    ref = run1(λ, 1e-13, :exact).x
    row = String[]
    for variant in (:exact, :built, :x10, :x100, :x1000, :second)
        r = run1(λ, tol, variant)
        err = maximum(abs.(r.x .- ref) ./ (1e-3tol .+ tol .* abs.(ref)))
        push!(row, @sprintf("%s %d (%.2g)", variant, r.attempts, err))
    end
    @printf("  λ=%.0e tol=%.0e | %s\n", λ, tol, join(row, " | "))
end
