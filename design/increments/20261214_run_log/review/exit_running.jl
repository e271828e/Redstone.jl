# A run on another thread when the process exits: Julia runs every finalizer at
# exit, Mmap's munmap among them, while the loop may still write its log.
include(joinpath(@__DIR__, "thin_fuzz_setup.jl"))
init!(sim, set(u = (in = 1.0,)); log_max = parse(Int, get(ENV, "LOGMAX", "65536")))
t = Threads.@spawn run!(sim; t_end = Inf)
sleep(2.0)
println("lifecycle: ", lifecycle(sim), " boundary ", latest(sim).boundary); flush(stdout)
exit(0)
