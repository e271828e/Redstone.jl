# lateness.jl <row> <seconds>: one paced run at 1 kHz, over 10 240 published cells and a compute that fills most of
# a step. A step is late when it starts more than 200 µs after its schedule. The rows are at the end of the file.
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, m_init, u_types, y_types, y_state, y_feedthrough, x_deriv, state_events,
    Group, Simulation, init!, run!, set, signal, latest, status_series,
    AbstractDevice, loop, running, wait_next_snapshot, stage!, attach!,
    AbstractBinding, is_input, claims
include("older_trees.jl")

const HZ = 1000
const row, seconds = ARGS[1], parse(Float64, ARGS[2])

# --- the model ---

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, _) = (q = 1.0,)

# Stands for the model's compute, and stamps each step's start.
struct Compute <: AbstractComponent end
x_init(::Compute) = (q = 0.0,)
y_types(::Compute) = (q = Float64,)
y_state(::Compute, (; x)) = (q = x.q,)
x_deriv(::Compute, (; t)) = (t isa Float64 && ON[] && (note_start!(t); SINK[] += spin(SPINS[])); (q = 0.0,))
const ON, SPINS, SINK, STARTS = Ref(false), Ref(0), Ref(UInt64(0)), UInt64[]

# A step's first evaluation strictly inside its span. Those at its ends share their instant with another step's.
function note_start!(t)
    k = t * HZ
    abs(k - round(k)) < 1e-6 && return
    step = floor(Int, k) + 1
    step <= length(STARTS) && STARTS[step] == 0 && (STARTS[step] = time_ns())
    nothing
end

# A count, not a time, so that a pause inside the compute lengthens it. The safepoint lets a collection stop it anywhere.
@noinline function spin(n)
    acc = UInt64(0)
    for _ in 1:n
        acc += time_ns() & 0x1
        GC.safepoint()
    end
    acc
end
calibrate(ns) = (spin(1000); round(Int, ns * 100_000 / minimum(_ -> 1e9 * @elapsed(spin(100_000)), 1:20)))

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)

# Its event fires first at `at` seconds, then every 10 ms. A guard of G = Float64 is localized, one of Bool is not.
struct Tripper{G} <: AbstractComponent; at::Float64; end
x_init(u::Tripper) = (q = -u.at,)
m_init(::Tripper) = (n = 0,)
y_types(::Tripper) = (n = Int,)
y_state(::Tripper, (; m)) = (n = m.n,)
x_deriv(::Tripper, _) = (q = 1.0,)
tripped(_, (; x, m)) = (x = (q = x.q - 0.01,), m = (n = m.n + 1,))
state_events(::Tripper{Bool}) = (trip = state_event((_, (; x)) -> x.q >= 0.0, tripped; localized = false),)
state_events(::Tripper{Float64}) = (trip = state_event((_, (; x)) -> x.q, tripped; localized = true),)

# --- the devices ---

struct Claim{F} <: AbstractBinding; faces::F; end
is_input(::Claim) = true
claims(binding::Claim) = binding.faces

# Waits for every boundary and calls `act` on its snapshot. `n` counts the boundaries.
mutable struct Waiter{F} <: AbstractDevice; const act::F; n::Int; end
function loop(dev::Waiter, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        (running(handle) && snapshot !== nothing) || continue
        dev.act(handle, snapshot); dev.n += 1
    end
end
stage_four(handle, snapshot) = (t = Float64(snapshot.t); stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t))
const READ = Ref(0.0)
read_four(_, snapshot) = for _ in 1:4; READ[] += signal(snapshot, "compute", :q)::Float64; end
only_wait(_, _) = nothing

# Reads the newest snapshot over and over.
mutable struct Poller <: AbstractDevice; n::Int; end
function loop(dev::Poller, handle)
    while running(handle)
        latest(handle); dev.n += 1
        for _ in 1:500; ccall(:jl_cpu_pause, Cvoid, ()); end
        GC.safepoint()
    end
end

# Allocates 64 kB about every 2 ms, at phases unrelated to the step.
mutable struct Allocator <: AbstractDevice; n::Int; last::Vector{UInt8}; end
function loop(dev::Allocator, handle)
    while running(handle)
        sleep(0.002)
        dev.last = Vector{UInt8}(undef, 65536); dev.n += 1
    end
end

# --- the run ---

function main(; devices = (), claim = Claim(()), sink = false, events = false, load = 0.8, warm = true,
               log_signals = false)
    children = Pair{Symbol,Any}[Symbol(:w, i) => Wide{64}() for i in 1:160]
    push!(children, :compute => Compute())
    sink && push!(children, :sink => Sink())
    # The localized event falls 0.3 into a step, since one at a step's end cuts no step.
    events && push!(children, :plain => Tripper{Bool}(seconds / 4), :localized => Tripper{Float64}(seconds / 2 + 0.3 / HZ))
    root = Group((; children...); input_wires = sink ? Tuple(k => "sink/$k" for k in ("a", "b", "c", "d")) : ())
    sim = Simulation(root; step_length(1 // HZ)...)
    foreach(dev -> attach!(sim, dev, claim), devices)
    prepare!() = init!(sim, sink ? set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0)) : set(); log_signals)
    if warm
        prepare!(); run!(sim; t_end = 0.2)
        prepare!(); run!(sim; pace = 1, t_end = 0.2, EVERY_STEP...)
    end
    prepare!()

    steps = round(Int, seconds * HZ)
    SPINS[] = calibrate(load * 1e9 / HZ / 4)                   # RK4 evaluates it four times a step
    append!(STARTS, zeros(UInt64, steps))
    foreach(dev -> dev.n = 0, devices)
    GC.gc(); GC.gc()
    Base.cumulative_compile_timing(true); ON[] = true
    collections, bytes, compiled = Base.gc_num().pause, Base.gc_bytes(), Base.cumulative_compile_time_ns()[1]
    run!(sim; pace = 1, t_end = seconds, EVERY_STEP...)
    compiled, bytes, collections = Base.cumulative_compile_time_ns()[1] - compiled, Base.gc_bytes() - bytes, Base.gc_num().pause - collections
    ON[] = false

    any(writer -> writer.totals.crash > 0, latest(sim).status.writers) && error("a device crashed")
    all(dev -> dev.n > 0, devices) || error("a device did nothing")
    all(>(0), STARTS) || error("a step has no stamp")
    events && (signal(sim, "plain", :n) > 0 && signal(sim, "localized", :n) > 0 || error("an event did not fire"))
    late = lateness(STARTS, status_series(sim))
    emit(figure, value) = println("DATA ", row, " ", figure, " ", value)
    # The last step sets no later start, so the steps before it alone are counted.
    pacer = latest(sim).status.pacer
    emit("busy_us", round(1e6 * ((steps - 1) / HZ + pacer.forgiven + pacer.debt - pacer.waited) / (steps - 1); digits = 1))
    emit("late_steps", count(>(200e-6), late))
    emit("worst_ms", round(1e3 * maximum(late); digits = 3))
    emit("compiled_ms", round(compiled / 1e6; digits = 2))
    emit("collections", collections)
    emit("bytes_a_step", round(Int, bytes / steps))
end

# Seconds of each step past its schedule. The pacer moves its schedule where it gives a debt up, and each step's
# status holds the sum it had given up as the step began. The debt given up at a step counts as that step's.
function lateness(starts, statuses)
    given_up = zeros(length(starts) + 1)                  # up to each step, the first in place 1
    for (t, status) in zip(statuses.t, statuses.status)
        step = ceil(Int, t * HZ - 1e-6)                   # the one that published it, a `t*` included
        given_up[step+1] = status.pacer.forgiven
    end
    offsets = [Int(s - starts[1]) / 1e9 - (k - 1) / HZ for (k, s) in pairs(starts)]
    offsets .- given_up[1:end-1] .- minimum(offsets .- given_up[2:end])
end

const staging = (; devices = (Waiter(stage_four, 0),), claim = Claim(("a", "b", "c", "d")), sink = true)
row == "unwarmed" ? main(; staging..., warm = false) :
row == "event" ? main(; events = true, load = 0.4) :   # a localized event cuts its step in two substeps, twice the compute
row == "signal" ? main(; devices = (Waiter(read_four, 0),)) :
row == "staging" ? main(; staging..., log_signals = true) :
row == "allocating" ? main(; devices = (Allocator(0, UInt8[]),)) :
row == "waiting" ? main(; devices = (Waiter(only_wait, 0), Waiter(only_wait, 0), Poller(0))) :
error("no row $row")
