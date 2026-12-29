# --- the library's controllers (§13.7) -----------------------------------------
# The PID and its discrete twin, the PID assembled from library components, the
# LQR tracker and its discrete twin, and the loops built from them alone, each
# built in a model and read off the snapshot. The models are built at top level,
# like the fixtures they reuse.

# The PID at the gains its direct calls and linearizations use, with the ports
# given.
pid_controller(; ports...) =
    PID(; Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0, ports...)

# The anti-windup keywords of a controller whose inputs are `u`, one port for
# each that `u` carries.
anti_windup_ports(u) =
    (; (name => AsPort() for name in keys(u) if name in (:saturation, :engaged, :v))...)

# `pid_controller`'s gains, and a second set apart from them in every term of
# the law.
pid_gain_sets() = ((Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0),
                   (Kp = 2.0, Ki = 0.25, Kd = 0.1, τd = 0.2, Tt = 2.0, u_min = -0.5, u_max = 0.5))

# A PID's outputs and the motion of its state at one point: `x_deriv` on the
# continuous tier, `s_update` at `Δt = 0.01` on the discrete one.
pid_law(c::PID, x, u, y) = (y_feedthrough(c, (; x, u)), x_deriv(c, (; x, u, y)))
pid_law(c::DiscretePID, s, u, y) = (y_feedthrough(c, (; s, u, Δt = 0.01)), s_update(c, (; s, u, y, Δt = 0.01)))

# A PID as the root's one child: its ports are root inputs, and `u` and `u_raw`
# leave the root.
function pid_root_model(controller::PID)
    Group((; controller = controller); input_wires = Tuple(String(name) => "controller/$name" for name in keys(u_types(controller))),
          output_wires = ("controller/u" => "u", "controller/u_raw" => "u_raw"))
end

# A PID as the root's one child with every port a root input, its scheduled
# parameters included; with `frozen`, each scheduled parameter's input reaches
# its port through a `Freeze`.
function scheduled_pid_root(controller::PID{V}; frozen = false) where {V}
    port_names = keys(u_types(controller))
    scheduled = filter(∉((:r, :y, :saturation, :engaged, :v)), port_names)
    freezes = NamedTuple{map(name -> Symbol(:freeze_, name), scheduled)}(map(_ -> Freeze{V}(), scheduled))
    port_entry(name) = frozen && name in scheduled ? "freeze_$name/u" : "controller/$name"
    Group(merge((; controller), frozen ? freezes : (;));
          input_wires = map(name -> String(name) => port_entry(name), port_names),
          local_wires = frozen ? map(name -> "freeze_$name/y" => "controller/$name", scheduled) : (),
          output_wires = ("controller/u" => "u", "controller/u_raw" => "u_raw"))
end

# A PID root model linearized at the root inputs `inputs`: the controller's two
# states, every real input and the face `u`.
function pid_linearization(model, inputs)
    sim = Simulation(model; h_max = 1//100)
    init!(sim, set(u = inputs))
    real_names = filter(∉((:saturation, :engaged)), keys(inputs))
    linearize(sim, taps(x = (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf)),
                        u = NamedTuple{real_names}(map(name -> get_input("", name), real_names)), y = (u = get_output("", :u),)))
end

# A tracking PID whose `v` is a memoryless clamp of its own `u`, the clamp also
# driving an integrator plant; the continuous PID unless given.
pid_clamp_loop(controller = PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, v = AsPort())) =
    Group((; reference = Step(t_step = 0.5, after = 5.0), controller = controller,
             sat = Fn{Float64}(v -> clamp(v, -1.0, 1.0)), plant = Integrator());
          local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                         "controller/u" => "sat/u", "sat/y" => "controller/v",
                         "sat/y" => "plant/u"))

# A PID whose scheduled parameter `name`, `Kp` unless given, is a memoryless
# function of its own `u`.
scheduled_pid_cycle(name = :Kp) =
    Group((; reference = Step(t_step = 0.5, after = 5.0),
             controller = PID(; merge((Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0), (; name => AsPort()))...),
             gain = Fn{Float64}(abs), plant = Integrator());
          local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                         "controller/u" => "gain/u", "gain/y" => "controller/$name",
                         "controller/u" => "plant/u"))

# The PID's first variant as library components, the inspector's example beside
# the primitive: the integrator is what splits the stages (§5.4).
pid_assembly(; Kp, Ki, Kd, τd, Tt, u_min, u_max) = Group((
        err = Junction{Float64, Float64, 2}((r, y) -> r - y),
        lag = FirstOrderLag(; τ = τd),
        der = Junction{Float64, Float64, 2}((y, yf) -> (y - yf) / τd),
        int = Integrator(),
        raw = Junction{Float64, Float64, 3}((e, u_int, rate) -> Kp * e + u_int - Kd * rate),
        sat = Fn{Float64}(v -> clamp(v, u_min, u_max)),
        aw  = Junction{Float64, Float64, 3}((e, u, u_raw) -> Ki * e + (u - u_raw) / Tt));
      input_wires  = ("r" => "err/in1", "y" => ("err/in2", "lag/u", "der/in1")),
      local_wires  = ("lag/y" => "der/in2",
                      "err/y" => "raw/in1", "int/y" => "raw/in2", "der/y" => "raw/in3",
                      "raw/y" => "sat/u",
                      "err/y" => "aw/in1", "sat/y" => "aw/in2", "raw/y" => "aw/in3",
                      "aw/y" => "int/u"),
      output_wires = ("sat/y" => "u", "raw/y" => "u_raw"))

# A single loop on the own limits: the controller drives an integrator plant,
# continuous unless given, to a reference step to `level`.
pid_single_loop(controller; plant = Integrator(), level = 5.0) = Group((
        reference = Step(t_step = 0.5, before = zero(level), after = level), controller = controller,
        plant = plant);
      local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                     "controller/u" => "plant/u"),
      output_wires = ("plant/y" => "y",))

# The single loop over two channels, one per gain set: channel 1 is the loop
# above at `pid_controller`'s gains, channel 2 the second set's on a reference of 3.
vector_pid_loop(component_type = PID; plant = Integrator(x0 = SVector(0.0, 0.0))) =
    pid_single_loop(component_type(; map(SVector, pid_gain_sets()...)...); plant = plant, level = SVector(5.0, 3.0))

# `vector_pid_loop` with hold and tracking: `v` is the plant's output, both codes
# are zero, and channel 1 is engaged while channel 2 is not.
vector_standby_loop(component_type = PID; plant = Integrator(x0 = SVector(0.0, 0.0))) = Group((
        reference = Step(t_step = 0.5, before = SVector(0.0, 0.0), after = SVector(5.0, 3.0)),
        controller = component_type(; map(SVector, pid_gain_sets()...)..., saturation = AsPort(), engaged = AsPort(), v = AsPort()),
        free = Constant(SVector{2, Int8}(0, 0)), engaged = Constant(SVector(true, false)), plant = plant);
      local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y", "plant/y" => "controller/v",
                     "free/y" => "controller/saturation", "engaged/y" => "controller/engaged",
                     "controller/u" => "plant/u"))

# The single loop at `pid_controller`'s gains with `Kp` a port, fed by a constant.
scheduled_pid_loop() = Group((
        reference = Step(t_step = 0.5, before = 0.0, after = 5.0),
        controller = PID(Kp = AsPort(), Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0),
        gain = Constant(1.0), plant = Integrator());
      local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                     "gain/y" => "controller/Kp", "controller/u" => "plant/u"),
      output_wires = ("plant/y" => "y",))

# A servo loop: a first-order position servo limited at ±1 between the
# controller and the plant, whose position a tracking controller tracks.
function pid_servo_loop(controller)
    wires = Pair{String, String}[
        "reference/y" => "controller/r", "plant/y" => "controller/y",
        "controller/u" => "servo_error/in1", "servo/out" => "servo_error/in2",
        "servo_error/y" => "servo/u"]
    haskey(u_types(controller), :v) && push!(wires, "servo/out" => "controller/v")
    push!(wires, "servo/out" => "plant/u")
    Group((reference = Step(t_step = 0.5, after = 5.0), controller = controller,
           servo_error = Junction{Float64, Float64, 2}(-),
           servo = LimitedIntegrator(lower = -1.0, upper = 1.0), plant = Integrator());
          local_wires = Tuple(wires), output_wires = ("plant/y" => "y",))
end

# A cascade: the controller sets a velocity servo's reference and reads the
# position that integrates the velocity. Of the controller's anti-windup ports,
# `saturation` reads the inner integrator's code, `engaged` a constant `true` and
# `v` the velocity.
function pid_cascade(controller)
    port_names = keys(u_types(controller))
    wires = Pair{String, String}[
        "reference/y" => "controller/r", "position/y" => "controller/y",
        "controller/u" => "error/in1", "velocity/y" => "error/in2",
        "error/y" => "inner/u", "inner/out" => "actuator/u",
        "actuator/y" => "velocity/u", "velocity/y" => "position/u"]
    :saturation in port_names && push!(wires, "inner/saturation" => "controller/saturation")
    :engaged in port_names && push!(wires, "engaged/y" => "controller/engaged")
    :v in port_names && push!(wires, "velocity/y" => "controller/v")
    kids = (reference = Step(t_step = 0.5, after = 5.0), controller = controller,
              error = Junction{Float64, Float64, 2}(-), inner = LimitedIntegrator(lower = -1.2, upper = 1.2),
              actuator = FirstOrderLag(τ = 0.1), velocity = FirstOrderLag(τ = 1.0), position = Integrator())
    Group(merge(kids, :engaged in port_names ? (engaged = Constant(true),) : (;));
          local_wires = Tuple(wires), output_wires = ("position/y" => "y",))
end

# Two sibling controllers driving one plant through a `Switch` on the root input
# `mode`, which selects `a` while true. A holding pair reads `mode` as `a`'s
# `engaged` and its negation as `b`'s, and the constant zero code `free` as both
# `saturation`; a tracking pair also reads the selected command as `v`, through
# a `UnitDelay` with `delay`.
function standby_siblings(controller_a, controller_b, plant; delay)
    holding = haskey(u_types(controller_a), :engaged)
    command = delay ? "delay/y" : "sel/y"
    wires = Pair{String, String}[
        "ref_a/y" => "a/r", "ref_b/y" => "b/r", "plant/y" => "a/y", "plant/y" => "b/y",
        "a/u" => "sel/in1", "b/u" => "sel/in2", "sel/y" => "plant/u"]
    delay && push!(wires, "sel/y" => "delay/u")
    haskey(u_types(controller_a), :v) && append!(wires, [command => "a/v", command => "b/v"])
    holding && append!(wires, ["negate/y" => "b/engaged", "free/y" => "a/saturation", "free/y" => "b/saturation"])
    kids = (ref_a = Step(t_step = 0.5, after = 5.0), ref_b = Constant(2.0), a = controller_a, b = controller_b,
              sel = Switch{Float64}(), plant = plant)
    Group(merge(kids, holding ? (negate = Fn{Bool}(!), free = Constant(Int8(0))) : (;),
                delay ? (delay = UnitDelay(0.0),) : (;));
          input_wires = ("mode" => (holding ? ("sel/select", "a/engaged", "negate/u") : ("sel/select",)),),
          local_wires = Tuple(wires))
end

# The trackers' twin of `standby_siblings` with no delay: two holding and
# tracking trackers close the loop on `tracker_plant()` through a `Switch` on the
# root input `mode`, which selects `a` while true. Each reads `mode`, or its
# negation, as `engaged` on both channels, the constant zero code `free` as
# `saturation`, and the selected command as `v`, straight from the switch.
function tracker_siblings(controller)
    wires = ("ref_a/y" => "a/z_ref", "ref_b/y" => "b/z_ref",
             "plant/y" => "a/x", "plant/y" => "a/z", "plant/y" => "b/x", "plant/y" => "b/z",
             "a/u" => "sel/in1", "b/u" => "sel/in2", "sel/y" => "plant/u", "sel/y" => "a/v", "sel/y" => "b/v",
             "engaged_a/y" => "a/engaged", "engaged_b/y" => "b/engaged",
             "free/y" => "a/saturation", "free/y" => "b/saturation")
    Group((ref_a = Constant(SVector(1.0, 0.5)), ref_b = Constant(SVector(0.5, -0.25)), a = controller, b = controller,
           sel = Switch{SVector{2, Float64}}(), plant = tracker_plant(),
           engaged_a = Fn{Bool, SVector{2, Bool}}(mode -> SVector(mode, mode)),
           engaged_b = Fn{Bool, SVector{2, Bool}}(mode -> SVector(!mode, !mode)),
           free = Constant(SVector{2, Int8}(0, 0)));
          input_wires = ("mode" => ("sel/select", "engaged_a/u", "engaged_b/u"),), local_wires = wires)
end

# A library controller with its marks stripped, as it was declared before them:
# every declaration forwards to the wrapped controller, and `u_types` unwraps
# each `NoFeedthrough` entry. A user may write it, and the refusals return.
struct MarksStripped{C} <: AbstractComponent
    inner::C
end
stripped_entry(::Type{NoFeedthrough{P}}) where {P} = P
stripped_entry(P) = P
u_types(c::MarksStripped) = map(stripped_entry, u_types(c.inner))
y_types(c::MarksStripped) = y_types(c.inner)
y_feedthrough(c::MarksStripped, bundle) = y_feedthrough(c.inner, bundle)
x_init(c::MarksStripped{<:Union{PID, LQRTracker}}) = x_init(c.inner)
x_deriv(c::MarksStripped{<:Union{PID, LQRTracker}}, bundle) = x_deriv(c.inner, bundle)
s_init(c::MarksStripped{<:Union{DiscretePID, DiscreteLQRTracker}}) = s_init(c.inner)
s_update(c::MarksStripped{<:Union{DiscretePID, DiscreteLQRTracker}}, bundle) = s_update(c.inner, bundle)

# A controller's own `u` fed back into one face, by identity where the types
# agree and as a zero of the face's type otherwise, its other faces root inputs.
# The loop passes through that face alone.
function face_loop(controller, face)
    entries = map(stripped_entry, u_types(controller))
    face_type, output_type = entries[face], y_types(controller).u
    feedback = Fn{output_type, face_type}(face_type === output_type ? identity : (_ -> zero(face_type)))
    Group((; controller, feedback);
          local_wires = ("controller/u" => "feedback/u", "feedback/y" => "controller/$face"),
          input_wires = Tuple(String(name) => "controller/$name" for name in keys(entries) if name !== face))
end

# A discrete controller's own code fed back into its reference `face`, negated
# at the face's type, with `delay` through a `UnitDelay` first. Its other faces
# are root inputs.
function code_loop(controller, face; delay)
    code_type, face_type = y_types(controller).saturated, u_types(controller)[face]
    wires = delay ? ("controller/saturated" => "delay/u", "delay/y" => "feedback/u", "feedback/y" => "controller/$face") :
                    ("controller/saturated" => "feedback/u", "feedback/y" => "controller/$face")
    Group(merge((; controller, feedback = Fn{code_type, face_type}(code -> -face_type(code))),
                delay ? (delay = UnitDelay(zero(code_type)),) : (;));
          local_wires = wires,
          input_wires = Tuple(String(name) => "controller/$name" for name in keys(u_types(controller)) if name !== face))
end

# A discrete cascade: the outer PID's `u` is the inner PID's reference, the
# inner PID drives a discrete integrator plant that both measure, and with
# `hold` the inner code reaches the outer `saturation`, the outer's `engaged`
# at its default.
function discrete_pid_cascade(; hold)
    wires = Pair{String, String}[
        "reference/y" => "outer/r", "outer/u" => "inner/r", "inner/u" => "plant/u",
        "plant/y" => "outer/y", "plant/y" => "inner/y"]
    hold && push!(wires, "inner/saturated" => "outer/saturation")
    kids = (reference = Step(t_step = 0.5, after = 5.0), outer = DiscretePID(Kp = 0.5, Ki = 0.5, Tt = 1.0, saturation = hold ? AsPort() : 0),
              inner = DiscretePID(Kp = 2.0, Ki = 1.0, Tt = 1.0, u_min = -1.0, u_max = 1.0), plant = DiscreteIntegrator())
    Group(kids; local_wires = Tuple(wires))
end

# A holding discrete PID, engaged by a constant `true`, driving a discrete
# integrator plant through a discrete limited integrator, whose code it reads.
discrete_hold_loop(controller) = Group((
        reference = Step(t_step = 0.5, after = 5.0), controller = controller, engaged = Constant(true),
        actuator = DiscreteLimitedIntegrator(lower = -1.0, upper = 1.0), plant = DiscreteIntegrator());
      local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                     "controller/u" => "actuator/u", "actuator/out" => "plant/u",
                     "actuator/saturation" => "controller/saturation", "engaged/y" => "controller/engaged"))

# A loop run at `h = 1//100` and sampled every 0.1 up to `t_end`: `read(sim)`
# at each sample.
function loop_samples(read, model, t_end)
    sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
    init!(sim, set())
    [(step!(sim; steps = 10); read(sim)) for _ in 1:round(Int, 10 * t_end)]
end

# The time of the first sample from which a loop's samples, taken every 0.1
# from 0.1, stay within 0.05 of the reference 5.
settling_time(samples) = (findlast(sample -> abs(sample - 5.0) > 0.05, samples) + 1) / 10

# A sibling model run at `h = 1//100` with `b` in command for 200 steps: the
# selected command's move over the step after `mode` switches to `a`.
function switchover_bump(model)
    sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
    init!(sim, set(u = (mode = false,)))
    step!(sim; steps = 200)
    before = signal(sim, "sel")
    poke!(sim, "mode", true)
    step!(sim; steps = 1)
    abs(signal(sim, "sel") - before)
end

# A cascade run `n` steps at `h = 1//100` from the root inputs `inputs`: after
# each step, the inner PID's `u_raw` and `saturated`, and the stored `u_int` of
# the PID `outer`.
function cascade_samples(model, n; outer = "outer", inputs = (;))
    sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
    init!(sim, set(u = inputs))
    [(step!(sim; steps = 1);
      (u_raw = signal(sim, "inner", :u_raw), saturated = signal(sim, "inner", :saturated), u_int = state(sim, outer).u_int))
     for _ in 1:n]
end

# The tracker's plant, `D = 0` so `out` is stage 1: with `B = C = I`, `K_fbk = I`
# gives `K_fwd = -A + K_fbk` and the closed loop `A - K_fbk`, both exact.
tracker_plant() = StateSpace(A = [0 1; -2 -3], B = [1 0; 0 1], C = [1 0; 0 1])

# The tracker's gains, the trims apart from each other and from zero.
tracker_gains() = (K_fbk = [1.0 0; 0 1], K_fwd = [1.0 -1; 2 4], K_int = [0.5 0; 0 0.25], x_trim = [0.1, -0.2],
                   u_trim = [0.3, 0.4], z_trim = [0.5, 0.6], Tt = 1.0, u_min = -1.0, u_max = 1.0)

# `tracker_gains()` about the plant's origin, with no trims and no limits.
function tracker_loop_gains()
    (; K_fbk, K_fwd, K_int, Tt) = tracker_gains()
    (; K_fbk, K_fwd, K_int, Tt)
end

# The tracker closing the loop on `tracker_plant()`: `plant/out` is both `x`
# and `z`, and `u` plus a constant disturbance drives the plant. With
# `stepped`, a step to `(1, 0.5)` at 0.5 drives `z_ref`; without, `z_ref` is
# the root input.
function tracker_loop(controller; disturbance = SVector(0.0, 0.0), stepped = true)
    wires = Pair{String, String}[
        "plant/y" => "controller/x", "plant/y" => "controller/z", "controller/u" => "sum/in1",
        "disturbance/y" => "sum/in2", "sum/y" => "plant/u"]
    stepped && push!(wires, "reference/y" => "controller/z_ref")
    kids = (controller = controller, disturbance = Constant(disturbance),
              sum = SumJunction{SVector{2, Float64}, 2}(), plant = tracker_plant())
    Group(merge(kids, stepped ? (reference = Step(t_step = 0.5, before = SVector(0.0, 0.0), after = SVector(1.0, 0.5)),) : (;));
          input_wires = stepped ? () : ("z_ref" => "controller/z_ref",), local_wires = Tuple(wires))
end

# A loop's plant state at `t_end`, run at `h = 1//100`.
plant_state(model, t_end) = last(loop_samples(sim -> state(sim, "plant"), model, t_end))

# `tracker_loop` without the step, linearized about the origin at the states
# `state_taps` and the root input `z_ref`.
function tracker_linearization(controller, state_taps)
    sim = Simulation(tracker_loop(controller; stepped = false); h_max = 1//100)
    init!(sim, set(u = (z_ref = SVector(0.0, 0.0),)))
    linearize(sim, taps(x = state_taps, u = (z_ref1 = get_input("", "z_ref[1]"), z_ref2 = get_input("", "z_ref[2]"))))
end

# A tracker whose input `name`, `z_ref` or `v`, is a memoryless function of its
# own `u`: the identity for `z_ref`, a clamp for `v`, with `z_ref` then constant.
function tracker_cycle(controller, name)
    wires = Pair{String, String}[
        "plant/y" => "controller/x", "plant/y" => "controller/z", "controller/u" => "plant/u",
        "controller/u" => "feedback/in1", "feedback/y" => "controller/$name"]
    name === :v && push!(wires, "reference/y" => "controller/z_ref")
    Group((plant = tracker_plant(), controller = controller, reference = Constant(SVector(1.0, 0.5)),
           feedback = Junction{SVector{2, Float64}, SVector{2, Float64}, 1}(name === :v ? (u -> clamp.(u, -1.0, 1.0)) : identity));
          local_wires = Tuple(wires))
end

# A cascade of the C172's shape: holding and tracking siblings measure the
# plant's first state and, through a `Switch` on the root input `mode`, which
# selects `a` while true, command channel 1 of a discrete tracker; channel 2 is
# commanded to zero. With `delay` the selected command reaches both `v` through
# a `UnitDelay`; with `hold` the tracker's channel 1 code reaches both
# `saturation`, and without it the constant zero code `free` does.
function tracker_cascade(; delay = true, hold = true)
    command = delay ? "delay/y" : "sel/y"
    wires = Pair{String, String}[
        "ref_a/y" => "a/r", "ref_b/y" => "b/r", "plant/y" => "measurement/u",
        "measurement/out1" => "a/y", "measurement/out1" => "b/y", "a/u" => "sel/in1", "b/u" => "sel/in2",
        command => "a/v", command => "b/v", "negate/y" => "b/engaged",
        "sel/y" => "reference/in1", "level/y" => "reference/in2", "reference/y" => "inner/z_ref",
        "plant/y" => "inner/x", "plant/y" => "inner/z", "inner/u" => "plant/u"]
    delay && push!(wires, "sel/y" => "delay/u")
    append!(wires, hold ? ["inner/saturated" => "code/u", "code/out1" => "a/saturation", "code/out1" => "b/saturation"] :
                          ["free/y" => "a/saturation", "free/y" => "b/saturation"])
    outer = DiscretePID(Kp = 0.5, Ki = 0.2, Tt = 0.1, saturation = AsPort(), engaged = AsPort(), v = AsPort())
    kids = (ref_a = Step(t_step = 0.5, after = 1.5), ref_b = Constant(0.5), measurement = Unpack{Float64, 2}(),
              a = outer, b = outer, sel = Switch{Float64}(), negate = Fn{Bool}(!),
              level = Constant(0.0), reference = Pack{Float64, 2}(),
              inner = DiscreteLQRTracker(; tracker_gains()..., K_int = zeros(2, 2), u_max = SVector(0.6, Inf)),
              plant = tracker_plant())
    Group(merge(kids, delay ? (delay = UnitDelay(0.0),) : (;), hold ? (code = Unpack{Int8, 2}(),) : (free = Constant(Int8(0)),));
          input_wires = ("mode" => ("sel/select", "a/engaged", "negate/u"),), local_wires = Tuple(wires))
end

function library_controllers_allocations()
    @testset "the discrete controllers' phase bodies, at Float64 and at ServiceDual, allocate nothing (§9.8)" begin
        standby_pid = DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 0.1, saturation = AsPort(), engaged = AsPort(), v = AsPort())
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (pid_single_loop(DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0)),
                      vector_pid_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      vector_standby_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())),
                      discrete_pid_cascade(hold = true),
                      tracker_loop(DiscreteLQRTracker(; tracker_loop_gains()...))))...,
                 (standby_siblings(standby_pid, standby_pid, DiscreteIntegrator(); delay = true), (mode = false,)),
                 (tracker_cascade(), (mode = false,)))
            @test build(model; activations = (Float64, ServiceDual)) isa Build
            sim = Simulation(model; h_max = 1//10, Δt_base = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set(u = inputs))
        end
    end

    @testset "the loops' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (pid_single_loop(pid_controller()), vector_pid_loop(), vector_standby_loop(),
                      scheduled_pid_loop(),
                      pid_single_loop(pid_assembly(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0)),
                      pid_servo_loop(PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, v = AsPort())),
                      pid_cascade(PID(Kp = 0.5, Ki = 0.1, Tt = 2.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())),
                      tracker_loop(LQRTracker(; tracker_loop_gains()...)))
            sim = Simulation(model; h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end
end

function library_pid_law()
    @testset "the PID's ports are the parameters given as `AsPort()`, the integral law's marked `NoFeedthrough` (§13.7, §8.2, D-313, D-554)" begin
        @test u_types(PID(Kp = 1.0)) == (r = Float64, y = Float64)
        @test u_types(PID(Kp = 1.0, saturation = AsPort(), engaged = AsPort())) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool})
        @test u_types(PID(Kp = 1.0, Tt = 1.0, v = AsPort())) == (r = Float64, y = Float64, v = NoFeedthrough{Float64})
        @test u_types(PID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool},
               v = NoFeedthrough{Float64})
        @test u_types(PID(Kp = SVector(1.0, 2.0), saturation = AsPort(), engaged = AsPort())).engaged === NoFeedthrough{SVector{2, Bool}}
        @test u_types(PID(Kp = AsPort(), Ki = AsPort(), Tt = AsPort())) ==
              (r = Float64, y = Float64, Kp = Float64, Ki = NoFeedthrough{Float64}, Tt = NoFeedthrough{Float64})
        @test u_types(DiscreteLQRTracker(; merge(tracker_gains(), (K_int = AsPort(),))...)).K_int ===
              NoFeedthrough{SMatrix{2, 2, Float64, 4}}
        @test u_types(LQRTracker(; tracker_gains()...)).z === NoFeedthrough{SVector{2, Float64}}
        @test y_types(PID(Kp = 1.0)) == (u = Float64, u_raw = Float64)
        @test PID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()) isa PID{Float64}
        @test PID(Kp = 1.0, Tt = 1.0, v = AsPort()) isa PID{Float64}
        @test keys(u_types(PID(Kp = 1.0, saturation = AsPort()))) == (:r, :y, :saturation)
        @test keys(u_types(PID(Kp = 1.0, engaged = AsPort()))) == (:r, :y, :engaged)
        # `v` is followed at rate `1/Tt`, so a fixed infinite `Tt` is refused; the
        # conditions alone need no `Tt`.
        @test_throws ArgumentError PID(Kp = 1.0, v = AsPort())
        @test_throws ArgumentError PID(Kp = 1.0, v = 0.0)
        @test_throws ArgumentError PID(Kp = SVector(1.0, 2.0), Tt = SVector(1.0, Inf), v = AsPort())
        @test build(PID(Kp = 1.0, Tt = AsPort(), v = AsPort())) isa Build
        # `v` alone may be `nothing`.
        for component_type in (PID, DiscretePID), name in keys(PID(Kp = 1.0).fixed)
            name === :v && continue
            err = failure(() -> component_type(; merge((Kp = 1.0,), (; name => nothing))...))
            @test err isa ArgumentError && occursin("`$name`", err.msg)
        end
        @test build(PID(Kp = 1.0, saturation = AsPort(), engaged = AsPort())) isa Build
        @test u_types(PID(Kp = AsPort(), Ki = 0.5)) == (r = Float64, y = Float64, Kp = Float64)
        @test keys(u_types(PID(Kp = 1.0, Ki = AsPort(), u_min = AsPort(), Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()))) ==
              (:r, :y, :saturation, :engaged, :v, :Ki, :u_min)
        @test fieldnames(typeof(PID(Kp = AsPort()).fixed)) == (:saturation, :engaged, :v, :Ki, :Kd, :τd, :Tt, :u_min, :u_max, :b, :c)
        @test u_types(PID(Kp = AsPort(), Ki = SVector(1.0, 2.0))).Kp === SVector{2, Float64}
    end

    @testset "the PID's law gates the error on the code's sign, falls back to `u` on a free path, and not engaged follows `v` or freezes (§13.7, D-313, D-554)" begin
        # `u_raw = 2.5 + 0.3 - 0.8`, clamped to `u = 1`; `Ki e = 1.25`, and the
        # correction reads `1 - 2` against `u` or `0.7 - 2` against `v`. Not
        # engaged, the error is gated off whatever the code: `0.7 - 2` alone with
        # tracking, and `1 - 2` alone without, the freeze. The second pass
        # schedules `Kp` and `u_min`, their values moved into `u`.
        x = (u_int = 0.3, yf = 0.1)
        y = (u = 1.0, u_raw = 2.0)
        for (u, u_int_deriv) in
                (((r = 3.0, y = 0.5), 0.25),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true), -1.0),    # the gate holds
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true), 0.25),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true), 0.25),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = false), -1.0),    # the freeze
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false), -1.0),    # the flag before the code
                 ((r = 3.0, y = 0.5, v = 0.7), -0.05),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7), -1.3),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7), 0.25),    # the fallback
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = false, v = 0.7), -1.3),    # not engaged follows `v`
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = false, v = 0.7), -1.3),
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false, v = 0.7), -1.3),    # the flag before the code
                 ((r = 3.0, y = 0.5, saturation = Int8(1)), -1.0),    # one condition alone
                 ((r = 3.0, y = 0.5, engaged = false), -1.0),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), v = 0.7), -1.3),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), v = 0.7), 0.25),
                 ((r = 3.0, y = 0.5, engaged = false, v = 0.7), -1.3),
                 ((r = 3.0, y = 0.5, engaged = true, v = 0.7), 0.25)),
                (controller, scheduled_values) in
                ((pid_controller(; anti_windup_ports(u)...), (;)),
                 (PID(Kp = AsPort(), Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = AsPort(), u_max = 1.0;
                      anti_windup_ports(u)...), (Kp = 1.0, u_min = -1.0)))
            inputs = merge(u, scheduled_values)
            outputs = y_feedthrough(controller, (; x, u = inputs))
            @test outputs.u_raw ≈ 2.0 atol = 1e-12
            @test outputs.u == 1.0
            deriv = x_deriv(controller, (; x, u = inputs, y))
            @test deriv.u_int ≈ u_int_deriv atol = 1e-12
            @test deriv.yf == 4.0
        end
        # Every parameter scheduled reads its port: the second set and the
        # weights, above `u_max` and below `u_min`, in both tiers.
        weighted_gains = merge(last(pid_gain_sets()), (b = 0.5, c = 1.0))
        scheduled = NamedTuple{keys(weighted_gains)}(map(_ -> AsPort(), values(weighted_gains)))
        for component_type in (PID, DiscretePID), u in ((r = 3.0, y = 0.5), (r = -3.0, y = 0.5))
            @test pid_law(component_type(; scheduled...), x, merge(u, weighted_gains), y) ===
                  pid_law(component_type(; weighted_gains...), x, u, y)
        end
        # The weights: `w = 0.5 - 3`, `u_raw = (1.5 - 0.5) + 0.3 + 0.2 · 2.6 / 0.1`,
        # `ẏf = -2.6 / 0.1`, `u̇_int = 0.5 · 2.5 + (1 - 6.5)`; at `b = 1`, `c = 0` the
        # first row exactly.
        gains = first(pid_gain_sets())
        weighted = PID(; gains..., b = 0.5, c = 1.0)
        outputs = y_feedthrough(weighted, (; x, u = (r = 3.0, y = 0.5)))
        @test outputs.u_raw ≈ 6.5 atol = 1e-12
        @test outputs.u == 1.0
        deriv = x_deriv(weighted, (; x, u = (r = 3.0, y = 0.5), y = (u = 1.0, u_raw = 6.5)))
        @test deriv.yf ≈ -26.0 atol = 1e-12
        @test deriv.u_int ≈ -4.25 atol = 1e-12
        @test pid_law(PID(; gains..., b = 1.0, c = 0.0), x, (r = 3.0, y = 0.5), y) ===
              pid_law(pid_controller(), x, (r = 3.0, y = 0.5), y)
    end

    @testset "the gate blocks the code's side of the integral term under a gain of either sign, a zero gain included (§13.7, D-601)" begin
        # Inside the limits the correction is zero, so the motion is `Ki (r - y)` or nothing.
        # With `Ki = -0.5` an error of `2.5` lowers the integral term, which the code `1` lets through.
        x, y = (u_int = 0.3, yf = 0.1), (u = 0.2, u_raw = 0.2)
        rate(::PID, moved) = moved.u_int
        rate(::DiscretePID, moved) = (moved.u_int - x.u_int) / 0.01
        for (Ki, r, saturation, expected) in
                ((0.5, 3.0, 1, 0.0), (0.5, 3.0, -1, 1.25), (0.5, -2.0, 1, -1.25), (0.5, -2.0, -1, 0.0),
                 (-0.5, 3.0, 1, -1.25), (-0.5, 3.0, -1, 0.0), (-0.5, -2.0, 1, 0.0), (-0.5, -2.0, -1, 1.25),
                 (-0.5, 3.0, 0, -1.25), (0.0, 3.0, 1, 0.0), (0.0, 3.0, -1, 0.0)),
                component_type in (PID, DiscretePID)
            u, port = (; r, y = 0.5, saturation = Int8(saturation)), (; saturation = AsPort())
            fixed = component_type(; Kp = 1.0, Ki, Tt = 1.0, port...)
            @test rate(fixed, last(pid_law(fixed, x, u, y))) ≈ expected atol = 1e-12
            scheduled = component_type(; Kp = 1.0, Ki = AsPort(), Tt = 1.0, port...)
            @test rate(scheduled, last(pid_law(scheduled, x, merge(u, (; Ki)), y))) ≈ expected atol = 1e-12
        end
        # A gain of each sign under one code, over an array.
        for component_type in (PID, DiscretePID)
            controller = component_type(Kp = 1.0, Ki = SVector(0.5, -0.5), Tt = 1.0, saturation = 1)
            moved = last(pid_law(controller, map(v -> SVector(v, v), x), (r = SVector(3.0, 3.0), y = SVector(0.5, 0.5)),
                                 map(v -> SVector(v, v), y)))
            @test rate(controller, (u_int = moved.u_int[1],)) ≈ 0.0 atol = 1e-12
            @test rate(controller, (u_int = moved.u_int[2],)) ≈ -1.25 atol = 1e-12
        end
    end

    @testset "a condition or a `v` given as a value acts as a port fed that value, under `Dual` too (§13.7, §7.2, D-554)" begin
        conditions, x, y = (saturation = AsPort(), engaged = AsPort()), (u_int = 0.3, yf = 0.1), (u = 1.0, u_raw = 2.0)
        for component_type in (PID, DiscretePID), gains in pid_gain_sets(),
                saturation in Int8.((-1, 0, 1)), engaged in (false, true), v in (nothing, 0.7)
            follow, fed = v === nothing ? ((;), (;)) : ((v = AsPort(),), (; v))
            u = (r = 3.0, y = 0.5)
            expected = pid_law(component_type(; gains..., conditions..., follow...), x, merge(u, (; saturation, engaged), fed), y)
            @test pid_law(component_type(; gains..., conditions..., v), x, merge(u, (; saturation, engaged)), y) === expected
            @test pid_law(component_type(; gains..., saturation = AsPort(), engaged, follow...), x,
                          merge(u, (; saturation), fed), y) === expected
            @test pid_law(component_type(; gains..., saturation, engaged = AsPort(), follow...), x,
                          merge(u, (; engaged), fed), y) === expected
            # With neither a port and no `v`, the values alone set the case.
            v === nothing && @test pid_law(component_type(; gains..., saturation, engaged), x, u, y) === expected
        end
        # Not engaged on a `v` given as a value, `u̇_int = v - u_raw`.
        for engaged in (false, true)
            linearization = pid_linearization(pid_root_model(pid_controller(engaged = AsPort(), v = 0.7)), (; r = 0.0, y = 0.0, engaged))
            @test isapprox(linearization.A, engaged ? [0.0 0.0; 0.0 -10.0] : [-1.0 -2.0; 0.0 -10.0]; atol = 1e-12)
            @test isapprox(linearization.B, engaged ? [0.5 -0.5; 0.0 10.0] : [-1.0 3.0; 0.0 10.0]; atol = 1e-12)
        end
        vector_controller = PID(; map(SVector, pid_gain_sets()...)..., engaged = AsPort(), v = SVector(0.7, -0.3))
        @test build(pid_root_model(vector_controller); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "the PID's four spellings linearize by the law and walk under `Dual` (§13.7, §7.2, D-313)" begin
        # Inside the limits the own correction is zero and the gate passes the
        # error, so only the ungated tracking variant adds the pole `-1/Tt`.
        plain_matrices = (A = [0.0 0.0; 0.0 -10.0], B = [0.5 -0.5; 0.0 10.0], C = [1.0 2.0], D = [1.0 -3.0])
        tracking_matrices = (A = [-1.0 -2.0; 0.0 -10.0], B = [-0.5 2.5 1.0; 0.0 10.0 0.0],
                             C = [1.0 2.0], D = [1.0 -3.0 0.0])
        both_matrices = (A = plain_matrices.A, B = [0.5 -0.5 0.0; 0.0 10.0 0.0],
                         C = plain_matrices.C, D = [1.0 -3.0 0.0])
        for (inputs, expected) in
                (((r = 0.0, y = 0.0), plain_matrices),
                 ((r = 0.0, y = 0.0, saturation = Int8(0), engaged = true), plain_matrices),
                 ((r = 0.0, y = 0.0, v = 0.0), tracking_matrices),
                 ((r = 0.0, y = 0.0, saturation = Int8(0), engaged = true, v = 0.0), both_matrices))
            model = pid_root_model(pid_controller(; anti_windup_ports(inputs)...))
            @test build(model; activations = (Float64, ServiceDual)) isa Build
            sim = Simulation(model; h_max = 1//100)
            init!(sim, set(u = inputs))
            real_inputs = haskey(inputs, :v) ? (r = get_input("", :r), y = get_input("", :y), v = get_input("", :v)) :
                                     (r = get_input("", :r), y = get_input("", :y))
            linearization = linearize(sim, taps(x = (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf)),
                                                u = real_inputs, y = (u = get_output("", :u),)))
            @test isapprox(linearization.A, expected.A; atol = 1e-12)
            @test isapprox(linearization.B, expected.B; atol = 1e-12)
            @test isapprox(linearization.C, expected.C; atol = 1e-12)
            @test isapprox(linearization.D, expected.D; atol = 1e-12)
        end
        # The weights touch `B[2, 1] = -c / τd` and `D[1, 1] = Kp b + Kd c / τd`.
        linearization = pid_linearization(pid_root_model(PID(; first(pid_gain_sets())..., b = 0.5, c = 1.0)),
                                          (r = 0.0, y = 0.0))
        @test isapprox(linearization.A, [0.0 0.0; 0.0 -10.0]; atol = 1e-12)
        @test isapprox(linearization.B, [0.5 -0.5; -10.0 10.0]; atol = 1e-12)
        @test isapprox(linearization.C, [1.0 2.0]; atol = 1e-12)
        @test isapprox(linearization.D, [2.5 -3.0]; atol = 1e-12)
    end

    @testset "a tracking input wired from a clamp of the PID's own output builds, `v` being `NoFeedthrough` (§5.4, §8.2)" begin
        @test build(pid_clamp_loop(); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "a scheduled parameter is a port: it carries partials, freezes through `Freeze`, and closes a cycle from the own output (§13.7, §5.4, §14.10)" begin
        # At `r = 1`, `y = 0.25`, `Kp = 1`, `u_raw = 0.75 - 0.2 · 0.25 / 0.1` is
        # inside the limits, so `∂u/∂Kp = b r - y` and the correction is zero.
        controller = PID(; first(pid_gain_sets())..., Kp = AsPort())
        operating_point = (r = 1.0, y = 0.25, Kp = 1.0)
        @test build(scheduled_pid_root(controller); activations = (Float64, ServiceDual)) isa Build
        linearization = pid_linearization(scheduled_pid_root(controller), operating_point)
        @test linearization.D[1, 3] ≈ 0.75 atol = 1e-12
        @test all(iszero, linearization.B[:, 3])
        frozen_linearization = pid_linearization(scheduled_pid_root(controller; frozen = true), operating_point)
        @test frozen_linearization.D[1, 3] == 0
        # A port computed from the own output closes a cycle through `Kp`, which
        # `y_feedthrough` reads, and none through `Ki`, which only `x_deriv` reads
        # and the PID marks `NoFeedthrough`.
        err = failure(() -> build(scheduled_pid_cycle()))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        @test d.wires == [("controller", :u) => ("gain", :u), ("gain", :y) => ("controller", :Kp)]
        @test build(scheduled_pid_cycle(:Ki); activations = (Float64, ServiceDual)) isa Build
        samples = loop_samples(sim -> signal(sim, "", :y), scheduled_pid_loop(), 20)
        plain_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(pid_controller()), 20)
        @test maximum(abs.(samples .- plain_samples)) <= 1e-12
    end

    @testset "the vector PID is two scalar PIDs side by side, in both tiers (§13.7, D-313)" begin
        # Channel 1 is the law testsets' row; channel 2 reads the second gain set,
        # its own state and outputs, `r = 1`, `y = 2`, the same code and flag and
        # `v = -0.3`, so its gate passes where channel 1's holds and holds where it
        # passes.
        first_gains, second_gains = pid_gain_sets()
        stacked_gains = map(SVector, first_gains, second_gains)
        x1, x2 = (u_int = 0.3, yf = 0.1), (u_int = -0.1, yf = 1.2)
        y1, y2 = (u = 1.0, u_raw = 2.0), (u = -0.5, u_raw = -0.9)
        x, y = map(SVector, x1, x2), map(SVector, y1, y2)
        for u1 in
                (((r = 3.0, y = 0.5)),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true)),
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true)),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true)),
                 ((r = 3.0, y = 0.5, v = 0.7)),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7)),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7)))
            u2 = merge(u1, (r = 1.0, y = 2.0), haskey(u1, :v) ? (v = -0.3,) : (;))
            u, ports = map(SVector, u1, u2), anti_windup_ports(u1)
            for component_type in (PID, DiscretePID)
                first_law = pid_law(component_type(; first_gains..., ports...), x1, u1, y1)
                second_law = pid_law(component_type(; second_gains..., ports...), x2, u2, y2)
                vector_law = pid_law(component_type(; stacked_gains..., ports...), x, u, y)
                for (first_part, second_part, vector_part) in zip(first_law, second_law, vector_law),
                        name in keys(vector_part)
                    @test vector_part[name] isa SVector{2, typeof(first_part[name])}
                    @test vector_part[name][1] ≈ first_part[name] atol = 1e-12
                    @test vector_part[name][2] ≈ second_part[name] atol = 1e-12
                end
            end
        end
        @test build(vector_pid_loop(); activations = (Float64, ServiceDual)) isa Build
        samples = loop_samples(sim -> signal(sim, "", :y), vector_pid_loop(), 20)
        first_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(pid_controller()), 20)
        second_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(PID(; second_gains...); level = 3.0), 20)
        @test maximum(abs.(getindex.(samples, 1) .- first_samples)) <= 1e-12
        @test maximum(abs.(getindex.(samples, 2) .- second_samples)) <= 1e-12
    end
end

function library_pid_loops()
    @testset "the PID's correction against its own limits stops a single loop's windup (§13.7, D-313)" begin
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, u_min = -1.0, u_max = 1.0)
        @test build(pid_single_loop(PID(; gains..., Tt = 1.0)); activations = (Float64, ServiceDual)) isa Build
        uncorrected, corrected =
            (loop_samples(sim -> (y = signal(sim, "", :y), u_int = state(sim, "controller").u_int),
                          pid_single_loop(PID(; gains..., Tt = Tt)), 40) for Tt in (Inf, 1.0))
        @test maximum(sample.y for sample in uncorrected) > 8.0    # 8.18
        @test maximum(sample.y for sample in corrected) < 5.5      # 5.33
        @test uncorrected[end].y ≈ 5.0 atol = 1e-4
        @test corrected[end].y ≈ 5.0 atol = 1e-4
        # The windup itself: the integral term peaks at 6.25 uncorrected, 0.67 corrected.
        @test maximum(abs(sample.u_int) for sample in corrected) < maximum(abs(sample.u_int) for sample in uncorrected)
    end

    @testset "the PID assembled from library components runs and linearizes as the primitive (§13.7, §5.4, §8.5)" begin
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0)
        @test build(pid_single_loop(pid_assembly(; gains...)); activations = (Float64, ServiceDual)) isa Build
        # One law in another association order. The assembly's integral term is
        # its child `int`, and its `u` a face. At `Tt = 2.0` the division by `Tt`
        # changes the correction.
        for Tt in (1.0, 2.0)
            primitive_samples = loop_samples(sim -> (y = signal(sim, "", :y), u = signal(sim, "controller", :u),
                                                 u_int = state(sim, "controller").u_int),
                                         pid_single_loop(PID(; gains..., Tt = Tt)), 40)
            assembly_samples = loop_samples(sim -> (y = signal(sim, "", :y), u = signal(sim, "controller", :u),
                                                    u_int = state(sim, "controller/int")),
                                            pid_single_loop(pid_assembly(; gains..., Tt = Tt)), 40)
            for name in (:y, :u, :u_int)
                @test maximum(abs(getfield(primitive_sample, name) - getfield(assembly_sample, name))
                              for (primitive_sample, assembly_sample) in zip(primitive_samples, assembly_samples)) ≤ 1e-9
            end
        end
        # Each as the root, its ports as root inputs, at a free operating point.
        plain_matrices = (A = [0.0 0.0; 0.0 -10.0], B = [0.5 -0.5; 0.0 10.0], C = [1.0 2.0], D = [1.0 -3.0])
        for (model, state_taps) in
                ((pid_root_model(pid_controller()), (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf))),
                 (pid_assembly(; gains...), (u_int = get_state("int"), yf = get_state("lag"))))
            @test build(model; activations = (Float64, ServiceDual)) isa Build
            sim = Simulation(model; h_max = 1//100)
            init!(sim, set(u = (r = 0.0, y = 0.0)))
            linearization = linearize(sim, taps(x = state_taps, u = (r = get_input("", :r), y = get_input("", :y)),
                                                y = (u = get_output("", :u),)))
            @test isapprox(linearization.A, plain_matrices.A; atol = 1e-12)
            @test isapprox(linearization.B, plain_matrices.B; atol = 1e-12)
            @test isapprox(linearization.C, plain_matrices.C; atol = 1e-12)
            @test isapprox(linearization.D, plain_matrices.D; atol = 1e-12)
        end
    end

    @testset "the tracking PID follows a stateful servo, whose `v` from state closes no cycle (§13.7, §5.4, D-313)" begin
        # The positive half of the cycle refusal above.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
        @test build(pid_servo_loop(PID(; gains..., v = AsPort(), Tt = 1.0)); activations = (Float64, ServiceDual)) isa Build
        untracked, tracked = (loop_samples(sim -> signal(sim, "", :y), pid_servo_loop(controller), 40)
                              for controller in (PID(; gains...), PID(; gains..., v = AsPort(), Tt = 1.0)))
        @test maximum(untracked) > 8.5    # 8.71
        @test maximum(tracked) < 6.5      # 5.96
        @test untracked[end] ≈ 5.0 atol = 1e-2
        @test tracked[end] ≈ 5.0 atol = 1e-2
    end

    @testset "in a cascade, ungated tracking couples the loops and the hold's gate removes the coupling (§13.7, D-313)" begin
        # pid_anti_windup.md, section 3: a shorter `Tt` slaves an ungated
        # integrator to the inner loop's transients, and costs a gated one nothing.
        gains = (Kp = 0.5, Ki = 0.1)
        conditions = (saturation = AsPort(), engaged = AsPort())
        @test build(pid_cascade(PID(; gains..., Tt = 2.0, conditions..., v = AsPort()));
                    activations = (Float64, ServiceDual)) isa Build
        plain, held, tracking_long, tracking_short, gated_long, gated_short =
            (loop_samples(sim -> signal(sim, "", :y),
                          pid_cascade(PID(; gains..., ports...)), 60)
             for ports in ((;), conditions, (v = AsPort(), Tt = 2.0), (v = AsPort(), Tt = 0.5),
                           (; conditions..., v = AsPort(), Tt = 2.0), (; conditions..., v = AsPort(), Tt = 0.5)))
        @test maximum(plain) - maximum(held) > 2.0                              # 8.33 against 6.10
        @test maximum(gated_long) < maximum(held) && maximum(gated_short) < maximum(held)
        @test maximum(tracking_short) - maximum(tracking_long) > 1.0            # 7.27 against 6.13
        @test maximum(gated_short) < maximum(gated_long)                        # 5.09 against 5.20
        for outputs in (plain, held, tracking_long, tracking_short, gated_long, gated_short)
            @test outputs[end] ≈ 5.0 atol = 3e-2
        end
    end
end

function library_discrete_pid()
    @testset "the discrete PID's law is the continuous one over `s`, with the backward filter and the exact correction step (§13.7, D-313)" begin
        # The continuous law's rows at `Δt = 0.01`: `u_raw = 2.5 + 0.3 - 0.2 · 0.4 / 0.11`,
        # clamped to `u = 1`; `Δt Ki e = 0.0125`, and the correction reads
        # `β (1 - 2)` against `u` or `β (0.7 - 2)` against `v`, `β = 1 - e^{-0.01}`.
        # Not engaged reads `β (0.7 - 2)` alone with tracking and `β (1 - 2)`
        # alone without, as the continuous rows do. `u_raw` is above `u_max`, so
        # the code is `1`, and the update returns the two store fields alone.
        # The second pass schedules `Ki` and `Tt`, their values moved into `u`.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0)
        s = (u_int = 0.3, yf = 0.1)
        y = (u = 1.0, u_raw = 2.0)
        Δt = 0.01
        for (u, u_int_next) in
                (((r = 3.0, y = 0.5), 0.30254983374916805),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true), 0.29004983374916804),    # the gate holds
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true), 0.30254983374916805),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true), 0.30254983374916805),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = false), 0.29004983374916804),    # the freeze
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false), 0.29004983374916804),    # the flag before the code
                 ((r = 3.0, y = 0.5, v = 0.7), 0.2995647838739185),
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7), 0.2870647838739185),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7), 0.30254983374916805),    # the fallback
                 ((r = 3.0, y = 0.5, saturation = Int8(0), engaged = false, v = 0.7),
                  0.2870647838739185),    # not engaged follows `v`
                 ((r = 3.0, y = 0.5, saturation = Int8(1), engaged = false, v = 0.7), 0.2870647838739185),
                 ((r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false, v = 0.7),
                  0.2870647838739185),    # the flag before the code
                 ((r = 3.0, y = 0.5, saturation = Int8(1)), 0.29004983374916804),    # one condition alone
                 ((r = 3.0, y = 0.5, engaged = false), 0.29004983374916804),
                 ((r = 3.0, y = 0.5, saturation = Int8(0), v = 0.7), 0.30254983374916805),
                 ((r = 3.0, y = 0.5, engaged = false, v = 0.7), 0.2870647838739185),
                 ((r = 3.0, y = 0.5, engaged = true, v = 0.7), 0.30254983374916805)),
                (controller, scheduled_values) in
                ((DiscretePID(; gains..., anti_windup_ports(u)...), (;)),
                 (DiscretePID(; gains..., Ki = AsPort(), Tt = AsPort(), anti_windup_ports(u)...), (Ki = 0.5, Tt = 1.0)))
            inputs = merge(u, scheduled_values)
            outputs = y_feedthrough(controller, (; s, u = inputs, Δt))
            @test outputs.u_raw ≈ 2.0727272727272723 atol = 1e-12
            @test outputs.u == 1.0
            @test outputs.saturated === Int8(1)
            updated = s_update(controller, (; s, u = inputs, y, Δt))
            @test updated.u_int ≈ u_int_next atol = 1e-12
            @test updated.yf ≈ 0.13636363636363635 atol = 1e-12
            @test keys(updated) == (:u_int, :yf)
        end
        # Inside the limits the code is `0`, `u_raw = 0.1 + 0.3 - 0.2 · 0.4 / 0.11`, and
        # below `u_min` it is `-1`, `u_raw = -3.5 + 0.3 - 0.2 · 0.4 / 0.11`.
        @test y_feedthrough(DiscretePID(; gains...), (; s, u = (r = 0.6, y = 0.5), Δt)).saturated === Int8(0)
        @test y_feedthrough(DiscretePID(; gains...), (; s, u = (r = -3.0, y = 0.5), Δt)).saturated === Int8(-1)
        # The weights: `deriv = -2.6 / 0.11`, `u_raw = 1.3 + 0.2 · 2.6 / 0.11`,
        # `yf⁺ = 0.1 - 0.026 / 0.11` and `u_int⁺ = 0.3 + 0.0125 + β (1 - u_raw)`.
        weighted = DiscretePID(; gains..., b = 0.5, c = 1.0)
        outputs = y_feedthrough(weighted, (; s, u = (r = 3.0, y = 0.5), Δt))
        @test outputs.u_raw ≈ 6.027272727272727 atol = 1e-12
        @test outputs.u == 1.0
        updated = s_update(weighted, (; s, u = (r = 3.0, y = 0.5), y = (u = 1.0, u_raw = 6.027272727272727), Δt))
        @test updated.u_int ≈ 0.262477800575363 atol = 1e-12
        @test updated.yf ≈ -0.13636363636363638 atol = 1e-12
        # The correction's step alone, `-β` from `u_int = 0` with `Ki = 0`: exactly
        # zero at `Tt = Inf` and exactly one at `Tt = 0`.
        for (Tt, β) in ((1.0, 0.009950166250831947), (Inf, 0.0), (0.0, 1.0))
            updated = s_update(DiscretePID(Kp = 1.0, Tt = Tt),
                               (; s = (u_int = 0.0, yf = 0.0), u = (r = 0.0, y = 0.0), y, Δt))
            @test -updated.u_int == β
        end
        # At `τd = 0` the D term is the backward difference, `0.1 / Δt`.
        @test y_feedthrough(DiscretePID(Kp = 1.0, Kd = 0.2, τd = 0.0),
                       (; s = (u_int = 0.0, yf = 0.4), u = (r = 0.0, y = 0.5), Δt)).u_raw == -2.5
        @test u_types(DiscretePID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool}, v = NoFeedthrough{Float64})
        @test y_types(DiscretePID(Kp = 1.0)) == (u = Float64, u_raw = Float64, saturated = Int8)
        @test s_init(DiscretePID(Kp = 1.0)) === (u_int = 0.0, yf = 0.0)
        @test PID(Kp = 1.0) isa Redstone.Library.AbstractPID{Float64}
        @test DiscretePID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()) isa Redstone.Library.AbstractPID{Float64}
        @test DiscretePID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()) isa Redstone.Library.AbstractAntiWindupController
        @test Redstone.has_stage(y_feedthrough, DiscretePID(Kp = 1.0))
        @test !Redstone.has_stage(y_state, DiscretePID(Kp = 1.0))
    end

    @testset "the discrete PID's loops match the continuous PID's, and `Tt = 0` and `τd = 0` are legal (§13.7, D-313)" begin
        # Peak and settling time beside the continuous PID's at the same gains
        # and limits: 5.327 at 11.3 on the single loop, 5.931 at 23.6 on the servo,
        # 5.202 at 26.9 on the cascade.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, u_min = -1.0, u_max = 1.0)
        @test build(pid_single_loop(DiscretePID(; gains..., Tt = 1.0)); activations = (Float64, ServiceDual)) isa Build
        for (model, t_end, peak, settled) in
                ((pid_single_loop(DiscretePID(; gains..., Tt = 1.0)), 40, 5.329, 11.3),
                 (pid_single_loop(DiscretePID(; gains..., Tt = Inf)), 40, 8.194, 18.7),
                 (pid_single_loop(DiscretePID(; gains..., Tt = 0.0)), 40, 5.229, 11.4),
                 (pid_single_loop(DiscretePID(; gains..., τd = 0.0, Tt = 1.0)), 40, 5.331, 11.2),
                 (pid_single_loop(DiscretePID(; gains..., Tt = 1.0); plant = DiscreteIntegrator()), 40, 5.329, 11.3),
                 (pid_servo_loop(DiscretePID(; gains..., Tt = 1.0, v = AsPort())), 40, 5.935, 23.6),
                 (pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())), 60, 5.202, 27.0))
            samples = loop_samples(sim -> signal(sim, "", :y), model, t_end)
            @test maximum(samples) ≈ peak atol = 0.005
            @test settling_time(samples) == settled
        end
        @test build(pid_single_loop(DiscretePID(; gains..., Tt = 1.0); plant = DiscreteIntegrator())) isa Build
        @test build(pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, saturation = AsPort(), engaged = AsPort(), v = AsPort())); activations = (Float64, ServiceDual)) isa Build
        # The hold wired from a discrete limited integrator's stage-1 code.
        @test build(discrete_hold_loop(DiscretePID(; gains..., Tt = 1.0, saturation = AsPort(), engaged = AsPort()))) isa Build
    end

    @testset "a tracking input wired from a clamp of the discrete PID's own output builds, `v` being `NoFeedthrough` (§5.4, §8.2)" begin
        @test build(pid_clamp_loop(DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, v = AsPort()));
                    activations = (Float64, ServiceDual)) isa Build
    end

    @testset "a tracking controller not engaged follows the selected command and engages without a bump, and the switch with no delay builds, `v` and `engaged` being `NoFeedthrough` (§13.7, §5.4, §8.2, §13.8, D-554)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # which adds no edge on either tier.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
        discrete_pair = DiscretePID(; gains..., Tt = 0.1, saturation = AsPort(), engaged = AsPort(), v = AsPort())
        continuous_pair = PID(; gains..., Tt = 0.1, saturation = AsPort(), engaged = AsPort(), v = AsPort())
        # With the marks stripped the edges return, and with them the refusal.
        for (pair, plant) in ((discrete_pair, DiscreteIntegrator()), (continuous_pair, Integrator()))
            @test build(standby_siblings(pair, pair, plant; delay = false); activations = (Float64, ServiceDual)) isa Build
            stripped = MarksStripped(pair)
            d = only(diagnostics(failure(() -> build(standby_siblings(stripped, stripped, plant; delay = false)))))
            @test d isa AlgebraicCycle
            @test d.wires == [("a", :u) => ("sel", :in1), ("sel", :y) => ("a", :v), ("sel", :y) => ("b", :v), ("b", :u) => ("sel", :in2)]
            @test build(standby_siblings(stripped, stripped, plant; delay = true)) isa Build
        end
        @test build(standby_siblings(continuous_pair, continuous_pair, Integrator(); delay = true)) isa Build
        model = standby_siblings(discrete_pair, discrete_pair, DiscreteIntegrator(); delay = true)
        @test build(model; activations = (Float64, ServiceDual)) isa Build
        plain = DiscretePID(; gains..., Tt = 0.1)
        @test switchover_bump(model) < 0.01                                                                # 0.0042
        @test switchover_bump(standby_siblings(plain, plain, DiscreteIntegrator(); delay = true)) > 4.0    # 4.76
    end

    @testset "a hold without tracking freezes its integrator while not engaged and back-calculates against its own clamp (§13.7, D-554)" begin
        # The discrete pair of the testset above without tracking, `v` unwired: with
        # `b` in command, `a`'s clamp is free, so its `u_int` holds, and at the
        # switchover its output carries none of the selected command. With limits
        # of its own, `a`'s `u_int` moves on exactly the steps its `u_raw` passes
        # `u_max`, 50 to 86, and holds before and after.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 0.1)
        frozen_pair = DiscretePID(; gains..., saturation = AsPort(), engaged = AsPort())
        model = standby_siblings(frozen_pair, frozen_pair, DiscreteIntegrator(); delay = false)
        @test build(model; activations = (Float64, ServiceDual)) isa Build
        sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (mode = false,)))
        u_int0 = state(sim, "a").u_int
        u_ints = [(step!(sim; steps = 1); state(sim, "a").u_int) for _ in 1:200]
        @test all(u_int -> u_int === u_int0, u_ints)
        tracking_pair = DiscretePID(; gains..., saturation = AsPort(), engaged = AsPort(), v = AsPort())
        @test switchover_bump(model) -
              switchover_bump(standby_siblings(tracking_pair, tracking_pair, DiscreteIntegrator(); delay = true)) ≈
              2.259898927223488 atol = 1e-9    # 2.264 against 0.0042
        limited_pair = DiscretePID(; gains..., u_min = -1.0, u_max = 1.0, saturation = AsPort(), engaged = AsPort())
        limited_sim = Simulation(standby_siblings(limited_pair, limited_pair, DiscreteIntegrator(); delay = false);
                                 h_max = 1//100, Δt_base = 1//100)
        init!(limited_sim, set(u = (mode = false,)))
        limited_samples = [(step!(limited_sim; steps = 1);
                           (u_raw = signal(limited_sim, "a", :u_raw), u_int = state(limited_sim, "a").u_int)) for _ in 1:200]
        moved = [limited_samples[k].u_int !== (k == 1 ? 0.0 : limited_samples[k - 1].u_int) for k in 1:200]
        @test findall(moved) == findall(sample -> sample.u_raw > 1.0, limited_samples) == 50:86
        @test limited_samples[end].u_int ≈ -2.9858991837419993 atol = 1e-9
    end

    @testset "the discrete PID's code reaches an outer controller's update at the tick of the saturation and stops its integrator (§13.7, §7.3, D-515)" begin
        # The inner PID publishes the code at the tick `u_raw` first passes
        # `u_max`, and the outer update of that tick reads it. Up to the tick
        # before, the two runs are one.
        @test build(discrete_pid_cascade(hold = true); activations = (Float64, ServiceDual)) isa Build
        free, held = (cascade_samples(discrete_pid_cascade(; hold), 3000) for hold in (false, true))
        first_saturated = findfirst(sample -> sample.u_raw > 1, free)
        @test free[first_saturated - 1].saturated === Int8(0)
        @test free[first_saturated].saturated === Int8(1)
        @test held[first_saturated - 1].u_int === free[first_saturated - 1].u_int
        stretch = findall(sample -> sample.saturated == 1, free)
        @test first(stretch) == first_saturated
        @test all(k -> held[k].u_int < free[k].u_int, stretch)
        @test maximum(sample -> sample.u_int, free) - maximum(sample -> sample.u_int, held) ≈ 1.263572812631148 atol = 1e-9    # 6.26 against 5.00
    end
end

function library_tracker()
    @testset "the tracker's ports and parameters follow its sizes, and any parameter given as `AsPort()` is a port (§13.7, D-383, D-554)" begin
        signals = (x = SVector{2, Float64}, z = NoFeedthrough{SVector{2, Float64}}, z_ref = SVector{2, Float64})
        @test u_types(LQRTracker(; tracker_gains()...)) == signals
        @test u_types(LQRTracker(; tracker_gains()..., saturation = AsPort(), engaged = AsPort(), v = AsPort())) ==
              merge(signals, (saturation = NoFeedthrough{SVector{2, Int8}}, engaged = NoFeedthrough{SVector{2, Bool}}, v = NoFeedthrough{SVector{2, Float64}}))
        @test u_types(DiscreteLQRTracker(; tracker_gains()..., saturation = AsPort(), engaged = AsPort())) ==
              merge(signals, (saturation = NoFeedthrough{SVector{2, Int8}}, engaged = NoFeedthrough{SVector{2, Bool}}))
        @test y_types(LQRTracker(; tracker_gains()...)) == (u = SVector{2, Float64}, u_raw = SVector{2, Float64})
        @test y_types(DiscreteLQRTracker(; tracker_gains()...)) ==
              (u = SVector{2, Float64}, u_raw = SVector{2, Float64}, saturated = SVector{2, Int8})
        @test LQRTracker(; tracker_gains()...) isa LQRTracker{2, 2, 2}
        @test DiscreteLQRTracker(; tracker_gains()..., saturation = AsPort(), engaged = AsPort()) isa
              Redstone.Library.AbstractLQRTracker{2, 2, 2}
        @test LQRTracker(; tracker_gains()..., saturation = AsPort(), engaged = AsPort(), v = AsPort()) isa Redstone.Library.AbstractAntiWindupController
        @test u_types(LQRTracker(; tracker_gains()..., K_fbk = AsPort())).K_fbk === SMatrix{2, 2, Float64, 4}
        @test keys(u_types(LQRTracker(; tracker_gains()..., K_int = AsPort(), u_min = AsPort(),
                                      saturation = AsPort(), engaged = AsPort(), v = AsPort()))) ==
              (:x, :z, :z_ref, :saturation, :engaged, :v, :K_int, :u_min)
        # No value carries a size, so the refusal names the explicit spelling,
        # which takes them.
        err = failure(() -> LQRTracker(K_fbk = AsPort(), K_fwd = AsPort(), K_int = AsPort()))
        @test err isa ArgumentError && occursin("`LQRTracker{NX, NU, NZ}(; …)`", err.msg)
        err = failure(() -> DiscreteLQRTracker(K_fbk = AsPort(), K_fwd = AsPort(), K_int = AsPort()))
        @test err isa ArgumentError && occursin("`DiscreteLQRTracker{NX, NU, NZ}(; …)`", err.msg)
        explicit = LQRTracker{3, 2, 2}(K_fbk = AsPort(), K_fwd = AsPort())
        @test u_types(explicit).x === SVector{3, Float64}
        @test u_types(explicit).K_fbk === SMatrix{2, 3, Float64, 6}
        @test build(explicit) isa Build
        # The sizes are read off `K_fbk` first, so the misfit is `K_fwd`.
        err = failure(() -> LQRTracker(K_fbk = [1.0 0; 0 1], K_fwd = ones(3, 2)))
        @test err isa ArgumentError && occursin("`K_fwd` is 3×2", err.msg)
        # `K_fbk` is read before the trims, so a misfit trim is the misfit.
        err = failure(() -> LQRTracker(; tracker_gains()..., x_trim = [0.1, -0.2, 0.3]))
        @test err isa ArgumentError && occursin("`x_trim` is 3 where 2", err.msg)
        err = failure(() -> LQRTracker(; tracker_gains()..., z_trim = [0.5, 0.6, 0.7]))
        @test err isa ArgumentError && occursin("`z_trim` is 3 where 2", err.msg)
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., u_max = [1.0, 2.0, 3.0])
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = Inf, v = AsPort())
        @test_throws ArgumentError DiscreteLQRTracker(; tracker_gains()..., Tt = SVector(1.0, Inf), v = AsPort())
        @test build(LQRTracker(; tracker_gains()..., Tt = AsPort(), v = AsPort())) isa Build
        @test fieldnames(typeof(LQRTracker(; tracker_gains()..., K_int = AsPort()).fixed)) ==
              (:saturation, :engaged, :v, :K_fbk, :K_fwd, :x_trim, :u_trim, :z_trim, :Tt, :u_min, :u_max)
        @test LQRTracker(; tracker_gains()..., Tt = SVector(1.0, 2.0)).fixed.Tt === SVector(1.0, 2.0)
        @test LQRTracker(; tracker_gains()...).fixed.u_max === SVector(1.0, 1.0)
        @test LQRTracker(K_fbk = [1.0 0; 0 1], K_fwd = [1.0 -1; 2 4]).fixed.K_int === zero(SMatrix{2, 2, Float64, 4})
    end

    @testset "the tracker's law is the feedforward, the feedback and the gated integral, on both tiers (§13.7, D-383, D-554)" begin
        # `u_raw = u_trim + K_fwd (0.4, -0.4) - (0.2, 0.3) + u_int = (0.95, -0.75)`, clamped
        # to `u = (0.95, -0.7)`; the integrator input `K_int (0.5, -0.5)` is
        # `(0.25, -0.125)`, and the correction reads `(0, 0.05) / Tt` against `u` or
        # `(-0.75, 0.45) / Tt` against `v`. `Tt = 2` and `u_min = -0.7` keep every
        # term apart. The code `(1, 0)` gates channel 1, whose input is positive,
        # `(0, -1)` channel 2, and `(-1, 0)` neither. Not engaged, both inputs are
        # zero: the correction alone, against `v` with tracking and against `u`
        # without, the freeze. The code is `(0, -1)`.
        # The second pass schedules `K_int` and `u_min`, their values moved into `u`.
        gains = merge(tracker_gains(), (Tt = 2.0, u_min = -0.7))
        signals = (x = SVector(0.3, 0.1), z = SVector(0.4, 0.7), z_ref = SVector(0.9, 0.2))
        v = SVector(0.2, -0.3)
        x = SVector(0.05, -0.05)
        s = SVector(0.05, -0.05)
        Δt = 0.01
        engaged, not_engaged = SVector(true, true), SVector(false, false)
        for (axis_inputs, u_int_deriv, u_int_next) in
                (((;), SVector(0.25, -0.1), SVector(0.0525, -0.05100062395963412)),
                 ((saturation = SVector{2, Int8}(1, 0), engaged), SVector(0.0, -0.1),
                  SVector(0.05, -0.05100062395963412)),    # the gate holds channel 1
                 ((saturation = SVector{2, Int8}(-1, 0), engaged), SVector(0.25, -0.1),
                  SVector(0.0525, -0.05100062395963412)),
                 ((saturation = SVector{2, Int8}(0, -1), engaged), SVector(0.25, 0.025),
                  SVector(0.0525, -0.049750623959634116)),    # and channel 2
                 ((saturation = SVector{2, Int8}(0, 0), engaged = not_engaged), SVector(0.0, 0.025),
                  SVector(0.05, -0.049750623959634116)),    # the freeze
                 ((; v), SVector(-0.125, 0.1), SVector(0.04875935939451174, -0.049005615636707044)),
                 ((saturation = SVector{2, Int8}(1, 0), engaged, v), SVector(-0.375, -0.1),
                  SVector(0.046259359394511736, -0.05100062395963412)),    # the fallback in channel 2
                 ((saturation = SVector{2, Int8}(0, 0), engaged, v), SVector(0.25, -0.1),
                  SVector(0.0525, -0.05100062395963412)),
                 ((saturation = SVector{2, Int8}(0, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),    # not engaged follows `v`
                 ((saturation = SVector{2, Int8}(1, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),
                 ((saturation = SVector{2, Int8}(-1, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),    # the flag before the code
                 ((saturation = SVector{2, Int8}(0, 0), engaged = SVector(true, false), v), SVector(0.25, 0.225),
                  SVector(0.0525, -0.04775561563670704)),    # a flag per channel
                 ((engaged = SVector(true, false), v), SVector(0.25, 0.225), SVector(0.0525, -0.04775561563670704)),    # and alone
                 ((saturation = SVector{2, Int8}(1, 0),), SVector(0.0, -0.1), SVector(0.05, -0.05100062395963412))),
                (scheduled, scheduled_values) in
                (((;), (;)),
                 ((K_int = AsPort(), u_min = AsPort()), (K_int = SMatrix{2, 2}(0.5, 0.0, 0.0, 0.25), u_min = SVector(-0.7, -0.7))))
            u = merge(signals, axis_inputs, scheduled_values)
            controller = LQRTracker(; gains..., scheduled..., anti_windup_ports(axis_inputs)...)
            outputs = y_feedthrough(controller, (; x, u))
            @test outputs.u_raw ≈ SVector(0.95, -0.75) atol = 1e-12
            @test outputs.u ≈ SVector(0.95, -0.7) atol = 1e-12
            @test x_deriv(controller, (; x, u, y = outputs)) ≈ u_int_deriv atol = 1e-12
            controller = DiscreteLQRTracker(; gains..., scheduled..., anti_windup_ports(axis_inputs)...)
            outputs = y_feedthrough(controller, (; s, u, Δt))
            @test outputs.u_raw ≈ SVector(0.95, -0.75) atol = 1e-12
            @test outputs.u ≈ SVector(0.95, -0.7) atol = 1e-12
            @test outputs.saturated === SVector{2, Int8}(0, -1)
            updated = s_update(controller, (; s, u, y = outputs, Δt))
            @test updated isa SVector{2, Float64}
            @test updated ≈ u_int_next atol = 1e-12
        end
        @test s_init(DiscreteLQRTracker(; tracker_gains()...)) === SVector(0.0, 0.0)
        @test !Redstone.has_stage(y_state, DiscreteLQRTracker(; tracker_gains()...))
        @test !Redstone.has_stage(y_state, LQRTracker(; tracker_gains()...))
    end

    @testset "the tracker closes the loop on the linear plant: zero error by the feedforward, the designed closed loop under `linearize`, and the integral action against a disturbance (§13.7, §14.10, D-383)" begin
        # `K_fwd = -A + K_fbk`, so the feedforward alone holds `z = z_ref`. The
        # closed loop `A - K_fbk` has its poles at -2 and -3, and with `K_int` the
        # slowest pole is at -0.069, so the integral loop is read at `t = 200`.
        integral = tracker_loop_gains()
        plain = merge(integral, (K_int = zeros(2, 2),))
        target = SVector(1.0, 0.5)
        disturbance = SVector(0.2, -0.1)
        @test plant_state(tracker_loop(LQRTracker(; plain...)), 20) ≈ target atol = 1e-6
        # `target + (A - K_fbk) \ (-disturbance)`.
        @test plant_state(tracker_loop(LQRTracker(; plain...); disturbance), 20) ≈
              SVector(1.1166666666666667, 0.4166666666666667) atol = 1e-6
        @test plant_state(tracker_loop(LQRTracker(; integral...); disturbance), 200) ≈ target atol = 1e-6
        plant_taps = (x1 = get_state("plant", "[1]"), x2 = get_state("plant", "[2]"))
        linearization = tracker_linearization(LQRTracker(; plain...), plant_taps)
        @test isapprox(linearization.A, [-1.0 1.0; -2.0 -4.0]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0 -1.0; 2.0 4.0]; atol = 1e-12)
        linearization = tracker_linearization(LQRTracker(; integral...),
                                              merge(plant_taps, (q1 = get_state("controller", "[1]"),
                                                                 q2 = get_state("controller", "[2]"))))
        @test isapprox(linearization.A, [-1.0 1.0 1.0 0.0; -2.0 -4.0 0.0 1.0; -0.5 0.0 0.0 0.0; 0.0 -0.25 0.0 0.0];
                       atol = 1e-12)
        @test isapprox(linearization.B, [1.0 -1.0; 2.0 4.0; 0.5 0.0; 0.0 0.25]; atol = 1e-12)
        @test plant_state(tracker_loop(DiscreteLQRTracker(; plain...)), 20) ≈ target atol = 1e-6
        # The step lifts `u_raw[1]` to 0.5 at once, and the code is published at
        # that tick.
        sim = Simulation(tracker_loop(DiscreteLQRTracker(; plain..., u_max = SVector(0.4, Inf))); h_max = 1//100, Δt_base = 1//100)
        init!(sim, set())
        samples = [(step!(sim; steps = 1);
                    (u_raw = signal(sim, "controller", :u_raw), saturated = signal(sim, "controller", :saturated)))
                   for _ in 1:100]
        first_saturated = findfirst(sample -> sample.u_raw[1] > 0.4, samples)
        @test samples[first_saturated - 1].saturated === SVector{2, Int8}(0, 0)
        @test samples[first_saturated].saturated === SVector{2, Int8}(1, 0)
        for component_type in (LQRTracker, DiscreteLQRTracker)
            @test build(tracker_loop(component_type(; integral...)); activations = (Float64, ServiceDual)) isa Build
        end
    end

    @testset "a reference wired from the tracker's own output closes a cycle on either tier, and a tracking input does not (§5.4, §5.5, §8.2)" begin
        # `z_ref` enters `u_raw` and closes a cycle; `v`, which the integral term
        # alone reads, is `NoFeedthrough`.
        gains = tracker_loop_gains()
        for component_type in (LQRTracker, DiscreteLQRTracker)
            d = only(diagnostics(failure(() -> build(tracker_cycle(component_type(; gains...), :z_ref)))))
            @test d isa AlgebraicCycle
            @test d.wires == [("controller", :u) => ("feedback", :in1), ("feedback", :y) => ("controller", :z_ref)]
            @test build(tracker_cycle(component_type(; gains..., v = AsPort()), :v);
                        activations = (Float64, ServiceDual)) isa Build
        end
    end
end

function library_controller_cycles()
    @testset "a discrete controller's code fed back memorylessly into its reference closes a cycle, and a unit delay on the code breaks it (§5.4, §5.5, D-515)" begin
        # The code comes from stage 2 off `u_raw`, which reads the reference.
        for (controller, face) in ((DiscretePID(Kp = 1.0, u_min = -1.0, u_max = 1.0), :r),
                                   (DiscreteLQRTracker(; tracker_gains()...), :z_ref))
            d = only(diagnostics(failure(() -> build(code_loop(controller, face; delay = false)))))
            @test d isa AlgebraicCycle
            @test d.wires == [("controller", :saturated) => ("feedback", :u), ("feedback", :y) => ("controller", face)]
            @test build(code_loop(controller, face; delay = true)) isa Build
        end
    end

    @testset "a loop from a controller's own output into any one of its marked faces builds, and with the marks stripped is refused, on both families and tiers (§5.4, §5.5, §8.2)" begin
        # The faces are listed here, not read off the marks, so a dropped mark fails.
        anti_windup = (saturation = AsPort(), engaged = AsPort(), v = AsPort())
        pid_gains = (Kp = 1.0, Ki = AsPort(), Kd = 0.2, Tt = AsPort(), anti_windup...)
        tracker_scheduled = (tracker_loop_gains()..., K_int = AsPort(), Tt = AsPort(), anti_windup...)
        pid_faces = (:saturation, :engaged, :v, :Ki, :Tt)
        tracker_faces = (:z, :saturation, :engaged, :v, :K_int, :Tt)
        for (controller, faces) in ((PID(; pid_gains...), pid_faces), (DiscretePID(; pid_gains...), pid_faces),
                                    (LQRTracker(; tracker_scheduled...), tracker_faces),
                                    (DiscreteLQRTracker(; tracker_scheduled...), tracker_faces))
            for face in faces
                @test build(face_loop(controller, face); activations = (Float64, ServiceDual)) isa Build
                d = only(diagnostics(failure(() -> build(face_loop(MarksStripped(controller), face)))))
                @test d isa AlgebraicCycle
                @test d.wires == [("controller", :u) => ("feedback", :u), ("feedback", :y) => ("controller", face)]
            end
        end
    end

    @testset "tracking trackers switched as siblings with no delay build on either tier, and the standby one follows the selected command (§13.7, §5.4, §8.2, D-554)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # `NoFeedthrough` with `engaged` and `saturation`, so the feedthrough line
        # names the switch's inputs alone. With `b` in command, `a`'s integral
        # term converges on the selected command at `Tt = 1` as the plant settles.
        for component_type in (LQRTracker, DiscreteLQRTracker)
            model = tracker_siblings(component_type(; tracker_loop_gains()..., saturation = AsPort(), engaged = AsPort(), v = AsPort()))
            built = build(model; activations = (Float64, ServiceDual))
            @test occursin("feedthrough: a/u → sel/in1, b/u → sel/in2\n", sprint(show, MIME"text/plain"(), built) * "\n")
            sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
            init!(sim, set(u = (mode = false,)))
            step!(sim; steps = 200)
            @test maximum(abs.(signal(sim, "a", :u) - signal(sim, "sel"))) > 0.5      # 0.549
            step!(sim; steps = 1800)
            @test maximum(abs.(signal(sim, "a", :u) - signal(sim, "sel"))) < 1e-3     # 1.6e-4
        end
    end

    @testset "a cascade of the C172's shape: holding and tracking siblings over a tracker, the tracker's code holding the outer integrators (§13.7, §5.4, D-383, D-554)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # which is `NoFeedthrough`, so the model builds with no delay; the
        # tracker's `u` reaches the plant, whose `out` is stage 1.
        @test build(tracker_cascade(delay = false); activations = (Float64, ServiceDual)) isa Build
        model = tracker_cascade()
        @test build(model) isa Build
        @test build(model; activations = (Float64, ServiceDual)) isa Build
        @test switchover_bump(model) < 0.01    # 0.0057
        # With `a` in command from the start, the trims hold channel 2 at its lower
        # limit until the step at 0.5, which lifts `u_raw[1]` to 1.08 at once.
        free, held = (cascade_samples(tracker_cascade(; hold), 300; outer = "a", inputs = (mode = true,))
                      for hold in (false, true))
        first_saturated = findfirst(sample -> sample.u_raw[1] > 0.6, free)
        @test free[first_saturated - 1].saturated === SVector{2, Int8}(0, -1)
        @test free[first_saturated].saturated === SVector{2, Int8}(1, 0)
        stretch = findall(sample -> sample.saturated[1] == 1, free)
        @test first(stretch) == first_saturated
        @test all(k -> held[k].u_int < free[k].u_int, stretch)
        @test maximum(k -> free[k].u_int - held[k].u_int, stretch) ≈ 0.27915749297649156 atol = 1e-9
    end
end

function test_library_controllers()
    library_controllers_allocations()
    library_pid_law()
    library_pid_loops()
    library_discrete_pid()
    library_tracker()
    library_controller_cycles()
end
