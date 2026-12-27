# aircraft.jl: the examples' `flight_modes`, 31 components, with its trim and its linearization as literals.
using RedstoneExamples
import RedstoneExamples: flight_modes, manual, lqr_gains, CASCADE
import Redstone: override

const solution = (θ = 0.019930198715528237, δe = 0.025058167737049112, δt = 0.37233719527321874)
const linearization = (;
    A = [-0.037226324916712204 -4.895724671096536 -4.914275328903464 0.0 0.0; 0.00783315947402994 -2.468613162458357 2.468613162458357 0.0 0.0; 0.0 0.0 0.0 1.0 0.0; 1.0480678824809077e-14 20.416666666666668 -20.416666666666668 -3.675 0.0; 0.0 50.0 0.0 0.0 0.0],
    B = [0.0 2.4995035004089425; 0.0 0.00099644396599953; 0.0 0.0; -24.5 0.0; 0.0 0.0],
    C = [0.0 0.0 0.0 0.0 1.0; 1.0 0.0 0.0 0.0 0.0],
    D = [0.0 0.0; 0.0 0.0],
    x_labels = (:V, :γ, :θ, :q, :h), u_labels = (:δe, :δt), y_labels = (:h, :V),
    x₀ = [50.0, 0.0, 0.019930198715528237, 0.0, 1000.0], u₀ = [0.025058167737049112, 0.37233719527321874], y₀ = [1000.0, 50.0])
lqr_gains(linearization)   # ControlSystemsBase compiles here, ahead of the clock

model(::Val{:aircraft}) = flight_modes(solution, linearization)
start(::Val{:aircraft}) = override(manual(solution), set(u = (mode = CASCADE, h_ref = 1010.0)))
rates(::Val{:aircraft}) = (; step_length(1//400)..., Δt_base = 1//200)
