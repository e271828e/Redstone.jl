# `series` of one 64-wide port over a full default log at 10 240 cells: 65 536
# frames, so 65 537 retained boundaries. Run from a tree's root with its project.
include("dropped_defs.jl")
using Redstone: series, reads, get_output
foot() = (s = read(`footprint -p $(getpid())`, String); m = match(r"Footprint:\s*([\d.]+ \w+)", s); m === nothing ? "?" : m[1])
sim = Simulation(model(); Δt_frame = 1 // 1000)
init!(sim)
t_run = @elapsed run!(sim; t_end = 65.536)
read_set = reads(a = get_output("w1", :v))
t_first = @elapsed (s = series(sim, read_set))
times = [@elapsed(series(sim, read_set)) for _ in 1:5]
bytes = @allocated series(sim, read_set)
println("run ", round(t_run; digits = 1), " s; first call ", round(1e3t_first; digits = 1), " ms; ", length(s.t), " boundaries; series of one 64-wide port: min ",
        round(1e3minimum(times); digits = 1), " ms, median ", round(1e3sort(times)[3]; digits = 1),
        " ms, ", round(bytes / 2^20; digits = 1), " MiB; footprint ", foot())
