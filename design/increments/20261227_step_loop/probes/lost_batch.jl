# Replays that their own `t_end` cuts and that are resumed from their checkpoint: how many lose the
# recording's one batch. 362 of 400 did before the checkpoint carried its run's last drain.
# Run it from the root of the tree: TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
println("--- a batch lost by an identical build")
rig() = Group((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0))); input_wires = ("in" => "f/u",))
dep = Deployment(rig(); h_max = 1, h_min = 1//10^6, algorithm = BS3())
live = Simulation(dep); init!(live, set(u = (in = 1.0,))); step!(live; steps = 3); stage!(live, "in" => -5.0); step!(live; steps = 3); trc = trace(live)
println("live boundaries ", status_series(live).t, "\n  the one batch drained at ", only(trc.batches).t)
function show_loss()
    lost = Tuple{Float64,Int}[]
    for k in 1:400
        own = trc.last_boundary * k / 401
        a = Simulation(dep); replay!(a, trc); run!(a; t_end = own); n = length(trace(a).batches)
        replay!(a, trc; from = checkpoint(a)); run!(a); n += length(trace(a).batches)
        n == 1 || push!(lost, (own, n))
    end
    println(length(lost), " of 400 end times lose it, from ", isempty(lost) ? "" : first(lost), " to ", isempty(lost) ? "" : last(lost))
    isempty(lost) && return
    own = first(lost[1]); a = Simulation(dep); replay!(a, trc); run!(a; t_end = own); t1 = status_series(a).t
    replay!(a, trc; from = checkpoint(a)); run!(a)
    println("t_end = ", own, ": first replay ", t1, ", resumed ", status_series(a).t, ", input at the end ", get_in(a), " for ", get_in(live), ", x ", a.model.exec.xbuf, " for ", live.model.exec.xbuf)
end
get_in(s) = signal(s, "", :in)
show_loss()
println("--- a fixed step halted at a t* and gone on, curved guards")
mutable struct HaltAt <: Rs.StepHooks; n::Int; at::Int; ts::Vector{Float64}; m::Any; end
Rs.step_start!(::HaltAt) = false
Rs.settled!(h::HaltAt) = (push!(h.ts, h.m.exec.clock.t); (h.n += 1) == h.at)
curved(ths) = Group(merge((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0))), NamedTuple{Tuple(Symbol("s", i) for i in eachindex(ths))}(Tuple(Stamper(th) for th in ths)));
    input_wires = ("in" => "f/u",), local_wires = Tuple("f/y" => "s$i/sig" for i in eachindex(ths)))
function halted(rtol)
    d = Deployment(curved((0.2, 0.5, 0.8, 1.1)); h_max = 2//5, localization_reltol = rtol)
    pt = set(u = (in = 1.0,)); same = Dict(true => 0, false => 0); ex = nothing
    w = Model(d); hw = HaltAt(0, -1, Float64[], w); init!(w, pt); for _ in 1:10; step!(w, hw); end
    for at in 1:length(hw.ts)-1
        q = Model(d); hq = HaltAt(0, at, Float64[], q); init!(q, pt); while !step!(q, hq); end
        r = Model(d); restore!(r, checkpoint(q)); hr = HaltAt(0, -1, Float64[], r); while r.exec.clock.t < hw.ts[end] - 1e-9; step!(r, hr); end
        ok = hw.ts[at+1:end] == hr.ts && w.exec.xbuf == r.exec.xbuf; same[ok] += 1
        ok || ex !== nothing || (i = findfirst(k -> hw.ts[at+k] != hr.ts[k], eachindex(hr.ts)); ex = (hw.ts[at], i === nothing ? nothing : (hw.ts[at+i], hr.ts[i]), w.exec.xbuf - r.exec.xbuf))
    end
    println("reltol ", rtol, ": boundaries ", length(hw.ts), ", restored same ", same, " e.g. ", ex)
end
halted(1e-6); halted(1e-3); halted(1e-9)
