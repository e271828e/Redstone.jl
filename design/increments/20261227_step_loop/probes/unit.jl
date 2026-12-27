# The bounded step on the shipped loop, under `BS3` with the localization budget lifted. The
# models and settings are those of `../../20261226_frame_removal/probes/unit.jl`.
# From the repo's root: julia --project=test <this file>
include("models.jl")
function summarize(name, make, events; stop)
    model, hooks = fly(make, events; stop, algorithm = BS3(), h_min = 1//100000, h_max = 1,
                       localization_budget = 10^6, localization_abstol = 1e-6)
    boundaries = sum(length, hooks.steps)
    stars = sum(s -> length(s) - 1, hooks.steps)
    # the run may end at a `t*`, which its event's count shows
    last_star = length(hooks.log) > 1 && hooks.log[end][2] > hooks.log[end-1][2]
    ends = [0.0; last.(hooks.steps)]
    println(rpad(name, 26), "steps ", lpad(length(hooks.steps), 4), "  substeps ", lpad(boundaries, 4), "  t* ",
            lpad(stars, 4), last_star ? " and the last" : "", "  most t* in a step ",
            maximum(s -> length(s) - 1, hooks.steps), "  longest step ", round(maximum(diff(ends)); digits = 3), " s",
            "  shortest ", minimum(diff(ends)))
end
for w in (0.3, 0.05, 0.01); summarize("relay every $(2w) s", () -> Relay(w), m -> modes(m, "").count; stop = 10.0); end
summarize("oscillator, rare events", osc, m -> modes(m, "c").count; stop = 60.0)
