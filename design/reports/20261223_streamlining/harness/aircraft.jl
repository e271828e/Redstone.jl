# The examples' aircraft under `flight_modes`: 33 components over 9 assemblies,
# with the trim and the linearization as literals, so nothing runs before the model.
using StaticArrays
using RedstoneExamples
import RedstoneExamples: Longitudinal, flight_modes, manual, level_flight, longitudinal_taps, CASCADE
import Redstone: Group, override, set
import Redstone.Library: FirstOrderLag
const deployment = (Δt_frame = 1//400, Δt_base = 1//200)
const horizon = 5.0
isfile(joinpath(@__DIR__, "operating_point.jl")) && include("operating_point.jl")
RedstoneExamples.lqr_gains(linearization)   # ControlSystemsBase's own compile, off the clocks
model(::Symbol) = flight_modes(solution, linearization)
condition(::Symbol) = override(manual(solution), set(u = (mode = CASCADE, h_ref = 1010.0)))
# The same model with one more lag at the root, an edit of the topology.
function previous(::Symbol)
    base = model(:aircraft)
    Group(base; children = (; lag = FirstOrderLag(τ = 0.05), base.children...),
          local_wires = (Redstone.local_wires(base)..., "plant/q" => "lag/u"))
end
