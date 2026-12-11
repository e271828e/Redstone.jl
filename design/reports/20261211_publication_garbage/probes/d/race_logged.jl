# probes_d: C's race.jl with the whole table logged at log_max = 64, and the log's rows checked whole after.
# The lease protocol under load: an unpaced run publishing as fast as it can,
# three checker devices taking lent snapshots on their own threads, a task with
# no handle polling latest(sim), and a negative control reading past its lease.
#   julia -t auto --startup-file=no --project=<tree>/test race.jl <tree> [seconds_sim]
# A lent snapshot is whole when its 64-wide ports all equal one value and that
# value is its `t` (q' = 1 from q = 0), and unchanged when a second read after a
# spin returns the same `t`, `boundary` and cells. A checker counts takes and
# failures; the control holds its previous snapshot past its next take and
# counts how often that one changed under it, which shows the check has teeth.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const TREE = ARGS[1]
const T_END = length(ARGS) ≥ 2 ? parse(Float64, ARGS[2]) : 60.0
# `mutant`: the take skips its slot, so the loop recycles what readers hold;
# the checkers must then see rewrites, which shows they can.
const MUTANT = length(ARGS) ≥ 3 && ARGS[3] == "mutant"
include(joinpath(TREE, "test", "imports.jl")); include(joinpath(TREE, "test", "fixtures.jl"))

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))

cells_of(snapshot) = first(values(snapshot.store.stores)).buffer

function whole(snapshot)
    buffer = cells_of(snapshot)
    v = buffer[1]
    all(==(v), buffer) && abs(v - snapshot.t) < 1e-9
end

function spin(n)
    acc = 0
    for _ in 1:n
        acc += time_ns() & 1
    end
    acc
end

mutable struct Checker <: AbstractDevice
    takes::Int
    torn::Int
    moved::Int
    waits::Bool
end
function loop(dev::Checker, handle)
    while running(handle)
        snapshot = dev.waits ? wait_next_snapshot(handle) : latest(handle)
        snapshot === nothing && continue
        dev.takes += 1
        t, boundary = snapshot.t, snapshot.boundary
        whole(snapshot) || (dev.torn += 1)
        spin(200)                                  # hold it across several publications
        (snapshot.t === t && snapshot.boundary == boundary && whole(snapshot)) ||
            (dev.moved += 1)
        dev.waits || yield()
    end
    nothing
end

# The negative control: keeps the snapshot of its previous take past its next one.
mutable struct Cheater <: AbstractDevice
    takes::Int
    changed::Int
    refused::Int
end
function loop(dev::Cheater, handle)
    previous = nothing
    seen_t = 0.0
    while running(handle)
        snapshot = latest(handle)
        snapshot === nothing && continue
        dev.takes += 1
        spin(500)                                  # hold the old one past its lease
        if previous !== nothing
            previous.t === seen_t || (dev.changed += 1)
            try
                Redstone._assert_lent(handle, previous)
            catch err
                err isa Redstone.DiagnosticError && (dev.refused += 1)
            end
        end
        previous, seen_t = snapshot, snapshot.t
        yield()
    end
    nothing
end

MUTANT && @eval Redstone hold_latest!(hazard::HazardSlot, published::Published) =
    @atomic :acquire published.latest

function main()
    sim = Simulation(model(2048); Δt_frame = 1 // 1000)
    checkers = [Checker(0, 0, 0, isodd(i)) for i in 1:3]
    for dev in checkers
        attach!(sim, dev, NoClaim())
    end
    cheater = Cheater(0, 0, 0)
    attach!(sim, cheater, NoClaim())
    init!(sim; log_max = 64)   # probes_d: the whole table logged
    inspections = Ref(0); inspect_bad = Ref(0); done = Threads.Atomic{Bool}(false)
    inspector = Threads.@spawn begin
        held = nothing; held_t = 0.0
        while !done[]
            owned = latest(sim)
            owned === nothing && continue
            inspections[] += 1
            whole(owned) || (inspect_bad[] += 1)
            held === nothing || (held.t === held_t && whole(held)) || (inspect_bad[] += 1)
            held, held_t = owned, owned.t
            yield()
        end
    end
    elapsed = @elapsed run!(sim; t_end = T_END)
    done[] = true
    wait(inspector)
    pool = length(sim.plane.pool)
    println("RACE mutant=", MUTANT, " frames=", sim.run.frame, " wall_s=", round(elapsed, digits = 2),
            " pool=", pool, " slots=", length(sim.plane.hazards))
    for (i, dev) in enumerate(checkers)
        println("  checker ", i, dev.waits ? " (wait)" : " (latest)", " takes=", dev.takes,
                " torn=", dev.torn, " moved=", dev.moved)
    end
    println("  inspector takes=", inspections[], " bad=", inspect_bad[])
    rows = logged(sim)
    println("  logged rows=", length(rows), " torn=", count(!whole, rows), " terminal_equal=", rows[end].boundary == latest(sim).boundary && cells_of(rows[end]) == cells_of(latest(sim)))
    println("  control takes=", cheater.takes, " changed_after_lease=", cheater.changed,
            " refused=", cheater.refused)
end
main()
