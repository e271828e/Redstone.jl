# Items 1, 3, 4 and 9: publication, the take, the simulation's take, the pool's memory.
#   julia -t auto --startup-file=no --project=<tree>/test pubcost.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test, Statistics
include(joinpath(tree, "test", "utils.jl"))
const R = Redstone
const PROTO = isdefined(R, :take_snapshot!)
println("tree: ", tree, "  prototype: ", PROTO)

struct Wide{N} <: AbstractComponent end
Redstone.x_init(::Wide) = (q = 0.0,)
Redstone.y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
Redstone.y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
Redstone.x_deriv(::Wide, (; x)) = (q = 1.0,)
wide(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))
mutable struct Idle <: AbstractDevice end
Redstone.loop(::Idle, handle) = nothing
struct Talk <: AbstractBinding end
Redstone.is_input(::Talk) = true
Redstone.claims(::Talk) = ()

med(f, n) = (ts = Float64[]; for _ in 1:n; push!(ts, f()); end; median(ts))
timed(f) = (t0 = time_ns(); f(); (time_ns() - t0) / 1e3)   # µs

for cells in (640, 2048, 10240, 40960)
    sim = Simulation(wide(cells); Δt_frame = 1//1000)
    handles = [attach!(sim, Idle(), Talk()) for _ in 1:4]
    init!(sim; log_signals = false, log_status = false)
    roster = sim.data_plane.roster
    for _ in 1:50; publish!(sim, roster); end
    quiet_b = allocated_bytes(publish!, sim, roster)
    quiet_t = med(() -> timed(() -> publish!(sim, roster)), 2000)
    noisy = function ()
        report!(handles[1], MalformedDatum("x")); drain!(sim, roster)
        timed(() -> publish!(sim, roster))
    end
    for _ in 1:50; noisy(); end
    report!(handles[1], MalformedDatum("x")); drain!(sim, roster)
    noisy_b = allocated_bytes(publish!, sim, roster)
    noisy_t = med(noisy, 2000)
    # the take on a device's task: after a publication (copy), and again (skip)
    take = fetch(Threads.@spawn begin
        h = handles[2]
        latest(h); 
        copy_t = med(() -> (publish!(sim, roster); timed(() -> latest(h))), 2000)
        skip_t = med(() -> timed(() -> latest(h)), 2000)
        publish!(sim, roster); latest(h)
        wait_t = med(() -> (publish!(sim, roster); timed(() -> wait_next_snapshot(h))), 2000)
        (copy_t, skip_t, wait_t)
    end)
    publish!(sim, roster); take_b = allocated_bytes(latest, handles[2]); skip_b = allocated_bytes(latest, handles[2])
    # the simulation's take
    new_t = med(() -> (publish!(sim, roster); timed(() -> latest(sim))), 1000)
    old_t = med(() -> timed(() -> latest(sim)), 2000)
    publish!(sim, roster); new_b = allocated_bytes(latest, sim); old_b = allocated_bytes(latest, sim)
    lock_t = PROTO ? med(() -> timed(() -> (lock(sim.data_plane.inspection); unlock(sim.data_plane.inspection))), 2000) : NaN
    show_t = med(() -> timed(() -> sprint(show, MIME"text/plain"(), sim)), 200)
    println("cells=$cells publish quiet: $(quiet_b) B $(round(quiet_t, digits=2)) µs | noisy: $(noisy_b) B $(round(noisy_t, digits=2)) µs")
    println("  take(handle) copy $(round(take[1], digits=2)) µs $(take_b) B | skip $(round(take[2], digits=3)) µs $(skip_b) B | wait after a publication $(round(take[3], digits=2)) µs")
    println("  latest(sim) new $(round(new_t, digits=2)) µs $(new_b) B | old $(round(old_t, digits=3)) µs $(old_b) B | lock+unlock $(round(lock_t, digits=3)) µs | show(sim) $(round(show_t, digits=1)) µs")
end

# Item 9: the pool's memory at 10 240 cells.
if PROTO
    table_bytes(s) = sum(sizeof, values(s.table.blocks))
    for n in (0, 1, 20)
        sim = Simulation(wide(10240); Δt_frame = 1//1000)
        devs = [Idle() for _ in 1:n]
        foreach(d -> attach!(sim, d, Talk()), devs)
        sizes = Int[]
        for _ in 1:3
            init!(sim; log_signals = false, log_status = false); step!(sim; frames = 5)
            push!(sizes, length(sim.data_plane.pool)); stop!(sim); step!(sim)
        end
        tb = sum(table_bytes, sim.data_plane.pool) + sum(h -> table_bytes(R._handle(h).snapshot), sim.data_plane.roster; init = 0)
        line = "roster=$n pool after 3 doors: $(sizes) tables in pool $(length(sim.data_plane.pool)), pool+handles table bytes $(tb)"
        if n > 0
            detach!(sim, devs[end]); init!(sim; log_signals = false, log_status = false); step!(sim; frames = 5)
            line *= " | after a detach and a door: $(length(sim.data_plane.pool))"
        end
        println(line)
    end
end
