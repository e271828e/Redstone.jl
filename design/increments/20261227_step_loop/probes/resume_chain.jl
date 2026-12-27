# A replay cut several times by its own end times and resumed each time from its checkpoint,
# taken directly, through a restored twin without a trace, or after an empty overlay, against one
# replay that goes on. The whole one meets the cuts as `land_at` instants.
# Run it from the root of the tree: JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(pwd(), "test", "repl.jl"))
using Random, Test; include(joinpath(pwd(), "test", "utils.jl"))
rng = Xoshiro(5)
published(sim) = [(s.t) for s in (series(sim, reads()),)][1]
quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
rig(ω, ticks) = ticks ?
    Group((; p = Plant(; ω, ζ = 0.0, q₀ = SVector(1.0, 0.0)), a = TickCounter()); input_wires = ("in" => "p/u",), sample_times = (; a = Absolute(1//2))) :
    fed(Plant(; ω, ζ = 0.0, q₀ = SVector(1.0, 0.0)), "u")
parted = 0; owed = 0; total = 0; none = 0
quiet() do
for c in 1:400
    global parted, owed, total, none
    alg = rand(rng, (BS3(), BS3(), RK4())); kw = alg isa BS3 ? (; h_min = 1//10^6) : (;)
    ticks = rand(rng, Bool); t0 = rand(rng, (0//1, 1766793600//1, 3//1))
    make(ω) = Simulation(rig(ω, ticks); h_max = 1//4, algorithm = alg, kw...)
    pt = set(u = (in = 0.0,))
    rec = make(20.0); init!(rec, pt; t0)
    for k in 1:14
        stage!(rec, "in" => 50randn(rng)); step!(rec)
    end
    rand(rng, Bool) && run!(rec; t_end = rec.model.exec.clock.t + 0.1rand(rng))
    trc = trace(rec); lo = Float64(t0); hi = trc.last_boundary
    ω = rand(rng, (20.0, 20.0, 7.0, 0.5))
    cuts = sort!([rand(rng, Bool) ? lo + rand(rng) * (hi - lo) : clamp(nextfloat(rand(rng, trc.batches).t, rand(rng, -9:9)), lo, hi) for _ in 1:4])
    rand(rng, Bool) && (cuts[3] = cuts[2])
    open_(t) = (s = make(ω); init!(s, pt; t0); replay!(s, t; from = ω == 20.0 ? t.header : checkpoint(s)); s)
    going = trace(rec); append!(going.header.land_at, cuts)
    whole = open_(going); run!(whole)
    sim = open_(trc); times = Float64[lo]; batches = []
    for own in [cuts; Inf]
        run!(sim; t_end = own)
        ts = published(sim); append!(times, ts[2:end]); append!(batches, trace(sim).batches)
        mode(sim) === :live && break
        cp = checkpoint(sim)
        cp.last_drain !== nothing && any(b -> cp.last_drain < b.t < cp.state.t, trc.batches) && (owed += 1)
        how = rand(rng, 1:3)
        if how == 2
            twin = make(ω); restore!(twin, cp; trace = false); cp = checkpoint(twin)
        elseif how == 3
            twin = make(ω); restore!(twin, cp); replay!(twin, trc; from = cp); live!(twin); cp = checkpoint(twin)
        end
        replay!(sim, trc; from = cp)
    end
    total += 1
    ok = times == published(whole) && batches == trace(whole).batches && sim.model.exec.xbuf == whole.model.exec.xbuf &&
         mode(sim) === mode(whole) === :live
    ok || (parted += 1; parted ≤ 5 && println((c, alg, ω, ticks, t0, cuts, hi, length(times), length(published(whole)), length(batches), length(trace(whole).batches))))
end
end
println("chains ", total, ", checkpoints that owe a batch ", owed, ", parted ", parted)

# A backend that proposes a longer retry than the attempt it rejected.
include(joinpath(pwd(), "test", "test_stepper.jl"))
for factor in (1.0, 3.0)
    sim = Simulation(Group((; r = BareRamp())); h_max = 1, h_min = 1//1000, algorithm = Scheduled(0.5; rejected = (1,), factor))
    init!(sim; land_at = 0.1); step!(sim)
    println("factor ", factor, ": first step ends at ", latest(sim).t, " with land_at = 0.1")
    sim = Simulation(Group((; r = BareRamp())); h_max = 1, h_min = 1//1000, algorithm = Scheduled(0.5; rejected = (1,), factor))
    init!(sim); run!(sim; t_end = 0.1)
    println("factor ", factor, ": run ends at ", latest(sim).t, " with t_end = 0.1")
end
