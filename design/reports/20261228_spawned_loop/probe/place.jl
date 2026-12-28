# Where a paced run's loop runs: thread sharing with the root task and with a device.
# julia -t T,I --project=<repo> place.jl <where> <root> <margin> [lead] [device]
#  where  root|default|interactive   root  idle|busy200|busy20   device none|wait|busy
# Reads only public figures: the pacer's status, and the loop's thread from a model stage.
using Redstone
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, Simulation, init!, run!, latest, set,
    AbstractDevice, loop, attach!, running, wait_next_snapshot, stop!
const TIDS = zeros(Int, 64)
struct Osc <: AbstractComponent end
x_init(::Osc) = (q = 1.0, v = 0.0)
y_types(::Osc) = (y = Float64,)
y_state(::Osc, (; x)) = (TIDS[Threads.threadid()] += 1; (y = x.q,))
x_deriv(::Osc, (; x)) = (q = x.v, v = -x.q)
mutable struct Dev <: AbstractDevice; mode::Symbol; seen::Int; tids::Set{Int}; end
function busy(sec); t = time_ns(); while time_ns() - t < sec * 1e9; GC.safepoint(); end; end
function loop(d::Dev, h)
    while running(h)
        wait_next_snapshot(h); d.seen += 1; push!(d.tids, Threads.threadid())
        d.mode === :busy && busy(0.02)
    end
end
where_, root, margin = ARGS[1], ARGS[2], parse(Float64, ARGS[3])
lead = parse(Float64, get(ARGS, 4, "0.01")); device = Symbol(get(ARGS, 5, "none"))
const SECONDS = 5.0
sim = Simulation(Osc(); h_max = 1 // 1000)
dev = Dev(device, 0, Set{Int}()); device === :none || attach!(sim, dev)
go(t) = run!(sim; pace = 1, t_end = t, margin, lead)
start(t) = where_ == "root" ? (go(t); nothing) : where_ == "default" ? Threads.@spawn(go(t)) : Threads.@spawn(:interactive, go(t))
init!(sim); r = start(0.3); r === nothing || wait(r)          # warm-up
init!(sim); fill!(TIDS, 0)
r = start(SECONDS)
if r !== nothing
    if root == "idle"; wait(r)
    else
        d = root == "busy200" ? 0.2 : 0.02
        while !istaskdone(r); busy(d); sleep(0.05); end        # a command, then an idle prompt
    end
end
p = latest(sim).status.pacer
println(rpad("t=$(Threads.nthreads()),$(Threads.nthreads(:interactive)) loop=$where_ root=$root margin=$margin lead=$lead dev=$device", 78),
    " peak_debt_ms=", round(1e3p.peak_debt; digits = 1), " overruns=", p.overruns, " reanchors=", p.reanchors, " forgiven_s=", round(p.forgiven; digits = 2),
    " oversleeps=", p.oversleeps, "/", p.waits, " tids=", [i => c for (i, c) in enumerate(TIDS) if c > 0], device === :none ? "" : " dev_seen=$(dev.seen) dev_tids=$(sort!(collect(dev.tids)))")
