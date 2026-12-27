# The same random cases on either tree, a line each to ARGS[1]. The old one runs Δt_frame = h,
# the new one h_max = h. Every due instant lies on a multiple of h. both.sh runs the two and
# compares them. One tree alone, from its root:
#   TREE=$PWD CASES=4000 SEED=7 JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file> <output>
include(joinpath(@__DIR__, "bits.jl"))
rng = Xoshiro(parse(Int, get(ENV, "SEED", "7")))
frame(m, k, hooks) = OLD ? Rs.frame!(m, k, hooks) : Rs.step!(m, hooks)
# MULTIPLE=1: the frame is `m` ticks, so every frame top is a due instant, with any `h_max`. The
# width is given in seconds and the budget never binds, since both were the frame's.
const MULTIPLE = get(ENV, "MULTIPLE", "0") == "1"
ticked(rig, p, D, Φ) = Group((; g = rig, every = TickCounter(), some = TickCounter());
    (rig.input_wires == () ? (;) : (; input_wires = ("in" => "g/in",)))...,
    sample_times = (; every = Absolute(p), some = Absolute(D * p, Φ * p)))
upto(m, t, hooks) = while m.exec.clock.t < t; Rs.step!(m, hooks); end
function multiple(io, c)
    p = rand(rng, 1:20)//rand(rng, (8, 10, 20, 64, 100, 330)); m = rand(rng, 1:12); h = m * p
    kind = rand(rng, 1:5); alg = rand(rng, (RK4(), Heun())); D = rand(rng, 1:9); Φ = rand(rng, 0:D-1)
    h_max = rand(rng, Bool) ? h : rand(rng, 1:40) * p // rand(rng, 1:40)
    h_max = min(h_max, h)
    t0 = rand(rng, (0//1, 0//1, -3//10, 1//7, 1766793600//1, 17667936001//10, rand(rng, 1:10^9)//7))
    tol = rand(rng, (1e-6, 1e-6, 2.0^-20, 1e-3, 1e-9)) * Float64(h)
    inner = (plant, saw, _ -> stamps(1//1), bounce, osc)[kind](p * rand(rng, 1:3))
    pt = kind in (1, 5) ? set(u = (in = 1.0,)) : set()
    top(k) = Float64(big(t0) + k * big(h))
    line = try
        rig = ticked(inner, p, D, Φ)
        grid = OLD ? (; Δt_frame = h, h_max, localization_tol = tol / Float64(h)) : (; h_max, localization_abstol = tol)
        OLD && tol / Float64(h) * Float64(h) != tol && (grid = (; grid..., localization_tol = nextfloat(tol / Float64(h))))
        M = Model(rig; grid..., algorithm = alg, localization_budget = 10^6)
        k = H(UInt(0), 0, M); init!(M, pt; t0, hooks = k)
        OLD ? foreach(i -> Rs.frame!(M, i, k), 1:12) : upto(M, top(12), k)
        w = Model(M.deployment); k2 = H(k.h, k.n, w); restore!(w, checkpoint(M); hooks = k2)
        OLD ? foreach(i -> Rs.frame!(w, i, k2), 13:20) : upto(w, top(20), k2)
        sim = Simulation(M.deployment); init!(sim, pt; t0)
        OLD ? step!(sim; frames = 5) : step!(sim; t_until = top(5))
        t0 + 9h ≥ 0 ? run!(sim; t_end = top(9)) : step!(sim; (OLD ? (; frames = 4) : (; t_until = top(9)))...)
        string(k2.h, " ", k2.n, " ", foldl(mix, sim.model.exec.xbuf; init = mix(UInt(0), latest(sim).t)), " ", latest(sim).boundary)
    catch err
        err isa Rs.StepError ? string("FAILED ", err.cause, " ", err.cursor) :
            string("REFUSED ", first(replace(sprint(showerror, err), "\n" => " "), 160))
    end
    println(io, (c, kind, alg, p, m, h_max, (D, Φ), t0, tol), " => ", line)
end
open(ARGS[1], "w") do io
    MULTIPLE && (foreach(c -> multiple(io, c), 1:parse(Int, ENV["CASES"])); return)
    for c in 1:parse(Int, ENV["CASES"])
        h = rand(rng, 1:20)//rand(rng, (8, 10, 20, 64, 100, 330))
        p = h * rand(rng, 1:7); kind = rand(rng, 1:5); alg = rand(rng, (RK4(), Heun()))
        t0 = rand(rng, (0//1, 0//1, -3//10, 1//7, 1766793600//1, 17667936001//10, rand(rng, 1:10^9)//7))
        budget = rand(rng, (1, 2, 8)); tol = rand(rng, (1e-6, 1e-6, 2.0^-20, 1e-3, 1e-9))
        rig = (plant, saw, stamps, bounce, osc)[kind](p)
        pt = kind in (1, 5) ? set(u = (in = 1.0,)) : set()
        grid = OLD ? (; Δt_frame = h, localization_tol = tol) : (; h_max = h, localization_reltol = tol)
        line = try
            m = Model(rig; grid..., algorithm = alg, localization_budget = budget)
            k = H(UInt(0), 0, m); init!(m, pt; t0, hooks = k)
            for i in 1:40; frame(m, i, k); end
            w = Model(m.deployment); k2 = H(k.h, k.n, w); restore!(w, checkpoint(m); hooks = k2)
            for i in 41:60; frame(w, i, k2); end
            sim = Simulation(m.deployment); init!(sim, pt; t0)
            OLD ? step!(sim; frames = 11) : step!(sim; steps = 11)
            (t0 + 31h ≥ 0 ? run!(sim; t_end = Float64(t0 + 31h)) : step!(sim))
            string(k2.h, " ", k2.n, " ", foldl(mix, sim.model.exec.xbuf; init = mix(UInt(0), latest(sim).t)), " ", latest(sim).boundary)
        catch err; string("REFUSED ", first(replace(sprint(showerror, err), "\n" => " "), 160)); end
        println(io, (c, kind, alg, h, p, t0, budget, tol), " => ", line)
    end
end
