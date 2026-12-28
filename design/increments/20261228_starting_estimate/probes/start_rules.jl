# Four ways to start an adaptive run, on the real loop. Each rule is emulated by
# evaluating the model after `init!` and writing the stepper's proposal by hand.
using Redstone, RedstoneExamples, StaticArrays, LinearAlgebra, Printf
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, Simulation, init!, run!, set,
    BS3, DP5, state, step!, trim!
import RedstoneExamples: Longitudinal, level_flight

const N = Ref(0)          # derivative evaluations
const REACH = Ref(0.0)    # the largest |x| any evaluation saw
seen(x...) = (N[] += 1; REACH[] = max(REACH[], maximum(abs, x)))

struct Osc <: AbstractComponent end                       # q = cos t
x_init(::Osc) = (q = 1.0, v = 0.0); y_types(::Osc) = (q = Float64,); y_state(::Osc, (; x)) = (q = x.q,)
x_deriv(::Osc, (; x)) = (seen(x.q, x.v); (q = x.v, v = -x.q))

struct Kick <: AbstractComponent end                      # from rest at zero, q = 1 − cos t
x_init(::Kick) = (q = 0.0, v = 0.0); y_types(::Kick) = (q = Float64,); y_state(::Kick, (; x)) = (q = x.q,)
x_deriv(::Kick, (; x)) = (seen(x.q, x.v); (q = x.v, v = 1 - x.q))

struct Kep <: AbstractComponent; e::Float64; end
x_init(c::Kep) = (r = SVector(1 - c.e, 0.0), v = SVector(0.0, sqrt((1 + c.e) / (1 - c.e))))
y_types(::Kep) = (rx = Float64,); y_state(::Kep, (; x)) = (rx = x.r[1],)
x_deriv(::Kep, (; x)) = (seen(x.r..., x.v...); (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3))

struct Fast <: AbstractComponent; a0::Float64; end        # a pole at −1000 pulled along a slow one
x_init(c::Fast) = (a = c.a0, b = 1.0); y_types(::Fast) = (a = Float64,); y_state(::Fast, (; x)) = (a = x.a,)
x_deriv(::Fast, (; x)) = (seen(x.a, x.b); (a = -1000 * (x.a - x.b), b = -x.b))

struct Tank <: AbstractComponent end                      # throws below zero
x_init(::Tank) = 1.0; y_types(::Tank) = Float64; y_state(::Tank, (; x)) = x
x_deriv(::Tank, (; x)) = (seen(x); -0.1 * sqrt(x))

struct Still <: AbstractComponent end                     # an exact equilibrium
x_init(::Still) = (q = 1.0, v = 0.0); y_types(::Still) = (q = Float64,); y_state(::Still, (; x)) = (q = x.q,)
x_deriv(::Still, (; x)) = (seen(x.q, x.v); (q = x.v, v = 1 - x.q))

order(::BS3) = 3; order(::DP5) = 5
rms(v) = sqrt(sum(abs2, v) / length(v)); top(v) = maximum(abs, v)

"The model's derivative at its buffer and clock, a full sweep and flow."
f!(m) = (Redstone.evaluate!(m.exec); copy(m.exec.ẋbuf))

# MATLAB's rule for ode23 and ode45, one evaluation.
function matlab(m, alg, _)
    x0 = copy(m.exec.xbuf); f0 = f!(m)
    rate = top(f0 ./ max.(abs.(x0), alg.abstol / alg.reltol)) / (0.8 * alg.reltol^(1 / order(alg)))
    rate > 0 ? 1 / rate : Inf
end

# Hairer, Nørsett and Wanner, II.4, two evaluations.
function hairer(m, alg, h_max; norm = rms)
    x, clock = m.exec.xbuf, m.exec.clock
    x0 = copy(x); t0 = clock.t; f0 = f!(m)
    sc = alg.abstol .+ alg.reltol .* abs.(x0)
    d0, d1 = norm(x0 ./ sc), norm(f0 ./ sc)
    h0 = min((d0 < 1e-5 || d1 < 1e-5) ? 1e-6 : 0.01 * d0 / d1, h_max)
    x .= x0 .+ h0 .* f0; clock.t = t0 + h0
    f1 = f!(m)
    x .= x0; clock.t = t0
    d2 = norm((f1 .- f0) ./ sc) / h0
    h1 = max(d1, d2) ≤ 1e-15 ? max(1e-6, h0 * 1e-3) : (0.01 / max(d1, d2))^(1 / order(alg))
    min(100 * h0, h1)
end
hairer_max(m, alg, h_max) = hairer(m, alg, h_max; norm = top)

const RULES = (("today", nothing), ("matlab", matlab), ("hairer", hairer), ("hairer-max", hairer_max))

function trial(component, alg, h_max, T; condition = set(), exact = nothing, read = s -> state(s, "").q)
    for (name, rule) in RULES
        N[] = 0; REACH[] = 0.0
        sim = Simulation(component; h_max = h_max, algorithm = alg)
        init!(sim, condition); m = sim.model
        N[] = 0; REACH[] = 0.0
        outcome = try
            estimate = Inf
            if rule !== nothing
                estimate = rule(m, alg, Float64(h_max))
                m.stepper.control.proposal = estimate
            end
            spent = N[]
            step!(sim)
            first_n, first_h, reach = N[], Float64(m.exec.clock.t), REACH[]
            run!(sim; t_end = T)
            err = exact === nothing ? NaN : abs(read(sim) - exact)
            @sprintf("estimate %9.3g  first step %9.3g  evals in it %3d (%d the rule's)  reach %8.3g | to T: steps %5d evals %6d  err %8.2g",
                     estimate, first_h, first_n, spent, reach, m.steps, N[], err)
        catch e
            "throws " * string(nameof(typeof(e))) * (e isa Redstone.StepError ? " (" * string(nameof(typeof(e.cause))) * ")" : "")
        end
        @printf("  %-11s %s\n", name, outcome)
    end
end

for (A, tag) in ((BS3, "BS3"), (DP5, "DP5")), tol in (1e-3, 1e-6)
    alg = A(reltol = tol, abstol = tol / 1000)
    println("\n######## ", tag, " reltol ", tol, " abstol ", tol / 1000)
    for hm in (1, 100)
        println("== oscillator from (1, 0), h_max ", hm, ", T = 10");      trial(Osc(), alg, hm, 10.0; exact = cos(10.0))
        println("== oscillator kicked from (0, 0), h_max ", hm, ", T = 10"); trial(Kick(), alg, hm, 10.0; exact = 1 - cos(10.0))
        println("== exact equilibrium, h_max ", hm, ", T = 10");           trial(Still(), alg, hm, 10.0; exact = 1.0)
        println("== Kepler e = 0.8, h_max ", hm, ", T = 2π");              trial(Kep(0.8), alg, hm, 2π; exact = 0.2, read = s -> state(s, "").r[1])
        println("== fast pole, off its manifold, h_max ", hm, ", T = 1");  trial(Fast(0.0), alg, hm, 1.0; exact = NaN, read = s -> state(s, "").a)
        println("== fast pole, on its manifold, h_max ", hm, ", T = 1");   trial(Fast(1.0), alg, hm, 1.0; exact = NaN, read = s -> state(s, "").a)
        println("== tank, h_max ", hm, ", T = 10");                        trial(Tank(), alg, hm, 10.0; exact = (1 - 0.05 * 10)^2, read = s -> state(s, ""))
    end
    sim0 = Simulation(Longitudinal(); h_max = 1 // 100)
    sol = trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
    trimmed = set(x = (θ = sol.θ,), u = (δe = sol.δe, δt = sol.δt))
    off = set(x = (V = 55.0, θ = sol.θ), u = (δe = sol.δe, δt = sol.δt))
    for hm in (1, 100)
        println("== aircraft from trim, h_max ", hm, ", T = 120");     trial(Longitudinal(), alg, hm, 120.0; condition = trimmed, read = s -> state(s, "").V)
        println("== aircraft off trim, h_max ", hm, ", T = 120");      trial(Longitudinal(), alg, hm, 120.0; condition = off, read = s -> state(s, "").V)
    end
end
