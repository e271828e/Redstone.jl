# Which plant parameter change moves chapter 4's loop phase outside (-180°, 0°), for a mutant of the pin
# "phase within (-180°, 0°)"; and the continuous step's distance from its reference at 9 s.
#   julia --startup-file=no --project=docs ../tutorial_3_review_probes/probe_phase.jl
import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, at, combine, linearize, labeled
module Nominal
using Redstone
import Redstone: AbstractComponent, StateEvent, x_init, m_init, s_init, u_types, y_types, y_state, y_direct, x_deriv,
    state_events, set, at, combine, TrimProblem, reads, get_state, get_deriv,
    get_input_face, get_output, taps, Absolute, Relative, Group, input_passthrough
import Redstone.Library: PID, DiscretePID
include(joinpath(@__DIR__, "longitudinal_head.jl"))
end
import .Nominal: Longitudinal, level_flight, longitudinal_taps, pitch_hold
import ComponentArrays
using LinearAlgebra

function phase_range(plant)
    sim = Simulation(plant; Δt_frame = 1//100)
    report = trim!(sim, level_flight(); baseline = set())
    lin = labeled(linearize(sim, longitudinal_taps()))
    s4 = [:V, :γ, :θ, :q]
    A = lin.A[s4, s4]; b = lin.B[s4, :δe]; c = [0 0 1 0]
    L(s) = (-2.0 - 1.0 / s) * (c * ((s * I - A) \ b))[1]
    ω = exp10.(range(-1, 2; length = 30001))
    i = findfirst(w -> abs(L(im * w)) < 1, ω)
    (status = report.status, range = extrema(w -> rad2deg(angle(L(im * w))), ω),
     ω_c = i === nothing ? NaN : ω[i], eig = eigvals(A))
end

for (name, plant) in (("nominal", Longitudinal()), ("Cmα = +0.3", Longitudinal(Cmα = 0.3)),
                      ("Cmα = -0.1", Longitudinal(Cmα = -0.1)), ("CD0 = 0", Longitudinal(CD0 = 0.0, k = 0.0)),
                      ("Cmq = +5", Longitudinal(Cmq = 5.0)), ("Cmδe = +1.2", Longitudinal(Cmδe = 1.2)),
                      ("CLα = 1", Longitudinal(CLα = 1.0)), ("Iyy = 18000", Longitudinal(Iyy = 18000.0)))
    r = try phase_range(plant) catch err; sprint(showerror, err)[1:min(end, 200)] end
    println(name, " => ", r)
end

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
sim = Simulation(pitch_hold(); Δt_frame = 1//200)
init!(sim, combine(set(u = (θ_ref = solution.θ + 0.05, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                   at("θ_ctl", set(x = (q = solution.δe,)))))
run!(sim; t_end = 60.0)
f = series(sim, reads(θ = get_output("plant", :θ)))
ref = solution.θ + 0.05
for t in (4.0, 9.0, 20.0, 40.0, 60.0)
    println("t = $t: θ - θ_ref = ", f.θ[findfirst(==(t), f.t)] - ref)
end
