include(joinpath(@__DIR__, "setup.jl"))
for bound in (Inf, 64)
    sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
    shows = 0; errs = Dict{String,Int}(); first_err = ""
    t0 = time()
    while time() - t0 < 25
        init!(sim, set(u = (in = 1.0,)); log_max = bound)
        task = Threads.@spawn run!(sim; t_end = 2000.0)
        while !istaskdone(task)
            try; sprint(show, MIME"text/plain"(), sim); shows += 1
            catch e; k = string(nameof(typeof(e))); errs[k] = get(errs, k, 0) + 1
                isempty(first_err) && (first_err = sprint(showerror, e, catch_backtrace())[1:min(end,700)]); end
        end
        wait(task)
    end
    println("log_max=$bound shows=$shows errors=$errs\n", first_err)
end
