# How late the frames of a 1 ms paced run start at the default lead, each against its own deadline, without a
# device and with one that stages at every snapshot it gets. Every frame more than 1 ms late is listed with what
# could explain it. From the repo's root, on a quiet machine:
#     julia --project=test <this file> [seconds a run, 20] [runs a row, 3]
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, set, attach!, AbstractDevice, AbstractBinding, is_input, claims, running,
    wait_next_snapshot, stage!, Pacer, _run_body!, _bind_policy
const seconds = parse(Float64, get(ARGS, 1, "20"))
const runs = parse(Int, get(ARGS, 2, "3"))
const FRAME_NS, LATE_NS, MARGIN_NS = 1_000_000, 1_000_000, 3_000_000

# --- the stamps: one a frame, at its first derivative evaluation, microseconds after its top ---

# Totals up to the stamp, but for the anchor. `core` is the time this thread has spent on a core.
struct Stamp
    wall::Int; core::Int; collecting::Int; compiling::Int
    waits::Int; waited::Int; forgiven::Int; thread::Int
    deadline::Int
end
const STAMPS = Stamp[]
const PACER = Ref{Pacer}()
const NEXT = Ref(typemax(Int))                       # the frame to stamp next

thread_ns() = ccall(:clock_gettime_nsec_np, UInt64, (Cint,), 16) % Int      # macOS, CLOCK_THREAD_CPUTIME_ID
ns(s) = round(Int, 1e9s)

struct Stamper <: AbstractComponent end
x_init(::Stamper) = (q = 0.0,)
y_types(::Stamper) = (q = Float64,)
y_state(::Stamper, (; x)) = (q = x.q,)
x_deriv(::Stamper, (; t)) = (t isa Float64 && note_start!(t); (q = 0.0,))
# Stamps the first evaluation strictly inside a frame, since one at its end belongs to the frame before.
function note_start!(t)
    t * 1000 > NEXT[] - 1 + 1e-6 || return
    pacer = PACER[]
    top = (NEXT[] - 1) / 1000
    push!(STAMPS, Stamp(time_ns() % Int, thread_ns(), Base.gc_num().total_time, Base.cumulative_compile_time_ns()[1] % Int,
                        pacer.waits, ns(pacer.waited), ns(pacer.forgiven), Threads.threadid(),
                        ns(pacer.τ_anchor) + ns(top - pacer.t_anchor)))
    NEXT[] += 1
    nothing
end

# --- the staging device ---

struct Claim <: AbstractBinding end
is_input(::Claim) = true
claims(::Claim) = ("f",)
mutable struct Stager <: AbstractDevice; n::Int; end
function Redstone.loop(dev::Stager, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) && snapshot !== nothing || continue
        stage!(handle, "f" => 1e-3 * sin(Float64(snapshot.t))); dev.n += 1
    end
end

# --- the report ---

# A frame's lateness counts the debt that its own top gave up. What explains it is looked for since the last frame
# that started on time. `off` is the time off the core past the sleep that the wait asked for.
function report(stamps)
    late(k) = stamps[k].wall - stamps[k].deadline + (k == 1 ? 0 : stamps[k].forgiven - stamps[k-1].forgiven)
    lateness = map(late, eachindex(stamps))
    ms(x) = lpad(round(x / 1e6; digits = 2), 7)
    late_frames = findall(>(LATE_NS), lateness)
    unexplained = 0
    for k in late_frames
        j = something(findprev(≤(LATE_NS), lateness, k - 1), 1)
        (from, to) = (stamps[j], stamps[k])
        collecting, compiling = to.collecting - from.collecting, to.compiling - from.compiling
        asked = to.waits == from.waits ? 0 : max(0, to.waited - from.waited - lateness[k] - MARGIN_NS)
        off = (to.wall - from.wall) - (to.core - from.core) - asked
        (most, cause) = findmax((collection = collecting, compilation = compiling, off_the_core = off))
        explained = most ≥ lateness[k] - (to.waits == from.waits ? LATE_NS : 0)
        unexplained += !explained
        println("    frame ", lpad(k, 6), ms(lateness[k]), " ms late, since frame ", lpad(j, 6), ": collecting", ms(collecting),
                "  compiling", ms(compiling), "  off", ms(off), "  on", ms(to.core - from.core),
                to.waits == from.waits ? "  no wait" : "  a wait ", to.thread == from.thread ? "  " : "  another thread  ",
                explained ? cause : "UNEXPLAINED")
    end
    println("  frames ", length(stamps), "  over 0.2 ms late ", count(>(200_000), lateness), "  over 1 ms ", length(late_frames),
            "  unexplained ", unexplained, "  worst", ms(maximum(lateness)), " ms  earliest", ms(minimum(lateness)),
            " ms  waits ", last(stamps).waits, "  collected", ms(last(stamps).collecting - first(stamps).collecting), " ms")
end

function measure(staging)
    sim = Simulation(Group((; c = VdP(), s = Stamper()); input_wires = ("f" => "c/f",)); Δt_frame = 1 // 1000)
    dev = Stager(0)
    staging && attach!(sim, dev, Claim())
    open!() = init!(sim, set(u = (f = 0.0,)))
    open!(); run!(sim; t_end = 20.0)
    open!(); run!(sim; pace = 1, t_end = 0.2)
    for run in 1:runs
        open!()
        dev.n = 0
        # `run!`'s own steps, with the pacer kept for the stamps.
        policy = _bind_policy(sim, seconds, (), :run!)
        @atomic sim.control.stop_source = nothing
        @atomic sim.control.pace = 1.0
        @atomic sim.control.margin = MARGIN_NS / 1e9
        PACER[] = Pacer(0.01)
        sizehint!(empty!(STAMPS), ceil(Int, 1000seconds) + 1)
        GC.gc(); GC.gc()
        NEXT[] = 1
        _run_body!(sim, policy, typemax(Int), PACER[])
        NEXT[] = typemax(Int)
        println(staging ? "staging device" : "no device", ", run ", run, staging ? ", $(dev.n) batches staged" : "")
        report(STAMPS)
    end
end

Base.cumulative_compile_timing(true)
foreach(measure, (false, true))
