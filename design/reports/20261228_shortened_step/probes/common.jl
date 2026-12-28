using Redstone, StaticArrays, Printf
import Redstone: x_init, y_types, y_state, x_deriv, s_init, s_update, state_events, m_init,
    AbstractComponent, Group, Absolute, StateEvent, Simulation, init!, run!, step!, series, reads,
    get_output, BS3, DP5, RULE, TALLY, H_MAX
struct Osc <: AbstractComponent; ω::Float64; end
x_init(::Osc) = SVector(1.0, 0.0); y_types(::Osc) = SVector{2,Float64}
y_state(::Osc, (; x)) = x
x_deriv(c::Osc, (; x)) = SVector(x[2], -c.ω^2 * x[1])
struct VdP <: AbstractComponent; μ::Float64; end
x_init(::VdP) = SVector(2.0, 0.0); y_types(::VdP) = SVector{2,Float64}
y_state(::VdP, (; x)) = x
x_deriv(c::VdP, (; x)) = SVector(x[2], c.μ * (1 - x[1]^2) * x[2] - x[1])
struct Kepler <: AbstractComponent end
x_init(::Kepler) = SVector(0.2, 0.0, 0.0, 3.0); y_types(::Kepler) = SVector{4,Float64}
y_state(::Kepler, (; x)) = x
x_deriv(::Kepler, (; x)) = (r3 = sqrt(x[1]^2 + x[2]^2)^3; SVector(x[3], x[4], -x[1]/r3, -x[2]/r3))
struct Scalar{F} <: AbstractComponent; f::F; x₀::Float64; end
x_init(c::Scalar) = c.x₀; y_types(::Scalar) = Float64
y_state(::Scalar, (; x)) = x
x_deriv(c::Scalar, (; x, t)) = c.f(t, x)
stiff() = Scalar((t, x) -> -200 * (x - cos(t)), 1.0)
burst() = Scalar((t, x) -> -x + 20 * exp(-((mod(t, 5.0) - 2.5) / 0.05)^2), 0.0)
ramp() = Scalar((t, x) -> 1.0, 0.0)
struct Tick <: AbstractComponent end
s_init(::Tick) = (n = 0,); y_types(::Tick) = (n = Int,)
y_state(::Tick, (; s)) = (n = s.n,); s_update(::Tick, (; s)) = (n = s.n + 1,)
# a localized event at `period` that resets its own ramp, beside the plant
struct Bounce <: AbstractComponent; period::Float64; end
x_init(::Bounce) = (q = 0.0,); m_init(::Bounce) = (n = 0,); y_types(::Bounce) = (q = Float64,)
y_state(::Bounce, (; x)) = (q = x.q,); x_deriv(::Bounce, _) = (q = 1.0,)
bg(c::Bounce, (; x)) = x.q - c.period
bh(::Bounce, (; x, m)) = (x = (q = 0.0,), m = (n = m.n + 1,))
state_events(::Bounce) = (b = StateEvent(bg, bh; localized = true),)

rig(p; tick = nothing, event = nothing) = 
    tick !== nothing ? Group((; p, a = Tick()); sample_times = (; a = Absolute(tick))) :
    event !== nothing ? Group((; p, b = Bounce(event))) : Group((; p))
function fly(rule, root, alg; h_max, t_end, land_at = (), chop = nothing, h_min = 1//10^9)
    RULE[] = rule; H_MAX[] = Float64(h_max); fill!(TALLY, 0)
    sim = Simulation(root; h_max, algorithm = alg, h_min)
    init!(sim; land_at, log_max = Inf)
    chop === nothing ? run!(sim; t_end) : foreach(t -> run!(sim; t_end = t), chop)
    s = series(sim, reads(x = get_output("p")))
    (t = s.t, x = s.x, acc = TALLY[1], rej = TALLY[2], short = TALLY[3], over = TALLY[4], n = length(s.t))
end
const RULES = (:now, :scale, :scalecap, :bounded, :elem_clear, :elem_keep, :keepmax, :freeze, :integral)
function compare(name, root, alg; ref = true, rules = RULES, kw...)
    order = alg isa BS3 ? 3 : 5
    base = nothing
    println("\n== ", name, "  ", alg)
    @printf("  %-11s %8s %7s %7s %6s %7s %9s %7s\n", "rule", "attempts", "reject", "short", "over1", "ratio", "error", "cost=")
    for rule in rules
        f = try fly(rule, root, alg; kw...) catch e; println("  $rule  FAILED ", first(sprint(showerror, e), 150)); continue end
        err = NaN
        if ref
            r = fly(:now, root, DP5(reltol = 1e-12, abstol = 1e-13); h_max = kw[:h_max], t_end = kw[:t_end], land_at = f.t)
            pos = Dict(zip(r.t, r.x)); 
            err = maximum(haskey(pos, t) ? maximum(abs, x .- pos[t]) : 0.0 for (t, x) in zip(f.t, f.x))
        end
        a = f.acc + f.rej
        base === nothing && (base = (a, err))
        @printf("  %-11s %8d %7d %7d %6d %7.3f %9.2e %7.3f\n", rule, a, f.rej, f.short, f.over, a / base[1], err,
                a / base[1] * (err / base[2])^(1 / order))
    end
end
