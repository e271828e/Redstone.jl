# Runs without frames, approximated by one 1000 s frame under `h_max`, against today's.
# From the repo's root: julia --project=test <this file>
include("models.jl")
rd(m) = (state(m, "c").p, state(m, "c").v, modes(m, "c").count)

function compare(name, a, b)
    ta, tb = first.(a), first.(b)
    println(rpad(name, 52), " boundaries ", length(a), " / ", length(b), "  identical: ", isequal(a, b),
            "  common t: ", length(intersect(ta, tb)))
end
BIG = 1000
println("== fixed step, frame as step  vs  one 1000 s frame + h_max")
for (name, dt, h) in (("ticks on frame tops (0.1, h=0.05)", 1//10, 1//20), ("tick period below h (0.05, h=0.1)", 1//20, 1//10),
                      ("ticks off the frame tops (0.07, h=0.1)", 7//100, 1//10), ("ticks off (0.13, h=0.1)", 13//100, 1//10))
    _, a = fly(loop(dt), rd; Δt_frame = h)
    _, b = fly(loop(dt), rd; Δt_frame = BIG, h_max = h, localization_tol = 1e-6 * Float64(h) / BIG)
    compare(name, a, b)
end
println("== BS3: which clocks fall on whole seconds in (0,6]")
for (name, kw) in (("1 s frame", (; Δt_frame = 1)), ("no frame, h_max = 1", (; Δt_frame = BIG, h_max = 1)))
    try
        _, l = fly(osc, rd; algorithm = BS3(), h_min = 1//100000, kw...)
        ts = first.(l)
        println(rpad(name, 24), length(l) - 1, " boundaries, whole seconds hit: ", count(t -> t > 0 && isinteger(t), ts), ", last t = ", ts[end])
    catch e; showerror(stdout, e); println(); end
end
println("== relay, BS3, budget lifted: longest run of localized boundaries with no quiet step between")
for w in (0.3, 0.05, 0.01)
    m, l = fly(() -> Relay(w), m -> modes(m, "").count; stop = 10.0, algorithm = BS3(), h_min = 1//100000,
               Δt_frame = BIG, h_max = 1, localization_budget = 10^6, localization_tol = 1e-9)
    counts = last.(l); run = best = 0
    for i in 2:length(counts)
        run = counts[i] > counts[i-1] ? run + 1 : 0; best = max(best, run)
    end
    println("switch every ", 2w, " s: ", counts[end], " switches in 10 s, longest unbroken run ", best, ", boundaries ", length(l))
end
