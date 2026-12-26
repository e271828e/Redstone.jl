# How often the shipped pacer forgives, and so reports `DebtReanchor`, in a run too slow for its
# pace. A discrete controller burns the wall time given at each tick of 0.1 s.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, run!, latest
const BURN = Ref(0.0)
function s_update(::Ctl, (; u))
    t0 = time_ns(); while time_ns() - t0 < 1e9BURN[]; end
    -0.3 * u.p
end
sim = Simulation(loop(1//10)(); Δt_frame = 1//50, h_max = 1//50); init!(sim); run!(sim; t_end = 0.2)
for (burn, T) in ((0.0, 2.0), (0.15, 3.0), (0.3, 3.0))
    BURN[] = burn; init!(sim); w = time_ns(); run!(sim; pace = 1.0, t_end = T)
    st = latest(sim).status
    println("burn $burn s per tick: wall ", round((time_ns() - w) / 1e9; digits = 2), " s; ", st.pacer)
end
