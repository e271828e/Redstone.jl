include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
using .RedstoneTests, Redstone
const R = RedstoneTests
const N = Ref(0)      # nominal evaluations of the flow
counted_flow() = R.Flow((t, x) -> (x isa Float64 && (N[] += 1); cos(t) - x), 0.0)
beside(rig) = R.Group((; rig = rig, tally = counted_flow()))
# name, rig, keywords of the deployment, end
const CASES = [
    ("kaps",    () -> beside(R.Kaps(1e-3)),               (h_max = 1//10,), 2.0),
    ("vdp",     () -> beside(R.VanDerPol(50.0)),          (h_max = 1//10,), 5.0),
    ("kicked",  () -> beside(R.kicked_rig(rate = 1e3)),   (h_max = 1//10, Δt_base = 1//10), 2.0),
    ("pitch",   () -> beside(R.pitch_rig(rate = 1e3)),    (h_max = 1//50, Δt_base = 1//50), 2.0),
    ("drag",    () -> beside(R.Drag(1.0)),                (h_max = 1//10,), 2.0),
    ("stamped", () -> beside(R.stamped()),                (h_max = 1//10,), 2.0),
]
ALGS = [("RK4", R.RK4(), true), ("Heun", R.Heun(), true)]
for tol in (1e-3, 1e-6), A in (R.BS3, R.DP5, R.Rodas5P)
    push!(ALGS, ("$(nameof(A)) $tol", A(reltol = tol, abstol = 1e-3tol), false))
end
for (name, rig, kw, t_end) in CASES, (alg, algorithm, fixed) in ALGS
    kws = fixed ? merge(kw, (h_max = 1//2000,)) : merge(kw, (h_min = 1//10^7,))
    sim = R.Simulation(rig(); kws..., algorithm)
    R.init!(sim)
    N[] = 0
    R.run!(sim; t_end)
    m = sim.model
    ts = R.series(sim, R.reads()).t
    totals = R.writer_status(R.latest(sim), "loop").totals
    println(join((name, alg, m.steps, string(hash(copy(m.executor.xbuf)), base = 16), string(hash(ts), base = 16),
                  string(hash(totals), base = 16), N[]), "\t"))
end
