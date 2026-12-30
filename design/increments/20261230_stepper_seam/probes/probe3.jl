src = read(joinpath(@__DIR__, "probe2.jl"), String)
include_string(Main, first(split(src, "for (name, alg)")))
using Serialization
values_of(sim) = [(s.t, [copy(getfield(s.table.blocks, k)) for k in keys(s.table.blocks)]) for s in R.logged(sim)]
function flat(sim)
    ts = R.series(sim, R.reads(y = R.get_output("n", :y), q = R.get_output("src", :q), p = R.get_output("c", :y)))
    [ts.t, ts.y, ts.q, ts.p]
end
for (name, alg) in (("RK4", R.RK4()), ("Heun", R.Heun()), ("BS3", R.BS3(reltol = 1e-6, abstol = 1e-9)),
                    ("DP5", R.DP5(reltol = 1e-6, abstol = 1e-9)), ("Rodas5P", R.Rodas5P(reltol = 1e-6, abstol = 1e-9)))
    sim = R.Simulation(rig(); h_max = 1//10, Δt_base = 1//10, h_min = 1//2^20, algorithm = alg)
    R.init!(sim, R.set(u = (in = 0.0,)); land_at = 0.25)
    R.step!(sim; steps = 4); R.stage!(sim, "in" => 1.0); R.step!(sim; t_until = 0.8); R.stage!(sim, "in" => -0.5); R.step!(sim; t_until = 2.0)
    first_run = flat(sim); R.replay!(sim, R.trace(sim)); R.run!(sim)
    println(name, "\t", length(first_run[1]), " boundaries\t", string(hash(first_run), base = 16), "\treplay equal ", isequal(flat(sim), first_run))
end
sim = R.Simulation(R.Group((; b = R.Flow((t, x) -> sqrt(x), 0.0), c = R.Flow((t, x) -> t > 1e-9 && x isa Float64 ? error("late") : -x, 1.0)));
                   h_max = 1//10, h_min = 1//10^8, algorithm = R.Rodas5P())
R.init!(sim); R.restore_stepper!(sim.model.stepper, (0.1, 0.0))
err = try R.step!(sim); nothing catch e; e end
println("late throw: ", (err.cursor.phase, err.cursor.index, err.cursor.attempt), " cause ", err.cause)
