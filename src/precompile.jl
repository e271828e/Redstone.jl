# The precompile workload (§9.7, D-289), a closed loop of library components
# under a `Group` that `@compile_workload` runs while the package precompiles.
# `test/test_precompile.jl` runs `workload` in a fresh process and bounds what
# it still compiles.

# COV_EXCL_START

# `integral` is there to run the event machinery.
workload_loop() = Group((
        reference = Library.Step(t_step = 0.5, after = 1.0),
        controller = Library.DiscretePID(Kp = 2.0, Ki = 1.0, Tt = 1.0, u_min = -1.0, u_max = 1.0),
        actuator = Library.FirstOrderLag(τ = 0.05),
        force = Library.SumJunction{Float64, 2}(),
        plant = Library.TransferFunction(num = (1.0,), den = (1.0, 0.6, 1.0)),
        integral = Library.LimitedIntegrator(lower = -0.5, upper = 0.5));
    local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                   "controller/u" => "actuator/u", "actuator/y" => "force/in1",
                   "force/y" => "plant/u", "plant/y" => "integral/u"),
    input_wires = ("disturbance" => "force/in2",),
    output_wires = ("plant/y" => "y",),
    sample_times = (controller = Absolute(1//50),))

function workload()
    loop_build = build(workload_loop())
    sprint(show, MIME"text/plain"(), loop_build)
    sim = Simulation(loop_build; Δt_frame = 1//1000)
    init!(sim, set(u = (disturbance = 0.0,)))
    stage!(sim, "disturbance" => 0.1)
    step!(sim)
    run!(sim; t_end = 0.1)
    signal(sim, "plant")
    state(sim, "plant")
    series(sim, reads(y = get_output("plant")))
    restore!(sim, checkpoint(sim))
    adaptive = Simulation(loop_build; Δt_frame = 1//1000, h_min = 1//10^6, algorithm = BS3())
    init!(adaptive, set(u = (disturbance = 0.0,)))
    run!(adaptive; t_end = 0.1)
    # The other common grid keywords, and one node of each kind in the condition.
    trim_sim = Simulation(loop_build; Δt_frame = 1//1000, Δt_base = 1//1000)
    init!(trim_sim, override(combine(set(u = (disturbance = 0.0,)), at("actuator", set(x = 0.0))),
                             set(u = (disturbance = 0.1,))))
    trim!(trim_sim, TrimProblem(
        guess = (d = 0.3,), lower = (d = -1.0,), upper = (d = 1.0,),
        condition = d -> set(u = (disturbance = d.d,)),
        reads = reads(q̇₂ = get_deriv("plant", "[2]")),
        residuals = (derivatives, d) -> (q̇₂ = derivatives.q̇₂,),
        tolerances = (q̇₂ = 1e-9,)); baseline = set(u = (disturbance = 0.0,)))
    linearize(trim_sim, taps(
        x = (q₁ = get_state("plant", "[1]"), q₂ = get_state("plant", "[2]")),
        u = (d = get_input("", :disturbance),), y = (y = get_output("plant"),)))
    nothing
end

@setup_workload begin
    @compile_workload begin
        workload()
    end
end

# The exit hook runs once, at exit, where nothing else would compile it first.
precompile(_keep_logs_mapped, ())

# COV_EXCL_STOP
