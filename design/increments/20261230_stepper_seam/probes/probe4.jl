# Bits at a `Dual`, every logged block, and the diagnostics' order. ARGS[1] is the tree.
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
using .RedstoneTests, Redstone
const R = RedstoneTests
const F = R.ForwardDiff
flat(x::Float64) = (x,)
flat(x::F.Dual) = (flat(F.value(x))..., Iterators.flatten(flat.(Tuple(F.partials(x))))...)
algs = (("RK4", R.RK4()), ("Heun", R.Heun()), ("BS3", R.BS3(reltol = 1e-6, abstol = 1e-9)),
        ("DP5", R.DP5(reltol = 1e-6, abstol = 1e-9)), ("Rodas5P", R.Rodas5P(reltol = 1e-6, abstol = 1e-9)))
for (name, algorithm) in algs, T in (R.D8, R.ServiceDual)
    model = R.Model(R.kicked_rig(rate = 10.0), T; h_max = 1//10, Δt_base = 1//10, algorithm)
    slow = T(0.7, F.Partials(ntuple(i -> 1.0 * i, 8)))
    R.init!(model, R.at("c", R.set(x = R.SVector(slow, one(T)))))
    clocks = Float64[]
    for _ in 1:60
        R.step!(model); push!(clocks, F.value(model.executor.clock.t))
    end
    println(name, " ", T === R.D8 ? "D8" : "ServiceDual", " ", string(hash(collect.(flat.(model.executor.xbuf))), base = 16), " ", string(hash(clocks), base = 16))
end
# every block of every logged table, by the snapshots
for (name, algorithm) in algs
    sim = R.Simulation(R.everything_rig(); h_max = 1//20, Δt_base = 1//10, algorithm)
    R.init!(sim, R.start_values(); log_max = Inf)
    R.step!(sim; t_until = 0.5); R.stage!(sim, "drive" => -20.0); R.run!(sim; t_end = 2.0)
    cells = R.logged_cells(sim)
    keys_ = sort!(collect(propertynames(cells)); by = string)
    println(name, " logged ", length(cells.t), " columns ", length(keys_), " ",
            string(hash([repr(collect(getproperty(cells, k))) for k in keys_]), base = 16), " ", string(hash(cells.t), base = 16),
            " totals ", string(hash(R.writer_status(R.latest(sim), "loop").totals), base = 16))
end
# two bad rows, the lower row's in a later column
sim = R.Simulation(R.single(R.VectorFlow((t, x) -> R.SVector(sqrt(x[2]), sqrt(x[1])), R.SVector(0.0, 0.0))); h_max = 1//10, algorithm = R.Rodas5P())
R.init!(sim); R.step!(sim; steps = 2)
println([(d.leaf, d.value) for st in R.status_series(sim).status for d in R.writer_status(st, "loop").recent])
sim = R.Simulation(R.single(R.VectorFlow((t, x) -> sqrt.(reverse(x)), zero(R.SVector{20,Float64}))); h_max = 1//10, algorithm = R.Rodas5P())
R.init!(sim); R.step!(sim; steps = 2)
println([d.leaf for st in R.status_series(sim).status for d in R.writer_status(st, "loop").recent])
# slopes that overflow, each not finite in its own column alone, so the order tells rows from columns
steep(x) = 1e200 * (1e200 * x)
sim = R.Simulation(R.single(R.VectorFlow((t, x) -> R.SVector(steep(x[2]), steep(x[1]) - steep(x[2])), R.SVector(0.0, 0.0))); h_max = 1//10, algorithm = R.Rodas5P())
R.init!(sim); R.step!(sim; steps = 2)
println([(d.leaf, d.value) for st in R.status_series(sim).status for d in R.writer_status(st, "loop").recent])
