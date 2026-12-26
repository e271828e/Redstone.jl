# A paced run by two rules for when a burst ends, for steps of 1 to 20 ms and a lead of 10 ms.
# `:clock` waits once the loop is more than the lead ahead of the wall clock. `:schedule` waits
# once the lead has passed on the schedule since the deadline last waited for or missed.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, run!, latest
const LEAD = Ref(0.0); const RULE = Ref(:clock); const MARK = Ref(-Inf); const LATE = Float64[]; const AHEAD = Float64[]
@eval Redstone function wait_deadline!(control::Control, pacer::Pacer, loop_diag::DiagCell, t::Float64, h::Float64)
    p = @atomic control.pace
    p == pacer.pace || reanchor!(pacer, t, p)
    isinf(p) && return nothing
    t == pacer.t_anchor && return nothing
    deadline = pacer.τ_anchor + (t - pacer.t_anchor) / p
    now = _wall_now()
    push!($LATE, max(now - deadline, 0.0))
    $MARK[] = max($MARK[], pacer.τ_anchor)              # an anchor opens a burst
    if now > deadline
        $MARK[] = deadline
        now - deadline > pacer.debt && (pacer.overruns += 1)
        pacer.debt = now - deadline; pacer.peak_debt = max(pacer.peak_debt, pacer.debt)
        return nothing
    end
    pacer.debt = 0.0
    push!($AHEAD, deadline - now)
    ($RULE[] === :clock ? deadline - now > $LEAD[] :
                          deadline - $MARK[] >= $LEAD[] - 1e-6) || return nothing   # the burst goes on
    $MARK[] = deadline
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
for rule in (:clock, :schedule), ms in (1, 3, 5, 10, 20)
    RULE[] = rule
    paced("$ms ms steps, lead 10 ms, $rule"; lead = 0.01, Δt_frame = ms//1000, T = 2.0)
end
