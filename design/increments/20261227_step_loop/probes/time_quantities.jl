# The figures of `design/companions/time_quantities.md`.
# From the repo's root: julia --startup-file=no --project=examples <this file>
using Redstone, RedstoneExamples
import Redstone: AbstractComponent, Absolute, BS3, Group, Simulation, at, get_output, init!, latest,
    lifecycle, override, reads, run!, s_init, s_update, series, set, stage!, step!, trim!
import RedstoneExamples: Longitudinal, approach, autopilot, cruise, hand_flown, level_flight,
    sensor_noise_psd

# --- section 2: a base tick finer than any due instant, and unequal spans ---------

struct Ticks <: AbstractComponent end
s_init(::Ticks) = 0
s_update(::Ticks, (; s)) = s + 1
Redstone.y_types(::Ticks) = (n = Int,)
Redstone.y_state(::Ticks, (; s)) = (n = s,)

ends(root, stop; kw...) = (sim = Simulation(root; kw...); init!(sim); run!(sim; t_end = stop);
                           series(sim, reads(n = get_output("a", :n))).t)
one = Group((; a = Ticks()); sample_times = (; a = Absolute(1 // 100)))
two = Group((; a = Ticks(), b = Ticks());
            sample_times = (; a = Absolute(1 // 100), b = Absolute(1 // 100, 3 // 1000)))
println("steps of 0.1 s at h_max = 1//100: Δt_base derived ", length(ends(one, 0.1; h_max = 1 // 100)) - 1,
        ", Δt_base = 1//10_000 ", length(ends(one, 0.1; h_max = 1 // 100, Δt_base = 1 // 10_000)) - 1)
println("steps of two spans, in ms, h_max = 1//500: ", round.(1000 .* diff(ends(two, 0.01; h_max = 1 // 500)); digits = 6))

# --- section 3: an adaptive method, with and without declared instants -----------

solution = trim!(Simulation(Longitudinal(); h_max = 1 // 100), level_flight();
                 baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function glide(; land_at = (), kw...)
    sim = Simulation(Longitudinal(); algorithm = BS3(), h_min = 1 // 1000, kw...)
    init!(sim, set(x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt)); land_at)
    run!(sim; t_end = 120.0)
    flight = series(sim, reads(V = get_output("", :V)))
    d = diff(flight.t)
    (steps = length(d), shortest = minimum(d), longest = maximum(d),
     whole_seconds = count(isinteger, flight.t))
end
println("BS3, h_max = 1:                   ", glide(h_max = 1))
println("BS3, h_max = 1//10:               ", glide(h_max = 1 // 10))
println("BS3, h_max = 1, land_at = 0:120:  ", glide(h_max = 1, land_at = 0:120))

# --- section 4: the tutorial's loop under two bounds -----------------------------

function climb(; t_end, kw...)
    sim = Simulation(autopilot(solution; noise_psd = sensor_noise_psd); Δt_base = 1 // 200, kw...)
    init!(sim, override(cruise(solution), set(u = (h_ref = 1050.0,))))
    run!(sim; t_end)
    series(sim, reads(get_output("plant", (:h, :V, :θ, :q, :γ))))
end
for h_max in (1 // 200, 1 // 400)
    println("snapshots of 60 s at h_max = $h_max: ", length(climb(; t_end = 60.0, h_max).t))
end
coarse, fine = climb(t_end = 120.0, h_max = 1 // 200), climb(t_end = 120.0, h_max = 1 // 400)
shared = findall(in(Set(coarse.t)), fine.t)
println("shared instants: ", length(shared), " of ", length(coarse.t))
for name in (:h, :V, :θ, :q, :γ)
    println("  largest gap in $name: ", maximum(abs, getproperty(coarse, name) .- getproperty(fine, name)[shared]))
end
# chapter 7's flight
function fly_by_hand!(sim)
    step!(sim; t_until = 5); stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_until = 7); stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_until = 30); stage!(sim, "engage" => true)
end
function descend!(sim)
    h_ref = 1000.0
    while lifecycle(sim) !== :stopped
        h_ref -= 0.15
        stage!(sim, "h_ref" => h_ref)
        step!(sim; t_plus = 1 // 10)
    end
end
function fly(; kw...)
    sim = Simulation(approach(solution); Δt_base = 1 // 200, kw...)
    init!(sim, at("vehicle", hand_flown(solution)))
    fly_by_hand!(sim)
    step!(sim; t_until = 60)
    descend!(sim)
    sim
end
for h_max in (1 // 200, 1 // 400)
    fly(; h_max)
    sim = fly(; h_max)
    println("approach at h_max = $h_max: ", latest(sim).boundary, " boundaries to ", latest(sim).t, " s, wall ",
            round(minimum(@elapsed(fly(; h_max)) for _ in 1:5); digits = 3), " s")
end
