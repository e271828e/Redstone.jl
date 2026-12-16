using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))

# --- the model: `cells` Float64 cells in 64-wide ports, plus one stamping component ---
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)

# Stamps wall time at every derivative and output evaluation, into preallocated memory.
const STAMP_T = Float64[]; const STAMP_W = UInt64[]; const STAMP_KIND = UInt8[]
const STAMP_N = Ref(0); const STAMP_ON = Ref(false)
@inline function stamp!(t, kind::UInt8)
    STAMP_ON[] || return nothing
    i = STAMP_N[] + 1
    i > length(STAMP_T) && return nothing
    @inbounds STAMP_T[i] = t; @inbounds STAMP_W[i] = time_ns(); @inbounds STAMP_KIND[i] = kind
    STAMP_N[] = i
    nothing
end
struct Stamp <: AbstractComponent end
x_init(::Stamp) = (q = 0.0,)
y_types(::Stamp) = (q = Float64,)
y_state(::Stamp, (; x, t)) = (t isa Float64 && stamp!(t, 0x01); (q = x.q,))
# The model's stand-in compute: each derivative call spins a fixed count of iterations,
# calibrated to a quarter of `busy` of the frame, allocating nothing. A count, not a
# time, so a pause inside the compute lengthens it. It polls the safepoint as it spins,
# the conservative case: a collection another thread asks for can then stop the loop
# anywhere in its compute. `safepoint=off` drops the poll, and the collector must wait
# for the loop instead.
const BURN_ITERS = Ref(0); const BURN_POLL = Ref(true); const BURN_SINK = Ref(UInt64(0))
@noinline function spin(n::Int, poll::Bool)
    acc = UInt64(0)
    for _ in 1:n
        acc += time_ns() & 0x1
        poll && GC.safepoint()
    end
    acc
end
@inline burn!() = (STAMP_ON[] && (BURN_SINK[] += spin(BURN_ITERS[], BURN_POLL[])); nothing)
function calibrate(target_ns, poll)
    spin(1000, poll)
    best = Inf
    for _ in 1:20
        t0 = time_ns(); spin(100_000, poll); best = min(best, (time_ns() - t0) / 100_000)
    end
    round(Int, target_ns / best)
end
x_deriv(::Stamp, (; x, t)) = (t isa Float64 && (stamp!(t, 0x02); burn!()); (q = 0.0,))

function model(cells)
    n = cells ÷ 64
    names = (ntuple(i -> Symbol(:w, i), n)..., :stamp)
    Group(NamedTuple{names}((ntuple(_ -> Wide{64}(), n)..., Stamp())))
end

# --- the run log's costs (decision 9's reported figures and figure 3) -------------
const R = Redstone
using Test; include(joinpath(REPO, "test", "utils.jl"))
cells = 10240
sim = Simulation(model(cells); Δt_frame = 1 // 1000)
ports = [Symbol(:w, i) for i in 1:cells ÷ 64]
scattered = Redstone._reads(NamedTuple(Symbol(:p, i) => get_output(String(ports[i]), :v) for i in 1:2:length(ports)))
configs = [("whole", (;)), ("every other port, 80 cells of 64 leaves", (; log_signals = scattered)),
           ("one port", (; log_signals = reads(a = get_output("w1", :v)))),
           ("status only", (; log_signals = false))]
for (label, kw) in configs
    init!(sim; log_max = 4096, kw...); step!(sim; frames = 10)
    snapshot = latest(sim)
    run_log = sim.run.log
    allocated_bytes(R.log!, run_log, snapshot)
    bytes = allocated_bytes(R.log!, run_log, snapshot)
    t = minimum(@elapsed(R.log!(sim.run.log, snapshot)) for _ in 1:2000)
    ts = sort([@elapsed(R.log!(sim.run.log, snapshot)) for _ in 1:2000])
    println("log! ", rpad(label, 42), " ranges ", sum(length, values(sim.run.log.ranges)),
            "  alloc ", bytes, " B  min ", round(t * 1e6; digits = 2), " µs  p50 ",
            round(ts[1000] * 1e6; digits = 2), " µs  slot ", sim.run.log.slot_bytes, " B")
end
