# Bits against the old tree over cases the committed probes leave out. ARGS[1] is the tree.
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
using .RedstoneTests, Redstone
const R = RedstoneTests
const N = Ref(0)
h16(x) = string(hash(x), base = 16)
counted(f, x₀) = R.Flow((t, x) -> (x isa Float64 && (N[] += 1); f(t, x)), x₀)
algs = [("RK4", R.RK4()), ("Heun", R.Heun())]
for tol in (1e-3, 1e-7), A in (R.BS3, R.DP5, R.Rodas5P); push!(algs, ("$(nameof(A)) $tol", A(reltol = tol, abstol = 1e-3tol))); end
rejections(sim) = nothing
# 1. drains, land_at off the grid, ticks, two stampers, a checkpoint in the middle, a restore, an overlay
rig() = R.Group((; c = R.Plant(), src = R.Sawtooth(1.0), s = R.Stamper(0.63), s2 = R.Stamper(0.31), a = R.TickCounter(),
                  n = counted((t, x) -> cos(3t) - 40 * (x - sin(7t)), 0.2));
                input_wires = ("in" => "c/u",), local_wires = ("src/q" => "s/sig", "src/q" => "s2/sig"), sample_times = (; a = R.Absolute(1//5)))
state_of(sim) = (copy(sim.model.executor.xbuf), sim.model.executor.clock.t, R.modes(sim, "s").count, R.modes(sim, "s2").count)
for (name, alg) in algs
    sim = R.Simulation(rig(); h_max = 1//10, Δt_base = 1//10, h_min = 1//2^20, algorithm = alg)
    R.init!(sim, R.set(u = (in = 0.0,)); land_at = [0.05, 0.25, 0.777, 1.3])
    N[] = 0
    R.step!(sim; steps = 3); R.stage!(sim, "in" => 1.0); R.step!(sim; t_until = 0.7)
    cp = R.checkpoint(sim)
    R.step!(sim; t_until = 1.5); a = state_of(sim); n1 = N[]
    R.restore!(sim, cp); R.step!(sim; t_until = 1.5); b = state_of(sim)
    R.stage!(sim, "in" => -0.5); R.run!(sim; t_end = 2.05)
    println(name, "\t", h16(a), "\t", isequal(a, b), "\t", h16(state_of(sim)), "\t", h16(R.series(sim, R.reads()).t), "\tflows ", n1)
end
# 2. no continuous state, under every method
for (name, alg) in algs
    model = R.Model(R.Group((; a = R.TickCounter())); h_max = 1//30, Δt_base = 1//10, algorithm = alg)
    R.init!(model); clocks = Float64[]
    for _ in 1:9; R.step!(model); push!(clocks, model.executor.clock.t); end
    println(name, "\tempty ", h16(clocks), " ", model.executor.cursor.phase)
end
# 3. a start that is not finite, at the run's start and in mid-run; what is thrown and warned
for (name, alg) in algs, bad in (-1.0, 0.25)
    sim = R.Simulation(R.Group((; ok = R.Flow((t, x) -> -x, 1.0), k = R.Flow((t, x) -> t > bad ? (t isa Float64 || true ? NaN * x : x) : -x, 1.0))); h_max = 1//10, h_min = 1//10^4, algorithm = alg)
    R.init!(sim)
    err = R.failure(() -> R.run!(sim; t_end = 1.0))
    err === nothing && (println(name, "\t", bad, "\tnothing"); continue)
    println(name, "\t", bad, "\t", nameof(typeof(err)), " ", hasproperty(err, :cause) ? err.cause : "", " ", hasproperty(err, :cursor) ? err.cursor : "")
end
# 4. Partials read as zero at the start, across a `t*` and drains: the order, the times and the counts
for tol in (1e-3, 1e-7)
    sim = R.Simulation(R.Group((; tank = R.Flow((t, x) -> sqrt(abs(x)), 0.0), drag = R.Drag(0.0), src = R.Sawtooth(1.0), s = R.Stamper(0.23)); local_wires = ("src/q" => "s/sig",));
                       h_max = 1//10, algorithm = R.Rodas5P(reltol = tol, abstol = 1e-3tol))
    R.init!(sim); R.run!(sim; t_end = 1.0)
    println(tol, "\t", [(round(st_t; digits = 9), d.path, d.leaf, d.value, d.t) for (st_t, st) in zip(R.series(sim, R.reads()).t, R.status_series(sim).status) for d in R.writer_status(st, "loop").recent])
    println(R.writer_status(R.latest(sim), "loop").totals)
end
