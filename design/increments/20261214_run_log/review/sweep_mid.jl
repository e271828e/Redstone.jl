# A sweep whose logs reserve less than half of memory each: dropped logs pile up
# until their reservations pass half of memory. Footprint after each simulation.
include(joinpath(@__DIR__, "..", "..", "wt_land", "design", "increments", "20261214_run_log", "probes", "dropped_defs.jl"))
foot() = (s = read(`footprint -p $(getpid())`, String); m = match(r"Footprint:\s*([\d.]+ \w+)", s); m === nothing ? "?" : m[1])
const LOGMAX = parse(Int, get(ENV, "LOGMAX", "6000"))
const N = parse(Int, get(ENV, "N", "10"))
@noinline function one_bounded(frames)
    sim = Simulation(model(); Δt_frame = 1 // 1000)
    init!(sim; log_max = LOGMAX); run!(sim; t_end = frames / 1000)
    Redstone._mapped_bytes(sim.run.log)
end
full0 = Base.gc_num().full_sweep
print("start ", foot(), " half=", Sys.total_memory() ÷ 2 ÷ 2^20, " MiB"); flush(stdout)
for k in 1:N
    b = one_bounded(LOGMAX)
    print(" | ", foot(), " (mapped ", Redstone.LOG_MAPPED[] ÷ 2^20, " MiB, full ", Base.gc_num().full_sweep - full0, ")"); flush(stdout)
end
println()
