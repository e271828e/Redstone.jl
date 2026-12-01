# Why the tracker at 50 Hz limit-cycles in chapter 9's model when `closed_loop` flew it at 50 Hz:
# the old model under its own deployment and under chapters 5 to 8's.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
Core.eval(RedstoneExamples, :(import Redstone.Library: SumJunction, Junction))
Core.eval(RedstoneExamples, Meta.parseall(read(joinpath(@__DIR__, "old_closed_loop.jl"), String)))
old = RedstoneExamples.closed_loop(solution, lqr_gains(linearization); noise_σ = 0.0)
for dep in ((Δt_frame = 1//200,), (Δt_frame = 1//400,), loop_deployment)
    sim = Simulation(old; dep...)
    init!(sim, override(RedstoneExamples.trimmed(solution), set(u = (mode = false,))))
    step!(sim; t_plus = 5)
    stage!(sim, "h_ref" => 1050.0)
    run!(sim; t_end = 120.0)
    h = logged_signal(sim, "plant", :h); δe = logged_face(sim, "selection", :δe)
    @printf("%s: peak %.3f late %.4f δe std late %.3e\n", dep, maximum(h), maximum(abs, h[logged_times(sim) .>= 80] .- 1050), std(δe[window(sim, 90, 120)]))
end
# The new model at the tracker's 50 Hz with the frame and base at 1/200, and with the actuators'
# limiters at 50 Hz too.
for dep in ((Δt_frame = 1//200, Δt_base = 1//200), loop_deployment)
    sim = Simulation(variant(; rate = 4, x = :true, noise_psd = quiet); dep...)
    init!(sim, override(manual(solution), set(u = (mode = TRACKER,))))
    step!(sim; t_plus = 5); stage!(sim, "h_ref" => 1050.0); run!(sim; t_end = 120.0)
    h = logged_signal(sim, "plant", :h); δe = logged_face(sim, "selection", :δe)
    @printf("new %s: peak %.3f δe std late %.3e\n", dep, maximum(h), std(δe[window(sim, 90, 120)]))
end
m = variant(; rate = 4, x = :true, noise_psd = quiet)
act = m.children.actuators
m2 = Group(m; children = merge(m.children, (actuators = Group(act; sample_times = (δe_limiter = Relative(4), δt_limiter = Relative(4))),)))
sel = m2.children.selection
m3 = Group(m2; children = merge(m2.children, (selection = Group(sel; sample_times = (latch = Relative(20), command_δe = Relative(4), command_δt = Relative(4))),)))
for (label, model) in (("limiters at 4", m2), ("limiters and delays at 4", m3))
    sim = Simulation(model; loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = TRACKER,))))
    step!(sim; t_plus = 5); stage!(sim, "h_ref" => 1050.0); run!(sim; t_end = 120.0)
    h = logged_signal(sim, "plant", :h); δe = logged_face(sim, "selection", :δe)
    @printf("%s: peak %.3f δe std late %.3e\n", label, maximum(h), std(δe[window(sim, 90, 120)]))
end
