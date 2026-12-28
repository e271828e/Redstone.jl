# Is the first step ever longer than `h_max_start`?
include("head.jl")
rest = Vec((t, x) -> zero(x), SVector(1.0))
first_length(rig; kw...) = (sim = Simulation(rig; kw...); init!(sim); step!(sim); diff(series(sim, reads()).t)[1])
ticked(T) = Group((; f = rest, a = TickCounter()); sample_times = (; a = Absolute(T)))
for (T, h_max, h_min, start) in ((19//1000, 1//1, 1//100, 1//100), (19//1000, 1//1, 1//100, 12//1000), (29//1000, 1//1, 1//100, 1//100),
                                 (39//1000, 1//1, 1//100, 2//100), (19//1000, 1//1, 1//1000, 1//100), (3//1000, 1//10, 1//500, 1//500))
    got = first_length(ticked(T); h_max, h_min, h_max_start = start, algorithm = BS3())
    println((; T, h_min, start), "  first step ", got, got > Float64(start) * (1 + 1e-9) ? "   LONGER by $(got / Float64(start))" : "")
end
# the same at the default floor
got = first_length(ticked(19//10^5); h_max = 100, h_max_start = 1//10^4, algorithm = BS3())
println("h_max 100, default floor 1e-4, h_max_start 1e-4, tick 1.9e-4: ", got)
