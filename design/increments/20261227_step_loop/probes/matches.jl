# A whole run against its replay, its restore and its split into calls, to the bit, on the
# new tree, under every method, with land_at instants, staged inputs and an end time that
# cuts a step. Then the replay of a run that stages into each of its first steps, cut by an
# end time of its own, and gone on by `run!` or resumed from its checkpoint, on the same model
# and on a changed one. From the repo's root:
#   TREE=$PWD CASES=2000 SEED=11 JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
rng = Xoshiro(parse(Int, get(ENV, "SEED", "11"))); N = parse(Int, ENV["CASES"])
published(sim) = (s = status_series(sim); s.t)
state_of(sim) = (sim.model.exec.xbuf, stores(sim.model.exec), sim.model.exec.clock.t, checkpoint(sim).state.stepper)
same(a, b) = isequal(a, b)
# the rigs with other parameters, over the same layout and ticks
changed(kind, p) = kind == 1 ? Group((; c = Plant(; ω = 3.0, ζ = 0.05), a = TickCounter()); input_wires = ("in" => "c/u",), sample_times = (; a = Absolute(p))) :
    kind == 2 ? Group((; c = Sawtooth(0.7), a = TickCounter()); sample_times = (; a = Absolute(p))) :
    kind == 3 ? Group((; src = Sawtooth(1.3), s1 = Stamper(0.31), s2 = Stamper(0.335), s3 = Stamper(0.36)); local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig", "src/q" => "s3/sig")) :
    kind == 4 ? Group((; b = Bouncer(1.4, 0.07), a = TickCounter()); sample_times = (; a = Absolute(p))) :
    Group((; f = TransferFunction(num = (1.0,), den = (0.09, 0.02, 1.0)), r = Relay(lower = -0.4, upper = 0.55), a = TickCounter());
          input_wires = ("in" => "f/u",), local_wires = ("f/y" => "r/u",), sample_times = (; a = Absolute(p)))
resumes = Dict{Tuple{Symbol,Symbol},Vector{Int}}()     # by model and method: replays cut, those that owe a batch, those that part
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
            # the replays that their own end cuts, on two recordings
            busy = Simulation(dep); init!(busy, pt; t0, land_at = land)
            for _ in 1:12
                lifecycle(busy) === :initialized || break
                kind in (1, 5) && stage!(busy, "in" => 5randn(rng))
                step!(busy; t_end = ends)
            end
            rand(rng, Bool) && lifecycle(busy) === :initialized && run!(busy; t_end = ends)
            for recording in (trc, trace(busy)), (model, build) in ((:same, rig), (:changed, changed(kind, p)))
                (; last_drain, last_boundary) = recording; lo, hi = Float64(t0), last_boundary
                last_drain === nothing && continue
                inside = isempty(recording.batches) ? lo : rand(rng, recording.batches).t
                own = clamp(rand(rng, (lo + rand(rng) * (hi - lo), last_drain, hi, nextfloat(last_drain, rand(rng, -9:9)),
                                       last_drain + rand(rng) * (hi - last_drain), nextfloat(inside, rand(rng, 0:9)),
                                       inside + rand(rng) * (last_drain - inside))), lo, hi)
                opened() = (sim = Simulation(build; h_max = h, algorithm = alg, kw..., tolerance...); init!(sim, pt; t0);
                            replay!(sim, recording; from = model === :same ? recording.header : checkpoint(sim)); sim)
                cut = opened(); run!(cut; t_end = own)
                first_part, first_trace = published(cut), trace(cut)
                on = opened(); run!(on; t_end = own)
                # `run!` refuses a run that ended, so the record goes by hand
                mode(on) === :replay && (on.run.termination = nothing; run!(on))
                replay!(cut, recording; from = checkpoint(cut)); run!(cut)
                counts = get!(resumes, (model, nameof(typeof(alg))), zeros(Int, 3))
                counts[1] += 1
                counts[2] += any(b -> something(first_trace.last_drain, -Inf) < b.t < last(first_part), recording.batches)
                ok = published(on) == [first_part; published(cut)[2:end]] && same(state_of(cut), state_of(on)) &&
                     trace(on).batches == [first_trace.batches; trace(cut).batches] && mode(cut) === mode(on) === :live
                ok || (counts[3] += 1; note(Symbol(:resume_, model), (case, own)))
            end
        end
    catch err
        refused[] += 1; note(:threw, (case, first(sprint(showerror, err), 300)))
    end
end
println(done[], " runs, ", cutends[], " ended at a t_end that cut a step, ", landed[], " land_at instants published; mismatches ", bad)
for (key, counts) in sort!(collect(resumes))
    println("replays cut by their own end, ", join(key, " model under "), ": ", counts[1], ", over a recorded batch ", counts[2], ", parted ", counts[3])
end
