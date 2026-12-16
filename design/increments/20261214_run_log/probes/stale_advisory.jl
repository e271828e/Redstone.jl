# A door's advisory on a log that a second door replaces before any frame runs.
include("dropped_defs.jl")
using Redstone: latest, step!
sim = Simulation(Group((a = Wide{4}(),)); Δt_frame = 1 // 1000)
init!(sim)
big = cld(Sys.total_memory() ÷ 2, sim.run.log.slot_bytes)
init!(sim; log_max = big)     # past half of memory, and no frame
init!(sim; log_max = 16)      # small
step!(sim)
loop = only(w for w in latest(sim).status.writers if w.who == "loop")
println("advisories in the small run: ", loop.totals.log_memory, "  ", loop.recent)
println("the small log reserves ", first(Redstone._log_bytes(sim.run.log)), " B")
