# The load of a paced loop and the lateness of its frames, over `lead` and `margin`, by the shipped pacer.
# `grid` crosses the two, and `default` sets a margin of 3 ms against 4 ms, and `lead`
# varies the lead at 4 ms over several frame lengths. The label only marks the rows,
# as with the state of the display. From the repo's root, on a quiet machine:
#     julia --project=test <this file> grid|default|lead <label> [seconds a run, 2] [passes, 2]
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, set, Pacer, _run_body!, _bind_policy
const SET, TAG = ARGS[1], ARGS[2]
const SECS = parse(Float64, get(ARGS, 3, "2")); const PASSES = parse(Int, get(ARGS, 4, "2"))
const PACER = Ref{Pacer}(); const NEXT = Ref(typemax(Int)); const DT = Ref(1e-3); const BUSY = Ref(0.0)
const LATE = Float64[]; const OPEN = Bool[]; const WAITS = Ref(0)
cpu() = ccall(:clock, Culong, ()) / 1e6
struct Stamper <: AbstractComponent end
x_init(::Stamper) = (q = 0.0,)
y_types(::Stamper) = (q = Float64,)
y_state(::Stamper, (; x)) = (q = x.q,)
x_deriv(::Stamper, (; t)) = (t isa Float64 && note!(t); (q = 0.0,))
function note!(t)
    t / DT[] > NEXT[] - 1 + 1e-6 || return
    now = time_ns() / 1e9
    p = PACER[]; top = (NEXT[] - 1) * DT[]
    push!(LATE, 1e3 * (now - (p.τ_anchor + (top - p.t_anchor) / p.pace)))
    push!(OPEN, p.waits != WAITS[]); WAITS[] = p.waits
    NEXT[] += 1
    stop = now + BUSY[]
    while time_ns() / 1e9 < stop; end
    nothing
end
r(x) = lpad(round(x; digits = 2), 7)
q(v, a) = isempty(v) ? NaN : sort(v)[clamp(ceil(Int, a * length(v)), 1, length(v))]
function cell(sim, dt, lead, margin, busy, secs; show = true)
    DT[] = dt; BUSY[] = busy
    init!(sim, set(u = (f = 0.0,)))
    policy = _bind_policy(sim, secs, (), :run!)
    @atomic sim.control.stop_source = nothing
    @atomic sim.control.pace = 1.0
    @atomic sim.control.margin = margin
    PACER[] = Pacer(lead); WAITS[] = 0
    empty!(LATE); empty!(OPEN); sizehint!(LATE, 100000); sizehint!(OPEN, 100000)
    GC.gc(); NEXT[] = 1
    c0, w0 = cpu(), time_ns()
    _run_body!(sim, policy, typemax(Int), PACER[])
    load = 100 * (cpu() - c0) / ((time_ns() - w0) / 1e9)
    NEXT[] = typemax(Int)
    show || return
    o = LATE[OPEN]
    println(TAG, " dt", lpad(round(Int, 1e3dt), 3), " busy", r(1e3busy), " lead", r(1e3lead), " margin", r(1e3margin),
        " | load", r(load), "% | wake late med", r(q(o, .5)), " p95", r(q(o, .95)), " max", r(q(o, 1.0)),
        " | all frames min", r(minimum(LATE)), " max", r(maximum(LATE)), " | waits ", PACER[].waits, " reanch ", PACER[].reanchors)
end
mk(ms) = Simulation(Group((; c = VdP(), s = Stamper()); input_wires = ("f" => "c/f",)); Δt_frame = ms // 1000)
const SIMS = Dict(ms => mk(ms) for ms in (1, 3, 5, 8, 20))
# (frame in ms, lead in ms, margin in ms, compute time of a frame in ms)
const GRID = vcat([(1, l, m, 0.0) for l in (0, 2, 3, 4, 5, 10, 20, 50) for m in (0, 3, Inf)],
                  [(ms, 0, m, 0.0) for ms in (5, 20) for m in (0, 3, 4, Inf)],
                  [(1, l, m, 0.5) for l in (0, 5, 10, 20) for m in (0, 3)])
const DEFAULT = [(ms, l, m, b) for (ms, l, b) in ((1, 10, 0.0), (1, 10, 0.37), (5, 0, 0.0), (20, 0, 0.0)) for m in (3, 4)]
const LEAD = vcat([(1, l, 4, 0.0) for l in (3, 4, 8, 9, 10)], [(3, l, 4, 0.0) for l in (0, 4)],
                  [(5, l, 4, 0.0) for l in (0, 3, 9, 10)], [(8, l, 4, 0.0) for l in (0, 4)], [(20, l, 4, 0.0) for l in (0, 10)])
const cells = SET == "grid" ? GRID : SET == "lead" ? LEAD : DEFAULT
for ms in (1, 3, 5, 8, 20); cell(SIMS[ms], ms/1000, 0.01, 0.003, 0.0, 0.3; show = false); end
for pass in 1:PASSES
    println("pass ", pass)
    for (ms, l, m, b) in (isodd(pass) ? cells : reverse(cells))
        cell(SIMS[ms], ms/1000, l/1000, m/1000, b/1000, SECS)
    end
end
