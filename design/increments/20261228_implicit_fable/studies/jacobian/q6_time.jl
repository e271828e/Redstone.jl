include("models.jl"); include("jac.jl")
"""∂ẋ/∂t by one evaluation with the clock seeded."""
function dt_a!(d, p)
    refresh!(p); t = ForwardDiff.value(p.dual.clock.t)
    p.dual.clock.t = D8(t, SEEDS[1]); evaluate!(p.dual)
    for i in eachindex(d); d[i] = ForwardDiff.partials(p.dual.ẋbuf[i])[1]; end
    p.dual.clock.t = D8(t, NOSEED); d
end
function dt_b(model, δ)
    ex = model.executor; t = ex.clock.t
    evaluate!(ex); f₀ = copy(ex.ẋbuf); ex.clock.t = t + δ; evaluate!(ex); f₁ = copy(ex.ẋbuf); h = ex.clock.t - t; ex.clock.t = t
    (f₁ .- f₀) ./ h
end
m = rig_midrun().model; p = LiftPlan(m); d = zeros(14); dt_a!(d, p)
println("rig: A ∂t a = ", d[1], " exact cos(t)·a = ", cos(0.7) * m.executor.xbuf[1], "  B = ", dt_b(m, 1e-8)[1], "  other rows max ", maximum(abs, d[2:end]))
println("alloc ", allocated_bytes(dt_a!, d, p))
driven = Group((; s = Source(sin), i = Integrator()); local_wires = ("s/y" => "i/u",))
for t0 in (0, 1_700_000_000)
    model = Model(driven; h_max = 1//100); init!(model; t0); step!(model); t = model.executor.clock.t
    q = LiftPlan(model); e = zeros(1); dt_a!(e, q)
    println("Source(sin) at t = ", t, ": A ", e[1], " exact ", cos(t), "  B with δ = √ε·max(|t|,1): ", dt_b(model, sqrt(eps()) * max(abs(t), 1))[1],
            "  δ = 1e-8: ", dt_b(model, 1e-8)[1], "  δ = 1e-3: ", dt_b(model, 1e-3)[1], "  δ = √eps(t): ", dt_b(model, sqrt(eps(t)))[1])
end
