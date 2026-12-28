# Where a throw inside a Jacobian evaluation is reported, per source, and the loop's allocations under the toy.
include("models.jl"); include("jac.jl"); include("toy.jl")
struct ThrowsAtDual <: AbstractComponent end            # a value-dependent branch no probe reaches
x_init(::ThrowsAtDual) = (q = 0.0, r = 0.0); u_types(::ThrowsAtDual) = (;); y_types(::ThrowsAtDual) = (y = Float64,)
y_state(::ThrowsAtDual, (; x)) = (y = x.q,)
x_deriv(::ThrowsAtDual, (; x)) = (q = 1.0, r = x.q > 0.05 ? Float64(x.q) : x.q)     # Float64(::Dual) has no method
struct Domain <: AbstractComponent end                  # a wall the perturbation crosses
x_init(::Domain) = (q = 0.0, r = 1.0); u_types(::Domain) = (;); y_types(::Domain) = (y = Float64,)
y_state(::Domain, (; x)) = (y = x.q,)
x_deriv(::Domain, (; x)) = (q = 0.0, r = sqrt(1.0 - x.r) - x.q)
frame(err) = (e = err.cursor; (path = e.path, fn = e.fn, phase = e.phase, index = e.index, attempt = e.attempt, t = err.t, cause = nameof(typeof(err.cause))))
for (name, root) in ("throws at a Dual alone" => ThrowsAtDual(), "throws past a wall" => Domain()), source in (:A, :B)
    m = Model(Group((; other = FirstOrderLag(τ = 1.0), c = root); input_wires = ("u" => "other/u",)); h_max = 1//100, algorithm = Toy(; source)); attach!(m); init!(m, set(u = (u = 1.0,)))
    try
        for _ in 1:20; step!(m); end
        println(rpad(name, 24), " ", source, " no throw, at t = ", m.executor.clock.t)
    catch err
        err isa StepError || rethrow()
        println(rpad(name, 24), " ", source, " ", try frame(err) catch; sprint(showerror, err) end, "\n      rendered: ", join(first(split(sprint(showerror, err), "\n"), 1)))
        source === :A && (c = m.stepper.plan.dual.cursor; println("      the scratch's own cursor: comp ", c.comp, " = ", c.comp == 0 ? "none" : m.deployment.build.structure.components[c.comp].path, " fn ", c.fn, " phase ", c.phase, " index ", c.index))
    end
end
for source in (:A, :B)
    sim = Simulation(rig(); h_max = 1//200, algorithm = Toy(; source)); attach!(sim.model); init!(sim, rig_init()); step!(sim; t_until = 0.5)
    m = sim.model; m.position.i > m.position.steps
    s = m.stepper; Redstone.attempt!(s, m, 0.005)
    println("toy attempt! under ", source, " allocates ", allocated_bytes(attempt!, s, m, 0.005))
    c = m.executor.cursor; Redstone._phase!(c, :integrate); Redstone.attempt!(s, m, 0.005); println("   stage ordinal after one attempt of a one-stage method: ", c.index)
end
