# Conference test 1: the partials that are not finite. Run alike against both branches:
#   julia --startup-file=no --project=<worktree> test1.jl
# and again under ForwardDiff's `nansafe_mode`, with the scratch environment `prefs/` on the load path.
# The rule was agreed before any number of this script:
#   - a treatment fails if a throw reaches the caller in any case that BS3 runs, or an error passes 10
#     tolerances where the other's does not;
#   - between two that pass, the one with fewer attempts by more than 1.5 times on both parked models
#     (P1 and P2) is the default. A smaller margin is a tie, and the tie goes to zero with a warning.
# Counts alone, no timing. The only internals read are guarded: `lost` of one branch and `partial_steps`
# of the other, to say whether a row stayed lost or a warning was filed.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Printf, Logging
const R = Redstone
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, BS3, DP5, Rodas5P,
    bind_stepper, propose, proposes, attempt!, start!, start_point, end_point, checkpoint_stepper,
    restore_stepper!, reset_stepper!, discontinuity!, dense!, x_init, s_init, u_types, y_types, y_state,
    x_deriv, s_update, Group, init!, step!, set, Deployment, Executor

quiet(f) = with_logger(f, NullLogger())
value(x) = R._seconds(x)

struct Counted{A} <: AbstractAlgorithm; inner::A; end
mutable struct Wrapped{S} <: AbstractStepper
    const inner::S
    attempts::Int; t::Float64; streak::Int; spent::Int; budget::Int; lost::Int
end
bind_stepper(a::Counted, d::Deployment, e::Executor) = Wrapped(bind_stepper(a.inner, d, e), 0, NaN, 0, 0, d.attempt_budget, 0)
proposes(a::Counted) = proposes(a.inner)
propose(s::Wrapped) = propose(s.inner)
for f in (:checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point)
    @eval $f(s::Wrapped) = $f(s.inner)
end
start!(s::Wrapped, m, r, h) = start!(s.inner, m, r, h)
restore_stepper!(s::Wrapped, c) = restore_stepper!(s.inner, c)
dense!(s::Wrapped, x̂, ẋ₁, θ::Float64, h′) = dense!(s.inner, x̂, ẋ₁, θ, h′)
close_streak!(s::Wrapped) = (s.streak >= s.budget && (s.spent += 1); s.streak = 0)
function attempt!(s::Wrapped, m::Model, h)
    t = value(m.executor.clock.t)
    t == s.t || (close_streak!(s); s.t = t)
    s.attempts += 1
    ok = attempt!(s.inner, m, h)
    ok || (s.streak += 1)
    # one branch's record of the last try that left a row not finite: 3 is a row lost on both sides
    jacobian = hasproperty(s.inner, :jacobian) ? s.inner.jacobian : nothing
    jacobian !== nothing && hasproperty(jacobian, :lost) && !isempty(jacobian.lost) && (s.lost = max(s.lost, maximum(jacobian.lost)))
    ok
end
# what the run says of its partials: "lost" where a row stayed lost after the displaced passes,
# "warned" where a `NonfinitePartial` episode opened, "" where neither
function sign_of(m::Model)
    s = m.stepper
    s isa Wrapped || return ""
    hasproperty(m, :partial_steps) && return any(!=(R.NO_STEP), m.partial_steps) ? "warned" : ""
    s.lost >= 3 ? "lost" : s.lost > 0 ? "displaced" : ""
end
fly!(m, t_end) = (while value(m.executor.clock.t) < t_end - 1e-12; step!(m; land_at = t_end); end; m)
tolerances(x, ref, tol) = maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref)))
short(err) = replace(first(err isa R.StepError ? "StepError: " * string(nameof(typeof(err.cause))) : sprint(showerror, err), 110), '\n' => ' ')

println("nansafe_mode = ", ForwardDiff.NANSAFE_MODE_ENABLED)

# --- the 18 natural cases: no stiffness, one component, 1 s, no tick -----------------------------------
struct Natural{F,X} <: AbstractComponent; f::F; x₀::X; end
x_init(c::Natural) = c.x₀
y_types(::Natural) = Float64
y_state(::Natural, (; x)) = first(x)
x_deriv(c::Natural, (; x)) = c.f(x)
const V3 = SVector{3,Float64}
const e1 = SVector(1.0, 0.0, 0.0)
q̄(v) = 0.5 * 1.2 * dot(v, v)
α(v) = atan(v[3], v[1])
NATURAL = [
    ("N01 quadratic drag norm(v)*v, at rest, pushed", x -> e1 - norm(x) * x, zeros(V3)),
    ("N02 the same, at rest, unpushed", x -> -norm(x) * x, zeros(V3)),
    ("N03 the same, in motion", x -> e1 - norm(x) * x, V3(1, 0, 0)),
    ("N04 scalar drag abs(v)*v, at rest", x -> 1 - abs(x) * x, 0.0),
    ("N05 drag as sqrt(u^2+w^2)*v, at rest", x -> e1 - sqrt(x[1]^2 + x[3]^2) * x, zeros(V3)),
    ("N06 drag q̄(v)*v/norm(v), at rest (the value is NaN)", x -> e1 - q̄(x) * x / norm(x), zeros(V3)),
    ("N07 angle of attack atan(w, u), at rest", x -> e1 - SVector(0.0, 0.0, 0.1 * atan(x[3], x[1])), zeros(V3)),
    ("N08 the same times q̄, at rest", x -> e1 + SVector(0.0, 0.0, q̄(x) * -α(x)), zeros(V3)),
    ("N09 the same, in flight", x -> SVector(0.0, 0.0, q̄(x) * -α(x)), V3(50, 0, 2)),
    ("N10 the same, u = 0, w = 1", x -> e1 + SVector(0.0, 0.0, q̄(x) * -α(x)), V3(0, 0, 1)),
    ("N11 Torricelli 1 - sqrt(level), empty tank", x -> 1 - sqrt(x), 0.0),
    ("N12 the same guarded sqrt(max(level, 0))", x -> 1 - sqrt(max(x, 0)), 0.0),
    ("N13 the same, a full tank", x -> 0.1 - sqrt(x), 1.0),
    ("N14 orifice sign(dp)*sqrt(abs(dp)), dp = 0", x -> 1 - sign(x) * sqrt(abs(x)), 0.0),
    ("N15 spring norm(r) - 1, r = 0", x -> -(norm(x) - 1) * SVector(1.0, 1.0, 1.0), zeros(V3)),
    ("N16 power law max(x, 0)^0.7 at zero", x -> 1 - max(x, 0)^0.7, 0.0),
    ("N17 power law max(x, 0)^1.4 at zero", x -> 1 - max(x, 0)^1.4, 0.0),
    ("N18 acos(x) at x = 1", x -> -acos(x), 1.0),
]
function natural_run(f, x₀, algorithm)
    m = quiet(() -> Model(Group((; c = Natural(f, x₀))); h_max = 10, h_min = 1//10^9, algorithm = Counted(algorithm)))
    quiet(() -> (init!(m); fly!(m, 1.0)))
    close_streak!(m.stepper)
    (x = value.(copy(m.executor.xbuf)), attempts = m.stepper.attempts, spent = m.stepper.spent, sign = sign_of(m))
end
println("\nNATURAL CASES, to 1 s: error in tolerances, attempts, steps that spent the budget, the sign")
for (name, f, x₀) in NATURAL
    println(name)
    reference = try natural_run(f, x₀, DP5(reltol = 1e-11, abstol = 1e-13)).x catch err; println("   no reference: ", short(err)); nothing end
    for tol in (1e-3, 1e-6), method in (Rodas5P, BS3)
        try
            r = natural_run(f, x₀, method(reltol = tol, abstol = 1e-3tol))
            error = reference === nothing ? NaN : tolerances(r.x, reference, tol)
            @printf("   %-8s %.0e  error %9.3g  attempts %7d  spent %3d  %s\n", nameof(method), tol, error, r.attempts, r.spent, r.sign)
        catch err
            @printf("   %-8s %.0e  THROWS %s\n", nameof(method), tol, short(err))
        end
    end
end

# --- coupled and stiff models, 10 ms ticks, a command that cycles ----------------------------------------
const P = 1//100
struct Coupled{F,N} <: AbstractComponent; f::F; x₀::SVector{N,Float64}; end
x_init(c::Coupled) = c.x₀
u_types(::Coupled) = (kick = Float64, go = Float64, w = Float64)
y_types(::Coupled) = Float64
y_state(::Coupled, (; x)) = x[1]
x_deriv(c::Coupled, (; x, u, t)) = c.f(x, u, t)
struct Command{N} <: AbstractComponent; values::NTuple{N,Float64}; end
s_init(::Command) = (n = 0,)
y_types(::Command) = Float64
y_state(c::Command, (; s)) = c.values[mod1(s.n + 1, length(c.values))]
s_update(::Command, (; s)) = (n = s.n + 1,)
# 0 until the tick `at`, then 1: a release on a boundary
struct Release <: AbstractComponent; at::Int; end
s_init(::Release) = (n = 0,)
y_types(::Release) = Float64
y_state(c::Release, (; s)) = s.n >= c.at ? 1.0 : 0.0
s_update(::Release, (; s)) = (n = s.n + 1,)
# `w` is a root input, left at its default of zero
rig(f, x₀, values; release = typemax(Int)) = Group((; c = Coupled(f, x₀), cmd = Command(values), rel = Release(release));
    local_wires = ("cmd/y" => "c/kick", "rel/y" => "c/go"), input_wires = ("w" => "c/w",))
vel(x) = SVector(x[1], x[2], x[3])
const τ = 1e-4
lag(x, u) = (norm(vel(x)) + u.kick - x[4]) / τ
const KICKS = (0.05, -0.05)
STIFF = [
    ("P1 parked body, airspeed lag at 1e-4 s, kicked",
     () -> rig((x, u, t) -> (v̇ = -norm(vel(x)) * vel(x); SVector(v̇..., lag(x, u))), SVector(0.0, 0, 0, 0), KICKS)),
    ("P2 the same, pushed off rest at 0.5 s by `t ≥ 0.5`",
     () -> rig((x, u, t) -> (v̇ = (t ≥ 0.5) * e1 - norm(vel(x)) * vel(x); SVector(v̇..., lag(x, u))), SVector(0.0, 0, 0, 0), KICKS)),
    ("P3 rigid body at rest, drag, actuator at 1e4 rad/s",
     () -> rig(function (x, u, t)
            v, ω, δ = vel(x), SVector(x[4], x[5], x[6]), x[7]
            v̇ = -cross(ω, v) - 0.5norm(v) * v + SVector(5δ, 0.0, -2δ)
            ω̇ = SVector(-0.3 * (ω[2] * ω[3]), 4δ - 1.5ω[2] - 0.8norm(v) * v[3], 0.4 * (ω[1] * ω[2]) + 0.5δ) - 0.5norm(ω) * ω
            SVector(v̇..., ω̇..., 1e4 * (u.kick - δ))
        end, SVector(0.0, 0, 0, 0, 0, 0, 0), (0.0, 0.1, 0.1, 0.05, -0.05))),
    ("P4 tank that empties, behind a valve at 1e4 rad/s",
     () -> rig((x, u, t) -> SVector(-x[2] * sqrt(max(x[1], 0.0)), 1e4 * (u.kick - x[2])), SVector(0.02, 0.5), (0.5, 0.8))),
    # the additions agreed in the conference
    ("A1 the body parked, released at the tick of 0.5 s by a discrete output",
     () -> rig((x, u, t) -> (v̇ = u.go * e1 - norm(vel(x)) * vel(x); SVector(v̇..., lag(x, u))), SVector(0.0, 0, 0, 0), KICKS; release = 50)),
    ("A2 a lag at 1e-4 s on the square root of a root input at zero",
     () -> rig((x, u, t) -> SVector(1 - x[1], (sqrt(u.w) + x[1] + u.kick - x[2]) / τ), SVector(0.0, 0.0), KICKS)),
    ("A3 the same on sqrt(t), from a clock at zero",
     () -> rig((x, u, t) -> SVector(1 - x[1], (sqrt(t) + x[1] + u.kick - x[2]) / τ), SVector(0.0, 0.0), KICKS)),
    ("A4 the same on sqrt(0t), a clock's term that stays at zero",
     () -> rig((x, u, t) -> SVector(1 - x[1], (sqrt(0t) + x[1] + u.kick - x[2]) / τ), SVector(0.0, 0.0), KICKS)),
    ("A5 two bodies at rest at equal positions, a lag at 1e-4 s on their distance",
     () -> rig((x, u, t) -> SVector(0.0, 0.0, 0.0, 0.0, (norm(SVector(x[1] - x[3], x[2] - x[4])) + u.kick - x[5]) / τ), SVector(0.3, -0.2, 0.3, -0.2, 0.0), KICKS)),
    ("A6 the same, three bodies evenly spaced, the lag on norm(r1 - 2r2 + r3)",
     () -> rig((x, u, t) -> SVector(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, (norm(SVector(x[1] - 2x[3] + x[5], x[2] - 2x[4] + x[6])) + u.kick - x[7]) / τ),
               SVector(0.25, 0.0, 0.5, 0.125, 0.75, 0.25, 0.0), KICKS)),
]
# the state at every tick, and once inside the transient after the last
function sampled(make, algorithm; kw...)
    m = quiet(() -> Model(make(); h_max = P, Δt_base = P, algorithm, kw...))
    samples = Vector{Float64}[]
    quiet() do
        init!(m, set(u = (w = 0.0,)))
        for k in 1:100
            fly!(m, Float64(k * P)); push!(samples, value.(copy(m.executor.xbuf)))
        end
        fly!(m, 1.0002); push!(samples, value.(copy(m.executor.xbuf)))
    end
    m.stepper isa Wrapped && close_streak!(m.stepper)
    (; samples, m)
end
println("\nSTIFF MODELS, 100 ticks of 10 ms: the largest error in tolerances over the ticks, attempts, steps that spent the budget, the sign")
for (name, make) in STIFF
    println(name)
    reference = try sampled(make, DP5(reltol = 1e-12, abstol = 1e-15); h_min = 1//10^12).samples catch err; println("   no reference: ", short(err)); nothing end
    for tol in (1e-3, 1e-6), method in (Rodas5P, BS3)
        try
            (; samples, m) = sampled(make, Counted(method(reltol = tol, abstol = 1e-3tol)))
            error = reference === nothing ? NaN : maximum(tolerances(p, q, tol) for (p, q) in zip(samples, reference))
            @printf("   %-8s %.0e  error %9.3g  attempts %7d  spent %3d  %s\n", nameof(method), tol, error, m.stepper.attempts, m.stepper.spent, sign_of(m))
        catch err
            @printf("   %-8s %.0e  THROWS %s\n", nameof(method), tol, short(err))
        end
    end
end
