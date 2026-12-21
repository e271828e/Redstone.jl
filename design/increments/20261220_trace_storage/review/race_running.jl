# trace(sim) on the main task while a paced run! records on another thread.
# A device stages all 40 faces of a wide writer with one value each frame, so a
# whole record holds 40 equal positive values at positions 1:40.
include(joinpath(@__DIR__, "prelude.jl"))
mutable struct Stager40 <: AbstractDevice
    n::Int
end
function loop(dev::Stager40, handle)
    while running(handle)
        wait_next_snapshot(handle)
        dev.n += 1
        v = Float64(dev.n)
        stage!(handle, ("a$i" => v for i in 1:20)..., ("b$i" => v for i in 1:20)...)
    end
    nothing
end
const PACE = parse(Float64, get(ARGS, 1, "20")); const T_END = parse(Float64, get(ARGS, 2, "100"))
sim = Simulation(wide_root_inputs(20); Δt_frame = 1//1000)
attach!(sim, Stager40(0), Greedy())
init!(sim, wide_zero(20))
task = Threads.@spawn run!(sim; pace = PACE, t_end = T_END)
calls, anomalies, errors = 0, Dict{String,Int}(), Dict{String,Int}()
examples = String[]
deadline = time() + 4 * T_END / PACE + 30
while !istaskdone(task) && time() < deadline
    global calls += 1
    try
        trc = trace(sim)
        for r in trc.batches
            vals = [last(e) for e in r.entries]
            what = r.writer != 1 ? "writer $(r.writer)" :
                   length(r.entries) != 40 ? "n=$(length(r.entries))" :
                   first.(r.entries) != 1:40 ? "positions" :
                   !all(==(vals[1]), vals) ? "torn values" :
                   !(vals[1] > 0) ? "value $(vals[1])" : ""
            if what != ""
                anomalies[what] = get(anomalies, what, 0) + 1
                length(examples) < 5 && push!(examples, "call $calls frame $(r.frame): $what $(r.entries[1:min(end,3)])")
            end
        end
    catch err
        key = string(typeof(err))
        errors[key] = get(errors, key, 0) + 1
        length(examples) < 10 && push!(examples, "call $calls threw " * sprint(showerror, err)[1:min(end, 200)])
    end
end
timedwait(() -> istaskdone(task), 60.0)
println("task done: ", istaskdone(task), " failed: ", istaskfailed(task), " lifecycle: ", lifecycle(sim))
println("threads: ", Threads.nthreads(), " calls: ", calls, " frames: ", sim.run.frame,
        " pages: ", length(sim.run.trace.pages))
println("anomalies: ", anomalies)
println("errors: ", errors)
foreach(println, examples)
final = try trace(sim) catch err; println("final trace threw ", typeof(err)); exit() end
println("final trace clean: ", all(r -> length(r.entries) == 40 && all(==(last(r.entries[1])), last.(r.entries)), final.batches))
