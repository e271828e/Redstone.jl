include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
using .RedstoneTests, Redstone
const R = RedstoneTests
const SW = Ref(0); const FL = Ref(0)
struct Tally <: Redstone.AbstractComponent end
Redstone.x_init(::Tally) = 0.0
Redstone.y_types(::Tally) = Float64
Redstone.y_state(::Tally, (; x)) = (x isa Float64 && (SW[] += 1); x)
Redstone.x_deriv(::Tally, (; x, t)) = (x isa Float64 && (FL[] += 1); cos(t) - x)
rig() = R.Group((; c = R.Plant(), src = R.Sawtooth(1.0), s = R.Stamper(0.63), n = Tally(), a = R.TickCounter());
                input_wires = ("in" => "c/u",), local_wires = ("src/q" => "s/sig",), sample_times = (; a = R.Absolute(1//5)))
for (name, alg) in (("RK4", R.RK4()), ("Heun", R.Heun()), ("BS3", R.BS3(reltol = 1e-6, abstol = 1e-9)),
                    ("DP5", R.DP5(reltol = 1e-6, abstol = 1e-9)), ("Rodas5P", R.Rodas5P(reltol = 1e-6, abstol = 1e-9)))
    sim = R.Simulation(rig(); h_max = 1//10, Δt_base = 1//10, h_min = 1//2^20, algorithm = alg)
    R.init!(sim, R.set(u = (in = 0.0,)); land_at = 0.25)
    sweeps, flows = Int[], Int[]
    call(; kw...) = (SW[] = FL[] = 0; R.step!(sim; kw...); push!(sweeps, SW[]); push!(flows, FL[]))
    call(steps = 3); call(); R.stage!(sim, "in" => 1.0); call(steps = 2); call(steps = 1); call(t_until = 0.8)
    R.stage!(sim, "in" => -0.5); call(t_until = 2.0)
    events = R.modes(sim, "s").count
    h = hash(repr(R.logged_cells(sim)))
    trc = R.trace(sim); R.replay!(sim, trc); SW[] = FL[] = 0; R.run!(sim); push!(sweeps, SW[]); push!(flows, FL[])
    println(name, "\tsweeps ", sweeps, "\tflows ", flows, "\tevents ", events, "\tlog ", string(h, base = 16), " ", hash(repr(R.logged_cells(sim))) )
end
# a bad partial at the start, and a throw in a later stage of the first attempt
sim = R.Simulation(R.Group((; b = R.Flow((t, x) -> sqrt(x), 0.0), c = R.Flow((t, x) -> t > 1e-9 && x isa Float64 ? error("late") : -x, 1.0)));
                   h_max = 1//10, h_min = 1//10^12, algorithm = R.Rodas5P())
R.init!(sim)
R.restore_stepper!(sim.model.stepper, (0.1, 0.0))
err = try R.step!(sim); nothing catch e; e end
println("late throw: ", err.cursor.phase, " ", err.cursor.index, "  loop cell totals after it: ", R.writer_status(R.latest(sim), "loop").totals.nonfinite_partial, "  held or reported: ", sim.model.step_diag.pending === nothing)
