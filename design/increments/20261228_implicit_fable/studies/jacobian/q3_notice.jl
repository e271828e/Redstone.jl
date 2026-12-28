include("models.jl"); include("jac.jl"); include("toy.jl")
import Redstone: boundary!, resolve_condition, apply!, replay!, trace
alg(hooks = (:notice, :restore, :reset); held = :notice) = Toy(; held, hooks, audit = true)
toysim(a) = (sim = Simulation(rig(); h_max = 1//200, algorithm = a); attach!(sim.model); sim)
toymodel(a) = attach!(Model(rig(); h_max = 1//200, algorithm = a))
steps!(m, n, hooks = NoHooks()) = for _ in 1:n; step!(m, hooks); end
report(name, m) = (s = m.stepper; println(rpad(name, 62), " attempts ", lpad(s.attempts, 4), " held copies ", lpad(s.refreshes, 4), " stale ",
    isempty(s.stale) ? "none" : string(length(s.stale), " first ", first(s.stale), " names ", unique(last.(s.stale)))); empty!(s.stale); s.refreshes = s.attempts = 0)
for hooks in ((:notice, :restore, :reset), (:notice,), (:restore, :reset))
    println("--- flag raised by ", hooks)
    sim = toysim(alg(hooks)); init!(sim, rig_init()); step!(sim; t_until = 0.25); cp = checkpoint(sim)
    stage!(sim, "gain" => 0.9); stage!(sim, "wind" => 0.77); stage!(sim, "cmd" => -1.0)
    step!(sim; t_until = 0.705); report("run with ticks, events and a drain", sim.model)
    restore!(sim, cp); step!(sim; steps = 1); report("restore! to t = 0.25, one step", sim.model)
    init!(sim, rig_init()); step!(sim; t_plus = 0.02); report("init! again, then steps", sim.model)
    step!(sim; t_until = 0.305); overlay!(sim, combine(set(u = (wind = 5.0,)), at("ev", set(m = (sector = 7,)))))
    step!(sim; steps = 1); report("overlay! of a root input and a mode, one step", sim.model)
end
println("--- a bare Model, flag raised by all three")
all3 = (:notice, :restore, :reset)
m = toymodel(alg(all3)); init!(m, rig_init()); steps!(m, 61); report("steps", m)
plan = resolve_condition(set(u = (wind = 9.0,)), m.deployment.build, Float64)
apply!(m, plan); println("consistent after apply!: ", m.consistent); steps!(m, 1); report("apply!(model, plan), one step", m)
struct Liar <: StepHooks; model::Any; answer::Bool; value::Float64; end
step_start!(h::Liar) = (ex = h.model.executor; Redstone.scatter_cell!(ex.table, ex.act.layout.addr[("", :wind)], h.value); h.answer)
settled!(::Liar) = false
steps!(m, 1, Liar(m, true, 3.0)); report("a step_start! hook that writes and returns true", m)
steps!(m, 1, Liar(m, false, 4.0)); report("a step_start! hook that writes and returns false", m)
boundary!(m, 10); steps!(m, 1); report("a bare boundary!(model, 10)", m)
ex = m.executor; ex.bodies.ticks(10); ex.bodies.sweep_1(10); ex.bodies.sweep_2(10); steps!(m, 1); report("bare phase bodies at a tick", m)
# a throw in the middle of a boundary leaves the model refused until a door resets it
# the trajectory does not depend on the policy
a, b = toysim(alg(all3; held = :always)), toysim(alg(all3))
for s in (a, b); init!(s, rig_init()); step!(s; t_until = 0.4); stage!(s, "gain" => 0.9); step!(s; t_until = 1.0); end
println("trajectory with :notice equals :always bitwise: ", a.model.executor.xbuf == b.model.executor.xbuf)
# a replay writes through the drain
rep = toysim(alg(all3)); replay!(rep, trace(b)); step!(rep; t_until = 1.0); println("replay lands on the run: ", rep.model.executor.xbuf == b.model.executor.xbuf); report("replay!", rep.model)
