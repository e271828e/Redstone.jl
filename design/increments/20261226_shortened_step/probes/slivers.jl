# The scaled rule across slivers: two components tick `gap` apart, so a step far below the
# proposal comes at every period. The limit says when such a step leaves the controller alone.
# From the repo's root: julia --project=test <this file>
include("rule.jl")
include("../../20261226_frame_removal/probes/models.jl")
rd(m) = state(m, "c").p
pair(gap) = () -> Group((; c = VdP(), k = Ctl(), l = Ctl()); local_wires = ("c/p" => "k/p", "k/f" => "c/f", "c/p" => "l/p"),
                        sample_times = (; k = Absolute(1//2), l = Absolute(1//2, gap)))
for gap in (1//10^3, 1//10^5, 1//10^7)
    kw = (; Δt_frame = 1000, h_max = 1, h_min = 1//10^8, localization_budget = 1000, stop = 60.0)
    LIMIT[] = 1.0
    fine = Dict(last(fly(pair(gap), rd; kw..., algorithm = BS3(reltol = 1e-9, abstol = 1e-12))))
    for limit in (1.0, 10.0, 1e3, Inf)
        LIMIT[] = limit; ATTEMPTS[] = REJECTED[] = SHORTENED[] = LEFT[] = 0
        l = last(fly(pair(gap), rd; kw..., algorithm = BS3()))
        println("ticks ", rpad(Float64(gap), 7), " s apart  ", limit == 1 ? "today       " : rpad("limit $limit", 12), " attempts ", lpad(ATTEMPTS[], 5),
                "  rejected ", lpad(REJECTED[], 4), "  left ", lpad(LEFT[], 4), "  max error ",
                round(maximum(abs(v - fine[t]) for (t, v) in l if haskey(fine, t)); sigdigits = 2))
    end
end
