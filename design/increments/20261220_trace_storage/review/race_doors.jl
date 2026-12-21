# trace(sim) on the main task while another thread opens doors and steps.
include(joinpath(@__DIR__, "prelude.jl"))
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
const ROUNDS = parse(Int, get(ARGS, 1, "300"))
sim = Simulation(four(); Δt_frame = 1//10)
init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0)))
step!(sim; frames = 3)
cp = checkpoint(sim)
recording = trace(sim)
door_errors = Dict{String,Int}()
function doors!()
    for r in 1:ROUNDS
        door = (() -> init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))), () -> overlay!(sim),
                () -> restore!(sim, cp), () -> restore!(sim, cp.state), () -> replay!(sim, recording))[mod1(r, 5)]
        try
            door()
            for k in 1:50
                stage!(sim, "a" => Float64(k), "d" => -Float64(k)); step!(sim)
            end
        catch err
            key = string(typeof(err)); door_errors[key] = get(door_errors, key, 0) + 1
        end
    end
end
task = Threads.@spawn doors!()
calls, errors, examples, bad = 0, Dict{String,Int}(), String[], 0
deadline = time() + 600
while !istaskdone(task) && time() < deadline
    global calls += 1
    try
        t = trace(sim)
        global bad += count(r -> any(e -> !(last(e) isa Float64), r.entries), t.batches)
    catch err
        key = string(typeof(err))
        errors[key] = get(errors, key, 0) + 1
        length(examples) < 6 && push!(examples, sprint(showerror, err)[1:min(end, 300)])
    end
end
println("task done: ", istaskdone(task), " failed: ", istaskfailed(task))
println("threads: ", Threads.nthreads(), " calls: ", calls, " bad records: ", bad)
println("trace errors: ", errors)
println("door errors: ", door_errors)
foreach(println, unique(examples))
