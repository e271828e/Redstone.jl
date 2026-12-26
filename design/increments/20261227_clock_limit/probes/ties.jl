include(joinpath(pwd(), "test", "repl.jl"))
@eval Redstone _last_frame(::Deployment, ::Float64) = 10^6
fmt(x) = string(x)
root = feedback_model()
point = set(u = (ref = 0.7,))
function go(name; t0, n, kw...)
    model = Model(root; kw...)
    init!(model, point; t0)
    clocks = [model.exec.clock.t]
    boundaries = Ref(0)
    for k in 1:n
        try
            frame!(model, k)
        catch err
            println(name, ": frame ", k, " threw ", sprint(showerror, err)[1:min(end, 300)]); return
        end
        push!(clocks, model.exec.clock.t)
    end
    ties = count(i -> clocks[i] == clocks[i+1], 1:n)
    ck = try checkpoint(model); "taken" catch err; sprint(showerror, err)[1:min(end, 260)] end
    println(name, ": ulp ", eps(clocks[end]), ", ", n, " frames, ", ties, " tie(s) passed in silence; checkpoint: ", ck)
end
go("ties, dt 0.1 from 1e15"; t0 = 1e15, n = 10, Δt_frame = 1//10)
go("no tie, dt 1/4 from 1e15"; t0 = 1e15, n = 10, Δt_frame = 1//4)
go("no tie, dt 1/2 from 1e15"; t0 = 1e15, n = 10, Δt_frame = 1//2)
go("no tie, dt 1 from 1e15"; t0 = 1e15, n = 10, Δt_frame = 1)
go("Unix origin, dt 1/100"; t0 = 1.7980000001e9, n = 10, Δt_frame = 1//100)
go("Unix origin, BS3, h_min 1e-9"; t0 = 1.7980000001e9, n = 100, Δt_frame = 1//100, h_min = 1//10^9, algorithm = BS3())
# conversions
for f in (() -> Redstone._frames_to(1e300, 0.0, 0.1), () -> Redstone._frame_at(1e300, 0.0, 0.1))
    println(try f() catch err; typeof(err) end)
end

# a discrete component whose ticks tie: the count of ticks run against the ticks due
let model = Model(Group((; c = TickCounter()); sample_times = (; c = Relative(1))); Δt_frame = 1//10, Δt_base = 1//10)
    init!(model; t0 = 1e15)
    foreach(k -> frame!(model, k), 1:10)
    println("ticks from 1e15 at 0.1 s: ", state(model, "c").n, " run, 11 due")
end
