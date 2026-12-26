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
# the adaptive step below the clock's resolution: how many boundaries at one clock
mutable struct Count <: Redstone.FrameHooks; n::Int; same::Int; t::Float64; model::Any; end
Redstone.frame_top!(::Count) = false
Redstone.settled!(h::Count) = (t = h.model.exec.clock.t; h.same += t == h.t; h.t = t; h.n += 1; h.n >= 10_000)
let model = Model(root; Δt_frame = 1//100, h_min = 1//10^9, algorithm = BS3(reltol = 1e-14, abstol = 1e-20))
    init!(model, point; t0 = 1.7980000001e9)
    h = Count(0, 0, NaN, model)
    stopped = frame!(model, 1, h)
    println("tight BS3 at the Unix origin: ", h.n, " boundaries, ", h.same, " with the clock unmoved, abandoned ", stopped)
end
