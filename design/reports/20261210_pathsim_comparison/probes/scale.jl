# First run and rebuild as the model grows, in one session.
include(joinpath(@__DIR__, "bench_redstone.jl"))
for N in (10, 11, 100, 300)
    t = @elapsed begin s = Simulation(loops(N); Δt_frame = 1//1000); init!(s, set(u = (r = 0.7,)); log = false, trace = false); run!(s; t_end = 0.002); end
    w = @elapsed begin s = Simulation(loops(N); Δt_frame = 1//1000); init!(s, set(u = (r = 0.7,)); log = false, trace = false); run!(s; t_end = 0.002); end
    @printf("components %4d: first %.2f s, rebuild %.3f s\n", 3N, t, w); flush(stdout)
end
