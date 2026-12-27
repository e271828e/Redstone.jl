# The door's check of a hand-built clock against what `_place!` does with it, over random deployments and origins.
# Run it from the root of the tree: JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(pwd(), "test", "repl.jl")); using Random
const R = Redstone; rng = Xoshiro(5)
rnd(b) = max(1, rand(rng, 1:(big(1) << rand(rng, 1:b))) % Int)
function run(N)
    counts = Dict{Any,Int}()
    for _ in 1:N
        proposing = rand(rng, Bool); kw = proposing ? (; algorithm = BS3(), h_min = 1//10^9) : (;)
        discrete = rand(rng, 1:6) > 1
        rig = discrete ? Group((; a = TickCounter(), b = TickCounter()); sample_times = (; a = Relative(max(1, typemax(Int) - rnd(rand(rng, (12, 62))))), b = (D = rnd(12); Relative(D, rand(rng, 0:D-1))))) :
              Group((; f = Plant()); input_wires = ("in" => "f/u",))
        t0 = rand(rng, (0//1, -rnd(40)//1, rnd(62)//rnd(62), 1//typemax(Int)))
        unit = discrete ? rand(rng, (1//1, 1//10, rnd(40)//rnd(20))) : rand(rng, (2^62//1, rnd(62)//1, rnd(62)//rnd(10)))
        deployment = try discrete ? Deployment(rig; Δt_base = unit, h_max = unit * rand(rng, 1:5), kw...) : Deployment(rig; h_max = unit, kw...) catch; continue end
        model = Model(deployment)
        try init!(model, discrete ? set() : set(u = (in = 0.0,)); t0) catch; continue end
        clock, rows, state = model.exec.clock, deployment.schedule.rows, checkpoint(model); last = clock.last_position
        lastdue = isempty(rows) ? last : R._last_due(rows, last)
        for base in (lastdue, last, max(0, last - rnd(8))), k in -3:3
            at = iszero(clock.unit) ? 1e3 : R._instant(clock, base); t = k < 0 ? prevfloat(at, -k) : nextfloat(at, k)
            t ≥ clock.t && isfinite(t) || continue
            forged = ModelState(state.x, state.s, state.m, state.table, state.prior, state.stepper, t, state.t₀, state.deployment)
            diags = R.Diagnostic[]; R._check_clock!(diags, :restore!, forged)
            twin = Model(deployment)
            placed = try R._restore_state!(twin, forged); true catch err; err isa StepError && err.cause isa ClockLimit || rethrow(); false end
            key = (isempty(diags) ? :taken : :refused, placed ? :placed : :threw, isempty(rows) ? :free : :discrete, proposing ? :BS3 : :RK4); counts[key] = get(counts, key, 0) + 1
        end
    end
    foreach(println, sort(collect(counts); by = string))
end
run(4000)
