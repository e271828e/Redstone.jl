# How late the waits of a paced run end, with the timer request of a run and without it. Each step is stamped at
# its first evaluation inside it, against the first step, which starts at the anchor. From the repo's root:
#     julia --project=test <this file>
using Redstone
import Redstone: x_init, y_types, y_state, x_deriv, Simulation, Group, init!, run!, latest, AbstractComponent
const STAMPS, H, NEXT = Float64[], Ref(0.02), Ref(0)
struct Stamper <: AbstractComponent end
x_init(::Stamper) = (q = 0.0,)
y_types(::Stamper) = (q = Float64,)
y_state(::Stamper, (; x)) = (q = x.q,)
function x_deriv(::Stamper, (; t))
    if t isa Float64 && t / H[] > NEXT[] + 1e-6
        push!(STAMPS, 1e3 * (time_ns() / 1e9 - NEXT[] * H[])); NEXT[] += 1
    end
    (q = 0.0,)
end
r(x) = lpad(round(x; digits = 2), 6)
function measure(label, ms, lead, seconds)
    sim = Simulation(Group((; s = Stamper())); h_max = ms // 1000)
    H[] = ms / 1000
    for t_end in (0.1, seconds)                 # the first run warms up
        init!(sim); empty!(STAMPS); sizehint!(STAMPS, 10_000); NEXT[] = 0
        run!(sim; pace = 1, lead, t_end)
    end
    late = STAMPS[2:end] .- STAMPS[1]
    burst = max(1, ceil(Int, 1000lead / ms - 1e-3))
    waited = sort(late[burst:burst:end])        # the steps that open a burst
    println(rpad(label, 22), " steps of ", lpad(ms, 2), " ms, lead ", r(1000lead), " ms:  median ", r(waited[(end+1)÷2]),
            "  p95 ", r(waited[ceil(Int, 0.95end)]), "  worst ", r(waited[end]), " ms late, waits ", latest(sim).status.pacer.waits)
end
both(label) = (measure(label, 20, 0.0, 6.0); measure(label, 1, 0.01, 6.0); measure(label, 10, 0.01, 6.0))
println(Sys.MACHINE, ", Julia ", VERSION, Sys.iswindows() ? ", Windows $(Sys.windows_version())" : "")
both("with the request")
@eval Redstone _request_fine_timer() = (false, true)
both("without it")
