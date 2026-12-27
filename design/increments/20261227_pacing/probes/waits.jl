# The waits and the load of a paced run at the default lead, for frames of 1 to 20 ms and no device.
# The waits and overruns of a row should add up to `expected`, give or take 2, and its load stay at or
# under 12% of a core. From the repo's root, on a quiet machine:
#     julia --project=test <this file> [seconds a run, 2] [runs a row, 3]
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, latest
const seconds = parse(Float64, get(ARGS, 1, "2"))
const runs = parse(Int, get(ARGS, 2, "3"))
const lead = 0.01

cpu() = ccall(:clock, Culong, ()) / 1e6
function paced(ms)
    sim = Simulation(osc(); Δt_frame = ms // 1000)
    init!(sim); run!(sim; pace = 1.0, t_end = 0.1)
    frames = ceil(Int, seconds / (ms / 1000) - 1e-9)
    expected = (frames - 1) ÷ ceil(Int, lead / (ms / 1000) - 1e-9)      # the last top ends the run
    for _ in 1:runs
        init!(sim); GC.gc()
        used, start = cpu(), time_ns()
        run!(sim; pace = 1.0, t_end = seconds)
        load = 100 * (cpu() - used) / ((time_ns() - start) / 1e9)
        pacer = latest(sim).status.pacer
        within = abs(pacer.waits + pacer.overruns - expected) ≤ 2 && load ≤ 12
        println(lpad(ms, 3), " ms frames  waits ", lpad(pacer.waits, 4), "  overruns ", lpad(pacer.overruns, 3),
                "  expected ", lpad(expected, 4), "  load ", lpad(round(load; digits = 1), 5), " %  peak debt ",
                round(1e3 * pacer.peak_debt; digits = 2), " ms  ", within ? "ok" : "OUT")
    end
end
foreach(paced, (1, 3, 5, 10, 20))
