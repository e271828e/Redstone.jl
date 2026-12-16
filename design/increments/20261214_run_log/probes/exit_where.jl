using Redstone
import Redstone: Simulation, init!, set, run!, stop!, lifecycle, latest
say(s) = (println(stderr, "  ", s); flush(stderr))
say("default threads $(Threads.nthreads(:default)), interactive $(Threads.nthreads(:interactive)), main in $(Threads.threadpool())")
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
init!(sim, set(u = (disturbance = 0.0,)))
t_end = parse(Float64, ARGS[1])
Threads.@spawn run!(sim; t_end)
say("spawned"); sleep(0.5); say("main is back: $(lifecycle(sim)), boundary $(latest(sim).boundary)")
say("calling exit"); exit(0)
