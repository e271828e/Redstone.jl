# A session probe of 2026-11-30, read-only, against the tip 48833670.
# Run from the repository root: julia --project=docs design/increments/20261130_read_surface/probe_bare_trim.jl
# Chapters 2 and 3 with the primitive as the root: the trim and the linearization against the grouped model.

using Redstone
import Redstone: Simulation, TrimProblem, trim!, set, reads, get_deriv, get_state, get_input, get_face, state, taps, linearize
import RedstoneExamples: Longitudinal, aircraft, level_flight, longitudinal_taps

bare_level_flight(; V = 50.0, h = 1000.0) = TrimProblem(
    guess = (θ = 0.0, δe = 0.0, δt = 0.5),
    lower = (θ = -0.3, δe = -0.5, δt = 0.0),
    upper = (θ = 0.3, δe = 0.5, δt = 1.0),
    condition = d -> set(x = (V = V, γ = 0.0, θ = d.θ, q = 0.0, h = h), u = (δe = d.δe, δt = d.δt)),
    reads = reads(V̇ = get_deriv("", :V), γ̇ = get_deriv("", :γ), q̇ = get_deriv("", :q)),
    residuals = (derivatives, d) -> (V̇ = derivatives.V̇, γ̇ = derivatives.γ̇, q̇ = derivatives.q̇),
    tolerances = (V̇ = 1e-9, γ̇ = 1e-9, q̇ = 1e-9))

bare = Simulation(Longitudinal(); Δt_frame = 1//100)
bare_report = trim!(bare, bare_level_flight(); baseline = set())
grouped = Simulation(aircraft(); Δt_frame = 1//100)
grouped_report = trim!(grouped, level_flight(); baseline = set())
println("bare solution:    ", bare_report.solution)
println("same solution:    ", bare_report.solution == grouped_report.solution)
println("state(bare, \"\"):  ", state(bare, ""))
println("same state:       ", state(bare, "") == state(grouped, "plant"))

bare_taps = taps(x = (V = get_state("", :V), γ = get_state("", :γ), θ = get_state("", :θ),
                      q = get_state("", :q), h = get_state("", :h)),
                 u = (δe = get_input(:δe), δt = get_input(:δt)),
                 y = (h = get_face(:h), V = get_face(:V)))
a = linearize(bare, bare_taps)
b = linearize(grouped, longitudinal_taps())
println("same A, B, C:     ", (a.A == b.A, a.B == b.B, a.C == b.C))
