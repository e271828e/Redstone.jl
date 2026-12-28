# J8: a NaN partial taken again beside the point, against zero and the row's differences.
include("common.jl")
using Logging
import Redstone: _zero_nonfinite!, _seed, NO_STEP, SERVICE_WIDTH
const P = 1//100
const EVALS = [0, 0]                         # of the component's flow: at `Float64`, at a `Dual`
tally(x) = (EVALS[eltype(x) === Float64 ? 1 : 2] += 1)
struct Coupled{F,N} <: AbstractComponent; f::F; x₀::SVector{N,Float64}; end
x_init(c::Coupled) = c.x₀
u_types(::Coupled) = Float64
y_types(::Coupled) = Float64
y_state(::Coupled, (; x)) = x[1]
x_deriv(c::Coupled, (; x, u, t)) = (tally(x); c.f(x, u, t))
# the tick's command: `values[k]` cycled
struct Command{N} <: AbstractComponent; values::NTuple{N,Float64}; end
s_init(::Command) = (n = 0,)
y_types(::Command) = Float64
y_state(c::Command, (; s)) = c.values[mod1(s.n + 1, length(c.values))]
s_update(::Command, (; s)) = (n = s.n + 1,)
rig(f, x₀, values) = Group((; c = Coupled(f, x₀), cmd = Command(values)); local_wires = ("cmd/y" => "c/u",))
e₁ = SVector(1.0, 0.0, 0.0); vel(x) = SVector(x[1], x[2], x[3])
const τ = 1e-4
lag(x, u) = (norm(vel(x)) + u - x[4]) / τ
MODELS = [
    ("1 parked body, airspeed lag at 1e-4 s, kicked", () -> rig((x, u, t) -> (v̇ = -norm(vel(x)) * vel(x); SVector(v̇..., lag(x, u))), SVector(0.0, 0, 0, 0), (0.05, -0.05))),
    ("2b pushed off rest by the tick at 0.5 s", () -> rig(function (x, u, t)
            push, kick = u > 5 ? (1.0, u - 10) : (0.0, u)
            v̇ = push * e₁ - norm(vel(x)) * vel(x)
            SVector(v̇..., lag(x, kick))
        end, SVector(0.0, 0, 0, 0), ntuple(k -> (isodd(k) ? 0.05 : -0.05) + 10 * (k > 50), 101))),
    ("3 rigid body at rest, drag, actuator at 1e4 rad/s", () -> rig(function (x, u, t)
            v, ω, δ = vel(x), SVector(x[4], x[5], x[6]), x[7]
            v̇ = -cross(ω, v) - 0.5norm(v) * v + SVector(5δ, 0.0, -2δ)
            ω̇ = SVector(-0.3 * (ω[2] * ω[3]), 4δ - 1.5ω[2] - 0.8norm(v) * v[3], 0.4 * (ω[1] * ω[2]) + 0.5δ) - 0.5norm(ω) * ω
            SVector(v̇..., ω̇..., 1e4 * (u - δ))
        end, SVector(0.0, 0, 0, 0, 0, 0, 0), (0.0, 0.1, 0.1, 0.05, -0.05))),
    ("4 tank that empties, behind a valve at 1e4 rad/s", () -> rig((x, u, t) -> SVector(-x[2] * sqrt(max(x[1], 0.0)), 1e4 * (u - x[2])), SVector(0.02, 0.5), (0.5, 0.8))),
]
struct Natural{F,X} <: AbstractComponent; f::F; x₀::X; end
x_init(c::Natural) = c.x₀
y_types(::Natural) = Float64
y_state(::Natural, (; x)) = first(x)
x_deriv(c::Natural, (; x, t)) = c.f(x, t)
V3 = SVector{3,Float64}
e1 = SVector(1.0, 0.0, 0.0)
q̄(v) = 0.5 * 1.2 * dot(v, v)
α(v) = atan(v[3], v[1])
sideslip(v) = asin(v[2] / norm(v))
lift(v) = q̄(v) * SVector(-0.1, -0.3sideslip(v), -5.0α(v))
CASES = [
    ("quadratic drag norm(v)*v, at rest, pushed", x -> e1 - norm(x) * x, zeros(V3)),
    ("the same, at rest, unpushed (trimmed on the ground)", x -> -norm(x) * x, zeros(V3)),
    ("the same, in motion", x -> e1 - norm(x) * x, V3(1, 0, 0)),
    ("scalar drag abs(v)*v, at rest", x -> 1 - abs(x) * x, 0.0),
    ("drag as sqrt(u^2+w^2)*v, at rest", x -> e1 - sqrt(x[1]^2 + x[3]^2) * x, zeros(V3)),
    ("drag q̄(v)*v/norm(v), at rest (value itself NaN)", x -> e1 - q̄(x) * x / norm(x), zeros(V3)),
    ("angle of attack atan(w, u), at rest", x -> e1 - SVector(0.0, 0.0, 0.1 * atan(x[3], x[1])), zeros(V3)),
    ("the same times q̄, at rest", x -> e1 + SVector(0.0, 0.0, q̄(x) * -α(x)), zeros(V3)),
    ("the same, in flight", x -> SVector(0.0, 0.0, q̄(x) * -α(x)), V3(50, 0, 2)),
    ("the same, one component only: u = 0, w = 1", x -> e1 + SVector(0.0, 0.0, q̄(x) * -α(x)), V3(0, 0, 1)),
    ("Torricelli outflow 1 - sqrt(level), empty tank", x -> 1 - sqrt(x), 0.0),
    ("the same guarded sqrt(max(level, 0))", x -> 1 - sqrt(max(x, 0)), 0.0),
    ("the same, a full tank", x -> 0.1 - sqrt(x), 1.0),
    ("orifice sign(dp)*sqrt(abs(dp)), dp = 0", x -> 1 - sign(x) * sqrt(abs(x)), 0.0),
    ("position along a spring norm(r) - 1, r = 0", x -> -(norm(x) - 1) * SVector(1.0, 1.0, 1.0), zeros(V3)),
    ("power law max(x, 0)^0.7 at zero", x -> 1 - max(x, 0)^0.7, 0.0),
    ("power law max(x, 0)^1.4 at zero", x -> 1 - max(x, 0)^1.4, 0.0),
    ("acos(x) at x = 1", x -> -acos(x), 1.0),
]

EXTRA = [
    ("X1 flow between two empty tanks, sqrt(h1) - sqrt(h2), the first filling", x -> (q = sqrt(x[1]) - sqrt(x[2]); SVector(1.0 - q, q - 0.5x[2])), SVector(0.0, 0.0)),
    ("X2 a level counted down, 1 - sqrt(-x), filling", x -> -(1.0 - sqrt(-x[1])) * SVector(1.0, 0.0) - SVector(0.0, x[2]), SVector(0.0, 1.0)),
    ("X3 the same, empty and at rest", x -> SVector(sqrt(-x[1]), -x[2]), SVector(0.0, 1.0)),
    ("X4 a lag at 1e4 behind the relative speed of two bodies at rest", x -> SVector(0.0, 0.0, 0.0, 0.0, 1e4 * (norm(SVector(x[1] - x[3], x[2] - x[4])) + cos(x[6]) - x[5]), 1.0), SVector(0.0, 0.0, 0.0, 0.0, 1.0, 0.0)),
]
# --- the arms
const ARM = Ref(:zero); const δ₀ = Ref(1e-75); const CUT = Ref(1/sqrt(1e-75)); const REFINED = Ref(false)
# the shift of the state k at zero: `δ` as stated, or of its own size and along its own flow
@inline shift(k, ẋ) = REFINED[] ? copysign(δ₀[] * (1 + k / 64), ẋ == 0 ? 1.0 : ẋ) : δ₀[]
function second_pass!(jacobian, executor)
    (; matrix, scratch) = jacobian
    x, ẋ = scratch.xbuf, scratch.ẋbuf
    any(isnan, matrix) || return nothing
    @inbounds for k in eachindex(x)
        x[k] == 0 && (x[k] = ServiceDual(shift(k, ForwardDiff.value(ẋ[k]))))
    end
    for group in Iterators.partition(eachindex(x), SERVICE_WIDTH)
        any(isnan, view(matrix, :, group)) || continue
        @inbounds for k in group; x[k] = _seed(ForwardDiff.value(x[k]), k, group); end
        evaluate!(scratch)
        @inbounds for (slot, k) in enumerate(group), i in eachindex(ẋ)
            isnan(matrix[i, k]) || continue
            slope = ForwardDiff.partials(ẋ[i], slot)
            matrix[i, k] = abs(slope) ≤ CUT[] ? slope : NaN
        end
        @inbounds for k in group; x[k] = ServiceDual(ForwardDiff.value(x[k])); end
    end
    nothing
end
function row_differences!(jacobian, ex)
    matrix = jacobian.matrix
    all(isfinite, matrix) && return nothing
    rows = [i for i in axes(matrix, 1) if !all(isfinite, view(matrix, i, :))]
    x = copy(ex.xbuf); evaluate!(ex); f₀ = copy(ex.ẋbuf)
    for j in axes(matrix, 2)
        copyto!(ex.xbuf, x); ex.xbuf[j] = x[j] + sqrt(eps()) * max(abs(x[j]), 1e-3); δ = ex.xbuf[j] - x[j]
        evaluate!(ex)
        foreach(i -> matrix[i, j] = (ex.ẋbuf[i] - f₀[i]) / δ, rows)
    end
    copyto!(ex.xbuf, x)
    nothing
end
function Redstone.state_jacobian!(jacobian::StateJacobian{Float64}, executor::Executor)
    invoke(state_jacobian!, Tuple{StateJacobian,Executor}, jacobian, executor)
    ARM[] === :second && second_pass!(jacobian, executor)
    ARM[] === :differences && row_differences!(jacobian, executor)
    jacobian.matrix
end
arm!(name) = (ARM[] = startswith(name, "second") || startswith(name, "refined") ? :second : Symbol(name);
              REFINED[] = startswith(name, "refined"); δ₀[] = endswith(name, "1e-30") ? 1e-30 : 1e-75;
              CUT[] = REFINED[] ? δ₀[]^(-1/4) : 1 / sqrt(δ₀[]); nothing)
ARMS = ["zero", "differences", "second", "second 1e-30", "refined", "refined 1e-30"]
warned(m) = count(!=(NO_STEP), m.partial_steps)
why(err) = err isa StepError ? string(nameof(typeof(err.cause))) : string("THROWN ", nameof(typeof(err)))

function coupled(make, algorithm; kw...)
    m = Model(make(); h_max = P, Δt_base = P, algorithm, kw...); init!(m)
    samples = Vector{Float64}[]
    for k in 1:100
        while m.executor.clock.t < Float64(k * P); step!(m); end
        push!(samples, copy(m.executor.xbuf))
    end
    while m.executor.clock.t < 1.0002; step!(m; land_at = 1.0002); end
    push!(samples, copy(m.executor.xbuf)), m
end
println("=== J7's coupled models: error in tolerances, attempts, states warned of")
for (name, make) in MODELS
    println(name); arm!("zero")
    reference, = coupled(make, DP5(reltol = 1e-12, abstol = 1e-15); h_min = 1//10^12)
    for tol in (1e-3, 1e-6), arm in [ARMS; "BS3"]
        arm == "BS3" || arm!(arm)
        method = arm == "BS3" ? BS3 : Rodas5P
        line = try
            samples, m = coupled(make, Counted(method(reltol = tol, abstol = 1e-3tol)))
            e = maximum(maximum(abs.(p .- q) ./ (1e-3tol .+ tol .* abs.(q))) for (p, q) in zip(samples, reference))
            @sprintf("%10.3g %8d %3d", e, m.stepper.attempts[], warned(m))
        catch err; why(err) end
        @printf("   %.0e  %-14s %s\n", tol, arm, line)
    end
end
println("\n=== figure 2's cases and four more: error in tolerances / attempts / warned")
function single_run(f, x₀, algorithm)
    m = Model(single(Natural((x, t) -> f(x), x₀)); h_max = 10, h_min = 1//10^9, algorithm = Counted(algorithm)); init!(m)
    while m.executor.clock.t < 1; step!(m; land_at = 1.0); end
    copy(m.executor.xbuf), m
end
for (name, f, x₀) in [CASES; EXTRA]
    println(name); arm!("zero")
    reference = try first(single_run(f, x₀, DP5(reltol = 1e-11, abstol = 1e-13))) catch err; println("   no reference: ", why(err)); nothing end
    for tol in (1e-3, 1e-6)
        print("   ", tol, " ")
        for arm in [ARMS; "BS3"]
            arm == "BS3" || arm!(arm)
            method = arm == "BS3" ? BS3 : Rodas5P
            print(" | ", arm, ": ", try
                x, m = single_run(f, x₀, method(reltol = tol, abstol = 1e-3tol))
                e = reference === nothing ? NaN : maximum(abs.(x .- reference) ./ (1e-3tol .+ tol .* abs.(reference)))
                @sprintf("%.2g/%d/%d", e, m.stepper.attempts[], warned(m))
            catch err; why(err) end)
        end
        println()
    end
end
println("\n=== bytes of an attempt with a NaN to repair, after one like it")
for arm in ARMS[[1, 3, 5]]
    arm!(arm)
    m = Model(first(MODELS)[2](); h_max = P, Δt_base = P, algorithm = Rodas5P()); init!(m)
    foreach(_ -> step!(m), 1:5)
    bytes(m) = @allocated attempt!(m.stepper, m, 1e-5)
    bytes(m); println("   ", arm, " ", bytes(m))
end
