# The protocol under load: an unpaced run, three checker devices taking on their
# own tasks, a task polling latest(sim), for T seconds of simulated time.
#   julia -t auto --startup-file=no --project=<tree>/test race.jl <tree> [t_end] [mutant]
# `mutant`: the take names nothing, so the loop may rewrite what a take copies.
tree = ARGS[1]
const T_END = length(ARGS) ≥ 2 ? parse(Float64, ARGS[2]) : 20.0
const MUTANT = length(ARGS) ≥ 3 && ARGS[3] == "mutant"
# Without a safepoint a device that takes without a pause blocks every collection.
const SAFE = get(ENV, "SAFEPOINT", "1") == "1"
# DEVICE_SAFEPOINT=0 drops the probe-side safepoint in the device loops alone.
const DEV_SAFE = get(ENV, "DEVICE_SAFEPOINT", SAFE ? "1" : "0") == "1"
include(joinpath(tree, "test", "repl.jl"))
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
whole(s) = (b = first(values(s.table.blocks)); v = b[1]; all(==(v), b) && abs(v - s.t) < 1e-9)
mutable struct Checker <: AbstractDevice; takes::Int; torn::Int; waits::Bool; end
function Redstone.loop(dev::Checker, handle)
    while running(handle)
        s = dev.waits ? wait_next_snapshot(handle) : latest(handle)
        s === nothing && continue
        dev.takes += 1
        whole(s) || (dev.torn += 1)
        DEV_SAFE && GC.safepoint()
        dev.waits || Threads.nthreads() > 1 || yield()   # one thread: let the loop run
    end
end
MUTANT && @eval R _hold!(hazard::HazardSlot{ST}, published::Published{ST}) where {ST} =
    @atomic :acquire published.latest
sim = Simulation(wide(2048); Δt_frame = 1//1000)
checkers = [Checker(0, 0, isodd(i)) for i in 1:3]
foreach(d -> attach!(sim, d, Talk()), checkers)
init!(sim; log_signals = false, log_status = false)
done = Threads.Atomic{Bool}(false)
inspector = Threads.@spawn begin
    takes, bad = 0, 0
    while !done[]
        s = latest(sim); s === nothing && continue
        takes += 1; whole(s) || (bad += 1)
        SAFE && GC.safepoint()
        Threads.nthreads() > 1 || yield()
    end
    (takes, bad)
end
wall = @elapsed run!(sim; t_end = T_END)
done[] = true
(itakes, ibad) = fetch(inspector)
println("RACE mutant=$MUTANT threads=$(Threads.nthreads()) frames=$(sim.run.frame) wall_s=$(round(wall, digits=1)) pool=$(isdefined(sim.data_plane, :pool) ? length(sim.data_plane.pool) : 0) safepoint=$SAFE device_safepoint=$DEV_SAFE")
for (i, d) in enumerate(checkers)
    println("  checker $i ", d.waits ? "(wait)" : "(latest)", " takes=$(d.takes) torn=$(d.torn)")
end
println("  latest(sim) takes=$itakes torn=$ibad")
