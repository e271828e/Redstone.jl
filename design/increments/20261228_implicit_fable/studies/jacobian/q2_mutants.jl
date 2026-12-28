# Leave out one copy at a time, starting from a scratch lifted at boundary zero, and see whether `A` notices.
include("models.jl"); include("jac.jl")
fresh = Simulation(rig(); h_max = 1//200); init!(fresh, rig_init())
late = rig_midrun(); model = late.model
R = reference_A(model); J = similar(R)
function start()   # a scratch in step with boundary zero, then pointed at the late model
    p = LiftPlan(model); q = LiftPlan(fresh.model)
    refresh!(LiftPlan(p.dual, fresh.model.executor, model.deployment.build.structure, model.deployment.build.outputs))
    p
end
ex = model.executor
println("wide copy: ", jacobian_a!(J, start()) == R)
steps = (plain = p -> (for (i, j) in p.plain; p.f_dst[i] = p.f_src[j]; end), lifted = p -> (for (i, j) in p.lifted; p.d_dst[i] = D8(p.f_src[j]); end),
         blocks = p -> each_block!(p.blocks), modes = p -> each_group!(p.modes),
         state = p -> (for i in eachindex(ex.xbuf); p.dual.xbuf[i] = D8(ex.xbuf[i]); end), clock = p -> (p.dual.clock.t = D8(ex.clock.t)))
for skipped in keys(steps)
    p = start()
    for (name, f) in pairs(steps); name === skipped || f(p); end
    seeded_passes!(J, p)
    println("without ", rpad(skipped, 7), " max |A - ref| = ", maxabs(J, R))
end
# sharing the mode stores instead of copying them: compile the scratch on the nominal model's own Refs
const SHARED = Ref{Any}(nothing)
original = Redstone._mstores(model.deployment.build.structure)
@eval Redstone _mstores(structure::Structure) = Main.SHARED[]
SHARED[] = ex.mstores
held = Any[store === nothing ? nothing : store[] for store in ex.mstores]
shared = Base.invokelatest(LiftPlan, model)
println("shared refs: ", all(a -> a[1] === a[2], zip(shared.dual.mstores, ex.mstores)))
println("compiling on shared Refs reset the nominal model's modes: ", held != Any[s === nothing ? nothing : s[] for s in ex.mstores])
foreach((s, v) -> s === nothing || (s[] = v), ex.mstores, held)      # `compile` writes the declared defaults into them
sp = LiftPlan(shared.dual, shared.nominal, shared.f_dst, shared.f_src, shared.plain, shared.d_dst, shared.lifted, shared.blocks, ())
Base.invokelatest(jacobian_a!, J, sp)
println("with the mode stores shared and never copied: ", J == R)
