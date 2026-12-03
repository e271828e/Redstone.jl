# Does a permuted linearization give the same tracker, and do the inputs
# separate a positional mistake? Run with --project=examples from the root.
using Redstone, RedstoneExamples
import Redstone: Simulation, init!, step!, set, signal, linearize, taps, trim!, get_state, get_input_face, get_output, build
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, tracker
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
standard = linearize(sim, longitudinal_taps())
permuted = linearize(sim, taps(x = (h = get_state("", :h), q = get_state("", :q), θ = get_state("", :θ),
                                    γ = get_state("", :γ), V = get_state("", :V)),
                               u = (δt = get_input_face(:δt), δe = get_input_face(:δe)),
                               y = (V = get_output("", :V), h = get_output("", :h))))
at_trim = NamedTuple{standard.x_labels}(Tuple(standard.x₀))
@show at_trim standard.u₀ permuted.u_labels
function commands(design, inputs; t_plus = 1//10)
    loop = Simulation(tracker(design); Δt_frame = 1//400, Δt_base = 1//200)
    init!(loop, set(u = inputs))
    step!(loop; t_plus)
    (δe = signal(loop, "u_unpack", :δe), δt = signal(loop, "u_unpack", :δt))
end
for (label, offsets) in (("above and fast", (V = 1.0, h = 5.0)), ("below and slow", (V = -1.0, h = -5.0)), ("far below", (V = -3.0, h = -40.0)))
    inputs = (V_meas = at_trim.V + offsets.V, γ_meas = at_trim.γ + 0.01, θ_meas = at_trim.θ + 0.02, q_meas = 0.03,
              h_meas = at_trim.h + offsets.h, h_ref = at_trim.h, V_ref = at_trim.V, δe_track = 0.0, δt_track = 0.0, engaged = true)
    a, b = commands(standard, inputs), commands(permuted, inputs)
    println(label, ": standard ", a, "  permuted ", b, "  gap ", maximum(abs, (a.δe - b.δe, a.δt - b.δt)))
end
