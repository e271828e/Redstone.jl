# Prototype probe: chapters 1 to 3 on the bare primitive against the grouped model,
# bit for bit. Runs against the worktree before stage 3 removes `aircraft()`.
# julia --startup-file=no --project=/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface/examples/test \
#     /Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_probe_bare_primitive.jl

using Redstone
import Redstone: Simulation, TrimProblem, trim!, set, at, combine, init!, run!, series, reads,
    get_output, get_output_face, get_state, get_deriv, get_input_face, state, taps, linearize
import RedstoneExamples: Longitudinal, aircraft, level_flight, longitudinal_taps

# Chapter 1.
bare = Simulation(Longitudinal(); Δt_frame = 1//100)
init!(bare, set(x = (V = 55.0, θ = 0.019930), u = (δe = 0.025058, δt = 0.37234)))
run!(bare; t_end = 120.0)
grouped = Simulation(aircraft(); Δt_frame = 1//100)
init!(grouped, combine(at("plant", set(x = (V = 55.0, θ = 0.019930))), set(u = (δe = 0.025058, δt = 0.37234))))
run!(grouped; t_end = 120.0)
a = series(bare, reads(V = get_output("", :V), h = get_output("", :h)))
b = series(grouped, reads(V = get_output("plant", :V), h = get_output("plant", :h)))
f = series(bare, reads(V = get_output_face(:V)))
println("ch1 flight V, h bitwise: ", (a.V == b.V, a.h == b.h), "  get_output_face(:V) same: ", f.V == a.V)
println("ch1 state bitwise: ", state(bare, "") == state(grouped, "plant"))

# Chapter 2.
bare_level_flight(; V = 50.0, h = 1000.0) = TrimProblem(
    guess = (θ = 0.0, δe = 0.0, δt = 0.5),
    lower = (θ = -0.3, δe = -0.5, δt = 0.0),
    upper = (θ = 0.3, δe = 0.5, δt = 1.0),
    condition = d -> set(x = (V = V, γ = 0.0, θ = d.θ, q = 0.0, h = h), u = (δe = d.δe, δt = d.δt)),
    reads = reads(V̇ = get_deriv("", :V), γ̇ = get_deriv("", :γ), q̇ = get_deriv("", :q)),
    residuals = (derivatives, d) -> (V̇ = derivatives.V̇, γ̇ = derivatives.γ̇, q̇ = derivatives.q̇),
    tolerances = (V̇ = 1e-9, γ̇ = 1e-9, q̇ = 1e-9))
bare_t = Simulation(Longitudinal(); Δt_frame = 1//100)
grouped_t = Simulation(aircraft(); Δt_frame = 1//100)
bare_report = trim!(bare_t, bare_level_flight(); baseline = set())
grouped_report = trim!(grouped_t, level_flight(); baseline = set())
println("ch2 solution bitwise: ", bare_report.solution == grouped_report.solution, " ", bare_report.solution)
println("ch2 state bitwise: ", state(bare_t, "") == state(grouped_t, "plant"))
slow_b = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), bare_level_flight(V = 20.0); baseline = set())
slow_g = trim!(Simulation(aircraft(); Δt_frame = 1//100), level_flight(V = 20.0); baseline = set())
println("ch2 slow trim same: ", slow_b.solution == slow_g.solution, " ", slow_b.converged, " ", slow_g.converged)

# Chapter 3.
bare_taps = taps(x = (V = get_state("", :V), γ = get_state("", :γ), θ = get_state("", :θ),
                      q = get_state("", :q), h = get_state("", :h)),
                 u = (δe = get_input_face(:δe), δt = get_input_face(:δt)),
                 y = (h = get_output("", :h), V = get_output("", :V)))
la = linearize(bare_t, bare_taps)
lb = linearize(grouped_t, longitudinal_taps())
println("ch3 A, B, C, D bitwise: ", (la.A == lb.A, la.B == lb.B, la.C == lb.C, la.D == lb.D))
