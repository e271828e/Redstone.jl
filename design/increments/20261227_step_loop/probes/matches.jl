# A whole run against its replay, its restore and its split into calls, to the bit, on the
# new tree, under every method, with land_at instants, staged inputs and an end time that
# cuts a step. From the repo's root:
#   TREE=$PWD CASES=2000 SEED=11 JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
rng = Xoshiro(parse(Int, get(ENV, "SEED", "11"))); N = parse(Int, ENV["CASES"])
published(sim) = (s = status_series(sim); s.t)
state_of(sim) = (sim.model.exec.xbuf, stores(sim.model.exec), sim.model.exec.clock.t, checkpoint(sim).state.stepper)
same(a, b) = isequal(a, b)
bad = Dict{Symbol,Int}(); shown = Ref(0); done = Ref(0); refused = Ref(0); cutends = Ref(0); landed = Ref(0)
note(k, c) = (bad[k] = get(bad, k, 0) + 1; shown[] < 12 && (shown[] += 1; println(k, " ", c)))
quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
for c in 1:N
    h = rand(rng, 1:20)//rand(rng, (8, 10, 20, 64, 100, 330)); p = h * rand(rng, 1:7) // rand(rng, 1:3)
    kind = rand(rng, 1:5); alg = rand(rng, (RK4(), Heun(), BS3(), BS3(reltol = 1e-6, abstol = 1e-8)))
    t0 = rand(rng, (0//1, 0//1, 1//7, 1766793600//1, 17667936001//10))
    kw = alg isa BS3 ? (; h_min = h // 10^4) : (;)
    tolerance = rand(rng, Bool) ? (;) : (; localization_abstol = 1e-7)
    rig = (plant, saw, stamps, bounce, osc)[kind](p); pt = kind in (1, 5) ? set(u = (in = 1.0,)) : set()
    T = Float64(12h); land = rand(rng, Bool) ? Float64(t0) .+ T .* sort(rand(rng, 4)) : rand(rng, Bool) ? [Float64(t0) + k * Float64(h) for k in 1:9] : Float64[]
    ends = Float64(t0) + T * (0.8 + 0.2rand(rng))
    case = (c, kind, alg, h, p, t0, land, ends)
    try
        quiet() do
            dep = Deployment(rig; h_max = h, algorithm = alg, kw..., tolerance...)
            # the reference: stages at set step counts, then runs to an end time declared late
            counts = [rand(rng, 1:6) for _ in 1:3]; inputs = randn(rng, 3)
            drive(split) = begin
                sim = Simulation(dep); init!(sim, pt; t0, land_at = land)
                for (n, u) in zip(counts, inputs)
                    split ? (for _ in 1:n; step!(sim); end) : step!(sim; steps = n)
                    kind in (1, 5) && lifecycle(sim) === :initialized && sim.model.exec.clock.t < ends && stage!(sim, "in" => u)
                end
                sim
            end
            whole = drive(false); cp = checkpoint(whole); run!(whole; t_end = ends)
            trc = trace(whole); done[] += 1
            whole.model.exec.clock.t == ends && (cutends[] += 1)
            landed[] += count(t -> t in published(whole), land)
            ref = state_of(whole)
            # split: one step a call
            parts = drive(true)
            while lifecycle(parts) === :initialized; step!(parts; steps = rand(rng, 1:3), t_end = ends); end
            same(state_of(parts), ref) && published(parts) == published(whole) || note(:split, case)
            # replay, whole, then split by t_until
            again = Simulation(dep); replay!(again, trc); run!(again)
            same(state_of(again), ref) && published(again) == published(whole) && mode(again) === :live || note(:replay, case)
            twice = trace(again)
            twice.end_times == trc.end_times && twice.last_drain == trc.last_drain &&
                [b.t for b in twice.batches] == [b.t for b in trc.batches] || note(:retrace, case)
            pieces = Simulation(dep); replay!(pieces, trc)
            t = Float64(t0); while mode(pieces) === :replay; t += T * 0.13; step!(pieces; t_until = max(t, pieces.model.exec.clock.t)); end
            same(state_of(pieces), ref) || note(:replay_split, case)
            # seek: replay from the checkpoint, which the recording passed through
            seek = Simulation(dep); replay!(seek, trc; from = cp); run!(seek)
            same(state_of(seek), ref) || note(:seek, case)
            # restore: the checkpoint, the same staged input, the same end
            back = Simulation(dep); restore!(back, cp)
            kind in (1, 5) && cp.state.t < ends && stage!(back, "in" => inputs[3])
            run!(back; t_end = ends)
            same(state_of(back), ref) || note(:restore, case)
            # past an end time that cut a step, a fixed-step run keeps its later ends
        end
    catch err
        refused[] += 1; note(:threw, (case, first(sprint(showerror, err), 300)))
    end
end
println(done[], " runs, ", cutends[], " ended at a t_end that cut a step, ", landed[], " land_at instants published; mismatches ", bad)
