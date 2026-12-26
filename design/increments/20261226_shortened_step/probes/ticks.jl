# Today's rule against the scaled one in the loop as it stands, with real ticks and real frames,
# so with the discontinuity notice that every tick raises.
# From the repo's root: julia --project=examples/test <this file>
include("rule.jl")
include("../../20261226_frame_removal/probes/models.jl")
using RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight
import Redstone: Simulation, init!, run!, trim!, set, series, reads, get_output

function report(label, fly_once, gap)
    for limit in (1.0, 3.0, 10.0, 100.0, Inf)
        LIMIT[] = limit; ATTEMPTS[] = REJECTED[] = SHORTENED[] = LEFT[] = 0
        flight = fly_once()
        println(rpad(label, 34), limit == 1 ? "today      " : rpad("limit $limit", 11), " attempts ", lpad(ATTEMPTS[], 6),
                "  rejected ", lpad(REJECTED[], 4), "  shortened ", lpad(SHORTENED[], 6), "  left ", lpad(LEFT[], 5),
                "  max error ", round(gap(flight); sigdigits = 2))
    end
end
rd(m) = state(m, "c").p
at(l) = Dict(l)
for dt in (1//1, 3//10, 1//10, 1//50)
    kw = (; Δt_frame = 1000, h_max = 1, h_min = 1//10^6, localization_budget = 1000, localization_tol = 1e-9, stop = 60.0)
    LIMIT[] = 1.0
    fine = at(last(fly(loop(dt), rd; kw..., algorithm = BS3(reltol = 1e-9, abstol = 1e-12))))
    report("oscillator, ticks every $(Float64(dt)) s", () -> last(fly(loop(dt), rd; kw..., algorithm = BS3())),
           l -> maximum(abs(v - fine[t]) for (t, v) in l if haskey(fine, t)))
end
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function flight(; kw...)
    s = Simulation(Longitudinal(); kw...)
    init!(s, set(; x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt)))
    run!(s; t_end = 120.0)
    series(s, reads(V = get_output("", :V)))
end
reference = flight(Δt_frame = 1//100)
for frame in (1, 1//5, 1//20)
    report("aircraft, frames of $(Float64(frame)) s", () -> flight(Δt_frame = frame, algorithm = BS3(), h_min = 1//1000),
           f -> maximum(abs(f(t).V - reference(t).V) for t in 0:120))
end
