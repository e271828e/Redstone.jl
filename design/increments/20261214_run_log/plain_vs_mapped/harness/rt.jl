# The shared soft-real-time harness. One paced run, one result line.
#   julia -t auto --startup-file=no --project=<repo>/test rt.jl <repo> key=value...
# Keys: cells (10240), hz (1000), seconds (20), log (off|on|small),
#       device (none|tail|gui|churn|gui+churn|noisy), churn_mb (20, MB/s the churn device allocates),
#       busy (0.5, the fraction of a frame the model computes), safepoint (on|off),
#       tol_us (200), label.
# A prototype's own keywords: `init:<name>=<julia expr>` and `run:<name>=<julia expr>`, each
# evaluated in Main after the fixtures load and passed to the measured `init!` or `run!`,
# as in  init:log='reads(q = get_output("stamp", :q))'  or  run:collect=true.
# It reads no framework internals beyond `latest(sim).status.pacer` and `sim.run.frame`,
# so it runs unchanged on every prototype worktree.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics, Mmap
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
const OPT = Dict{String,String}(split(a, "=", limit = 2)[1] => split(a, "=", limit = 2)[2] for a in ARGS[2:end])
opt(k, d) = get(OPT, k, d)

# --- the model: `cells` Float64 cells in 64-wide ports, plus one stamping component ---
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)

# Stamps wall time at every derivative and output evaluation, into preallocated memory.
# mapped, so the harness's own arrays do not lengthen the collector's wait
const STAMP_MAX = 16 * round(Int, parse(Float64, get(OPT, "seconds", "20")) * parse(Int, get(OPT, "hz", "1000")))
const STAMP_T = Mmap.mmap(Vector{Float64}, STAMP_MAX); const STAMP_W = Mmap.mmap(Vector{UInt64}, STAMP_MAX); const STAMP_KIND = Mmap.mmap(Vector{UInt8}, STAMP_MAX)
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

# --- the stand-in for a GUI bridge: 60 Hz, holds the snapshot, encodes a slice as JSON ---
const GUI_REPS = parse(Int, get(OPT, "gui_reps", "1"))
mutable struct BridgeStandIn <: AbstractDevice
    renders::Int
    bytes::Int
end
function loop(dev::BridgeStandIn, handle)
    held = nothing
    while running(handle)
        sleep(1 / 60)
        snapshot = latest(handle)
        snapshot === nothing && continue
        held = snapshot                                   # a front end holds what it draws
        block = hasproperty(snapshot, :table) ? first(values(snapshot.table.blocks)) :
                first(values(snapshot.store.stores)).buffer
        slice = Dict{String,Any}("t" => snapshot.t, "frame" => snapshot.frame,
                                 "values" => block[1:min(256, length(block))])
        for _ in 1:GUI_REPS; dev.bytes += sizeof(JSON.json(slice)); end
        dev.renders += 1
    end
    nothing
end

# A device that allocates at a steady rate at phases unrelated to the frame, as a bridge
# serializing whole snapshots would: 64 kB pieces, dropped at once.
mutable struct Churn <: AbstractDevice
    mb_per_s::Float64
    pieces::Int
end
function loop(dev::Churn, handle)
    per_ms = max(1, round(Int, dev.mb_per_s * 1e6 / 65536 / 1000))
    sink = Vector{UInt8}[]
    while running(handle)
        sleep(0.001)
        for _ in 1:per_ms
            push!(sink, Vector{UInt8}(undef, 65536)); dev.pieces += 1
        end
        empty!(sink)
    end
    nothing
end

# A device that reports one `MalformedDatum` at every boundary it sees, for the
# paced promotion figure of the status log (decision 8).
mutable struct Noisy <: AbstractDevice
    reports::Int
end
function loop(dev::Noisy, handle)
    while running(handle)
        wait_next_snapshot(handle)
        running(handle) || break
        report!(handle, MalformedDatum("a boundary's report")); dev.reports += 1
    end
    nothing
end

pct(v, q) = isempty(v) ? NaN : sort(v)[clamp(ceil(Int, q * length(v)), 1, length(v))]

# A device that crashed, or a stand-in that never rendered, ends the process with an
# error, so a run without its device's load cannot pass for one with it.
function check_devices(sim, dev, when)
    for record in latest(sim).status.writers
        record.totals.crash == 0 && continue
        causes = [sprint(showerror, d.cause) for d in record.recent if hasproperty(d, :cause)]
        error("DEVICE CRASH $when: writer $(record.who), $(record.totals.crash) crash(es): ",
              first(join(causes, " | "), 600))
    end
    dev === nothing || dev.renders > 0 || error("DEVICE IDLE $when: the GUI stand-in never rendered")
end

function main()
    cells = parse(Int, opt("cells", "10240")); hz = parse(Int, opt("hz", "1000"))
    seconds = parse(Float64, opt("seconds", "20")); tol = parse(Float64, opt("tol_us", "200"))
    logmode = opt("log", "off"); device = opt("device", "none")
    busy = parse(Float64, opt("busy", "0.5")); BURN_POLL[] = opt("safepoint", "on") == "on"
    BURN_ITERS[] = calibrate(busy * 1e9 / hz / 4, BURN_POLL[])
    # the base tree takes the bare `log`, the run log's tree the two switches
    off = opt("api", "new") == "old" ? (; log = false) : (; log_signals = false, log_status = false)
    initkw = logmode == "off" ? off : logmode == "small" ? (; log_max = 4096) : (;)
    extra(prefix) = NamedTuple(Symbol(k[length(prefix)+1:end]) => Core.eval(Main, Meta.parse(v))
                               for (k, v) in OPT if startswith(k, prefix))
    initkw = merge(initkw, extra("init:")); runkw = extra("run:")
    sim = Simulation(model(cells); Δt_frame = 1 // hz)
    dev = nothing
    device == "tail" && attach!(sim, TailProbe(), NoClaim())
    occursin("gui", device) && (dev = BridgeStandIn(0, 0); attach!(sim, dev, NoClaim()))
    noisy = occursin("noisy", device) ? Noisy(0) : nothing
    noisy === nothing || attach!(sim, noisy, NoClaim())
    occursin("churn", device) && attach!(sim, Churn(parse(Float64, opt("churn_mb", "20")), 0), NoClaim())
    init!(sim; initkw...); run!(sim; t_end = 0.2, runkw...)              # compile, unpaced
    check_devices(sim, nothing, "in the unpaced warm-up")
    init!(sim; initkw...); run!(sim; pace = 1, t_end = 0.2, runkw...)    # compile, paced
    check_devices(sim, dev, "in the paced warm-up")
    init!(sim; initkw...)
    frames = round(Int, seconds * hz)
    STAMP_N[] = 0
    GC.gc(); GC.gc()
    g0 = Base.gc_num(); b0 = Base.gc_bytes()
    live0 = Base.gc_live_bytes(); gcoff = opt("gc", "on") == "off"
    gcoff && GC.enable(false)
    STAMP_ON[] = true; GC.enable_logging(true)
    run!(sim; pace = 1, t_end = seconds, runkw...)
    GC.enable_logging(false); STAMP_ON[] = false
    footprint = match(r"Footprint: ([\d.]+ \w+)", read(`footprint -p $(getpid())`, String))[1]
    println("NOTE garbage and live growth MB ", round(Int, (Base.gc_bytes() - b0) / 2^20), "  live at start MB ", round(Int, live0 / 2^20), "  footprint at end ", footprint)
    g1 = Base.gc_num(); b1 = Base.gc_bytes()
    d = Base.GC_Diff(g1, g0)
    gcoff && (GC.enable(true); t = @elapsed(GC.gc()); println("NOTE the collection after a run with the collector off: ", round(1e3t; digits = 1), " ms"))
    pacer = latest(sim).status.pacer
    done = sim.run.frame
    check_devices(sim, dev, "in the measured run")

    # per frame: its start is the first stamp strictly inside its span, RK4's second
    # stage (the evaluations at the top time run before the pacer's wait), its end
    # the first output stamp at the next top, just ahead of publication
    h = 1 / hz
    starts = fill(typemax(UInt64), done); ends = fill(typemax(UInt64), done)
    for i in 1:STAMP_N[]
        k = STAMP_T[i] * hz
        r = round(Int, k)
        if abs(k - r) < 1e-6
            STAMP_KIND[i] == 0x01 && 1 ≤ r ≤ done && (ends[r] = min(ends[r], STAMP_W[i]))
        else
            f = floor(Int, k) + 1
            1 ≤ f ≤ done && starts[f] == typemax(UInt64) && (starts[f] = STAMP_W[i])
        end
    end
    ok = [k for k in 1:done if starts[k] != typemax(UInt64)]
    # lateness against the schedule, the anchor estimated as the tightest start,
    # re-anchored as the pacer does past five frames of debt
    offs = [starts[k] / 1e9 - (k - 1) * h for k in ok]
    anchor = minimum(offs[1:min(end, 200)])
    late = Float64[]; shifts = 0
    for o in offs
        l = o - anchor
        l < 0 && (anchor = o; l = 0.0)
        l > 5h && (anchor = o; shifts += 1)
        push!(late, l * 1e6)
    end
    compute = [(ends[k] - starts[k]) / 1e3 for k in ok if ends[k] != typemax(UInt64) && ends[k] > starts[k]]
    worst = [string(ok[i], ":", round(Int, late[i])) for i in eachindex(late) if late[i] > 1000]
    isempty(worst) || println("LATE frame:us ", join(worst[1:min(end, 24)], " "))
    us(x) = round(x, digits = 1)
    println("RESULT label=", opt("label", "base"), " cells=", cells, " hz=", hz, " log=", logmode,
            " device=", device, " busy=", busy, " threads=", Threads.nthreads(), " gcthreads=", Threads.ngcthreads(), " frames=", done,
            " B_per_frame=", round(Int, (b1 - b0) / done),
            " gcs=", d.pause, " full=", d.full_sweep, " gc_total_ms=", round(d.total_time / 1e6, digits = 2),
            " heap_mb=", round(Int, Base.gc_live_bytes() / 2^20), " maxrss_mb=", round(Int, Sys.maxrss() / 2^20),
            " late_p50_us=", us(pct(late, 0.5)), " late_p99_us=", us(pct(late, 0.99)),
            " late_p999_us=", us(pct(late, 0.999)), " late_max_us=", us(maximum(late)),
            " late_over_tol=", count(>(tol), late), " tol_us=", tol,
            " compute_p50_us=", us(pct(compute, 0.5)), " compute_max_us=", us(maximum(compute)),
            " overruns=", pacer.overruns, " peak_debt_us=", us(pacer.peak_debt * 1e6),
            " reanchors=", pacer.reanchors, " shifts=", shifts,
            dev === nothing ? "" : string(" renders=", dev.renders),
            noisy === nothing ? "" : string(" reports=", noisy.reports))
end

main()
