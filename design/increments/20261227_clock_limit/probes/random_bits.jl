include(joinpath(ENV["TREE"], "test", "repl.jl"))
using Random, Test
include(joinpath(ENV["TREE"], "test", "utils.jl"))
const Rs = Redstone
println(stderr, pkgdir(Redstone))
mutable struct H <: Rs.FrameHooks; h::UInt; n::Int; model::Any; end
Rs.frame_top!(::H) = false
mix(h, v::Float64) = hash(reinterpret(UInt64, v), h)
mix(h, v) = foldl(mix, ForwardDiff.partials(v); init = mix(h, ForwardDiff.value(v)))
function Rs.settled!(k::H)
    e = k.model.exec
    k.h = foldl(mix, e.xbuf; init = mix(k.h, e.clock.t))
    k.h = hash(string([s === nothing ? nothing : s[] for s in e.sstores], [s === nothing ? nothing : s[] for s in e.mstores]), k.h)
    k.n += 1; false
end
rigp(p) = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",), sample_times = (; a = Absolute(p)))
rige(p) = Group((; c = Sawtooth(1.0), a = TickCounter()); sample_times = (; a = Absolute(p)))
rigs(p) = Group((; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.335), s3 = Stamper(0.36)); local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig", "src/q" => "s3/sig"))
rigt(p) = Group((; a = TickCounter()); sample_times = (; a = Absolute(p)))
rng = Xoshiro(99)
open(ARGS[1], "w") do io
    for c in 1:3000
        f, p, h = (rand(rng, 1:20)//rand(rng, (8, 10, 20, 64, 100, 330)) for _ in 1:3)
        kind = rand(rng, 1:5); alg = rand(rng, 1:3); lo = 1//10^rand(rng, 2:7)
        # near the last frame that the first tree admits: |t0| about 2^50 least gaps, scaled down by up to 2^12
        gap = Float64(min(f, h, p))/2; far = gap * 2.0^(rand(rng, 34:50))
        t0 = rand(rng, (1,-1)) * floor(Int, far) // rand(rng, (1, 1, 3, 7))
        rand(rng, 1:6) == 1 && (t0 = rand(rng, (0//1, -3//10, 1//7)))
        budget = rand(rng, (1, 2, 8))
        algorithm = (RK4(), Heun(), BS3(reltol = 1e-5, abstol = 1e-8))[alg]
        kw = alg == 3 ? (; h_min = min(h//2, lo)) : (;)
        rig = kind == 1 ? rigp(p) : kind == 2 ? rige(p) : kind == 3 ? rigs(p) : kind == 4 ? rigt(p) : feedback_model()
        pt = kind == 1 ? set(u = (in = 1.0,)) : kind == 5 ? set(u = (ref = 0.7,)) : set()
        line = try
            m = Model(rig; Δt_frame = f, h_max = h, algorithm, localization_budget = budget, kw...)
            k = H(UInt(0), 0, m); init!(m, pt; t0, hooks = k)
            for i in 1:25; frame!(m, i, k); end
            state = checkpoint(m)
            w = Model(m.deployment); k2 = H(k.h, k.n, w); restore!(w, state; hooks = k2)
            for i in 26:40; frame!(w, i, k2); end
            sim = Simulation(m.deployment); init!(sim, pt; t0)
            a = step!(sim; t_plus = 3.3*Float64(f)); b = step!(sim; t_to = Float64(t0) + 7.6*Float64(f)); (Float64(t0) + 11.2*Float64(f) >= 0 ? run!(sim; t_end = Float64(t0) + 11.2*Float64(f)) : step!(sim; frames = 4))
            string(k2.h, " ", k2.n, " ", 0, " ", (a, b, sim.run.frame), " ", foldl(mix, sim.model.exec.xbuf; init = mix(UInt(0), latest(sim).t)))
        catch err; string("REFUSED ", nameof(typeof(err)), " ", first(replace(sprint(showerror, err), "\n" => " "), 150)); end
        println(io, (c, kind, alg, f, p, h, t0), " => ", line)
    end
end
