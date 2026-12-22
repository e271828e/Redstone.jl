# The starts of `BS3` compared, against the tree at `2fb080ef`. A wrapper backend
# holds a reference to the model, so its `propose` can evaluate it and `src/`
# needs no change. `:today`, `:floor` and `:bound` are the starts weighed, and
# `:rate` is the estimate chosen. The `:hairer*` modes are variants of it: his
# thresholds with `h_min` for `1e-6` s, no cap, and the cap with a clamped probe.
using Redstone, StaticArrays, Printf
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, BS3, Group, Simulation, Model,
    bind_stepper, propose, proposes, attempt!, discontinuity!, start_point, end_point,
    checkpoint_stepper, restore_stepper!, reset_stepper!, evaluate!, init!, run!, step!, set, trim!,
    x_init, y_types, y_state, x_deriv, series, reads, get_output
import Redstone.Library: Source, FirstOrderLag
import RedstoneExamples: Longitudinal, level_flight, autopilot, cruise, pitch_hold

const PROBE = Ref(NaN)
struct Start <: AbstractAlgorithm
    mode::Symbol
    inner::BS3
end
mutable struct StartStepper{T,S} <: AbstractStepper
    const mode::Symbol
    const inner::S
    model::Any
    probes::Int
    first::Float64                     # the start's estimate
    const log::Vector{NTuple{4,Float64}}   # t, h, accepted, excursion of the stage points
end
function bind_stepper(a::Start, ::Type{T}, n::Int) where {T}
    s = bind_stepper(a.inner, T, n)
    StartStepper{T,typeof(s)}(a.mode, s, nothing, 0, NaN, NTuple{4,Float64}[])
end
proposes(::Start) = true
checkpoint_stepper(s::StartStepper) = checkpoint_stepper(s.inner)
restore_stepper!(s::StartStepper, c) = restore_stepper!(s.inner, c)
discontinuity!(s::StartStepper) = discontinuity!(s.inner)
start_point(s::StartStepper) = start_point(s.inner)
end_point(s::StartStepper) = end_point(s.inner)
function reset_stepper!(s::StartStepper)
    reset_stepper!(s.inner)
    s.mode === :floor && (s.inner.proposal = 0.0)
    s.probes = 0; empty!(s.log); nothing
end
function propose(s::StartStepper)
    if s.inner.proposal == Inf && s.mode in (:bound, :hairer, :hairer_free, :hairer_cap, :rate)
        s.inner.proposal = s.first = estimate(s, s.model)
    end
    s.inner.proposal
end
function estimate(s, model)
    (; x₀, k₁, k₂, reltol, abstol) = s.inner
    exec = model.exec; x, ẋ = exec.xbuf, exec.ẋbuf; t = exec.clock.t
    h_min, h_max = Float64(model.deployment.h_min), Float64(model.deployment.h_max)
    copyto!(x₀, x)
    evaluate!(model); copyto!(k₁, ẋ); s.probes += 1
    if s.mode === :bound                       # ode23: one evaluation
        return Redstone._starting_bound(s.inner)
    end
    scale(i) = abstol + reltol * abs(x₀[i])
    worst(v) = maximum(i -> abs(v(i)) / scale(i), eachindex(x₀))
    d₀, d₁ = worst(i -> x₀[i]), worst(i -> k₁[i])
    if s.mode === :rate                        # 1% of each component's own scale, no fallback
        r = maximum(i -> abs(k₁[i]) / max(abs(x₀[i]), abstol / reltol), eachindex(x₀))
        h₀ = r > 0 ? min(0.01 / r, h_max) : h_max
    elseif s.mode === :hairer                  # its thresholds, the fallback h_min for 1e-6 s
        h₀ = (d₀ < 1e-5 || d₁ < 1e-5) ? h_min : clamp(d₀ / d₁ / 100, h_min, h_max)
    else                                       # no threshold: the clamp alone
        h₀ = d₁ == 0 ? h_max : clamp(d₀ / d₁ / 100, h_min, h_max)
    end
    x .= x₀ .+ h₀ .* k₁; exec.clock.t = t + h₀
    # the probe's shift against 1% of max(|xᵢ|) + abstol/reltol
    PROBE[] = maximum(i -> abs(h₀ * k₁[i]) / (0.01 * (abs(x₀[i]) + abstol / reltol)), eachindex(x₀))
    evaluate!(model); copyto!(k₂, ẋ); s.probes += 1
    copyto!(x, x₀); exec.clock.t = t
    d₂ = worst(i -> k₂[i] - k₁[i]) / h₀
    d = max(d₁, d₂)
    h₁ = d ≤ 1e-15 ? Inf : cbrt(0.01 / d)
    s.mode in (:hairer, :hairer_cap, :rate) ? min(100h₀, h₁) : h₁
end
function attempt!(s::StartStepper, model::Model, h)
    t = model.exec.clock.t
    length(s.log) ≥ LIMIT[] && error("cut off")
    ok = attempt!(s.inner, model, h)
    (; x₀, k₁, k₂, xnext) = s.inner
    e = maximum(i -> max(abs(h / 2 * k₁[i]), abs(0.75h * k₂[i]), abs(xnext[i] - x₀[i])), eachindex(x₀))
    push!(s.log, (t, h, ok, e))
    ok
end

function row(label, make, mode, t_end; condition = nothing, startcond = nothing, tol = (1e-3, 1e-6))
    alg = Start(mode, BS3(reltol = tol[1], abstol = tol[2]))
    sim = make(alg); s = sim.model.stepper; s.model = sim.model
    condition === nothing ? init!(sim) : init!(sim, condition)
    status = "ok"
    try
        Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
            run!(sim; t_end)
        end
    catch err
        status = "THROW " * first(replace(sprint(showerror, err), '\n' => ' '), 90)
    end
    L = s.log
    acc = count(l -> l[3] == 1, L); rej = length(L) - acc
    a = [l for l in L if l[3] == 1][1:min(acc, 60)]
    first_h = isempty(a) ? NaN : a[1][2]
    rej1 = something(findfirst(l -> l[3] == 1, L), length(L) + 1) - 1
    settled = isempty(a) ? 0 : findfirst(l -> l[3] == 1 && l[2] ≥ 0.5 * maximum(x -> x[2], a[1:min(end, 25)]), L)
    evals = 4 * length(L) + s.probes
    n1 = count(l -> l[3] == 1 && l[1] < Float64(sim.model.deployment.Δt_frame) - 1e-12, L)
    floor_n = 0
    try floor_n = Redstone.latest(sim) |> x -> Redstone.writer_status(x, "loop").totals.step_floor; catch; end
    far = isempty(L) ? NaN : maximum(l -> l[4], L[1:min(end, rej1 + 1)])
    mode === :rate && @printf("   estimate=%.3g probe shift/limit=%.3g\n", s.first, PROBE[])
    @printf("%-26s %-12s first_h=%-9.3g rej@start=%d att_to_settle=%-3d frame1=%-4d steps=%-5d rej=%-3d evals=%-6d floor=%d excursion=%-9.3g %s\n",
            label, mode, first_h, rej1, settled, n1, acc, rej, evals, floor_n, far, status)
end
const MODES = (:today, :floor, :bound, :rate)
const LIMIT = Ref(typemax(Int))         # attempts before a run is cut off
sweep(label, make, t_end; kw...) = (foreach(m -> row(label, make, m, t_end; kw...), MODES); println())
