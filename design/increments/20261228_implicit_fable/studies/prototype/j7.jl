# J7: a bad row of the Jacobian read as zero, or taken again by finite differences, against BS3, on four coupled models.
include("common.jl")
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
    ("2 the same, pushed off rest at 0.5 s", () -> rig((x, u, t) -> (v̇ = (t ≥ 0.5) * e₁ - norm(vel(x)) * vel(x); SVector(v̇..., lag(x, u))), SVector(0.0, 0, 0, 0), (0.05, -0.05))),
    ("3 rigid body at rest, drag, actuator at 1e4 rad/s", () -> rig(function (x, u, t)
            v, ω, δ = vel(x), SVector(x[4], x[5], x[6]), x[7]
            v̇ = -cross(ω, v) - 0.5norm(v) * v + SVector(5δ, 0.0, -2δ)
            ω̇ = SVector(-0.3 * (ω[2] * ω[3]), 4δ - 1.5ω[2] - 0.8norm(v) * v[3], 0.4 * (ω[1] * ω[2]) + 0.5δ) - 0.5norm(ω) * ω
            SVector(v̇..., ω̇..., 1e4 * (u - δ))
        end, SVector(0.0, 0, 0, 0, 0, 0, 0), (0.0, 0.1, 0.1, 0.05, -0.05))),
    ("4 tank that empties, behind a valve at 1e4 rad/s", () -> rig((x, u, t) -> SVector(-x[2] * sqrt(max(x[1], 0.0)), 1e4 * (u - x[2])), SVector(0.02, 0.5), (0.5, 0.8))),
]
# the three treatments of a bad row
const TREATMENT = Ref(:zero); const BAD = Ref(0)
function Redstone._check_partials(model::Model, matrix::Matrix{Float64})
    all(isfinite, matrix) && return nothing
    BAD[] += 1
    rows = [i for i in axes(matrix, 1) if !all(isfinite, view(matrix, i, :))]
    if TREATMENT[] === :zero
        replace!(v -> isfinite(v) ? v : 0.0, matrix)
    else
        ex = model.executor; x = copy(ex.xbuf); evaluate!(ex); f₀ = copy(ex.ẋbuf)
        for j in axes(matrix, 2)
            δ = sqrt(eps()) * max(abs(x[j]), 1e-3)
            copyto!(ex.xbuf, x); ex.xbuf[j] = x[j] + δ; δ = ex.xbuf[j] - x[j]
            evaluate!(ex)
            foreach(i -> matrix[i, j] = (ex.ẋbuf[i] - f₀[i]) / δ, rows)
        end
        copyto!(ex.xbuf, x)
    end
    nothing
end
# the state at every tick, and once inside the transient after the last
function sampled(make, algorithm; h_max = P, kw...)
    m = Model(make(); h_max, Δt_base = P, algorithm, kw...); init!(m)
    samples, floors = Vector{Float64}[], 0
    fill!(EVALS, 0); BAD[] = 0
    for k in 1:100
        while m.executor.clock.t < Float64(k * P); b = m.floor_step; step!(m); floors += m.floor_step != b; end
        push!(samples, copy(m.executor.xbuf))
    end
    while m.executor.clock.t < 1.0002; step!(m; land_at = 1.0002); end
    push!(samples, copy(m.executor.xbuf))
    samples, floors
end
@printf("%-52s %-6s %-18s %10s %9s %9s %8s %8s %6s\n", "model", "tol", "treatment", "error/tol", "attempts", "f at F64", "f at Dual", "bad J", "floor")
for (name, make) in MODELS
    reference, = sampled(make, DP5(reltol = 1e-12, abstol = 1e-15); h_min = 1//10^12)
    check, = sampled(make, DP5(reltol = 1e-10, abstol = 1e-13); h_min = 1//10^12)
    unit(a, tol) = maximum(maximum(abs.(p .- q) ./ (1e-3tol .+ tol .* abs.(q))) for (p, q) in zip(a, reference))
    @printf("%s\n    the reference against one at 1e-10: %.2g units of 1e-6\n", name, unit(check, 1e-6))
    for tol in (1e-3, 1e-6), (label, method, treatment) in (("zero", Rodas5P, :zero), ("row by differences", Rodas5P, :differences), ("BS3", BS3, :zero))
        TREATMENT[] = treatment
        algorithm = Counted(method(reltol = tol, abstol = 1e-3tol))
        m_samples, floors = try sampled(make, algorithm) catch err; println("    ", label, " ", tol, " ", first(sprint(showerror, err), 300)); continue end
        evals = copy(EVALS); bad = BAD[]
        # the attempts, from a second run whose stepper is at hand
        m = Model(make(); h_max = P, Δt_base = P, algorithm); init!(m)
        while m.executor.clock.t < 1.0002; step!(m; land_at = 1.0002); end
        @printf("%-52s %-6.0e %-18s %10.3g %9d %9d %8d %8d %6d\n", "", tol, label, unit(m_samples, tol), m.stepper.attempts[], evals..., bad, floors)
    end
end
