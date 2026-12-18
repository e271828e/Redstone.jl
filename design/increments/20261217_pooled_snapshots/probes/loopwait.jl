# Item 5: the loop's longest publication with readers that never pause.
#   julia -t auto --startup-file=no --project=<tree>/test loopwait.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Statistics
const R = Redstone
struct Wide{N} <: AbstractComponent end
Redstone.x_init(::Wide) = (q = 0.0,)
Redstone.y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
Redstone.y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
Redstone.x_deriv(::Wide, (; x)) = (q = 1.0,)
wide(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))
struct Talk <: AbstractBinding end
Redstone.is_input(::Talk) = true
Redstone.claims(::Talk) = ()
mutable struct Poller <: AbstractDevice; takes::Int; end
function Redstone.loop(dev::Poller, handle)
    while running(handle)
        latest(handle) === nothing || (dev.takes += 1)
        GC.safepoint()
    end
end
const SPANS = Float64[]
# Time every publication: `settled!` redefined with the timing around its call.
@eval R settled!(hooks::LoopHooks) =
    (t0 = time_ns(); publish!(hooks.sim, hooks.roster, hooks.pacer);
     push!(Main.SPANS, (time_ns() - t0) / 1e3);
     _stop_hit(hooks.sim, hooks.ignore_mask) !== nothing)
function one(case)
    empty!(SPANS); sizehint!(SPANS, 20000)
    sim = Simulation(wide(10240); Δt_frame = 1//1000)
    devs = case == :devices ? [Poller(0) for _ in 1:4] : Poller[]
    foreach(d -> attach!(sim, d, Talk()), devs)
    init!(sim; log_signals = false, log_status = false)
    done = Threads.Atomic{Bool}(false); sim_takes = Threads.Atomic{Int}(0)
    poll = case == :sim ? Threads.@spawn(while !done[]; latest(sim); GC.safepoint(); Threads.atomic_add!(sim_takes, 1); end) : nothing
    run!(sim; t_end = 10.0, pace = 1)
    done[] = true; poll === nothing || wait(poll)
    s = sort(SPANS)
    println(rpad(string(case), 8), " publications=", length(s), " median=", round(median(s), digits=2),
            " µs p99.9=", round(s[ceil(Int, 0.999length(s))], digits=1), " µs max=", round(maximum(s), digits=1),
            " µs takes=", sum(d -> d.takes, devs; init = 0) + sim_takes[])
end
for rep in 1:2, case in (:none, :devices, :sim)
    one(case)
end
