# Probe for ruling 6 of chapter 2 in `notes_tutorial_review.md`: the longitudinal
# aircraft under a density law, `ρ0 * exp(-h / H)`, with and without a thrust that
# follows the density, beside the constant density the examples package ships. For
# each it prints the trim at three altitudes, the `h` column and the eigenvalues of
# `A`, the modes with and without the altitude, and chapter 1's flight. Run from the
# repository's root as `julia --project=docs <this file>`.

import Redstone: AbstractComponent, x_init, u_types, y_types, y_state, x_deriv
import Redstone: Simulation, TrimProblem, trim!, set, reads, get_deriv, get_state, get_input, get_output
import Redstone: taps, linearize, labeled, init!, run!, series
import ComponentArrays
using LinearAlgebra
const g = 9.81

@kwdef struct Plane <: AbstractComponent
    m::Float64 = 1000.0; S::Float64 = 16.0; c̄::Float64 = 1.5; Iyy::Float64 = 1800.0
    T_max::Float64 = 2500.0; ρ0::Float64 = 1.225; H::Float64 = Inf
    lapse::Bool = false     # thrust proportional to density
    CL0::Float64 = 0.3; CLα::Float64 = 5.0; CD0::Float64 = 0.03; k::Float64 = 0.05
    Cm0::Float64 = 0.05; Cmα::Float64 = -1.0; Cmq::Float64 = -12.0; Cmδe::Float64 = -1.2
end
x_init(::Plane) = (V = 50.0, γ = 0.0, θ = 0.0, q = 0.0, h = 1000.0)
u_types(::Plane) = (δe = Float64, δt = Float64)
y_types(::Plane) = (V = Float64, γ = Float64, θ = Float64, q = Float64, h = Float64, α = Float64)
y_state(::Plane, (; x)) = (V = x.V, γ = x.γ, θ = x.θ, q = x.q, h = x.h, α = x.θ - x.γ)
function x_deriv(plant::Plane, (; x, u))
    (; m, S, c̄, Iyy, T_max, ρ0, H, CL0, CLα, CD0, k, Cm0, Cmα, Cmq, Cmδe) = plant
    (; V, γ, θ, q, h) = x
    (; δe, δt) = u
    α = θ - γ
    ρ = ρ0 * exp(-h / H)
    q̄ = 0.5 * ρ * V^2
    CL = CL0 + CLα * α
    Cm = Cm0 + Cmα * α + Cmq * q * c̄ / (2V) + Cmδe * δe
    lift = q̄ * S * CL
    drag = q̄ * S * (CD0 + k * CL^2)
    moment = q̄ * S * c̄ * Cm
    thrust = δt * T_max * (plant.lapse ? ρ / ρ0 : 1.0)
    (V = (thrust * cos(α) - drag) / m - g * sin(γ),
     γ = (lift + thrust * sin(α)) / (m * V) - g * cos(γ) / V,
     θ = q, q = moment / Iyy, h = V * sin(γ))
end
level_flight(; V = 50.0, h = 1000.0) = TrimProblem(
    guess = (θ = 0.0, δe = 0.0, δt = 0.5), lower = (θ = -0.3, δe = -0.5, δt = 0.0), upper = (θ = 0.3, δe = 0.5, δt = 1.0),
    condition = d -> set(x = (V = V, γ = 0.0, θ = d.θ, q = 0.0, h = h), u = (δe = d.δe, δt = d.δt)),
    reads = reads(V̇ = get_deriv("", :V), γ̇ = get_deriv("", :γ), q̇ = get_deriv("", :q)),
    residuals = (r, d) -> (V̇ = r.V̇, γ̇ = r.γ̇, q̇ = r.q̇), tolerances = (V̇ = 1e-9, γ̇ = 1e-9, q̇ = 1e-9))
the_taps() = taps(
    x = (V = get_state("", :V), γ = get_state("", :γ), θ = get_state("", :θ), q = get_state("", :q), h = get_state("", :h)),
    u = (δe = get_input("", :δe), δt = get_input("", :δt)),
    y = (h = get_output("", :h), V = get_output("", :V)))
modes(A) = [(ωn = round(abs(s), digits = 4), ζ = round(-real(s) / abs(s), digits = 4), period = round(2π / imag(s), digits = 3)) for s in eigvals(A) if imag(s) > 0]

function study(name, plant)
    println("\n===== ", name)
    for h in (0.0, 1000.0, 2000.0)
        sim = Simulation(plant; Δt_frame = 1//100)
        r = trim!(sim, level_flight(; h); baseline = set())
        println("trim h=$h: ", map(v -> round(v, sigdigits = 5), r.solution))
    end
    sim = Simulation(plant; Δt_frame = 1//100)
    sol = trim!(sim, level_flight(); baseline = set()).solution
    lin = labeled(linearize(sim, the_taps()))
    A = lin.A
    println("A h column: ", collect(A[:, :h]))
    println("eigvals(A): ", eigvals(collect(A)))
    println("modes 5-state: ", modes(collect(A)))
    s4 = [:V, :γ, :θ, :q]
    println("modes 4-state: ", modes(collect(A[s4, s4])))
    println("cond(A) = ", cond(collect(A)), "  cond([A B; C D]) = ", cond([collect(lin.A) collect(lin.B); collect(lin.C) collect(lin.D)]))
    # chapter 1's flight, 5 m/s fast at the trim's controls
    for t_end in (120.0, 1200.0)
        sim = Simulation(plant; Δt_frame = 1//100)
        init!(sim, set(x = (V = 55.0, θ = sol.θ), u = (δe = sol.δe, δt = sol.δt)))
        run!(sim; t_end)
        f = series(sim, reads(V = get_output("", :V), h = get_output("", :h)))
        up = [f.t[i] for i in 2:length(f.t) if f.V[i - 1] < 50.0 <= f.V[i]]
        println("flight to $t_end: V ", round.(extrema(f.V), digits = 3), " climb ", round(maximum(f.h) - 1000, digits = 2),
                " periods ", round.(diff(up)[1:min(4, end)], digits = 2), " final V,h ", round(f.V[end], digits = 3), " ", round(f.h[end], digits = 2))
    end
end
study("constant density", Plane())
study("exponential, H = 10 km", Plane(H = 10_000.0))
study("exponential with thrust lapse", Plane(H = 10_000.0, lapse = true))
