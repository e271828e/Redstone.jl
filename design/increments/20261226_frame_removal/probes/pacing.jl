# A paced run at 1 ms steps, by when the loop waits. It redefines `wait_deadline!` in its own
# session with a lead, how far ahead of the wall clock the loop may run before it waits.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, run!, latest
const LEAD = Ref(0.0); const LATE = Float64[]; const AHEAD = Float64[]
@eval Redstone function wait_deadline!(control::Control, pacer::Pacer, loop_diag::DiagCell, t::Float64, h::Float64)
    p = @atomic control.pace
    p == pacer.pace || reanchor!(pacer, t, p)
    isinf(p) && return nothing
    t == pacer.t_anchor && return nothing
    deadline = pacer.τ_anchor + (t - pacer.t_anchor) / p
    now = _wall_now()
    push!($LATE, max(now - deadline, 0.0))
    if now > deadline
        now - deadline > pacer.debt && (pacer.overruns += 1)
        pacer.debt = now - deadline; pacer.peak_debt = max(pacer.peak_debt, pacer.debt)
        return nothing
    end
    pacer.debt = 0.0
    push!($AHEAD, deadline - now)
    deadline - now > $LEAD[] || return nothing          # new: within the lead the loop goes on
    remaining = deadline - (@atomic control.margin) - now
    remaining > 0 && sleep(remaining)
    while _wall_now() < deadline; GC.safepoint(); end
    pacer.waits += 1; pacer.waited += _wall_now() - now
    nothing
end
cpu() = ccall(:clock, Culong, ()) / 1e6
function paced(name; lead, T = 3.0, kw...)
    LEAD[] = lead; sizehint!(empty!(LATE), 10^4); sizehint!(empty!(AHEAD), 10^4)
    sim = Simulation(osc(); kw...); init!(sim); run!(sim; pace = 1.0, t_end = 0.1); init!(sim)
    empty!(LATE); empty!(AHEAD); GC.gc()
    c, w = cpu(), time_ns()
    run!(sim; pace = 1.0, t_end = T)
    wall = (time_ns() - w) / 1e9; used = cpu() - c
    println(rpad(name, 40), " cpu ", lpad(round(100used / wall; digits = 1), 5), " %  waits ", lpad(latest(sim).status.pacer.waits, 5),
            "  worst lateness ", round(1e3maximum(LATE); digits = 2), " ms  most ahead ", round(1e3maximum(AHEAD); digits = 1), " ms")
end
paced("today, 20 ms frame, 1 ms bound"; lead = 0.0, Δt_frame = 1//50, h_max = 1//1000)
paced("a wait at every 1 ms step"; lead = 0.0, Δt_frame = 1//1000)
for lead in (0.005, 0.01, 0.02); paced("1 ms steps, lead $(1000lead) ms"; lead, Δt_frame = 1//1000); end
paced("20 ms steps, lead 20 ms"; lead = 0.02, Δt_frame = 1//50)
paced("20 ms steps, lead 10 ms"; lead = 0.01, Δt_frame = 1//50)
