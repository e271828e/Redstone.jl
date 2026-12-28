# The precompile workload (§9.7, D-289), what a first session calls, run by
# `@compile_workload` on three models of library components while the package
# precompiles. A method unspecialized on the model needs one model to be in the
# image. `test/test_precompile.jl` runs `workload` in a fresh process and bounds
# what it still compiles.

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

"""What the REPL prints for `artifact`."""
_displayed(@nospecialize(artifact)) = sprint(show, MIME"text/plain"(), artifact)

# A flat loop described, run under each stepper and read back, a one-decision
# trim, a linearization, and the model without its simulation.
function loop_workload()
    loop_build = build(workload_loop())
    _displayed(loop_build)
    descriptor(loop_build)
    sim = Simulation(loop_build; h_max = 1//1000)
    init!(sim, set(u = (disturbance = 0.0,)))
    stage!(sim, "disturbance" => 0.1)
    step!(sim)
    run!(sim; t_end = 0.1)
    signal(sim, "plant")
    state(sim, "plant")
    series(sim, reads(y = get_output("plant")))
    restore!(sim, checkpoint(sim))
    # `foreach` keeps each element's type, where a loop over their types infers none.
    foreach(((algorithm = BS3(),), (h_min = 1//10^6, algorithm = BS3()), (algorithm = DP5(),),
             (algorithm = Heun(),), (algorithm = Rodas5P(),))) do keywords
        other = Simulation(loop_build; h_max = 1//1000, keywords...)
        init!(other, set(u = (disturbance = 0.0,)))
        step!(other)
        run!(other; t_end = 0.1)
    end
    # The other common grid keywords, and one node of each kind in the condition.
    trim_sim = Simulation(loop_build; h_max = 1//1000, Δt_base = 1//1000)
    descriptor(trim_sim.model.deployment)    # its absolute rate gives the schedule an anchor
    init!(trim_sim, override(combine(set(u = (disturbance = 0.0,)), at("actuator", set(x = 0.0))),
                             set(u = (disturbance = 0.1,))))
    trim!(trim_sim, TrimProblem(
        guess = (d = 0.3,), lower = (d = -1.0,), upper = (d = 1.0,),
        condition = d -> set(u = (disturbance = d.d,)),
        reads = reads(q̇₂ = get_deriv("plant", "[2]")),
        residuals = (derivatives, d) -> (q̇₂ = derivatives.q̇₂,),
        tolerances = (q̇₂ = 1e-9,)); baseline = set(u = (disturbance = 0.0,)))
    linearization_taps = taps(
        x = (q₁ = get_state("plant", "[1]"), q₂ = get_state("plant", "[2]")),
        u = (d = get_input("", :disturbance),), y = (y = get_output("plant"),))
    linearize(trim_sim, linearization_taps)
    linearize(trim_sim, linearization_taps; about = set(u = (disturbance = 0.1,)))
    model = Model(loop_build; h_max = 1//1000)
    init!(model, set(u = (disturbance = 0.0,)))
    step!(model)
    _displayed(model)
    nothing
end

# Groups in a group under relative rates, a fanned input wire, computed wires,
# two root inputs, and events that fire within the run.
workload_cascade() = Group((
        command = Library.Step(t_step = 0.05, after = 1.0),
        cascade = Group((
                outer = Library.DiscretePID(Kp = 1.0, Ki = 0.5, Tt = 0.02, u_min = -1.0, u_max = 1.0,
                                            saturation = Library.AsPort(), engaged = Library.AsPort()),
                inner = Library.DiscretePID(Kp = 2.0, Ki = 1.0, Tt = 0.02, u_min = -1.0, u_max = 1.0,
                                            saturation = Library.AsPort(), engaged = Library.AsPort()),
                free = Library.Constant(Int8(0)));
            input_wires = ("command" => "outer/r", "measured" => ("outer/y", "inner/y"),
                           "engaged" => ("outer/engaged", "inner/engaged")),
            local_wires = ("outer/u" => "inner/r", "inner/saturated" => "outer/saturation",
                           "free/y" => "inner/saturation"),
            output_wires = ("inner/u" => "u",),
            sample_times = (outer = Relative(4), inner = Relative(1))),
        sensing = Group((noise = Library.GaussianWhiteNoise(seed = 3, psd = 1e-8),
                         sum = Library.SumJunction{Float64, (:truth, :noise)}());
            input_wires = ("truth" => "sum/truth",), local_wires = ("noise/y" => "sum/noise",),
            output_wires = ("sum/y" => "measured",), sample_times = (noise = Relative(2),)),
        actuator = Group((selected = Library.Switch{Float64}(), limiter = Library.RateLimiter(rising = 1.0));
            input_wires = ("auto" => "selected/in1", "manual" => "selected/in2", "engaged" => "selected/select"),
            local_wires = ("selected/y" => "limiter/u",), output_wires = ("limiter/y" => "u",),
            sample_times = (limiter = Relative(1),)),
        latch = Library.UnitDelay(false),
        plant = Library.FirstOrderLag(τ = 0.5),
        relay = Library.Relay(lower = 0.2, upper = 0.4),
        comparator = Library.Comparator(threshold = 0.3),
        count = Library.Constant(1));
    input_wires = _ -> ("manual" => "actuator/manual", "engage" => "latch/u"),
    local_wires = ("command/y" => "cascade/command", "plant/y" => "sensing/truth",
                   "sensing/measured" => "cascade/measured", "cascade/u" => "actuator/auto",
                   "latch/y" => "cascade/engaged", "latch/y" => "actuator/engaged",
                   "actuator/u" => "plant/u", "plant/y" => "relay/u", "plant/y" => "comparator/u"),
    output_wires = ("plant/y" => "position",),
    sample_times = (latch = Relative(4),))

# Writes on every snapshot until the run ends.
struct WorkloadKnob <: AbstractDevice end
function loop(::WorkloadKnob, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        snapshot === nothing || stage!(handle, "manual" => 0.1)
    end
end

# The recorded session: conditions composed, every reader of a run, a replay,
# an overlay and a run with a device.
function recording_workload()
    deployment = Deployment(workload_cascade(); h_max = 1//200, Δt_base = 1//200)
    _displayed(deployment)
    sim = Simulation(deployment)
    _displayed(sim)
    condition = combine(set(u = (manual = 0.0, engage = false)),
                        at("plant", set(x = 0.1)),
                        at("cascade/inner", set(s = (u_int = 0.1,))))
    init!(sim, override(condition, set(u = (engage = true,))))
    step!(sim; t_plus = 1//20)
    step!(sim; t_plus = 1)
    step!(sim; steps = 2)
    stage!(sim, "engage" => false, "manual" => 0.1)
    run!(sim; t_end = 2)
    _displayed(sim)
    signal(sim, "cascade/inner", :u)
    signal(sim, "count")
    modes(sim, "relay")
    gather(sim, get_state("plant"))
    signal(latest(sim), "cascade/inner", :u)
    _displayed(series(sim, reads(position = get_output("plant"), engage = get_input("", :engage),
                                count = get_output("count"))))
    _displayed(status_series(sim))
    replay!(sim, trace(sim))
    run!(sim)
    overlay!(sim, at("cascade/inner", set(s = (u_int = 0.0,))))
    stop!(sim)
    step!(sim)
    sprint(show, termination(sim))
    attach!(sim, WorkloadKnob(), TableBinding(manual = (face = "manual",)))
    init!(sim, condition)
    # A closure over a script's global `sim`, as one a task runs, is inferred for a
    # `Simulation` of unknown parameters, and so is this call.
    run!(Ref{Any}(sim)[]; t_end = 0.1)
    nothing
end

# A continuous primitive as the root, its ports and its states named, trimmed
# over three decisions, and what a failed build prints.
function primitive_workload()
    sim = Simulation(Library.PID(Kp = 2.0, Ki = 1.0); h_max = 1//100)
    init!(sim, set(u = (r = 0.0, y = 0.0)))
    report = trim!(sim, TrimProblem(
        guess = (r = 0.1, y = 0.1, u_int = 0.0), lower = (r = -1.0, y = -1.0, u_int = -1.0),
        upper = (r = 1.0, y = 1.0, u_int = 1.0),
        condition = d -> set(x = (u_int = d.u_int, yf = 0.0), u = (r = d.r, y = d.y)),
        reads = reads(u̇ = get_deriv("", :u_int), ẏ = get_deriv("", :yf), u = get_output("", :u)),
        residuals = (values, d) -> (u̇ = values.u̇, ẏ = values.ẏ, u = values.u - 0.5),
        tolerances = (u̇ = 1e-9, ẏ = 1e-9, u = 1e-9)))
    _displayed(report)
    _displayed(linearize(sim, taps(
        x = (u_int = get_state("", :u_int), yf = get_state("", :yf)),
        u = (r = get_input("", :r), y = get_input("", :y)), y = (u = get_output("", :u),))))
    # what a stage of the user's own does at the seeded scalar
    dual = ServiceDual(0.5)
    foreach(fn -> fn(dual), (-, inv, abs, sqrt, exp, log, sin, cos, tan, atan))
    foreach(fn -> (fn(dual, dual), fn(dual, 2.0), fn(2.0, dual)), (+, -, *, /, <, max, min, atan))
    (dual^2, dual^3, dual^0.5, clamp(dual, 0.0, 1.0))
    failure = try
        build(Group((lag = Library.FirstOrderLag(τ = 1.0),)))
    catch err
        err
    end
    sprint(showerror, failure)
    _displayed(only(failure.carried))
    nothing
end

# The library's costliest constructors that the models above leave out.
function library_workload()
    build(Group((continuous = Library.StateSpace(A = [0.0 1.0; -1.0 -1.0], B = [0.0; 1.0;;], C = [1.0 0.0]),
                 integrator = Library.Integrator(),
                 # The third order is there for the higher ones, which share much of its code.
                 first_order = Library.Discretized(Library.TransferFunction(num = (1.0,), den = (1.0, 1.0))),
                 second_order = Library.Discretized(Library.TransferFunction(num = (1.0,), den = (1.0, 1.0, 1.0))),
                 third_order = Library.Discretized(Library.TransferFunction(num = (1.0,), den = (1.0, 1.0, 1.0, 1.0))),
                 accumulator = Library.DiscreteIntegrator(), delay = Library.Delay(K = 3));
        input_wires = ("u" => ("continuous/u", "integrator/u", "first_order/u", "second_order/u", "third_order/u",
                               "accumulator/u", "delay/u"),),
        sample_times = (first_order = Absolute(1//50), second_order = Absolute(1//50), third_order = Absolute(1//50),
                        accumulator = Absolute(1//50), delay = Absolute(1//50))))
    Library.LQRTracker(K_fbk = [1.0 0.5], K_fwd = [1.0;;])
    Library.DiscreteLQRTracker(K_fbk = [1.0 0.5], K_fwd = [1.0;;])
    nothing
end

workload() = (loop_workload(); recording_workload(); primitive_workload(); library_workload())

@setup_workload begin
    @compile_workload begin
        workload()
    end
end

# The exit hook runs once, at exit, where nothing else would compile it first.
precompile(_keep_logs_mapped, ())

# COV_EXCL_STOP
