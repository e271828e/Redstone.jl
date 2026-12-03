# --- the standard component library (§13.7, §6.2) -------------------------------
# The components of `Redstone.Library`, each built in a model and read off the
# snapshot: the junction's contract and its folds, the pack, the unpack and the
# switch, `Fn`, the select and `Fields`, the source, the
# delay, the discrete integrators and the rate limiter, the noise, the time
# source, the stop-gradient, the stop request, the
# integrator, the lag, the state space, the transfer function, their discrete
# twins, the step, the sequence, the limited integrator, the relay, the
# comparator, the PID and its discrete twin, the PID assembled from library
# components, the LQR tracker and its discrete twin, and the loops built from
# them alone. The models are built at top level, like the fixtures they reuse:
# `RealEntry`, `PinnedEntry` and `requested` are test_build.jl's.

# One gate over three `Constant` sources, at the given input values.
gate_model(gate, (a, b, c)) =
    Group((; a = Constant(a), b = Constant(b), c = Constant(c), g = gate);
          local_wires = ("a/y" => "g/in1", "b/y" => "g/in2", "c/y" => "g/in3"))

# A sum over a walking source, a pinned source and a delayed copy of the first.
sum_model() =
    Group((; r = Ramp(1.0), k = Constant(2.0), d = UnitDelay(0.5), s = SumJunction{Float64,3}());
          local_wires = ("r/out" => "s/in1", "k/y" => "s/in2", "d/y" => "s/in3",
                         "r/out" => "d/u"))

# A delay behind a tick counter: the counter's `n` is its tick index. The delay
# line's `V` is a float, so a junction converts the count.
delay_model(delay) = Group((; c = TickCounter(), d = delay); local_wires = ("c/n" => "d/u",))
delay_model(delay::Delay) = Group((; c = TickCounter(), f = Fn{Int, Float64}(float), d = delay);
                                  local_wires = ("c/n" => "f/u", "f/y" => "d/u"))

# The tick counter through a tapped delay line of `K`, with the mean over the
# taps beside it.
window_model(K) =
    Group((; c = TickCounter(), f = Fn{Int, Float64}(float), d = Delay(K = K, v0 = -1, taps = true),
             m = Fn{SVector{K, Float64}, Float64}(window -> sum(window) / K));
          local_wires = ("c/n" => "f/u", "f/y" => "d/u", "d/taps" => "m/u"))

# A component fed by a source, under the given rates.
fed_by(src, c; sample_times = (;)) =
    Group((; k = src, c = c); local_wires = ("k/y" => "c/u",), sample_times = sample_times)

# A pack over a walking source and a pinned one, wired to the two inputs named.
pack_model(p, walking = "in1", pinned = "in2") =
    Group((; a = Ramp(0.0), b = Constant(2.0), p = p);
          local_wires = ("a/out" => "p/$walking", "b/y" => "p/$pinned"))

# A pack under the root inputs `a` and `b` and the root output `v`.
pack_root_model() = Group((; p = Pack{Float64, 2}()); input_wires = ("a" => "p/in1", "b" => "p/in2"),
                          output_wires = ("p/y" => "v",))

# An unpack fed by a constant vector.
unpack_model() = fed_by(Constant(SVector(1.0, -2.0, 3.5)), Unpack{Float64, 3}())

# An unpack under the root input `v` and the root outputs `a` and `b`.
unpack_root_model() = Group((; u = Unpack{Float64, 2}()); input_wires = ("v" => "u/u",),
                            output_wires = ("u/out1" => "a", "u/out2" => "b"))

# A pack into an unpack, over a walking source and a pinned one.
round_trip_model() =
    Group((; a = Ramp(0.0), b = Constant(2.0), p = Pack{Float64, 2}(), u = Unpack{Float64, 2}());
          local_wires = ("a/out" => "p/in1", "b/y" => "p/in2", "p/y" => "u/u"))

# A pack into an unpack, both with named ports, under the root inputs `h` and
# `V` and the root outputs `δe` and `δt`.
named_round_trip_root() =
    Group((; p = Pack{Float64, (:h, :V)}(), u = Unpack{Float64, (:δe, :δt)}());
          input_wires = ("h" => "p/h", "V" => "p/V"), local_wires = ("p/y" => "u/u",),
          output_wires = ("u/δe" => "δe", "u/δt" => "δt"))

# A switch under the root inputs `in1`, `in2` and `select` and the root output
# `out`.
switch_root() =
    Group((; s = Switch{Float64}());
          input_wires = ("in1" => "s/in1", "in2" => "s/in2", "select" => "s/select"),
          output_wires = ("s/y" => "out",))

# A switch between two constant vectors, selecting the second.
vector_switch_model() =
    Group((; a = Constant(SVector(1.0, 2.0)), b = Constant(SVector(-1.0, -2.0)), k = Constant(false),
             s = Switch{SVector{2, Float64}}());
          local_wires = ("a/y" => "s/in1", "b/y" => "s/in2", "k/y" => "s/select"))

# A switch between a walking source and a pinned one.
mixed_switch_model() =
    Group((; r = Ramp(0.0), k = Constant(2.0), f = Constant(true), s = Switch{Float64}());
          local_wires = ("r/out" => "s/in1", "k/y" => "s/in2", "f/y" => "s/select"))

# A switch whose selector is a memoryless function of its own output.
switch_cycle_model() =
    Group((; s = Switch{Float64}(), a = Constant(1.0), b = Constant(-1.0),
             g = Fn{Float64, Bool}(v -> v > 0));
          local_wires = ("a/y" => "s/in1", "b/y" => "s/in2", "s/y" => "g/u", "g/y" => "s/select"))

# A switch from `-1` to `1` at 0.5, its selector a source of `t`, into an
# integrator.
flip_model() =
    Group((; a = Constant(1.0), b = Constant(-1.0), k = Source{Bool}(t -> t >= 0.5), s = Switch{Float64}(),
             i = Integrator());
          local_wires = ("a/y" => "s/in1", "b/y" => "s/in2", "k/y" => "s/select", "s/y" => "i/u"))

# The legs a `Select` keys on, and a course with a walking field, a walking
# vector, an `Int` and an enum, which `Fields` splits. A root input of the
# course takes its probe value from `probe_value` (§9.3, D-051).
@enum FlightLeg CLIMB CRUISE DESCENT

struct Course{T}
    along::T
    cross::SVector{2, T}
    lap::Int
    leg::FlightLeg
end
probe_value(::Type{Course{T}}) where {T} = Course(zero(T), zero(SVector{2, T}), 0, CLIMB)

# An enum whose instance `select` collides with the selector input.
module SelectClash
@enum Clash select other
end

# The course built from a scalar `a`: `along` and `cross` follow `a`, `lap` and
# `leg` do not.
course_of(a) = Course(a, SVector(2a, -a), 3, CRUISE)

# A course with its partials dropped field by field, the strip a pinned `Fn`
# needs.
strip_partials(course::Course) =
    Course(ForwardDiff.value(course.along), ForwardDiff.value.(course.cross), course.lap, course.leg)

# The root input `a` built into a course by an `Fn`, passed through the child
# `pass` when given, and split by `Fields` into the root outputs `along`,
# `cross`, `lap` and `leg`.
function course_model(pass = nothing)
    build_course = Fn{Float64, Course{Float64}}(course_of)
    kids = pass === nothing ? (; m = build_course, g = Fields{Course{Float64}}()) :
           (; m = build_course, p = pass, g = Fields{Course{Float64}}())
    Group(kids; input_wires = ("a" => "m/u",),
          local_wires = pass === nothing ? ("m/y" => "g/u",) : ("m/y" => "p/u", "p/y" => "g/u"),
          output_wires = ("g/along" => "along", "g/cross" => "cross", "g/lap" => "lap", "g/leg" => "leg"))
end

# A `NamedTuple` holding a course, built from the root input `a` and split one
# level deep by `Fields`.
const NestedCourse = @NamedTuple{gain::Float64, course::Course{Float64}}
nested_course_model() =
    Group((; m = Fn{Float64, NestedCourse}(a -> (gain = 2a, course = course_of(a))), g = Fields{NestedCourse}());
          input_wires = ("a" => "m/u",), local_wires = ("m/y" => "g/u",))

# A select under the root inputs `climb`, `cruise`, `descent` and `leg` and the
# root output `out`.
select_root() =
    Group((; s = Select{Float64, FlightLeg}());
          input_wires = ("climb" => "s/CLIMB", "cruise" => "s/CRUISE", "descent" => "s/DESCENT", "leg" => "s/select"),
          output_wires = ("s/y" => "out",))

# A select among three constant vectors, its leg a constant `CRUISE`.
vector_select_model() =
    Group((; a = Constant(SVector(1.0, 2.0)), b = Constant(SVector(3.0, 4.0)), c = Constant(SVector(5.0, 6.0)),
             k = Constant(CRUISE), s = Select{SVector{2, Float64}, FlightLeg}());
          local_wires = ("a/y" => "s/CLIMB", "b/y" => "s/CRUISE", "c/y" => "s/DESCENT", "k/y" => "s/select"))

# A vector source of `t` into a vector integrator.
vector_source_model() =
    fed_by(Source{SVector{2, Float64}}(t -> SVector(sin(t), cos(t))), Integrator(x0 = SVector(0.0, 0.0)))

# A discrete limited integrator fed by a step from `1` down to `-1` at 0.1.
discrete_limited_model() =
    fed_by(Step(t_step = 0.1, before = 1.0, after = -1.0), DiscreteLimitedIntegrator(lower = -0.03, upper = 0.05))

# A rate limiter rising at 2 and falling at 5, fed by a step at 0.1 and
# starting at the step's first value.
limiter_model(before, after) =
    fed_by(Step(t_step = 0.1, before = before, after = after),
           RateLimiter(rising = 2.0, falling = 5.0, s0 = before))

# A backlash of width 0.2 fed by a schedule that leaves, re-enters and
# leaves its deadband: 0, then 1 at 0.1, 0.95 at 0.2 and 0.5 at 0.3.
backlash_model() =
    fed_by(Sequence(times = (0.1, 0.2, 0.3), values = (0.0, 1.0, 0.95, 0.5)), Backlash(width = 0.2))

# A noise source as the root's one child `c`, under the given rates.
noise_model(noise; sample_times = (;)) = Group((; c = noise); sample_times = sample_times)

# A noise model run at `h = 1//100`: `out` read after each of `n` steps.
function noise_samples(model, n)
    sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set())
    [(step!(sim; t_plus = 1//100); signal(sim, "c")) for _ in 1:n]
end

# The mean of a sample, and its variance and kurtosis over its length.
function moments(samples)
    center = sum(samples) / length(samples)
    second = sum(sample -> (sample - center)^2, samples) / length(samples)
    fourth = sum(sample -> (sample - center)^4, samples) / length(samples)
    (mean = center, variance = second, kurtosis = fourth / second^2)
end

# A noise source driving an integrator.
noise_integrator_model() =
    Group((; n = GaussianWhiteNoise(seed = 1, σ = 1.0), i = Integrator()); local_wires = ("n/y" => "i/u",))

# The pendulum's angle leaving the root twice, once through a freeze.
freeze_model() = Group((; p = Pendulum(), f = Freeze{Float64}());
                       local_wires = ("p/θ" => "f/u",), input_wires = ("τ" => "p/u",),
                       output_wires = ("p/θ" => "direct", "f/y" => "frozen"))

# An integrator from `x0` fed by a constant.
integrator_model(x0, value) =
    Group((; k = Constant(value), i = Integrator(x0 = x0)); local_wires = ("k/y" => "i/u",))

# An integrator from 0.5 fed by `input`, its `reset` a comparator on three steps
# summed: high from 0.25 to 0.55 and from 0.85 on.
pulse_reset_model(localized; integrator = Integrator(x0 = 0.5, reset = true), input = 1.0) =
    Group((; rise = Step(t_step = 0.25, localized = localized),
             fall = Step(t_step = 0.55, after = -1.0, localized = localized),
             again = Step(t_step = 0.85, localized = localized), pulse = SumJunction{Float64, 3}(),
             c = Comparator(threshold = 0.5), k = Constant(input), i = integrator);
          local_wires = ("rise/y" => "pulse/in1", "fall/y" => "pulse/in2", "again/y" => "pulse/in3",
                         "pulse/y" => "c/u", "c/y" => "i/reset", "k/y" => "i/u"))

# A discrete integrator fed by `input`, its `reset` a comparator on two
# non-localized steps summed: high from `5h` to `7h`.
discrete_reset_model(integrator, h; input = 1.0) =
    Group((; rise = Step(t_step = 5h, localized = false), fall = Step(t_step = 7h, after = -1.0, localized = false),
             pulse = SumJunction{Float64, 2}(), c = Comparator(threshold = 0.5, localized = false),
             k = Constant(input), d = integrator);
          local_wires = ("rise/y" => "pulse/in1", "fall/y" => "pulse/in2", "pulse/y" => "c/u",
                         "c/y" => "d/reset", "k/y" => "d/u"))

# A reset-form integrator in unit feedback from `1`, its `reset` held low.
reset_feedback_loop(integrator) =
    Group((; r = Constant(1.0), f = Constant(false), e = Junction{Float64, Float64, 2}(-), p = integrator);
          local_wires = ("r/y" => "e/in1", (integrator isa DiscreteLimitedIntegrator || integrator isa LimitedIntegrator ? "p/out" : "p/y") => "e/in2",
                         "e/y" => "p/u", "f/y" => "p/reset"))

# An integrator under a held `reset` and a constant input.
held_reset_model(integrator, value) =
    Group((; k = Constant(value), r = Constant(true), i = integrator); local_wires = ("k/y" => "i/u", "r/y" => "i/reset"))

# A reset integrator under the root inputs `in` and `reset`.
reset_root_model() = Group((; c = Integrator(reset = true)); input_wires = ("in" => "c/u", "reset" => "c/reset"))

# A lag at `τ = 0.5` from rest, fed by a constant.
lag_model(value) =
    Group((; k = Constant(value), l = FirstOrderLag(τ = 0.5, x0 = zero(value)));
          local_wires = ("k/y" => "l/u",))

# A vector lag from rest with a time constant per component, fed by a constant.
vector_lag_model() =
    Group((; k = Constant(SVector(1.0, -2.0)), l = FirstOrderLag(τ = SVector(0.5, 0.25)));
          local_wires = ("k/y" => "l/u",))

# The two-state state space with two inputs and two outputs, strictly proper
# unless given a direct term.
two_state_system(; kwargs...) = StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)

# Its discrete counterpart, a state space in `z`.
two_state_discrete(; kwargs...) = DiscreteStateSpace(A = [0.5 0.1; 0 0.8], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)

# A direct term for either, every entry apart from the others.
two_state_direct() = [1 0.5; 0.25 2]

# A scalar state space's arguments, with a direct term.
scalar_direct() = (A = [-0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])

# A linear system under the root faces `in` and `out`.
linear_root_model(system) =
    Group((; c = system); input_wires = ("in" => "c/u",), output_wires = ("c/y" => "out",))

# A unit-feedback loop through a difference junction around a scalar linear
# system, or around a scalar state space whose direct term is `D`.
feedback_loop(plant) =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), p = plant);
          local_wires = ("r/y" => "e/in1", "p/y" => "e/in2", "e/y" => "p/u"))
feedback_loop(D::Real) = feedback_loop(StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [D;;]))

# The transfer functions: the lag `1/(0.5s + 1)`, the lead-lag `(s + 2)/(s + 5)`
# and the second-order `4/(s² + 1.2s + 4)`.
lag_form() = TransferFunction(num = (1,), den = (0.5, 1))
lead_lag() = TransferFunction(num = (1, 2), den = (1, 5))
second_order() = TransferFunction(num = (4,), den = (1, 1.2, 4))

# The lag form beside `FirstOrderLag` at the same time constant, both fed by one
# constant.
lag_pair_model() =
    Group((; k = Constant(1.0), tf = lag_form(), l = FirstOrderLag(τ = 0.5));
          local_wires = ("k/y" => "tf/u", "k/y" => "l/u"))

# The lead-lag driving a lag plant in a unit-feedback loop.
lead_lag_loop() =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), controller = lead_lag(),
             plant = FirstOrderLag(τ = 1.0));
          local_wires = ("r/y" => "e/in1", "plant/y" => "e/in2", "e/y" => "controller/u",
                         "controller/y" => "plant/u"))

# The hold of the scalar lag `1/(s + 1)` from `x0`.
scalar_hold(; x0 = 0.0) = DiscretizedStateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], x0 = x0)

# The hold of the transfer function `num / den` beside a continuous component,
# both fed by one constant, under the given rates.
hold_pair_model(num, den, continuous; sample_times = (;)) =
    Group((; k = Constant(1.0), d = DiscretizedTransferFunction(num = num, den = den), c = continuous);
          local_wires = ("k/y" => "d/u", "k/y" => "c/u"), sample_times = sample_times)

# A step into an integrator, which ramps from the instant the jump lands.
step_model(source; x0 = 0.0) = Group((; s = source, i = Integrator(x0 = x0)); local_wires = ("s/y" => "i/u",))

# The step's row of the events product.
step_events(model) = only(row for row in build(model).events.components if row.path == "s")

# A component's one-state linearization through the root input `in`.
component_linearization(comp) =
    (sim = Simulation(fed(comp); Δt_frame = 1//100);
     init!(sim, set(u = (in = 0.0,)));
     linearize(sim, taps(x = (q = get_state("c"),), u = (in = get_input_face(:in),))))

# A limited integrator fed by a step from `1` down to `-1`.
limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = 1.0, after = -1.0),
             li = LimitedIntegrator(lower = -1.0, upper = 0.5, localized = localized));
          local_wires = ("s/y" => "li/u",))

# A limited integrator fed by the ramp `1.05 - t`, which crosses zero at 1.05
# with slope `-1`.
ramp_limited_model(localized) =
    Group((; k = Constant(-1.0), ramp = Integrator(x0 = 1.05),
             li = LimitedIntegrator(lower = -2.0, upper = 0.4, localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))

# The limited integrator's row of the events product.
limited_events(model) = only(row for row in build(model).events.components if row.path == "li")

# A limited integrator whose input falls from `level` to exactly zero at 1.05
# and returns to `level` at 2.05.
zero_input_model(level, lower, upper, localized) =
    Group((; release = Step(t_step = 1.05, before = level, after = 0.0),
             push = Step(t_step = 2.05, before = 0.0, after = level),
             input = SumJunction{Float64, 2}(),
             li = LimitedIntegrator(lower = lower, upper = upper, localized = localized));
          local_wires = ("release/y" => "input/in1", "push/y" => "input/in2",
                         "input/y" => "li/u"))

# A relay reading an integrator that a step drives up, then down.
relay_model() =
    Group((; s = Step(t_step = 1.0, before = 1.0, after = -1.0), i = Integrator(),
             r = Relay(lower = 0.2, upper = 0.8));
          local_wires = ("s/y" => "i/u", "i/y" => "r/u"))

# A vector limited integrator fed by a step: component 2 saturates at 0.4 and
# component 1 at 0.5; after 1.05 component 1 leaves and reaches its lower limit
# at 2.55, while component 2's input is exactly zero and it stays saturated.
vector_limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = SVector(1.0, 2.0), after = SVector(-1.0, 0.0)),
             li = LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8),
                                    localized = localized));
          local_wires = ("s/y" => "li/u",))

# A limited double integrator fed by a step from `1` down to `-1`: it reaches
# 0.5 at 1, leaves at 1.05 and reaches -1 at 1.05 + √3.
double_limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = 1.0, after = -1.0),
             li = LimitedDoubleIntegrator(lower = -1.0, upper = 0.5, localized = localized));
          local_wires = ("s/y" => "li/u",))

# The mirror of `double_limited_model`, a step from `-1` up to `1`: it reaches
# -0.5 at 1 and leaves at 1.05.
lower_double_limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = -1.0, after = 1.0),
             li = LimitedDoubleIntegrator(lower = -0.5, upper = 1.0, localized = localized));
          local_wires = ("s/y" => "li/u",))

# A limited double integrator fed by the ramp `1.05 - t`, which crosses zero
# at 1.05 with slope `-1`, after the integrator reaches 0.15 near 0.6.
ramp_double_limited_model(localized) =
    Group((; k = Constant(-1.0), ramp = Integrator(x0 = 1.05),
             li = LimitedDoubleIntegrator(lower = -2.0, upper = 0.15, localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))

# A limited double integrator whose input falls from `level` to exactly zero at
# 1.05 and returns to `level` at 2.05.
zero_input_double_model(level, lower, upper, localized) =
    Group((; release = Step(t_step = 1.05, before = level, after = 0.0),
             push = Step(t_step = 2.05, before = 0.0, after = level),
             input = SumJunction{Float64, 2}(),
             li = LimitedDoubleIntegrator(lower = lower, upper = upper, localized = localized));
          local_wires = ("release/y" => "input/in1", "push/y" => "input/in2",
                         "input/y" => "li/u"))

# A vector limited double integrator fed by a step: component 2 reaches 0.8 at
# √0.8 and component 1 0.5 at 1; after 1.05 component 1 leaves and reaches -1
# at 1.05 + √3, while component 2's input is exactly zero and it stays saturated.
vector_double_limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = SVector(1.0, 2.0), after = SVector(-1.0, 0.0)),
             li = LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8),
                                          localized = localized));
          local_wires = ("s/y" => "li/u",))

# `vector_double_limited_model` with component 2 driven to its lower limit:
# it reaches -0.8 at √0.8 while component 1 is free, leaves it at 1.05 and
# reaches 1.0 near 2.947.
vector_lower_double_limited_model(localized) =
    Group((; s = Step(t_step = 1.05, before = SVector(1.0, -2.0), after = SVector(-1.0, 1.0)),
             li = LimitedDoubleIntegrator(lower = SVector(-1.0, -0.8), upper = SVector(0.5, 1.0),
                                          localized = localized));
          local_wires = ("s/y" => "li/u",))

# Saturated by 0.1 under `u = (t - 0.45)(t - 0.52)`, with the dip across the
# boundary at 0.5, so a non-localized leave frees the integrator on the limit
# there and `u` turns outward just after. `side` is `1` for the upper limit,
# `-1` the lower.
dip_across_boundary_model(side, localized; reset = false) =
    Group((; k = Constant(side * 2.0), r1 = Integrator(x0 = -side * 0.97), r2 = Integrator(x0 = side * 0.234),
             flag = Constant(false),
             li = LimitedIntegrator(lower = side > 0 ? -5.0 : -0.02, upper = side > 0 ? 0.02 : 5.0,
                                    localized = localized, reset = reset));
          local_wires = ("k/y" => "r1/u", "r1/y" => "r2/u", "r2/y" => "li/u",
                         (reset ? ("flag/y" => "li/reset",) : ())...))

# The dip `u = (t - 0.45)(t - 0.49)` inside one step of 1, with a `Step` at 0.47
# ending the step where the leave is already observed, under either policy.
dip_in_split_step_model(side, localized) =
    Group((; k = Constant(side * 2.0), r1 = Integrator(x0 = -side * 0.94), r2 = Integrator(x0 = side * 0.2205),
             split = Step(t_step = 0.47),
             li = LimitedIntegrator(lower = side > 0 ? -5.0 : -0.02, upper = side > 0 ? 0.02 : 5.0,
                                    localized = localized));
          local_wires = ("k/y" => "r1/u", "r1/y" => "r2/u", "r2/y" => "li/u"))

# The dip in one component, `index`, with the other free under `u = side`.
function vector_dip_model(side, index, localized)
    pick(here, there) = index == 1 ? SVector(here, there) : SVector(there, here)
    Group((; k = Constant(pick(side * 2.0, 0.0)), r1 = Integrator(x0 = pick(-side * 0.97, 0.0)),
             r2 = Integrator(x0 = pick(side * 0.234, side * 1.0)),
             li = LimitedIntegrator(lower = pick(side > 0 ? -5.0 : -0.02, -5.0),
                                    upper = pick(side > 0 ? 0.02 : 5.0, 5.0), localized = localized));
          local_wires = ("k/y" => "r1/u", "r1/y" => "r2/u", "r2/y" => "li/u"))
end

# One component, `index`, reaches its limit at 0.2 and leaves it at the step's 1.05,
# with the other free under `u = side` throughout.
function vector_leave_model(side, index, localized)
    pick(here, there) = index == 1 ? SVector(here, there) : SVector(there, here)
    Group((; s = Step(t_step = 1.05, before = pick(side * 1.0, side * 1.0), after = pick(-side * 1.0, side * 1.0)),
             li = LimitedIntegrator(lower = pick(side > 0 ? -5.0 : -0.02, -5.0),
                                    upper = pick(side > 0 ? 0.02 : 5.0, 5.0), localized = localized));
          local_wires = ("s/y" => "li/u",))
end

# A departure at 1 under a ramp so slow that `x` rounds back onto the limit.
slow_single_departure_model(side, localized) =
    Group((; k = Constant(-side * 1e-10), ramp = Integrator(x0 = side * 1e-10),
             li = LimitedIntegrator(lower = side > 0 ? -5.0 : -1.0, upper = side > 0 ? 1.0 : 5.0,
                                    x0 = side * 1.0, localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))

# The free flight under the ramp `u = t - 0.55` from `v0 = 1`. It reaches this
# limit at 0.53 with `u` already inward, so the hit and the leave fire at one
# boundary; `u` turns outward at 0.55, and the flight returns to the limit at 0.59.
const CASCADE_LIMIT = 0.53 + (-0.02)^3 / 6 + 0.55^3 / 6 - 0.55^2 * 0.53 / 2

# `side` is `1` for the upper limit and `-1` for the lower.
cascade_return_model(side, localized) =
    Group((; k = Constant(side * 1.0), ramp = Integrator(x0 = -side * 0.55),
             li = LimitedDoubleIntegrator(lower = side > 0 ? -5.0 : -CASCADE_LIMIT,
                                          upper = side > 0 ? CASCADE_LIMIT : 5.0,
                                          v0 = side * 1.0, localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))

# The return in one component, `index`, with the other free under `u = side`.
function vector_cascade_return_model(side, index, localized)
    pick(here, there) = index == 1 ? SVector(here, there) : SVector(there, here)
    Group((; k = Constant(pick(side * 1.0, 0.0)), ramp = Integrator(x0 = pick(-side * 0.55, side * 1.0)),
             li = LimitedDoubleIntegrator(lower = pick(side > 0 ? -5.0 : -CASCADE_LIMIT, -5.0),
                                          upper = pick(side > 0 ? CASCADE_LIMIT : 5.0, 5.0),
                                          v0 = pick(side * 1.0, 0.0), localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))
end

# A departure at 1 from `side * 1`, under a ramp so slow that `q` rounds back onto
# the limit for many steps while `v` is already nonzero.
slow_departure_model(side, localized) =
    Group((; k = Constant(-side * 1e-10), ramp = Integrator(x0 = side * 1e-10),
             li = LimitedDoubleIntegrator(lower = side > 0 ? -5.0 : -1.0, upper = side > 0 ? 1.0 : 5.0,
                                          q0 = side * 1.0, localized = localized));
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "li/u"))

# A vector relay reading a vector integrator: component 1 is `relay_model`'s,
# and component 2 climbs to 0.5 and never reaches its upper threshold.
vector_relay_model() =
    Group((; s = Step(t_step = 1.0, before = SVector(1.0, 0.5), after = SVector(-1.0, -0.5)),
             i = Integrator(x0 = SVector(0.0, 0.0)),
             r = Relay(lower = SVector(0.2, 0.2), upper = SVector(0.8, 0.8)));
          local_wires = ("s/y" => "i/u", "i/y" => "r/u"))

# A comparator reading an integrator that a step drives up, then down: `u` is
# `t` until 1 and `2 - t` after.
comparator_model(comparator) =
    Group((; s = Step(t_step = 1.0, before = 1.0, after = -1.0), i = Integrator(), c = comparator);
          local_wires = ("s/y" => "i/u", "i/y" => "c/u"))

# A comparator fed by a constant.
constant_comparator(value, comparator) =
    Group((; k = Constant(value), c = comparator); local_wires = ("k/y" => "c/u",))

# A comparator on the ramp `t - 0.25` selecting a switch between `1` and `0`
# into an integrator, which ramps from the instant the comparator switches.
comparator_switch_model(localized) =
    Group((; k = Constant(1.0), ramp = Integrator(x0 = -0.25), c = Comparator(threshold = 0.0, localized = localized),
             a = Constant(1.0), b = Constant(0.0), s = Switch{Float64}(), i = Integrator());
          local_wires = ("k/y" => "ramp/u", "ramp/y" => "c/u", "c/y" => "s/select",
                         "a/y" => "s/in1", "b/y" => "s/in2", "s/y" => "i/u"))

# A vector comparator reading a vector integrator: component 1 is
# `comparator_model`'s `u`, with hysteresis between 0.25 and 0.75, and component
# 2 is half of it, at the plain threshold 0.325.
vector_comparator_model(localized) =
    Group((; s = Step(t_step = 1.0, before = SVector(1.0, 0.5), after = SVector(-1.0, -0.5)),
             i = Integrator(x0 = SVector(0.0, 0.0)),
             c = Comparator(lower = SVector(0.25, 0.325), upper = SVector(0.75, 0.325), localized = localized));
          local_wires = ("s/y" => "i/u", "i/y" => "c/u"))

# The comparator's row of the events product.
comparator_events(model) = only(row for row in build(model).events.components if row.path == "c")

# The servo loop: a reference step, the error, a limited integrator as the
# controller, a lag as the actuator and a lag as the plant, whose `out` leaves
# the root.
servo_loop(localized) =
    Group((; reference = Step(t_step = 0.5), error = Junction{Float64, Float64, 2}(-),
             controller = LimitedIntegrator(lower = -1.2, upper = 1.2, localized = localized),
             actuator = FirstOrderLag(τ = 0.1), plant = FirstOrderLag(τ = 1.0));
          local_wires = ("reference/y" => "error/in1", "plant/y" => "error/in2",
                         "error/y" => "controller/u", "controller/out" => "actuator/u",
                         "actuator/y" => "plant/u"),
          output_wires = ("plant/y" => "out",))

# The bang-bang loop: a relay switching an integrator's input on its output.
bang_bang_loop() =
    Group((; integrator = Integrator(), relay = Relay(lower = 0.2, upper = 0.8, off = 1.0, on = -1.0));
          local_wires = ("relay/y" => "integrator/u", "integrator/y" => "relay/u"))

# The PID at the gains its direct calls and linearizations use, in one spelling.
pid_controller(hold, tracking) =
    PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0,
        hold = hold, tracking = tracking)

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
function pid_root_model(controller::PID{V, Hold, Track}) where {V, Hold, Track}
    inputs = ["r" => "controller/r", "y" => "controller/y"]
    Hold && append!(inputs, ["saturation" => "controller/saturation", "engaged" => "controller/engaged"])
    Track && push!(inputs, "v" => "controller/v")
    Group((; controller = controller); input_wires = Tuple(inputs),
          output_wires = ("controller/u" => "u", "controller/u_raw" => "u_raw"))
end

# A PID as the root's one child with every port a root input, its scheduled
# parameters included; with `frozen`, each scheduled parameter's input reaches
# its port through a `Freeze`.
function scheduled_pid_root(controller::PID{V}; frozen = false) where {V}
    port_names = keys(u_types(controller))
    scheduled = filter(∉((:r, :y, :saturation, :v)), port_names)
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
    sim = Simulation(model; Δt_frame = 1//100)
    init!(sim, set(u = inputs))
    real_names = filter(!=(:saturation), keys(inputs))
    linearize(sim, taps(x = (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf)),
                        u = NamedTuple{real_names}(map(get_input_face, real_names)), y = (u = get_output_face(:u),)))
end

# A tracking PID whose `v` is a memoryless clamp of its own `u`, the clamp also
# driving an integrator plant; the continuous PID unless given.
pid_clamp_loop(controller = PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, tracking = true)) =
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
        controller = component_type(; map(SVector, pid_gain_sets()...)..., hold = true, tracking = true),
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
# position that integrates the velocity; `hold` wires the inner integrator's
# saturation into the controller and a constant `true` into its `engaged`,
# `tracking` the velocity into `v`.
function pid_cascade(controller; hold = false, tracking = false)
    wires = Pair{String, String}[
        "reference/y" => "controller/r", "position/y" => "controller/y",
        "controller/u" => "error/in1", "velocity/y" => "error/in2",
        "error/y" => "inner/u", "inner/out" => "actuator/u",
        "actuator/y" => "velocity/u", "velocity/y" => "position/u"]
    hold && push!(wires, "inner/saturation" => "controller/saturation", "engaged/y" => "controller/engaged")
    tracking && push!(wires, "velocity/y" => "controller/v")
    kids = (reference = Step(t_step = 0.5, after = 5.0), controller = controller,
              error = Junction{Float64, Float64, 2}(-), inner = LimitedIntegrator(lower = -1.2, upper = 1.2),
              actuator = FirstOrderLag(τ = 0.1), velocity = FirstOrderLag(τ = 1.0), position = Integrator())
    Group(merge(kids, hold ? (engaged = Constant(true),) : (;));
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
y_state(c::MarksStripped{<:Union{DiscretePID, DiscreteLQRTracker}}, bundle) = y_state(c.inner, bundle)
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

# A discrete cascade: the outer PID's `u` is the inner PID's reference, the
# inner PID drives a discrete integrator plant that both measure, and with
# `hold` the inner code reaches the outer hold and a constant `true` its
# `engaged`.
function discrete_pid_cascade(; hold)
    wires = Pair{String, String}[
        "reference/y" => "outer/r", "outer/u" => "inner/r", "inner/u" => "plant/u",
        "plant/y" => "outer/y", "plant/y" => "inner/y"]
    hold && push!(wires, "inner/saturated" => "outer/saturation", "engaged/y" => "outer/engaged")
    kids = (reference = Step(t_step = 0.5, after = 5.0), outer = DiscretePID(Kp = 0.5, Ki = 0.5, Tt = 1.0, hold = hold),
              inner = DiscretePID(Kp = 2.0, Ki = 1.0, Tt = 1.0, u_min = -1.0, u_max = 1.0), plant = DiscreteIntegrator())
    Group(merge(kids, hold ? (engaged = Constant(true),) : (;)); local_wires = Tuple(wires))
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
    sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set())
    [(step!(sim; frames = 10); read(sim)) for _ in 1:round(Int, 10 * t_end)]
end

# The time of the first sample from which a loop's samples, taken every 0.1
# from 0.1, stay within 0.05 of the reference 5.
settling_time(samples) = (findlast(sample -> abs(sample - 5.0) > 0.05, samples) + 1) / 10

# A sibling model run at `h = 1//100` with `b` in command for 200 frames: the
# selected command's move over the frame after `mode` switches to `a`.
function switchover_bump(model)
    sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set(u = (mode = false,)))
    step!(sim; frames = 200)
    before = signal(sim, "sel")
    poke!(sim, "mode", true)
    step!(sim; frames = 1)
    abs(signal(sim, "sel") - before)
end

# A cascade run `n` frames at `h = 1//100` from the root inputs `inputs`: after
# each frame, the inner PID's `u_raw` and `saturated`, and the stored `u_int` of
# the PID `outer`.
function cascade_frames(model, n; outer = "outer", inputs = (;))
    sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set(u = inputs))
    [(step!(sim; frames = 1);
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
    sim = Simulation(tracker_loop(controller; stepped = false); Δt_frame = 1//100)
    init!(sim, set(u = (z_ref = SVector(0.0, 0.0),)))
    linearize(sim, taps(x = state_taps, u = (z_ref1 = get_input_face("z_ref[1]"), z_ref2 = get_input_face("z_ref[2]"))))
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
    outer = DiscretePID(Kp = 0.5, Ki = 0.2, Tt = 0.1, hold = true, tracking = true)
    kids = (ref_a = Step(t_step = 0.5, after = 1.5), ref_b = Constant(0.5), measurement = Unpack{Float64, 2}(),
              a = outer, b = outer, sel = Switch{Float64}(), negate = Fn{Bool}(!),
              level = Constant(0.0), reference = Pack{Float64, 2}(),
              inner = DiscreteLQRTracker(; tracker_gains()..., K_int = zeros(2, 2), u_max = SVector(0.6, Inf)),
              plant = tracker_plant())
    Group(merge(kids, delay ? (delay = UnitDelay(0.0),) : (;), hold ? (code = Unpack{Int8, 2}(),) : (free = Constant(Int8(0)),));
          input_wires = ("mode" => ("sel/select", "a/engaged", "negate/u"),), local_wires = Tuple(wires))
end

function test_library()
    @testset "the junction's arity and port types come from its type (§13.7, D-311)" begin
        @test u_types(Or{3}()) == (in1 = Bool, in2 = Bool, in3 = Bool)
        @test y_types(Or{3}()) == Bool
        @test u_types(SumJunction{Float64,2}()) == (in1 = Float64, in2 = Float64)
        @test Junction{Float64,Float64,3}(max) isa Junction{Float64,Float64,3,typeof(max)}
        # A type as the fold is held as `Type{T}`, which fixes a method; `DataType` fixes none.
        @test typeof(Junction{Int, Float64, 1}(Float64)) === Junction{Int, Float64, 1, Type{Float64}}
        @test Or{3}() isa Junction && And{2}() isa Junction
        @test typeof(Or{3}()) === Junction{Bool,Bool,3,typeof(|)}
        @test SumJunction{Float64,2}().f === +
        @test y_feedthrough(SumJunction{Float64,2}(), (; u = (in1 = 1.0, in2 = 2.5))) == 3.5
        # The fold takes the inputs in positional order (§6.2).
        positional = Junction{Float64,Float64,3}((a, b, c) -> 100a + 10b + c)
        @test y_feedthrough(positional, (; u = (in1 = 1.0, in2 = 2.0, in3 = 3.0))) == 123.0
    end

    @testset "names in place of a count name a junction's inputs, and the fold takes them in the names' order (§13.7, §6.2, D-311)" begin
        @test u_types(SumJunction{Float64, (:aero, :thrust)}()) == (aero = Float64, thrust = Float64)
        @test typeof(SumJunction{Float64, (:aero, :thrust)}()) === Junction{Float64, Float64, (:aero, :thrust), typeof(+)}
        @test u_types(Or{(:low_fuel, :overheat)}()) == (low_fuel = Bool, overheat = Bool)
        @test typeof(Or{(:low_fuel, :overheat)}()) === Junction{Bool, Bool, (:low_fuel, :overheat), typeof(|)}
        @test typeof(And{(:armed, :ready)}()) === Junction{Bool, Bool, (:armed, :ready), typeof(&)}
        @test u_types(And{(:armed,)}()) == (armed = Bool,)
        named = Junction{Float64, Float64, (:hundreds, :tens, :units)}((a, b, c) -> 100a + 10b + c)
        @test named isa Junction{Float64, Float64, (:hundreds, :tens, :units)}
        @test u_types(named) == (hundreds = Float64, tens = Float64, units = Float64)
        @test y_feedthrough(named, (; u = (hundreds = 1.0, tens = 2.0, units = 3.0))) == 123.0
        # A type as the fold is held as `Type{T}` under names too.
        @test typeof(Junction{Int, Float64, (:n,)}(Float64)) === Junction{Int, Float64, (:n,), Type{Float64}}
    end

    @testset "a junction and an unpack refuse a count below one, no name, a repeated name and a parameter that is neither, at construction (§13.7)" begin
        below_one = (() -> SumJunction{Float64, 0}(), () -> Or{-1}(), () -> And{0}(), () -> Pack{Float64, 0}(),
                     () -> Junction{Float64, Float64, 0}(+), () -> Unpack{Float64, 0}())
        unnamed = (() -> SumJunction{Float64, ()}(), () -> Or{()}(), () -> And{()}(), () -> Pack{Float64, ()}(),
                   () -> Junction{Float64, Float64, ()}(+), () -> Unpack{Float64, ()}())
        repeated = (() -> SumJunction{Float64, (:a, :b, :a)}(), () -> Or{(:a, :a)}(), () -> And{(:a, :a)}(),
                    () -> Pack{Float64, (:h, :V, :h)}(), () -> Junction{Float64, Float64, (:a, :a)}(+),
                    () -> Unpack{Float64, (:a, :a)}())
        neither = (() -> Junction{Float64, Float64, 2.0}(+), () -> Junction{Float64, Float64, (:a, 1)}(+),
                   () -> SumJunction{Float64, :a}(), () -> Pack{Float64, 2.0}(), () -> Pack{Float64, :h}(),
                   () -> Pack{Float64, (:h, 1)}(), () -> Unpack{Float64, 2.0}(), () -> Unpack{Float64, (:a, 1)}())
        # Each refusal names its own fault, so one check cannot stand in for another.
        for (constructors, fault) in ((below_one, "got the count"), (unnamed, "a count or at least one"),
                                      (repeated, "distinct"), (neither, "a count or at least one"))
            for construct in constructors
                @test_throws ArgumentError construct()
                @test_throws fault construct()
            end
        end
        @test_throws "Junction" SumJunction{Float64, 0}()
        @test_throws "input" SumJunction{Float64, 0}()
        @test_throws "Unpack" Unpack{Float64, 0}()
        @test_throws "output" Unpack{Float64, 0}()
    end

    @testset "the gates fold their inputs at `|` and `&` (§13.7, D-311)" begin
        for (gate, truth) in ((Or{3}(), any), (And{3}(), all)),
            inputs in ((true, false, false), (false, true, true), (true, true, true),
                       (false, false, false))
            sim = Simulation(gate_model(gate, inputs); Δt_frame = 1//100)
            init!(sim, set())
            @test signal(sim, "g") === truth(inputs)
        end
    end

    @testset "the sum adds a walking, a pinned and a delayed cell (§13.7, §6.1)" begin
        sim = Simulation(sum_model(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 3//100)
        cells = (signal(sim, "r", :out), signal(sim, "k"), signal(sim, "d"))
        @test signal(sim, "s") == +(cells...)
        @test signal(sim, "d") ≈ 1.02 atol = 1e-12    # the ramp one tick back
        # The pinned producers feed the tolerant entries under a `Dual` activation.
        @test build(sum_model(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the pack is the junction at a static vector, and linearizes to the identity (§13.7, §14.10, D-311)" begin
        @test u_types(Pack{Float64, 3}()) == (in1 = Float64, in2 = Float64, in3 = Float64)
        @test y_types(Pack{Float64, 3}()) == SVector{3, Float64}
        @test typeof(Pack{Float64, 2}()) === Junction{Float64, SVector{2, Float64}, 2, typeof(Redstone.Library.pack)}
        @test Pack{Float64, 2}().f === Redstone.Library.pack
        @test Redstone.has_stage(y_feedthrough, Pack{Float64, 2}()) && !Redstone.has_stage(y_state, Pack{Float64, 2}())
        sim = Simulation(pack_model(Pack{Float64, 2}()); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.3)
        @test isapprox(signal(sim, "p"), SVector(0.3, 2.0); atol = 1e-12)
        @test build(pack_model(Pack{Float64, 2}()); activations = (Float64, LinearizeDual)) isa Build
        root_sim = Simulation(pack_root_model(); Δt_frame = 1//100)
        init!(root_sim, set(u = (a = 1.0, b = 2.0)))
        linearization = linearize(root_sim, taps(u = (a = get_input_face(:a), b = get_input_face(:b)),
                                                 y = (v1 = get_output_face("v[1]"), v2 = get_output_face("v[2]"))))
        @test isapprox(linearization.D, [1 0; 0 1]; atol = 1e-12)
    end

    @testset "a pack under names takes them as its inputs and packs in their order, the junction still (§13.7, §14.10, D-311)" begin
        named = Pack{Float64, (:h, :V)}()
        @test u_types(named) == (h = Float64, V = Float64)
        @test y_types(named) == SVector{2, Float64}
        @test typeof(named) === Junction{Float64, SVector{2, Float64}, (:h, :V), typeof(Redstone.Library.pack)}
        # Each form makes an instance of the type it is called on, the vector's length the alias's third parameter.
        @test named isa Pack{Float64, (:h, :V)} && Pack{Float64, 2}() isa Pack{Float64, 2}
        @test named isa Pack{Float64, (:h, :V), 2} && !(named isa Pack{Float64, 2})
        @test typeof(Pack{Float64, (:V, :γ, :θ)}()) === Junction{Float64, SVector{3, Float64}, (:V, :γ, :θ), typeof(Redstone.Library.pack)}
        # A length spelled by hand that disagrees with the names is a wrong `Out`, which the build refuses.
        err = failure(() -> build(pack_model(Pack{Float64, (:h, :V), 3}(Redstone.Library.pack), "h", "V")))
        @test err isa DiagnosticError && any(d -> d isa ConformanceFailure, diagnostics(err))
        @test Redstone._alias(typeof(named)) == "Redstone.Library.Pack"
        sim = Simulation(pack_model(named, "h", "V"); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.3)
        @test isapprox(signal(sim, "p"), SVector(0.3, 2.0); atol = 1e-12)
        # The vector follows the names' order, not the wires'.
        swapped = Simulation(pack_model(Pack{Float64, (:V, :h)}(), "h", "V"); Δt_frame = 1//10)
        init!(swapped, set())
        step!(swapped; t_plus = 0.3)
        @test isapprox(signal(swapped, "p"), SVector(2.0, 0.3); atol = 1e-12)
        @test build(pack_model(named, "h", "V"); activations = (Float64, LinearizeDual)) isa Build
        # A wire to a count's name finds no such input on a named pack.
        @test UnknownPort in kinds(failure(() -> build(pack_model(named))))
    end

    @testset "the unpack splits a static vector into scalar ports, named `out1` on (§13.7, D-313)" begin
        sim = Simulation(unpack_model(); Δt_frame = 1//10)
        init!(sim, set())
        @test (signal(sim, "c", :out1), signal(sim, "c", :out2), signal(sim, "c", :out3)) == (1.0, -2.0, 3.5)
        @test y_types(Unpack{Float64, 3}()) == (out1 = Float64, out2 = Float64, out3 = Float64)
        @test y_types(Unpack{Float64, 1}()) == (out1 = Float64,)
        @test Redstone.has_stage(y_feedthrough, Unpack{Float64, 3}()) && !Redstone.has_stage(y_state, Unpack{Float64, 3}())
        @test build(unpack_model(); activations = (Float64, LinearizeDual)) isa Build
        root_sim = Simulation(unpack_root_model(); Δt_frame = 1//100)
        init!(root_sim, set(u = (v = SVector(1.0, 2.0),)))
        linearization = linearize(root_sim, taps(u = (v1 = get_input_face("v[1]"), v2 = get_input_face("v[2]")),
                                                 y = (a = get_output_face(:a), b = get_output_face(:b))))
        @test isapprox(linearization.D, [1 0; 0 1]; atol = 1e-12)
        round_sim = Simulation(round_trip_model(); Δt_frame = 1//10)
        init!(round_sim, set())
        step!(round_sim; t_plus = 0.3)
        @test signal(round_sim, "u", :out1) ≈ 0.3 atol = 1e-12
        @test signal(round_sim, "u", :out2) == 2.0
        @test build(round_trip_model(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "an unpack under names takes them as its outputs, and a named round trip linearizes to the identity (§13.7, §14.10, D-313)" begin
        named = Unpack{Float64, (:δe, :δt)}()
        @test typeof(named) === Unpack{Float64, (:δe, :δt)}
        @test u_types(named) == SVector{2, Float64}
        @test y_types(named) == (δe = Float64, δt = Float64)
        @test y_types(Unpack{Float64, (:δe,)}()) == (δe = Float64,)
        @test u_types(Unpack{Float64, (:δe,)}()) == SVector{1, Float64}
        @test y_feedthrough(named, (; u = SVector(1.0, 2.0))) === (δe = 1.0, δt = 2.0)
        sim = Simulation(named_round_trip_root(); Δt_frame = 1//100)
        init!(sim, set(u = (h = 1.0, V = 2.0)))
        @test (signal(sim, "u", :δe), signal(sim, "u", :δt)) == (1.0, 2.0)
        linearization = linearize(sim, taps(u = (h = get_input_face(:h), V = get_input_face(:V)),
                                            y = (δe = get_output_face(:δe), δt = get_output_face(:δt))))
        @test isapprox(linearization.D, [1 0; 0 1]; atol = 1e-12)
        @test build(named_round_trip_root(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the switch publishes the selected input and linearizes to its selection (§13.7, §14.10, D-313)" begin
        for (select, out, row) in ((true, 1.0, [1 0]), (false, -1.0, [0 1]))
            sim = Simulation(switch_root(); Δt_frame = 1//100)
            init!(sim, set(u = (in1 = 1.0, in2 = -1.0, select = select)))
            @test signal(sim, "s") == out
            linearization = linearize(sim, taps(u = (in1 = get_input_face(:in1), in2 = get_input_face(:in2)),
                                                y = (out = get_output_face(:out),)))
            @test isapprox(linearization.D, row; atol = 1e-12)
        end
        @test build(switch_root(); activations = (Float64, LinearizeDual)) isa Build
        vector_sim = Simulation(vector_switch_model(); Δt_frame = 1//10)
        init!(vector_sim, set())
        @test signal(vector_sim, "s") == SVector(-1.0, -2.0)
        @test u_types(Switch{SVector{2, Float64}}()) ==
              (in1 = SVector{2, Float64}, in2 = SVector{2, Float64}, select = Bool)
        @test build(vector_switch_model(); activations = (Float64, LinearizeDual)) isa Build
        # A walking value beside a pinned one.
        @test build(mixed_switch_model(); activations = (Float64, LinearizeDual)) isa Build
        # A selector published by a source of `t`.
        @test build(flip_model(); activations = (Float64, LinearizeDual)) isa Build
        @test Redstone.has_stage(y_feedthrough, Switch{Float64}())
        @test !Redstone.has_stage(y_state, Switch{Float64}())
    end

    @testset "a selector wired from a memoryless function of the switch's own output closes an algebraic cycle (§5.3, §5.5)" begin
        err = failure(() -> build(switch_cycle_model()))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
    end

    @testset "a loop through the input a switch is not picking is refused whatever `select` reads (§5.3, §5.5, §13.8)" begin
        # The build presumes every hop and evaluates none, so the loop is
        # refused over a scalar and over a vector, with `select` a constant
        # that never flips to the input on the loop.
        for (switch, gain) in ((Switch{Float64}(), Fn{Float64}(v -> 0.5v)),
                               (Switch{SVector{2, Float64}}(), Fn{SVector{2, Float64}}(v -> 0.5v)))
            for picked in (false, true)
                d = only(diagnostics(failure(() -> build(
                    Group((; k = Constant(picked), s = switch, g = gain);
                          input_wires = ("other" => "s/in2",),
                          local_wires = ("k/y" => "s/select", "g/y" => "s/in1", "s/y" => "g/u"))))))
                @test d isa AlgebraicCycle
                @test d.members == ["s", "g"] && d.wires == ["s/y" => "g/u", "g/y" => "s/in1"]
            end
        end
    end

    @testset "`Fn` publishes `f` of its one bare input, its port types its parameters alone (§13.7, D-033, D-437)" begin
        triple = Fn{Float64}(v -> 3v - 1)
        @test u_types(triple) == Float64 && y_types(triple) == Float64
        @test typeof(Fn{Float64}(abs)) === Fn{Float64, Float64, typeof(abs)}
        # A type as `f` is held as `Type{T}`, which fixes a method; `DataType` fixes none.
        @test typeof(Fn{Int, Float64}(Float64)) === Fn{Int, Float64, Type{Float64}}
        @test u_types(Fn{Int, Float64}(float)) == Int && y_types(Fn{Int, Float64}(float)) == Float64
        @test Redstone.has_stage(y_feedthrough, triple) && !Redstone.has_stage(y_state, triple)
        sim = Simulation(fed_by(Constant(2.0), triple); Δt_frame = 1//10)
        init!(sim, set())
        @test signal(sim, "c") == 5.0
        # Alone at the root, its input is the root input `u` (D-210, D-437).
        @test build(triple) isa Build
        @test build(triple; activations = (Float64, LinearizeDual)) isa Build
        root_sim = Simulation(fed(triple); Δt_frame = 1//100)
        init!(root_sim, set(u = (in = 2.0,)))
        linearization = linearize(root_sim, taps(u = (in = get_input_face(:in),), y = (y = get_output("c"),)))
        @test isapprox(linearization.D, [3.0;;]; atol = 1e-12)
        # The output type is the parameter, never `f`'s: nothing converts.
        d = only(diagnostics(failure(() -> build(fed(Fn{Float64}(v -> 1))))))
        @test d isa ConformanceFailure && d.observed === Int && d.declared === Float64
    end

    @testset "a pinned `Fn` is the freeze of a struct: a strip walks to a zero coupling, an `f` that keeps the partials is refused where a `Dual` first runs it (§13.7, §9.5, D-266, D-312)" begin
        strip = Fn{Course{Float64}, Pinned{Course{Float64}}}(strip_partials)
        @test y_types(strip) == Pinned{Course{Float64}}
        for (pass, column) in ((nothing, [1.0, -1.0]), (strip, [0.0, 0.0]))
            model_build = build(course_model(pass); activations = (Float64, LinearizeDual))
            @test model_build isa Build
            sim = Simulation(model_build; Δt_frame = 1//10)
            init!(sim, set(u = (a = 1.5,)))
            @test signal(sim, "g", :along) == 1.5
            linearization = linearize(sim, taps(u = (a = get_input_face(:a),),
                                                y = (along = get_output_face(:along), cross2 = get_output_face("cross[2]"))))
            @test isapprox(linearization.D[:, 1], column; atol = 1e-12)
        end
        # An identity at the pinned output keeps the partials. The nominal build
        # has no `Dual` to see, and the first `Dual` probe refuses it.
        kept = course_model(Fn{Course{Float64}, Pinned{Course{Float64}}}(identity))
        @test build(kept) isa Build
        refusals = (failure(() -> build(kept; activations = (Float64, LinearizeDual))),
                    let sim = Simulation(kept; Δt_frame = 1//10)
                        init!(sim, set(u = (a = 1.5,)))
                        @test signal(sim, "g", :along) == 1.5
                        failure(() -> linearize(sim, taps(u = (a = get_input_face(:a),), y = (along = get_output_face(:along),))))
                    end)
        for err in refusals
            d = only(diagnostics(err))
            @test d isa ConformanceFailure && d.path == "p" && d.what == "y_feedthrough" && d.reason === :field_type
            @test d.observed === Course{LinearizeDual} && d.declared === Course{Float64}
        end
    end

    @testset "the select publishes the input its enum names, and linearizes to that input with no column for the selector (§13.7, §14.10, D-308)" begin
        @test u_types(Select{Float64, FlightLeg}()) ==
              (CLIMB = Float64, CRUISE = Float64, DESCENT = Float64, select = FlightLeg)
        @test y_types(Select{Float64, FlightLeg}()) == Float64
        @test Redstone.has_stage(y_feedthrough, Select{Float64, FlightLeg}())
        @test !Redstone.has_stage(y_state, Select{Float64, FlightLeg}())
        inputs = (climb = 1.0, cruise = 2.0, descent = 3.0)
        selector_taps = taps(u = (climb = get_input_face(:climb), cruise = get_input_face(:cruise), descent = get_input_face(:descent)),
                             y = (out = get_output_face(:out),))
        for (leg, out, row) in ((CLIMB, 1.0, [1 0 0]), (CRUISE, 2.0, [0 1 0]), (DESCENT, 3.0, [0 0 1]))
            sim = Simulation(select_root(); Δt_frame = 1//100)
            init!(sim, set(u = (; inputs..., leg)))
            @test signal(sim, "s") == out
            @test isapprox(linearize(sim, selector_taps).D, row; atol = 1e-12)
        end
        # The selector is held: its cell keeps the enum type, and no tap seeds it.
        select_build = build(select_root(); activations = (Float64, LinearizeDual))
        @test (FlightLeg => 1) in activation(select_build, LinearizeDual).layout.sizes
        sim = Simulation(select_build; Δt_frame = 1//100)
        init!(sim, set(u = (; inputs..., leg = CRUISE)))
        err = failure(() -> linearize(sim, taps(u = (leg = get_input_face(:leg),), y = (out = get_output_face(:out),))))
        @test only(diagnostics(err)) isa TapResolution
        vector_sim = Simulation(vector_select_model(); Δt_frame = 1//10)
        init!(vector_sim, set())
        @test signal(vector_sim, "s") == SVector(3.0, 4.0)
        @test build(vector_select_model(); activations = (Float64, LinearizeDual)) isa Build
        # Alone at the root, every input is a root input (D-210).
        @test build(Select{Float64, FlightLeg}(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "a loop through an input a select is not picking is refused whatever the leg (§5.3, §5.5, §13.8)" begin
        # The latch starts at each leg in turn, and the loop runs through
        # `CRUISE`: the build refuses it at every start, the two that pick
        # another input included.
        for start in instances(FlightLeg)
            d = only(diagnostics(failure(() -> build(
                Group((; latch = UnitDelay(start), s = Select{Float64, FlightLeg}(), g = Fn{Float64}(v -> 0.5v));
                      input_wires = ("climb" => "s/CLIMB", "descent" => "s/DESCENT", "leg" => "latch/u"),
                      local_wires = ("latch/y" => "s/select", "g/y" => "s/CRUISE", "s/y" => "g/u"))))))
            @test d isa AlgebraicCycle
            @test d.members == ["s", "g"] && d.wires == ["s/y" => "g/u", "g/y" => "s/CRUISE"]
        end
    end

    @testset "a select over an abstract `K`, or an enum with an instance named `select`, is refused at construction (§13.7)" begin
        @test_throws ArgumentError Select{Float64, SelectClash.Clash}()
        @test_throws ArgumentError Select{Float64, Enum}()
    end

    @testset "`Fields` publishes each field of its struct input as a port, one level deep, walked or held as the field's type (§4.3, §13.7, §8.2, D-276)" begin
        @test u_types(Fields{Course{Float64}}()) == Course{Float64}
        @test y_types(Fields{Course{Float64}}()) == (along = Float64, cross = SVector{2, Float64}, lap = Int, leg = FlightLeg)
        @test y_types(Fields{NestedCourse}()) == (gain = Float64, course = Course{Float64})
        @test Redstone.has_stage(y_feedthrough, Fields{Course{Float64}}())
        @test !Redstone.has_stage(y_state, Fields{Course{Float64}}())
        sim = Simulation(course_model(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 1.5,)))
        @test (signal(sim, "g", :along), signal(sim, "g", :cross), signal(sim, "g", :lap), signal(sim, "g", :leg)) ==
              (1.5, SVector(3.0, -1.5), 3, CRUISE)
        nested_sim = Simulation(nested_course_model(); Δt_frame = 1//10)
        init!(nested_sim, set(u = (a = 1.5,)))
        @test signal(nested_sim, "g", :gain) == 3.0 && signal(nested_sim, "g", :course) == course_of(1.5)
        # Under `Dual` the `Float64` leaves walk, and the `Int` and the enum hold.
        dual_model = Model(build(course_model(); activations = (Float64, LinearizeDual)), LinearizeDual; Δt_frame = 1//10)
        init!(dual_model, set(u = (a = LinearizeDual(1.5),)))
        @test signal(dual_model, "g", :along) isa LinearizeDual
        @test signal(dual_model, "g", :cross) isa SVector{2, LinearizeDual}
        @test signal(dual_model, "g", :lap) === 3 && signal(dual_model, "g", :leg) === CRUISE
        @test build(nested_course_model(); activations = (Float64, LinearizeDual)) isa Build
        # Alone at the root, the course is a root input with its probe value (D-210).
        @test build(Fields{Course{Float64}}(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "`Fields` refuses a type with no fields to split: a scalar, a static array, a tuple, a `UnionAll` (§13.7)" begin
        for V in (Float64, Int, Rational{Int}, SVector{2, Float64}, Tuple{Float64, Int}, @NamedTuple{}, Course)
            @test_throws ArgumentError Fields{V}()
        end
    end

    @testset "the source publishes `f` at the grid time, pinned, and walks nothing (§13.7, §7.2, D-312, D-313)" begin
        sim = Simulation(fed_by(Source(sin), Integrator()); Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1)
        @test state(sim, "c") ≈ 1 - cos(1) atol = 1e-10
        @test signal(sim, "k") == sin(1.0)    # a frame-top stamp of the grid time
        @test y_types(Source(sin)) == Pinned{Float64}
        @test typeof(Source(sin)) === Source{Float64, typeof(sin)}
        @test build(fed_by(Source(sin), Integrator()); activations = (Float64, LinearizeDual)) isa Build
        vector_sim = Simulation(vector_source_model(); Δt_frame = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1)
        @test isapprox(state(vector_sim, "c"), SVector(1 - cos(1), sin(1)); atol = 1e-10)
        @test build(vector_source_model(); activations = (Float64, LinearizeDual)) isa Build
        start_sim = Simulation(single(Source(t -> 2t)); Δt_frame = 1//10)
        init!(start_sim, set(); t0 = 1.0)
        @test signal(start_sim, "c") == 2.0
        # The pinned source feeds a pinned entry, which a walking `out` could not.
        model = Group((; s = Source(sin), e = PinnedEntry()); local_wires = ("s/y" => "e/u",))
        @test build(model; activations = (Float64, LinearizeDual)) isa Build
        integer_sim = Simulation(single(Source{Int}(t -> 1)); Δt_frame = 1//10)
        init!(integer_sim, set())
        @test signal(integer_sim, "c") === 1
        @test Redstone.has_stage(y_state, Source(sin))
        @test !Redstone.has_stage(y_feedthrough, Source(sin))
    end

    @testset "the source refuses a value that is not a `V` (§9.5)" begin
        for source in (Source(t -> 1), Source(t -> 1f0), Source(t -> SVector(t, t)))
            err = failure(() -> build(single(source)))
            @test err isa DiagnosticError && only(diagnostics(err)) isa ConformanceFailure
        end
    end

    @testset "the stateless components' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (gate_model(Or{3}(), (true, false, true)), gate_model(And{3}(), (true, false, true)),
                      pack_model(Pack{Float64, 2}()), unpack_model(), round_trip_model(),
                      vector_switch_model(), fed_by(Source(sin), Integrator()),
                      fed_by(Source(t -> 2 * sin(t)), Integrator()), vector_source_model(), flip_model(),
                      fed_by(Constant(1.0), Freeze{Float64}()),
                      fed_by(Constant(SVector(1.0, -1.0)), Freeze{SVector{2, Float64}}()),
                      requested(true, "x"), fed_by(Constant(2.0), Fn{Float64}(v -> 3v - 1)),
                      fed_by(Constant(2), Fn{Int, Float64}(Float64)),
                      Group((; k = Constant(2), j = Junction{Int, Float64, 1}(Float64)); local_wires = ("k/y" => "j/in1",)),
                      vector_select_model()))...,
                 (switch_root(), (in1 = 1.0, in2 = -1.0, select = true)),
                 (named_round_trip_root(), (h = 1.0, V = 2.0)),
                 (select_root(), (climb = 1.0, cruise = 2.0, descent = 3.0, leg = DESCENT)),
                 (course_model(), (a = 1.5,)),
                 (course_model(Fn{Course{Float64}, Pinned{Course{Float64}}}(strip_partials)), (a = 1.5,)),
                 (nested_course_model(), (a = 1.5,)))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set(u = inputs))
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the delay publishes its input one tick late, and `v0` first (§13.7, D-312)" begin
        sim = Simulation(delay_model(UnitDelay(-1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :n) == 0 && signal(sim, "d") == -1
        for k in 1:4
            step!(sim; t_plus = 1//100)
            @test signal(sim, "c", :n) == k && signal(sim, "d") == k - 1
        end
        # The store is isbits by rule (D-231), which bounds `V`.
        err = failure(() -> build(delay_model(UnitDelay([1.0]))))
        @test err isa DiagnosticError && only(diagnostics(err)) isa IllegalStoreField
    end

    @testset "the delay line publishes its input `K` ticks late, `v0` before, from a ring (§7.3, §13.7, D-313)" begin
        sim = Simulation(delay_model(Delay(K = 3, v0 = -1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :n) == 0 && signal(sim, "d") == -1
        # Past tick 5 the cursor has turned the three slots twice.
        for k in 1:8
            step!(sim; t_plus = 1//100)
            @test signal(sim, "c", :n) == k && signal(sim, "d") == (k < 3 ? -1 : k - 3)
        end
        # `K = 1` is `UnitDelay` in keyword spelling.
        line_sim = Simulation(delay_model(Delay(K = 1, v0 = -1)); Δt_frame = 1//100, Δt_base = 1//100)
        unit_sim = Simulation(delay_model(UnitDelay(-1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(line_sim, set()); init!(unit_sim, set())
        @test signal(line_sim, "d") == signal(unit_sim, "d")
        for _ in 1:4
            step!(line_sim; t_plus = 1//100); step!(unit_sim; t_plus = 1//100)
            @test signal(line_sim, "d") == signal(unit_sim, "d")
        end
        vector_sim = Simulation(fed_by(Constant(SVector(1.0, -2.0)), Delay(K = 2, v0 = SVector(0.0, 0.0)));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test signal(vector_sim, "c") == SVector(0.0, 0.0)
        for k in 1:4
            step!(vector_sim; t_plus = 1//100)
            @test signal(vector_sim, "c") == (k < 2 ? SVector(0.0, 0.0) : SVector(1.0, -2.0))
        end
        # The store is isbits by rule (D-231), so an array `v0` is converted to an `SArray`.
        @test Delay(K = 2, v0 = [1.0]).v0 === SVector(1.0)
        @test_throws ArgumentError Delay(K = 0)
        # `out` is the store's, from stage 1, so a loop through the line builds.
        @test build(feedback_loop(Delay(K = 2, v0 = 0.0))) isa Build
    end

    @testset "the tapped delay line publishes the last `K` inputs newest first, `y` the oldest, from stage 1 (§7.3, §13.7, D-313, D-437)" begin
        sim = Simulation(window_model(3); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "d", :y) == -1 && signal(sim, "d", :taps) == SVector(-1.0, -1.0, -1.0)
        for k in 1:8
            step!(sim; t_plus = 1//100)
            window = SVector{3}(max(k - i, -1) for i in 1:3)    # `k - 1` first, `v0` before the line fills
            @test signal(sim, "d", :taps) == window
            @test signal(sim, "d", :y) == window[end]
            @test signal(sim, "m") ≈ sum(window) / 3 rtol = 1e-12
        end
        # The named output side keeps the face `y`, so a headless read refuses.
        @test diagnostic(failure(() -> signal(sim, "d"))).reason === :port_shape
        vector_sim = Simulation(fed_by(Constant(SVector(1.0, -2.0)), Delay(K = 2, v0 = SVector(0.0, 0.0), taps = true));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//100)
        @test signal(vector_sim, "c", :taps) == SVector(SVector(1.0, -2.0), SVector(0.0, 0.0))
        @test signal(vector_sim, "c", :y) == SVector(0.0, 0.0)
        step!(vector_sim; t_plus = 1//100)
        @test signal(vector_sim, "c", :taps) == SVector(SVector(1.0, -2.0), SVector(1.0, -2.0))
        @test signal(vector_sim, "c", :y) == SVector(1.0, -2.0)
        # The taps are the store's, from stage 1, so a loop through the line still builds,
        # closed through `y` or through the taps.
        @test build(feedback_loop(Delay(K = 2, v0 = 0.0, taps = true))) isa Build
        @test build(Group((; d = Delay(K = 2, taps = true), f = Fn{SVector{2, Float64}, Float64}(window -> window[1] + 1));
                          local_wires = ("d/taps" => "f/u", "f/y" => "d/u"))) isa Build
        @test Delay(K = 2).v0 === 0.0 && Delay(K = 2) isa Delay{Float64, 2, false}
    end

    @testset "the discrete integrator accumulates `Δt in` per tick from `s0`, at its own period, and breaks a loop from stage 1 (§7.3, §6.3, §5.5, D-313)" begin
        sim = Simulation(fed_by(Constant(1.0), DiscreteIntegrator()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == 0.0
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.1 atol = 1e-12    # ten additions of 0.01
        # `Δt` is the component's own period, so half the rate reaches the same value.
        halved = Simulation(fed_by(Constant(1.0), DiscreteIntegrator(); sample_times = (c = Relative(2),));
                            Δt_frame = 1//100, Δt_base = 1//100)
        init!(halved, set())
        step!(halved; t_plus = 1//10)
        @test signal(halved, "c") ≈ 0.1 atol = 1e-12
        vector_model = fed_by(Constant(SVector(1.0, -2.0)), DiscreteIntegrator(s0 = SVector(0.0, 1.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test isapprox(signal(vector_sim, "c"), SVector(0.1, 0.8); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        @test !Redstone.has_stage(y_feedthrough, DiscreteIntegrator())
        @test Redstone.has_stage(y_state, DiscreteIntegrator())
        # Forward Euler around unit feedback: the error decays by `1 - Δt` per tick.
        loop_sim = Simulation(feedback_loop(DiscreteIntegrator()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(loop_sim, set())
        step!(loop_sim; t_plus = 1)
        @test signal(loop_sim, "p") ≈ 1 - 0.99^100 rtol = 1e-12
    end

    @testset "the discrete limited integrator clamps in one line and publishes its code off the state (§7.3, §13.7, D-313)" begin
        sim = Simulation(discrete_limited_model(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :out) == 0.0 && signal(sim, "c", :saturation) === Int8(0)
        # Up at 1 to the upper limit by tick 5; the step flips at tick 10, where
        # the code still reads the state on the limit; down at 1 from tick 11.
        for k in 1:16
            step!(sim; t_plus = 1//100)
            out, code = signal(sim, "c", :out), signal(sim, "c", :saturation)
            if 5 <= k <= 10
                @test out == 0.05 && code === Int8(1)
            else
                @test out ≈ (k < 5 ? 0.01k : 0.05 - 0.01(k - 10)) atol = 1e-12
                @test code === Int8(0)
            end
        end
        vector_integrator = DiscreteLimitedIntegrator(lower = SVector(-0.02, -0.02), upper = SVector(0.03, 0.03))
        vector_model = fed_by(Constant(SVector(1.0, -1.0)), vector_integrator)
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test signal(vector_sim, "c", :out) == SVector(0.03, -0.02)
        @test signal(vector_sim, "c", :saturation) === SVector{2, Int8}(1, -1)
        @test y_types(vector_integrator) == (out = SVector{2, Float64}, saturation = SVector{2, Int8})
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        @test !Redstone.has_stage(y_feedthrough, vector_integrator)
    end

    @testset "the limited discrete integrator publishes `s0` clamped into its limits at `t₀`, as a reset lands it (§5.3, D-313)" begin
        at_t₀(integrator) = (sim = Simulation(Group((; k = Constant(integrator.s0 .* 0.0), d = integrator);
                                               local_wires = ("k/y" => "d/u",)); Δt_frame = 1//10, Δt_base = 1//10);
                        init!(sim, set()); sim)
        above = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = 5.0))
        @test signal(above, "d", :out) === 0.5 && signal(above, "d", :saturation) === Int8(1)
        @test state(above, "d") === 0.5
        below = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = -3.0))
        @test signal(below, "d", :out) === -1.0 && signal(below, "d", :saturation) === Int8(-1)
        # The default `s0` is zero, which these limits leave out.
        default_s0 = at_t₀(DiscreteLimitedIntegrator(lower = 0.5, upper = 1.0))
        @test signal(default_s0, "d", :out) === 0.5 && signal(default_s0, "d", :saturation) === Int8(-1)
        # Inside the limits, and componentwise over an `SArray`.
        inside = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = 0.25))
        @test signal(inside, "d", :out) === 0.25 && signal(inside, "d", :saturation) === Int8(0)
        vector_integrator = at_t₀(DiscreteLimitedIntegrator(lower = SVector(-1, -1), upper = SVector(0.5, 0.5),
                                                       s0 = SVector(5.0, 0.25)))
        @test signal(vector_integrator, "d", :out) === SVector(0.5, 0.25)
        @test signal(vector_integrator, "d", :saturation) === SVector(Int8(1), Int8(0))
    end

    @testset "the discrete integrators' reset is a level: the state lands at the next tick, the output at the reset tick stale (§5.3, D-313)" begin
        h = 1//100
        for integrator in (DiscreteIntegrator(s0 = 0.5, reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 0.5, reset = true))
            @test u_types(integrator) == (u = Float64, reset = Bool)
            sim = Simulation(discrete_reset_model(integrator, h); Δt_frame = h, Δt_base = h)
            init!(sim, set())
            out = integrator isa DiscreteLimitedIntegrator ? (sim -> signal(sim, "d", :out)) : (sim -> signal(sim, "d"))
            # The flag rises at `5h`, where the output is still the integral, and
            # falls at `7h`, where the update first sums from `s0` again.
            for (t_plus, reset, value) in ((4h, false, 0.54), (h, true, 0.55), (h, true, 0.5), (h, false, 0.5),
                                           (h, false, 0.51), (h, false, 0.52))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "c") === reset
                @test out(sim) ≈ value atol = 1e-12
            end
            @test build(discrete_reset_model(integrator, h); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
        # The limited integrator's reset lands `s0` clamped.
        clamped = Simulation(held_reset_model(DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 2, reset = true), 1.0); Δt_frame = h, Δt_base = h)
        init!(clamped, set())
        step!(clamped; t_plus = h)
        @test signal(clamped, "i", :out) === 1.0 && signal(clamped, "i", :saturation) === Int8(1)
        vector_models = (held_reset_model(DiscreteIntegrator(s0 = SVector(0.0, 1.0), reset = true), SVector(1.0, -1.0)),
                         held_reset_model(DiscreteLimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1), reset = true), SVector(1.0, -1.0)))
        for model in vector_models
            @test build(model; activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
    end

    @testset "the rate limiter follows its input within two slews per tick and is feedthrough (§7.3, §5.3, D-313)" begin
        rising_sim = Simulation(limiter_model(0.0, 1.0); Δt_frame = 1//100, Δt_base = 1//100)
        init!(rising_sim, set())
        step!(rising_sim; t_plus = 1//10)
        @test signal(rising_sim, "c") == 0.02
        step!(rising_sim; t_plus = 1//100)
        @test signal(rising_sim, "c") == 0.04
        step!(rising_sim; t_plus = 1//4)
        @test signal(rising_sim, "c") ≈ 0.54 atol = 1e-12
        step!(rising_sim; t_plus = 1//4)
        @test signal(rising_sim, "c") == 1.0
        falling_sim = Simulation(limiter_model(1.0, 0.0); Δt_frame = 1//100, Δt_base = 1//100)
        init!(falling_sim, set())
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") == 0.95
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") ≈ 0.45 atol = 1e-12
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") == 0.0
        # `s0` is the previous output at the first tick, so `t₀` is one slew in.
        startup_sim = Simulation(fed_by(Constant(10.0), RateLimiter(rising = 2.0)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(startup_sim, set())
        @test signal(startup_sim, "c") == 0.02
        step!(startup_sim; t_plus = 1//100)
        @test signal(startup_sim, "c") == 0.04
        @test Redstone.has_stage(y_feedthrough, RateLimiter(rising = 1.0))
        @test !Redstone.has_stage(y_state, RateLimiter(rising = 1.0))
        err = failure(() -> build(feedback_loop(RateLimiter(rising = 1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        vector_model = fed_by(Constant(SVector(1.0, -1.0)),
                              RateLimiter(rising = 2.0, falling = 5.0, s0 = SVector(0.0, 0.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test isapprox(signal(vector_sim, "c"), SVector(0.22, -0.55); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        # The rates broadcast with `s0`, so each component slews at its own.
        rates_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)),
                                      RateLimiter(rising = SVector(2.0, 1.0), falling = SVector(5.0, 3.0))); Δt_frame = 1//100, Δt_base = 1//100)
        init!(rates_sim, set())
        step!(rates_sim; t_plus = 1//10)
        @test isapprox(signal(rates_sim, "c"), SVector(0.22, -0.33); atol = 1e-12)
    end

    @testset "the backlash holds its output inside its deadband, follows the input at half a width outside it, and is feedthrough (§7.3, §5.3, D-313)" begin
        sim = Simulation(backlash_model(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == 0.0
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.9 atol = 1e-12
        # 0.95 sits within 0.1 of 0.9, so the output holds.
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.9 atol = 1e-12
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.6 atol = 1e-12
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.6 atol = 1e-12
        # `s0` is the previous output at the first tick, so `t₀` already reads
        # within half a width of the input, or holds if it sat there.
        outside_sim = Simulation(fed_by(Constant(0.0), Backlash(width = 0.2, s0 = 0.5)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(outside_sim, set())
        @test signal(outside_sim, "c") ≈ 0.1 atol = 1e-12
        step!(outside_sim; t_plus = 1//100)
        @test signal(outside_sim, "c") ≈ 0.1 atol = 1e-12
        inside_sim = Simulation(fed_by(Constant(0.0), Backlash(width = 0.2, s0 = 0.05)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(inside_sim, set())
        @test signal(inside_sim, "c") == 0.05
        @test Redstone.has_stage(y_feedthrough, Backlash(width = 1.0))
        @test !Redstone.has_stage(y_state, Backlash(width = 1.0))
        err = failure(() -> build(feedback_loop(Backlash(width = 1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The deadband is componentwise, and a scalar width broadcasts with `s0`.
        vector_model = fed_by(Constant(SVector(1.0, -1.0)),
                              Backlash(width = SVector(0.2, 0.4), s0 = SVector(0.0, 0.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test isapprox(signal(vector_sim, "c"), SVector(0.9, -0.8); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        width_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)),
                                      Backlash(width = 0.2, s0 = SVector(0.0, 0.0))); Δt_frame = 1//100, Δt_base = 1//100)
        init!(width_sim, set())
        @test isapprox(signal(width_sim, "c"), SVector(0.9, -0.9); atol = 1e-12)
    end

    @testset "the Gaussian white noise is a pure function of its seed and tick, with the moments it claims (§7.3, §2.5, D-231, D-313)" begin
        sim = Simulation(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == Redstone.Library.gaussian(42, 0)
        @test Redstone.Library.gaussian(42, 0) ≈ 0.882248906222269 atol = 1e-12
        samples = [(step!(sim; t_plus = 1//100); signal(sim, "c")) for _ in 1:1000]
        @test samples == [Redstone.Library.gaussian(42, k) for k in 1:1000]
        # The store counts the ticks run, `t₀`'s included: the next sample's index.
        @test state(sim, "c") === UInt64(1001)
        sample_moments = moments(samples)
        @test abs(sample_moments.mean) < 0.1
        @test 0.9 < sqrt(sample_moments.variance) < 1.1
        # Replay reproduces the stream, and another seed is another stream.
        @test noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end] ===
              noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end]
        @test noise_samples(noise_model(GaussianWhiteNoise(seed = 43, σ = 1.0)), 10)[end] !=
              noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end]
        vector_noise = GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0))
        @test y_types(vector_noise) == SVector{2, Float64}
        vector_sim = Simulation(noise_model(vector_noise); Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test isapprox(signal(vector_sim, "c"), SVector(1.9884743323187353, -4.728511613462453); atol = 1e-12)
        # Three ticks on, `out` is sample 3, read over the sub-counters 6 and 7.
        for _ in 1:3
            step!(vector_sim; t_plus = 1//100)
        end
        @test signal(vector_sim, "c") ==
              SVector(1.0, -1.0) .+ SVector(1.0, 2.0) .* SVector(Redstone.Library.gaussian(7, 6), Redstone.Library.gaussian(7, 7))
        # A matrix is four components in column-major order: sample 3 reads the
        # sub-counters 12 to 15.
        matrix_noise = GaussianWhiteNoise(seed = 7, σ = SMatrix{2, 2}(1.0, 2.0, 3.0, 4.0))
        @test y_types(matrix_noise) == SMatrix{2, 2, Float64, 4}
        matrix_sim = Simulation(noise_model(matrix_noise); Δt_frame = 1//100, Δt_base = 1//100)
        init!(matrix_sim, set())
        for _ in 1:3
            step!(matrix_sim; t_plus = 1//100)
        end
        @test signal(matrix_sim, "c") ==
              SMatrix{2, 2}(1.0, 2.0, 3.0, 4.0) .* SMatrix{2, 2}(ntuple(i -> Redstone.Library.gaussian(7, 11 + i), 4))
        # A scalar pairs with a vector, `μ` defaults to the scale's zero, and
        # `Float32` widens.
        @test GaussianWhiteNoise(seed = 1, σ = SVector(1.0, 2.0)) isa GaussianWhiteNoise{SVector{2, Float64}}
        @test GaussianWhiteNoise(seed = 1, σ = SVector(1.0, 2.0)).μ == SVector(0.0, 0.0)
        @test GaussianWhiteNoise(seed = 1, μ = SVector(1.0, 2.0), σ = 1.0).σ == SVector(1.0, 1.0)
        @test GaussianWhiteNoise(seed = 1, σ = 1f0) isa GaussianWhiteNoise{Float64}
        # The first output of a SplitMix64 seeded with zero.
        @test Redstone.Library.splitmix(0, 0) == 0xe220a8397b1dcdaf
        stream_moments = moments([Redstone.Library.gaussian(42, k) for k in 0:999_999])
        @test abs(stream_moments.mean) < 0.005
        @test abs(stream_moments.variance - 1) < 0.01
        @test abs(stream_moments.kurtosis - 3) < 0.05
        @test Redstone.has_stage(y_state, vector_noise)
        @test !Redstone.has_stage(y_feedthrough, vector_noise)
        @test build(noise_integrator_model(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the noise's density form scales by the period (§7.3, §6.3)" begin
        # `psd = 4` reads `σ = 2 / sqrt(Δt)`: 20 at the base period and `sqrt(200)`
        # at twice it, where each sample is read at two base steps.
        for (rates, σ) in (((;), 20.0), ((c = Relative(2),), sqrt(200.0)))
            samples = noise_samples(noise_model(GaussianWhiteNoise(seed = 1, psd = 4.0); sample_times = rates), 20_000)
            @test abs(sqrt(moments(samples).variance) / σ - 1) < 0.03
        end
    end

    @testset "the discrete tier's phase bodies allocate nothing (§9.8)" begin
        standby_pid = DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 0.1, hold = true, tracking = true)
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (fed_by(Constant(1.0), DiscreteIntegrator()), feedback_loop(DiscreteIntegrator()),
                      discrete_limited_model(), limiter_model(0.0, 1.0),
                      discrete_reset_model(DiscreteIntegrator(s0 = 0.5, reset = true), 1//100),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 0.5, reset = true), 1//100),
                      fed_by(Constant(SVector(1.0, -1.0)), UnitDelay(SVector(0.0, 0.0))),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(1.0, 0.5), after = SVector(-1.0, -0.5)),
                             DiscreteLimitedIntegrator(lower = SVector(-0.03, -0.03), upper = SVector(0.05, 0.05))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             RateLimiter(rising = 2.0, falling = 5.0, s0 = SVector(0.0, 1.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             RateLimiter(rising = SVector(2.0, 1.0), falling = SVector(5.0, 3.0), s0 = SVector(0.0, 1.0))),
                      backlash_model(),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             Backlash(width = SVector(0.2, 0.4), s0 = SVector(0.0, 1.0))),
                      discrete_reset_model(DiscreteIntegrator(s0 = SVector(0.5, 0.5), reset = true), 1//100;
                                           input = SVector(1.0, -1.0)),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1),
                                                                     s0 = SVector(0.5, 0.5), reset = true), 1//100;
                                           input = SVector(1.0, -1.0)),
                      fed_by(Constant(1.0), Delay(K = 50, v0 = 0.0)),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0))),
                      window_model(50),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0), taps = true)),
                      fed_by(Constant(1.0), scalar_hold()),
                      fed_by(Constant(1.0), DiscretizedStateSpace(; scalar_direct()...)),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system())),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system(D = two_state_direct()))),
                      hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5)),
                      hold_pair_model((4,), (1, 1.2, 4), second_order()),
                      hold_pair_model((1, 2), (1, 5), FirstOrderLag(τ = 0.5)),
                      fed_by(Constant(1.0), DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;])),
                      fed_by(Constant(1.0), DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_discrete()),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_discrete(D = two_state_direct())),
                      fed_by(Constant(1.0), DiscreteTransferFunction(num = (0.5,), den = (1, -0.5))),
                      fed_by(Constant(1.0), DiscreteTransferFunction(num = (1, -0.9), den = (1, -0.5))),
                      pid_single_loop(DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0,
                                                  u_min = -1.0, u_max = 1.0)),
                      vector_pid_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      vector_standby_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                                  hold = true, tracking = true),
                      discrete_pid_cascade(hold = true),
                      tracker_loop(DiscreteLQRTracker(; tracker_loop_gains()...)),
                      noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)),
                      noise_model(GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0)))))...,
                 (standby_siblings(standby_pid, standby_pid, DiscreteIntegrator(); delay = true), (mode = false,)),
                 (tracker_cascade(), (mode = false,)))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set(u = inputs))
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the freeze drops the partials, and nothing else (§13.7, D-312)" begin
        sim = Simulation(freeze_model(); Δt_frame = 1//10)
        init!(sim, combine(at("p", condition(Pendulum(); θ = 0.3)), set(u = (τ = 0.0,))))
        @test signal(sim, "f") == signal(sim, "p", :θ) == 0.3
        linearization = linearize(sim, taps(x = (θ = get_state("p", :θ), ω = get_state("p", :ω)),
                                            u = (τ = get_input_face(:τ),),
                                            y = (direct = get_output_face(:direct), frozen = get_output_face(:frozen))))
        @test linearization.y_labels == (:direct, :frozen)
        @test isapprox(linearization.C[1, :], [1, 0]; atol = 1e-12)
        @test iszero(linearization.C[2, :])
        # Its purpose (§13.7, D-266): unfrozen, this wire is refused with `WalkingFaceAtFrozenEntry`.
        model = Group((; p = Pendulum(), f = Freeze{Float64}(), e = PinnedEntry());
                      local_wires = ("p/θ" => "f/u", "f/y" => "e/u"), input_wires = ("τ" => "p/u",))
        @test build(model; activations = (Float64, LinearizeDual)) isa Build
        # `V` is a `Float64` or an `SArray` of `Float64`, constrained at the type.
        @test_throws TypeError Freeze{Float32}
        @test_throws TypeError Freeze{HeightField}
    end

    @testset "a `Constant` spells the zero contributor into either entry (§6.2, D-312)" begin
        @test y_types(Constant(0.0)) == Pinned{Float64}
        for consumer in (RealEntry(), PinnedEntry())
            model = Group((; k = Constant(0.0), e = consumer); local_wires = ("k/y" => "e/u",))
            @test build(model) isa Build
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
        end
    end

    @testset "the stop request publishes its flag off its input, pinned, with its reason (§13.7, D-316)" begin
        for (value, flag) in ((true, STOP_REQUESTED), (false, NO_STOP))
            sim = Simulation(requested(value, "x"); Δt_frame = 1//100)
            init!(sim, set())
            @test signal(sim, "stop") === flag
            step!(sim; t_plus = 1//100)
            @test signal(sim, "stop") === flag
        end
        @test stop_reason(StopRequest(reason = "x")) == "x"
        @test stop_reason(StopRequest()) == ""
        # Pinned: under `Dual` the cell is still a `StopFlag`, in its own buffer.
        linearize_build = build(requested(true, "x"); activations = (Float64, LinearizeDual))
        @test linearize_build isa Build
        @test (StopFlag => 1) in activation(linearize_build, LinearizeDual).layout.sizes
    end

    @testset "the sum model's phase bodies allocate nothing (§9.8)" begin
        sim = Simulation(sum_model(); Δt_frame = 1//100, Δt_base = 1//100)
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end
    end

    @testset "the integrator integrates its input, scalar or vector, and linearizes to A = 0, B = 1 (§13.7, §7.2)" begin
        sim = Simulation(integrator_model(1.0, 2.0); Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 0.5)
        @test state(sim, "i") ≈ 2.0 atol = 1e-12
        @test signal(sim, "i") == state(sim, "i")
        vector_sim = Simulation(integrator_model(SVector(0.0, 1.0), SVector(1.0, -1.0)); Δt_frame = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 0.5)
        @test isapprox(state(vector_sim, "i"), SVector(0.5, 0.5); atol = 1e-12)
        linearization = component_linearization(Integrator())
        @test isapprox(linearization.A, [0.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
    end

    @testset "the integrator's reset form adds the `Bool` input `reset` beside `u` and declares one event, `reset` (§2.3, §3.1, §5.3, D-141, D-437)" begin
        @test u_types(Integrator(reset = true)) == (u = Float64, reset = Bool)
        @test u_types(Integrator()) == Float64
        @test y_types(Integrator(reset = true)) == Float64
        @test only(row for row in build(pulse_reset_model(true)).events.components if row.path == "i").policies ===
              (reset = :non_localized,)
        @test m_init(Integrator(reset = true)) === nothing
        @test only(row for row in build(integrator_model(1.0, 2.0)).events.components if row.path == "i").policies ===
              NamedTuple()
        @test m_init(Integrator()) === nothing
        for localized in (true, false)
            @test build(pulse_reset_model(localized); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
    end

    @testset "a rising `reset` writes `x0` once, on the boundary the step's event makes, and again at the next rise (§3.1, §5.3, §10.6, D-141)" begin
        h = 1//10
        bracket_width = Simulation(pulse_reset_model(true); Δt_frame = h).model.deployment.localization_tol * h    # in time (§10.4)
        # At t = 0.2, 0.3, 0.5, 0.8 and 1.0: the localized steps reset at 0.25
        # and 0.85, the non-localized ones at the boundaries 0.3 and 0.9.
        for (localized, expected, atol) in ((true, (0.7, 0.55, 0.75, 1.05, 0.65), bracket_width),
                                            (false, (0.7, 0.5, 0.7, 1.0, 0.6), 1e-12))
            sim = Simulation(pulse_reset_model(localized); Δt_frame = h)
            init!(sim, set())
            for (t_plus, x) in zip((2h, h, 2h, 3h, 2h), expected)
                step!(sim; t_plus = t_plus)
                @test state(sim, "i") ≈ x atol = atol
            end
        end
        # A `reset` holding at t₀ fires at boundary zero, over the condition's
        # state, and only there.
        held = Simulation(Group((; k = Constant(1.0), r = Constant(true), i = Integrator(x0 = 0.5, reset = true));
                                local_wires = ("k/y" => "i/u", "r/y" => "i/reset")); Δt_frame = h)
        init!(held, at("i", set(x = 2.0)))
        @test state(held, "i") === 0.5
        step!(held; t_plus = 3h)
        @test state(held, "i") ≈ 0.8 atol = 1e-12
    end

    @testset "the reset form linearizes as the plain one about a held `reset`, which no tap can seed (§14.10, D-168)" begin
        sim = Simulation(reset_root_model(); Δt_frame = 1//100)
        init!(sim, set(u = (in = 0.0, reset = false)))
        linearization = linearize(sim, taps(x = (q = get_state("c"),), u = (in = get_input_face(:in),)))
        @test isapprox(linearization.A, [0.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (q = get_state("c"),),
                                                              u = (in = get_input_face(:in), r = get_input_face(:reset)))))))
        @test d isa TapResolution && d.reason === :unseedable && d.tap === :u && d.declared === Bool
    end

    @testset "the limited integrator's reset lands `x0` with its code: inside free, on or beyond a limit saturated (§3.1, §5.3, §10.6, D-141)" begin
        integrator = LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true)
        @test u_types(integrator) == (u = Float64, reset = Bool)
        policies = only(row for row in build(pulse_reset_model(true; integrator = integrator)).events.components if row.path == "i").policies
        @test length(policies) == 5 && policies.reset === :non_localized
        h = 1//10
        bracket_width = Simulation(pulse_reset_model(true; integrator = integrator); Δt_frame = h).model.deployment.localization_tol * h
        # At t = 0.2, 0.3, 0.5, 0.8 and 1.0: the resets land as the integrator's,
        # the integrator saturates at 0.8, and the second reset frees it from
        # the limit.
        for (localized, expected, atol) in ((true, (0.7, 0.55, 0.75, 1.0, 0.65), bracket_width),
                                            (false, (0.7, 0.5, 0.7, 1.0, 0.6), 1e-12)),
            leaves_localized in (true, false)
            limited = LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true, localized = leaves_localized)
            sim = Simulation(pulse_reset_model(localized; integrator = limited); Δt_frame = h)
            init!(sim, set())
            for (t_plus, x, code) in zip((2h, h, 2h, 3h, 2h), expected, (0, 0, 0, 1, 0))
                step!(sim; t_plus = t_plus)
                @test state(sim, "i") ≈ x atol = atol
                @test modes(sim, "i") === Int8(code)
            end
        end
        # A reset onto the limit, and one beyond it, land clamped and saturated
        # over the condition's state, and stay there under an outward input.
        for x0 in (1.0, 2.0)
            held = Simulation(held_reset_model(LimitedIntegrator(lower = 0, upper = 1, x0 = x0, reset = true), 1.0); Δt_frame = h)
            init!(held, at("i", set(x = 0.2)))
            @test state(held, "i") === 1.0 && modes(held, "i") === Int8(1)
            step!(held; t_plus = 3h)
            @test state(held, "i") === 1.0 && modes(held, "i") === Int8(1)
        end
        # A reset arriving while the integrator sits saturated from t₀ lands
        # `x0` clamped with its code: no hit event follows to repair either,
        # since the hit guard held already.
        for x0 in (1.0, 2.0)
            saturated = Simulation(pulse_reset_model(true; integrator = LimitedIntegrator(lower = 0, upper = 1, x0 = x0, reset = true)); Δt_frame = h)
            init!(saturated, set())
            step!(saturated; t_plus = 3h)
            @test state(saturated, "i") === 1.0 && modes(saturated, "i") === Int8(1)
        end
        for leaves_localized in (true, false)
            vector_integrator = LimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1), x0 = SVector(0.5, 2.0),
                                             reset = true, localized = leaves_localized)
            @test build(held_reset_model(vector_integrator, SVector(1.0, 1.0)); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
            # Component 2 lands on its limit under an outward input, so it stays there.
            vector_sim = Simulation(held_reset_model(vector_integrator, SVector(1.0, 1.0)); Δt_frame = h)
            init!(vector_sim, at("i", set(x = SVector(0.2, 0.2))))
            @test state(vector_sim, "i") === SVector(0.5, 1.0) && modes(vector_sim, "i") === SVector{2, Int8}(0, 1)
            step!(vector_sim; t_plus = h)
            @test isapprox(state(vector_sim, "i"), SVector(0.6, 1.0); atol = 1e-12) && modes(vector_sim, "i") === SVector{2, Int8}(0, 1)
            # An inward input frees the component its reset landed on the limit.
            inward = Simulation(held_reset_model(vector_integrator, SVector(1.0, -1.0)); Δt_frame = h)
            init!(inward, at("i", set(x = SVector(0.2, 0.2))))
            @test modes(inward, "i") === SVector{2, Int8}(0, 0)
        end
        # The reset forms keep their output from stage 1, so they break a loop.
        for form in (integrator, DiscreteIntegrator(reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, reset = true))
            @test !Redstone.has_stage(y_feedthrough, form)
            @test build(reset_feedback_loop(form)) isa Build
        end
    end

    @testset "the reset model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        vector_limits = (lower = SVector(0, 0), upper = SVector(1, 1), x0 = SVector(0.5, 0.5))
        for localized in (true, false),
            (integrator, input) in ((Integrator(x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true, localized = false), 1.0),
                               (Integrator(x0 = SVector(0.5, 0.5), reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true, localized = false), SVector(1.0, -1.0)))
            sim = Simulation(pulse_reset_model(localized; integrator = integrator, input = input); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the lag relaxes to its input at 1/τ, and linearizes to A = -1/τ, B = 1/τ (§13.7, §7.2)" begin
        sim = Simulation(lag_model(1.0); Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1.0)
        @test state(sim, "l") ≈ 1 - exp(-2) rtol = 1e-7
        @test signal(sim, "l") == state(sim, "l")
        vector_sim = Simulation(lag_model(SVector(1.0, -2.0)); Δt_frame = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1.0)
        @test isapprox(state(vector_sim, "l"), (1 - exp(-2)) * SVector(1.0, -2.0); rtol = 1e-7)
        # `τ` broadcasts with `x0`, so each component relaxes at its own rate.
        rates_sim = Simulation(vector_lag_model(); Δt_frame = 1//100)
        init!(rates_sim, set())
        step!(rates_sim; t_plus = 1.0)
        @test isapprox(state(rates_sim, "l"), SVector(1 - exp(-2), -2 * (1 - exp(-4))); rtol = 1e-7)
        linearization = component_linearization(FirstOrderLag(τ = 0.5))
        @test isapprox(linearization.A, [-2.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [2.0;;]; atol = 1e-12)
        # The time constant is made `Float64` whatever the keyword's type.
        @test FirstOrderLag(τ = 1) isa FirstOrderLag{Float64}
    end

    @testset "the state space linearizes to its own matrices at any operating point, over scalar or vector ports (§13.7, §14.10, D-313)" begin
        sim = Simulation(linear_root_model(two_state_system()); Δt_frame = 1//100)
        init!(sim, set(u = (in = SVector(1.0, -1.0),)))
        step!(sim; t_plus = 0.3)
        linearization = linearize(sim, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                            u = (in1 = get_input_face("in[1]"), in2 = get_input_face("in[2]")),
                                            y = (out1 = get_output_face("out[1]"), out2 = get_output_face("out[2]"))))
        @test isapprox(linearization.A, [-1 0.5; 0 -2]; atol = 1e-12)
        @test isapprox(linearization.B, [1 0.5; 0 1]; atol = 1e-12)
        @test isapprox(linearization.C, [1 2; 0 1]; atol = 1e-12)
        @test isapprox(linearization.D, zeros(2, 2); atol = 1e-12)
        # The bare state's headless `"[1]"` is its field `x` stepped, the one site (D-438).
        headed = linearize(sim, taps(x = (q1 = get_state("c", "x[1]"), q2 = get_state("c", "x[2]")),
                                     u = (in1 = get_input_face("in[1]"), in2 = get_input_face("in[2]")),
                                     y = (out1 = get_output_face("out[1]"), out2 = get_output_face("out[2]"))))
        @test (headed.A, headed.B, headed.C, headed.D) ==
              (linearization.A, linearization.B, linearization.C, linearization.D)
        # The state is an `SVector` at every size, so a scalar system's tap
        # takes an index step.
        scalar_sim = Simulation(fed(StateSpace(A = [-2.0;;], B = [3.0;;], C = [1.0;;])); Δt_frame = 1//100)
        init!(scalar_sim, set(u = (in = 0.0,)))
        scalar_linearization = linearize(scalar_sim, taps(x = (q = get_state("c", "[1]"),),
                                                          u = (in = get_input_face(:in),)))
        @test isapprox(scalar_linearization.A, [-2.0;;]; atol = 1e-12)
        @test isapprox(scalar_linearization.B, [3.0;;]; atol = 1e-12)
        # The ports are scalars one wide and `SVector`s wider, by the matrix shapes.
        scalar_system = StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;])
        @test u_types(scalar_system) == Float64 && y_types(scalar_system) == Float64
        @test u_types(two_state_system()) == SVector{2, Float64}
        @test y_types(two_state_system()) == SVector{2, Float64}
        single_output = StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2])
        @test u_types(single_output) == SVector{2, Float64} && y_types(single_output) == Float64
    end

    @testset "the direct term picks the stage: `D = 0` breaks the loop, `D ≠ 0` closes an algebraic cycle (§5.3, §5.5, D-313)" begin
        @test build(feedback_loop(0.0)) isa Build
        err = failure(() -> build(feedback_loop(1.0)))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        @test StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]) isa StateSpace{1, 1, 1, true}
        @test StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;]) isa StateSpace{1, 1, 1, false}
    end

    @testset "the state space runs from `x0` and walks under `Dual` (§7.2, §13.7)" begin
        scalar_model = fed_by(Constant(1.0), StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], x0 = 2))
        sim = Simulation(scalar_model; Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1.0)
        @test state(sim, "c")[1] ≈ 1 + exp(-1) rtol = 1e-7
        @test signal(sim, "c") == state(sim, "c")[1]
        @test build(scalar_model; activations = (Float64, LinearizeDual)) isa Build
        @test build(fed_by(Constant(SVector(1.0, -1.0)), two_state_system()); activations = (Float64, LinearizeDual)) isa Build
        @test build(linear_root_model(two_state_system()); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the transfer function realizes in controllable canonical form, the direct term split off (§13.7, D-313)" begin
        for (transfer_function, A, B, C, D, parameters) in
                ((lag_form(), [-2.0;;], [1.0;;], [2.0;;], [0.0;;], (1, false, 1, 2, 1)),
                 (lead_lag(), [-5.0;;], [1.0;;], [-3.0;;], [1.0;;], (1, true, 2, 2, 1)),
                 (second_order(), [0.0 1.0; -4.0 -1.2], [0.0; 1.0;;], [4.0 0.0], [0.0;;], (2, false, 1, 3, 4)))
            system = Redstone.Library.realization(transfer_function)
            @test system.A == A
            @test system.B == B
            @test system.C == C
            @test system.D == D
            @test typeof(transfer_function) === TransferFunction{parameters...}
        end
        # The class follows the true degree, so a leading zero in `num` is strictly proper.
        @test TransferFunction(num = (0, 1), den = (1, 5)) isa TransferFunction{1, false}
    end

    @testset "the transfer function of the lag matches `FirstOrderLag` (§13.7)" begin
        sim = Simulation(lag_pair_model(); Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 0.3)
        @test signal(sim, "tf") ≈ signal(sim, "l") rtol = 1e-12
        step!(sim; t_plus = 0.7)
        @test signal(sim, "tf") ≈ signal(sim, "l") rtol = 1e-12
        # The realized state is the lag's scaled by `τ`.
        @test state(sim, "tf")[1] ≈ 0.5 * state(sim, "l") rtol = 1e-12
        @test build(lag_pair_model(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the lead-lag and the second-order system linearize to their transfer functions (§14.10, D-313)" begin
        sim = Simulation(linear_root_model(lead_lag()); Δt_frame = 1//100)
        init!(sim, set(u = (in = 0.0,)))
        linearization = linearize(sim, taps(x = (q = get_state("c", "[1]"),), u = (in = get_input_face(:in),),
                                            y = (out = get_output_face(:out),)))
        @test isapprox(linearization.A, [-5.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
        @test isapprox(linearization.C, [-3.0;;]; atol = 1e-12)
        @test isapprox(linearization.D, [1.0;;]; atol = 1e-12)
        second_sim = Simulation(linear_root_model(second_order()); Δt_frame = 1//100)
        init!(second_sim, set(u = (in = 0.0,)))
        (; A, B, C, D) = linearize(second_sim, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                                    u = (in = get_input_face(:in),), y = (out = get_output_face(:out),)))
        for s in (0, im, 2im, 1 + 3im)
            H = (C * ((s * I - A) \ B) + D)[1]
            @test abs(H - 4 / (s^2 + 1.2s + 4)) < 1e-12
        end
    end

    @testset "the transfer function starts at rest or at the steady state for `u0`, and refuses an improper function or an origin pole with `u0` (§13.7)" begin
        sim = Simulation(linear_root_model(TransferFunction(num = (1,), den = (0.5, 1), u0 = 3.0)); Δt_frame = 1//100)
        init!(sim, set(u = (in = 3.0,)))
        @test signal(sim, "c") == 3.0
        step!(sim; t_plus = 1.0)
        @test signal(sim, "c") ≈ 3.0 rtol = 1e-12
        # A pole at the origin starts at rest.
        origin_pole = TransferFunction(num = (1,), den = (1, 0))
        @test origin_pole isa TransferFunction{1, false}
        origin_sim = Simulation(fed_by(Constant(1.0), origin_pole); Δt_frame = 1//100)
        init!(origin_sim, set())
        step!(origin_sim; t_plus = 1.0)
        @test signal(origin_sim, "c") ≈ 1.0 rtol = 1e-12
        @test_throws ArgumentError TransferFunction(num = (1, 1, 1), den = (1, 1))
        @test_throws ArgumentError TransferFunction(num = (1,), den = (1, 0), u0 = 1.0)
        @test_throws ArgumentError TransferFunction(num = (1,), den = (0, 1))
        # The message is matched: both inputs threw Julia's own `ArgumentError`
        # before the explicit refusal existed.
        @test_throws "order zero" TransferFunction(num = (2,), den = (1,))
        @test_throws "order zero" TransferFunction(num = (), den = ())
    end

    @testset "the zero-pole spelling expands to the coefficients on all three transfer functions, and refuses a mixed spelling, an unpaired complex root, a gain that is not real and more zeros than poles (§13.7, D-313)" begin
        # The lead-lag `(s + 2)/(s + 5)` from its roots.
        zero_pole = TransferFunction(zeros = (-2,), poles = (-5,))
        @test zero_pole.num == lead_lag().num && zero_pole.den == lead_lag().den
        @test Redstone.Library.realization(zero_pole) == Redstone.Library.realization(lead_lag())
        # The second-order `4/(s² + 1.2s + 4)` from its conjugate pair, `zeros` left out.
        pole = -0.6 + sqrt(3.64)im
        resonant = TransferFunction(poles = (pole, conj(pole)), gain = 4)
        @test resonant.num == (4.0,)
        @test collect(resonant.den) ≈ [1.0, 1.2, 4.0] atol = 1e-12
        @test resonant isa TransferFunction{2, false}
        # The gain scales the numerator alone, vectors qualify, and `u0` reaches `G(0) u0`.
        scaled = TransferFunction(zeros = [-1], poles = [-2, -3], gain = 6, u0 = 2.0)
        @test scaled.num == (6.0, 6.0) && scaled.den == (1.0, 5.0, 6.0)
        sim = Simulation(linear_root_model(scaled); Δt_frame = 1//100)
        init!(sim, set(u = (in = 2.0,)))
        @test signal(sim, "c") ≈ 2.0 rtol = 1e-12
        # The discrete pair take the same spelling, the roots in `z` and in `s`.
        in_z = DiscreteTransferFunction(zeros = (0.9,), poles = (0.5,))
        @test in_z.num == (1.0, -0.9) && in_z.den == (1.0, -0.5)
        @test_throws ArgumentError DiscreteTransferFunction(poles = (1.0,), u0 = 1.0)
        # Twenty conjugate pairs on the unit circle expand to real coefficients, where a check
        # on the expansion's imaginary parts reads a residue 7500 times its tolerance, and one
        # root moved by `1e-6` leaves its partner unmatched.
        circle = [exp(im * π * k / 21) for k in 1:20]
        @test DiscreteTransferFunction(poles = [circle; conj.(circle)]) isa DiscreteTransferFunction{40, false}
        @test_throws ArgumentError DiscreteTransferFunction(poles = [circle; conj.(circle[1:end-1]); conj(circle[end]) + 1e-6])
        # Each refusal names the spelling it saw.
        @test_throws "without `poles`" TransferFunction(zeros = (-1,))
        @test_throws "zeros over" TransferFunction(zeros = (-1, -2), poles = (-3,))
        held_lead_lag = DiscretizedTransferFunction(zeros = (-2,), poles = (-5,))
        @test held_lead_lag.num == (1.0, 2.0) && held_lead_lag.den == (1.0, 5.0)
        @test Redstone.Library.held(held_lead_lag) == Redstone.Library.held(DiscretizedTransferFunction(num = (1, 2), den = (1, 5)))
        for spelling in ((num = (1,), den = (1, 2), poles = (-2,)), (num = (1,), den = (1, 2), gain = 2.0),
                         (zeros = (-1,),), (gain = 2.0,), (;), (poles = (),),
                         (poles = (-1 + 1im, -2),), (zeros = (-1 + 1im, -1 + 1im), poles = (-2, -3)),
                         (zeros = (-1, -2), poles = (-3,)), (poles = (-2,), gain = [1, 2]),
                         (poles = (-2,), gain = 2im))
            @test_throws ArgumentError TransferFunction(; spelling...)
            @test_throws ArgumentError DiscreteTransferFunction(; spelling...)
            @test_throws ArgumentError DiscretizedTransferFunction(; spelling...)
        end
    end

    @testset "the transfer function's stage follows its degree, and it declares no stage of its own (§5.3, D-313)" begin
        @test build(feedback_loop(lag_form())) isa Build
        err = failure(() -> build(feedback_loop(lead_lag())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The only stages are the arms on `AbstractLinearSystem`, picked by `FT`.
        @test !Redstone.has_stage(y_feedthrough, lag_form())
        @test !Redstone.has_stage(y_state, lead_lag())
    end

    @testset "the linear systems' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (fed_by(Constant(SVector(1.0, -1.0)), two_state_system()),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_system(D = two_state_direct())),
                      feedback_loop(0.0), fed_by(Constant(1.0), StateSpace(; scalar_direct()...)),
                      fed_by(Constant(1.0), lag_form()), lead_lag_loop(), lag_model(SVector(1.0, -1.0)),
                      vector_lag_model())
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//100)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the pair in `z` mirrors the continuous pair over `AbstractDiscreteLinearSystem`, with `D` picking the stage (§13.7, §5.3, D-313)" begin
        system = DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;])
        @test typeof(system) === DiscreteStateSpace{1, 1, 1, false, 1, 1, 1, 1}
        sim = Simulation(fed_by(Constant(1.0), system); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 5//100)
        @test signal(sim, "c") == 2(1 - 0.5^5)
        @test build(fed_by(Constant(1.0), system); activations = (Float64, LinearizeDual)) isa Build
        @test build(feedback_loop(system)) isa Build
        err = failure(() -> build(feedback_loop(DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The initial state is `s0`, the discrete tier's letter, checked as `StateSpace`'s `x0` is.
        @test s_init(DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], s0 = 4)) === SVector(4.0)
        @test_throws ArgumentError("`s0` has length 2 where `A` asks for 1") DiscreteStateSpace(
            A = [0.5;;], B = [1.0;;], C = [1.0;;], s0 = [1.0, 2.0])
        two_state = DiscreteStateSpace(A = [0.5 0.1; 0 0.8], B = [1 0; 0 1], C = [1 0; 0 1])
        @test u_types(two_state) == SVector{2, Float64} && y_types(two_state) == SVector{2, Float64}
        two_state_model = fed_by(Constant(SVector(1.0, 1.0)), two_state)
        two_state_sim = Simulation(two_state_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(two_state_sim, set())
        step!(two_state_sim; t_plus = 3//100)
        @test isapprox(signal(two_state_sim, "c"), SVector(1.98, 2.44); atol = 1e-12)
        @test build(two_state_model; activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the discrete transfer function realizes in `z`, starts at `G(1) u0` and refuses a pole at `z = 1` with `u0` by tolerance (§13.7, D-313)" begin
        strict = DiscreteTransferFunction(num = (0.5,), den = (1, -0.5))
        system = Redstone.Library.held(strict)
        @test system.A == [0.5;;] && system.B == [1.0;;] && system.C == [0.5;;] && system.D == [0.0;;]
        @test typeof(strict) === DiscreteTransferFunction{1, false, 1, 2, 1}
        sim = Simulation(fed_by(Constant(1.0), strict); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 5//100)
        @test signal(sim, "c") == 0.96875
        @test build(fed_by(Constant(1.0), strict); activations = (Float64, LinearizeDual)) isa Build
        # The steady state solves `(I - A) q = B u0`, so `out` starts at `G(1) u0`.
        steady = DiscreteTransferFunction(num = (0.5,), den = (1, -0.5), u0 = 2.0)
        @test Redstone.Library.held(steady).s0 == SVector(4.0)
        steady_sim = Simulation(fed_by(Constant(2.0), steady); Δt_frame = 1//100, Δt_base = 1//100)
        init!(steady_sim, set())
        @test signal(steady_sim, "c") == 2.0
        step!(steady_sim; t_plus = 1)
        @test signal(steady_sim, "c") == 2.0
        # At this pole `I - A` differs from `A`, which the pole at 0.5 cannot show.
        slow = DiscreteTransferFunction(num = (0.2,), den = (1, -0.8), u0 = 2.0)
        @test isapprox(Redstone.Library.held(slow).s0, SVector(10.0); atol = 1e-12)
        slow_sim = Simulation(fed_by(Constant(2.0), slow); Δt_frame = 1//100, Δt_base = 1//100)
        init!(slow_sim, set())
        @test signal(slow_sim, "c") ≈ 2.0 atol = 1e-12
        proper = DiscreteTransferFunction(num = (1, -0.9), den = (1, -0.5))
        @test typeof(proper) === DiscreteTransferFunction{1, true, 2, 2, 1}
        # The third denominator sums to about 5.6e-17, which an exact test would pass.
        for den in ((1, -1), (1, -0.7, -0.3), (1, -1.5, 0.5))
            @test_throws ArgumentError DiscreteTransferFunction(num = (1,), den = den, u0 = 1.0)
        end
        @test build(fed(DiscreteTransferFunction(num = (1,), den = (1, -1)))) isa Build
        @test !Redstone.has_stage(y_feedthrough, strict)
        @test !Redstone.has_stage(y_state, proper)
    end

    @testset "the zero-order hold reproduces the exact solution at every period and keeps the class (§6.3, §8.7, §13.7, D-313)" begin
        for sample_times in ((;), (c = Relative(2),))
            sim = Simulation(fed_by(Constant(1.0), scalar_hold(); sample_times); Δt_frame = 1//100, Δt_base = 1//100)
            init!(sim, set())
            step!(sim; t_plus = 1)
            @test signal(sim, "c") ≈ 1 - exp(-1) atol = 1e-12
        end
        from_x0 = Simulation(fed_by(Constant(1.0), scalar_hold(x0 = 2.0)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(from_x0, set())
        step!(from_x0; t_plus = 1)
        @test signal(from_x0, "c") ≈ 1 + exp(-1) atol = 1e-12
        (; A, B) = Redstone.Library.realization(scalar_hold(), 0.01)
        @test A[1] ≈ exp(-0.01) && B[1] ≈ 1 - exp(-0.01)
        # The two-state hold against the continuous system it wraps, RK4 at the
        # same h.
        hold_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system()));
                              Δt_frame = 1//100, Δt_base = 1//100)
        continuous_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)), two_state_system()); Δt_frame = 1//100)
        for sim in (hold_sim, continuous_sim)
            init!(sim, set())
            step!(sim; t_plus = 3//10)
        end
        @test isapprox(signal(hold_sim, "c"), signal(continuous_sim, "c"); atol = 1e-8)
        lag_sim = Simulation(hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(lag_sim, set())
        step!(lag_sim; t_plus = 1)
        @test signal(lag_sim, "d") ≈ 1 - exp(-2) atol = 1e-12
        @test signal(lag_sim, "d") ≈ signal(lag_sim, "c") atol = 1e-8
        slow_sim = Simulation(hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5);
                                              sample_times = (d = Relative(5),)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(slow_sim, set())
        step!(slow_sim; t_plus = 1)
        @test signal(slow_sim, "d") ≈ 1 - exp(-2) atol = 1e-12
        steady_sim = Simulation(fed_by(Constant(3.0), DiscretizedTransferFunction(num = (1,), den = (0.5, 1), u0 = 3.0));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(steady_sim, set())
        @test signal(steady_sim, "c") == 3.0
        step!(steady_sim; t_plus = 1)
        @test signal(steady_sim, "c") ≈ 3.0 rtol = 1e-12
        second_sim = Simulation(hold_pair_model((4,), (1, 1.2, 4), second_order()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(second_sim, set())
        step!(second_sim; t_plus = 1)
        @test signal(second_sim, "d") ≈ signal(second_sim, "c") atol = 1e-9
        # The class is the continuous one: the lag breaks a loop, the lead-lag closes one.
        lag = DiscretizedTransferFunction(num = (1,), den = (0.5, 1))
        lead_lag_hold = DiscretizedTransferFunction(num = (1, 2), den = (1, 5))
        @test typeof(lag) === DiscretizedTransferFunction{1, false, 1, 2, 1}
        @test typeof(lead_lag_hold) === DiscretizedTransferFunction{1, true, 2, 2, 1}
        @test build(feedback_loop(lag); activations = (Float64, LinearizeDual)) isa Build
        err = failure(() -> build(feedback_loop(lead_lag_hold)))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        @test !Redstone.has_stage(y_feedthrough, lag)
        @test !Redstone.has_stage(y_state, lead_lag_hold)
        @test_throws ArgumentError DiscretizedTransferFunction(num = (1,), den = (1, 0), u0 = 1.0)
    end

    @testset "the localized step jumps at the crossing (§2.3, §10.4, D-179)" begin
        sim = Simulation(step_model(Step(t_step = 0.25)); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.2)
        @test signal(sim, "s") == 0.0 && state(sim, "i") == 0.0
        step!(sim; t_plus = 0.1)
        bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
        @test state(sim, "i") ≈ 0.05 atol = bracket_width
        @test signal(sim, "s") == 1.0
        @test step_events(step_model(Step(t_step = 0.25))).policies === (fire = :localized,)
    end

    @testset "the non-localized step jumps at the first boundary at or after `t_step` (§2.3, §10.4, D-179)" begin
        sim = Simulation(step_model(Step(t_step = 0.25, localized = false)); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.2)
        @test signal(sim, "s") == 0.0
        step!(sim; t_plus = 0.1)
        @test state(sim, "i") == 0.0    # nothing lands inside the step
        @test signal(sim, "s") == 1.0
        step!(sim; t_plus = 0.1)
        @test state(sim, "i") ≈ 0.1 atol = 1e-12
        @test step_events(step_model(Step(t_step = 0.25, localized = false))).policies === (fire = :non_localized,)
    end

    @testset "a step at or before t₀ publishes `after` from boundary zero (§10.6)" begin
        for localized in (true, false), t_step in (0.0, -1.0)
            sim = Simulation(single(Step(t_step = t_step, localized = localized)); Δt_frame = 1//10)
            init!(sim, set())
            @test modes(sim, "c") && signal(sim, "c") == 1.0
        end
    end

    @testset "the step switches a vector, and its keywords broadcast (§13.7)" begin
        @test y_types(Step(t_step = 1.0)) == Pinned{Float64}    # D-312
        source = Step(t_step = 0.25, before = SVector(0.0, 0.0), after = SVector(1.0, -1.0))
        sim = Simulation(single(source); Δt_frame = 1//10)
        init!(sim, set())
        @test signal(sim, "c") == SVector(0.0, 0.0)
        step!(sim; t_plus = 0.3)
        @test signal(sim, "c") == SVector(1.0, -1.0)
        @test Step(t_step = 0.25, after = 2) isa Step{Float64, true}
        @test build(step_model(Step(t_step = 0.25)); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the step model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false), (before, after) in ((0.0, 1.0), (SVector(0.0, 0.0), SVector(1.0, -1.0)))
            source = Step(t_step = 0.25, before = before, after = after, localized = localized)
            sim = Simulation(step_model(source; x0 = zero(before)); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the sequence publishes its values between its breakpoints, each jump at its crossing or at the next boundary (§2.3, §10.4, D-179)" begin
        @test y_types(Sequence(times = (0.25,), values = (0.0, 1.0))) == Pinned{Float64}    # D-312
        h = 1//10
        bracket_width = Simulation(step_model(Step(t_step = 0.25)); Δt_frame = h).model.deployment.localization_tol * h    # in time (§10.4)
        # The values 0, 1, -1 and 2, switching at 0.25, 0.45 and 0.75: the
        # integral to 1.0 is 0.4 localized, and 0.3 from the boundaries 0.3, 0.5
        # and 0.8.
        for (localized, integral, atol) in ((true, 0.4, 3 * bracket_width), (false, 0.3, 1e-12))
            sequence = Sequence(times = (0.25, 0.45, 0.75), values = (0, 1, -1, 2), localized = localized)
            sim = Simulation(step_model(sequence); Δt_frame = h)
            init!(sim, set())
            for (t_plus, out, passed) in ((2h, 0.0, 0), (h, 1.0, 1), (2h, -1.0, 2), (3h, 2.0, 3))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "s") === out && modes(sim, "s") === passed
            end
            step!(sim; t_plus = 2h)
            @test state(sim, "i") ≈ integral atol = atol
            @test step_events(step_model(sequence)).policies === (advance = localized ? :localized : :non_localized,)
            @test build(step_model(sequence); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
    end

    @testset "breakpoints observed at one boundary advance together: two inside one step, and those at or before t₀ (§10.4, §10.6)" begin
        h = 1//10
        bracket_width = Simulation(step_model(Step(t_step = 0.25)); Δt_frame = h).model.deployment.localization_tol * h    # in time (§10.4)
        # The values 0, 1 and 3, switching at 0.23 and 0.27, inside the step
        # from 0.2 to 0.3: localized, each lands at its crossing; non-localized,
        # both land on the boundary 0.3.
        for (localized, integral, atol) in ((true, 0.04 + 0.39, 2 * bracket_width), (false, 0.3, 1e-12))
            sim = Simulation(step_model(Sequence(times = (0.23, 0.27), values = (0, 1, 3), localized = localized)); Δt_frame = h)
            init!(sim, set())
            step!(sim; t_plus = 3h)
            @test modes(sim, "s") === 2 && signal(sim, "s") === 3.0
            step!(sim; t_plus = h)
            @test state(sim, "i") ≈ integral atol = atol
        end
        # The breakpoints -1 and 0 are passed at boundary zero, and 0.5 later; a
        # lone breakpoint at t₀ is passed there too.
        for localized in (true, false)
            sim = Simulation(single(Sequence(times = (-1.0, 0.0, 0.5), values = (1, 2, 3, 4), localized = localized)); Δt_frame = h)
            init!(sim, set())
            @test modes(sim, "c") === 2 && signal(sim, "c") === 3.0
            step!(sim; t_plus = 6h)
            @test modes(sim, "c") === 3 && signal(sim, "c") === 4.0
            at_start = Simulation(single(Sequence(times = (0.0,), values = (1, 2), localized = localized)); Δt_frame = h)
            init!(at_start, set())
            @test modes(at_start, "c") === 1 && signal(at_start, "c") === 2.0
        end
    end

    @testset "the sequence at one breakpoint is the step, and it switches a vector (§13.7)" begin
        h = 1//10
        for localized in (true, false)
            step_sim = Simulation(step_model(Step(t_step = 0.25, localized = localized)); Δt_frame = h)
            sequence_sim = Simulation(step_model(Sequence(times = (0.25,), values = (0.0, 1.0), localized = localized)); Δt_frame = h)
            for sim in (step_sim, sequence_sim)
                init!(sim, set())
                step!(sim; t_plus = 5h)
            end
            @test state(sequence_sim, "i") === state(step_sim, "i")
        end
        sequence = Sequence(times = (0.25, 0.45), values = (SVector(0, 0), SVector(1.0, -1.0), SVector(2, 3)))
        @test y_types(sequence) == Pinned{SVector{2, Float64}}
        sim = Simulation(single(sequence); Δt_frame = h)
        init!(sim, set())
        @test signal(sim, "c") === SVector(0.0, 0.0)
        for (t_plus, out) in ((3h, SVector(1.0, -1.0)), (2h, SVector(2.0, 3.0)))
            step!(sim; t_plus = t_plus)
            @test signal(sim, "c") === out
        end
        @test build(single(sequence); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
    end

    @testset "the sequence model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false),
            levels in ((0.0, 1.0, -1.0, 2.0), (SVector(0.0, 0.0), SVector(1.0, -1.0), SVector(-1.0, 1.0), SVector(2.0, 0.0)))
            sequence = Sequence(times = (0.25, 0.45, 0.75), values = levels, localized = localized)
            sim = Simulation(step_model(sequence; x0 = zero(first(levels))); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the limited integrator saturates exactly, frees on its input's sign, and linearizes by its mode (§10.4, §10.6, D-313)" begin
        @test y_types(LimitedIntegrator(lower = -1.0, upper = 0.5)) == (out = Float64, saturation = Int8)
        # The step's jump carries its own boundary, so the non-localized
        # departure fires there too.
        for localized in (true, false)
            sim = Simulation(limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.7)
            @test state(sim, "li") == 0.5 && modes(sim, "li") === Int8(1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.3)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li") ≈ -0.45 atol = bracket_width
            @test modes(sim, "li") === Int8(0)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") == -1.0 && modes(sim, "li") === Int8(-1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        # The derivative reads the mode, so the Jacobian does too.
        @test isapprox(component_linearization(LimitedIntegrator(lower = -1.0, upper = 0.5)).B, [1.0;;]; atol = 1e-12)
        rig = Simulation(fed(LimitedIntegrator(lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(rig, set(u = (in = 1.0,)))
        step!(rig; t_plus = 0.7)
        @test state(rig, "c") == 0.5 && modes(rig, "c") === Int8(1)
        linearization = linearize(rig, taps(x = (q = get_state("c"),), u = (in = get_input_face(:in),)))
        @test isapprox(linearization.B, [0.0;;]; atol = 1e-12)
        # An `x0` outside the limits is clamped at boundary zero (§10.6).
        clamped = Simulation(fed(LimitedIntegrator(x0 = 2.0, lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(clamped, set(u = (in = 1.0,)))
        @test state(clamped, "c") == 0.5 && modes(clamped, "c") === Int8(1)
        clamped_lower = Simulation(fed(LimitedIntegrator(x0 = -2.0, lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(clamped_lower, set(u = (in = -1.0,)))
        @test state(clamped_lower, "c") == -1.0 && modes(clamped_lower, "c") === Int8(-1)
        @test LimitedIntegrator(lower = -1, upper = 0.5) isa LimitedIntegrator{Float64}
        @test LimitedIntegrator(lower = -1, upper = 0.5).x0 === 0.0
    end

    @testset "an input of exactly zero at a limit keeps the limited integrator saturated (§10.4, D-313)" begin
        # Freed at the zero, `q` would pass the limit at the return with no edge.
        for (level, lower, upper, limit, saturation) in ((1.0, -1.0, 0.5, 0.5, Int8(1)),
                                                         (-1.0, -0.5, 1.0, -0.5, Int8(-1))),
            localized in (true, false)
            sim = Simulation(zero_input_model(level, lower, upper, localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 3.0)
            @test state(sim, "li") == limit && modes(sim, "li") === saturation
        end
    end

    @testset "the vector limited integrator saturates and frees each component on its own (§10.4, §10.6, D-313)" begin
        # The step's jump carries its own boundary, so the non-localized
        # departure fires there too. At 0.4 only component 2 is clamped, which
        # tells a handler writing its one component from one writing them all;
        # from 1.05 component 2's input is exactly zero, which tells a leave
        # guard reading its own component from one reading the first.
        for localized in (true, false)
            sim = Simulation(vector_limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.4)
            @test state(sim, "li")[1] ≈ 0.4 atol = 1e-12
            @test state(sim, "li")[2] == 0.8
            @test modes(sim, "li") == SVector{2, Int8}(0, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 0.3)
            @test state(sim, "li") == SVector(0.5, 0.8)
            @test modes(sim, "li") == SVector{2, Int8}(1, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.3)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li")[1] ≈ -0.45 atol = bracket_width
            @test state(sim, "li")[2] == 0.8
            @test modes(sim, "li") == SVector{2, Int8}(0, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") == SVector(-1.0, 0.8)
            @test modes(sim, "li") == SVector{2, Int8}(-1, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        @test y_types(LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8))) ==
              (out = SVector{2, Float64}, saturation = SVector{2, Int8})
        @test build(vector_limited_model(true); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the vector limited integrator linearizes each component by its own mode (§7.2, §14.10, D-276, D-313)" begin
        # At 0.7 component 1 is clamped at its upper limit and component 2 is free.
        rig = Simulation(fed(LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8))); Δt_frame = 1//10)
        init!(rig, set(u = (in = SVector(1.0, 0.0),)))
        step!(rig; t_plus = 0.7)
        linearization = linearize(rig, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                            u = (in1 = get_input_face("in[1]"), in2 = get_input_face("in[2]"))))
        @test isapprox(linearization.A, zeros(2, 2); atol = 1e-12)
        @test isapprox(linearization.B, diagm([0.0, 1.0]); atol = 1e-12)
    end

    @testset "the limited integrator's hit guards read `u` on the limit, so a return after a leave stops it (§2.3, §10.4, §10.6)" begin
        for localized in (true, false), side in (1, -1)
            limit = side * 0.02
            code = Int8(side)
            for model in (dip_across_boundary_model(side, localized), dip_across_boundary_model(side, localized; reset = true))
                sim = Simulation(model; Δt_frame = 1//2)
                init!(sim, set())
                step!(sim; t_plus = 1.0)
                @test state(sim, "li") === limit && modes(sim, "li") === code
                step!(sim; t_plus = 1.0)
                @test state(sim, "li") === limit && modes(sim, "li") === code
            end
            split = Simulation(dip_in_split_step_model(side, localized); Δt_frame = 1//1)
            init!(split, set())
            step!(split; t_plus = 1.0)
            @test state(split, "li") === limit && modes(split, "li") === code
            # Over a vector, each guard reads its own component.
            for index in (1, 2)
                other = 3 - index
                vector_sim = Simulation(vector_dip_model(side, index, localized); Δt_frame = 1//2)
                init!(vector_sim, set())
                step!(vector_sim; t_plus = 0.5)
                # The non-localized leave frees it on the limit at the boundary,
                # with no event of its own at the input's zero.
                @test modes(vector_sim, "li")[index] === Int8(0)
                localized || @test state(vector_sim, "li")[index] === limit
                step!(vector_sim; t_plus = 0.5)
                @test state(vector_sim, "li")[index] === limit
                @test state(vector_sim, "li")[other] ≈ side * 1.0 atol = 1e-12
                @test modes(vector_sim, "li")[index] === code && modes(vector_sim, "li")[other] === Int8(0)
            end
            # A component freed from its limit stays free and leaves it.
            for index in (1, 2)
                other = 3 - index
                leaving = Simulation(vector_leave_model(side, index, localized); Δt_frame = 1//10)
                init!(leaving, set())
                step!(leaving; t_plus = 2.0)
                bracket_width = leaving.model.deployment.localization_tol * leaving.model.deployment.Δt_frame    # in time (§10.4)
                @test state(leaving, "li")[index] ≈ side * (0.02 - 0.95) atol = bracket_width
                @test state(leaving, "li")[other] ≈ side * 2.0 atol = bracket_width
                @test modes(leaving, "li") == SVector{2, Int8}(0, 0)
            end
            # A slow departure: `x` rounds back onto the limit and keeps leaving.
            slow = Simulation(slow_single_departure_model(side, localized); Δt_frame = 1//1000)
            init!(slow, set())
            step!(slow; t_plus = 2.0)
            @test state(slow, "li") - side * 1.0 ≈ -side * 1e-10 / 2 atol = 1e-13
            @test modes(slow, "li") === Int8(0)
        end
    end

    @testset "a limited integrator started on a limit follows the sign of `u` (§10.6)" begin
        for localized in (true, false), (limit, lower, upper, code) in ((0.5, -1.0, 0.5, Int8(1)), (-1.0, -1.0, 0.5, Int8(-1)))
            side = Float64(code)
            start(input) = begin
                rig = Simulation(fed(LimitedIntegrator(x0 = limit, lower = lower, upper = upper, localized = localized)); Δt_frame = 1//10)
                init!(rig, set(u = (in = input,)))
                (state(rig, "c"), modes(rig, "c"))
            end
            @test start(side) === (limit, code)
            @test start(0.0) === (limit, code)
            @test start(-side) === (limit, Int8(0))
        end
    end

    @testset "the limited integrator's departures follow `localized`, and its arrivals are localized (§2.3, §10.4, D-179)" begin
        @test limited_events(limited_model(true)).policies ===
              (hit_upper = :localized, hit_lower = :localized, leave_upper = :localized, leave_lower = :localized)
        @test limited_events(limited_model(false)).policies ===
              (hit_upper = :localized, hit_lower = :localized, leave_upper = :non_localized, leave_lower = :non_localized)
        # Over a vector, `N` copies of each event, in the scalar order.
        @test limited_events(vector_limited_model(true)).policies ===
              (hit_upper_1 = :localized, hit_upper_2 = :localized, hit_lower_1 = :localized,
               hit_lower_2 = :localized, leave_upper_1 = :localized, leave_upper_2 = :localized,
               leave_lower_1 = :localized, leave_lower_2 = :localized)
        @test limited_events(vector_limited_model(false)).policies ===
              (hit_upper_1 = :localized, hit_upper_2 = :localized, hit_lower_1 = :localized,
               hit_lower_2 = :localized, leave_upper_1 = :non_localized, leave_upper_2 = :non_localized,
               leave_lower_1 = :non_localized, leave_lower_2 = :non_localized)
    end

    @testset "the non-localized departure is off by at most `a h² / 2` (§2.3, §10.4)" begin
        # The integrator reaches 0.4 at t = 0.5 and leaves it at the input's
        # zero, 1.05, or at the boundary 1.1: θ = 0.5 and a = 1, so the offset
        # is a h² (1 - θ)² / 2 = 0.00125.
        localized_sim = Simulation(ramp_limited_model(true); Δt_frame = 1//10)
        init!(localized_sim, set())
        step!(localized_sim; t_plus = 3.0)
        bracket_width = localized_sim.model.deployment.localization_tol * localized_sim.model.deployment.Δt_frame    # in time (§10.4)
        @test state(localized_sim, "li") ≈ 0.4 - 1.95^2 / 2 atol = bracket_width
        non_localized_sim = Simulation(ramp_limited_model(false); Δt_frame = 1//10)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 3.0)
        @test state(non_localized_sim, "li") ≈ -1.5 atol = 1e-12    # RK4 is exact on the quadratic
        @test 0 < state(non_localized_sim, "li") - state(localized_sim, "li") ≤ 0.1^2 / 2
    end

    @testset "the limited double integrator stops exactly, at rest, frees on its input's sign, and linearizes by its mode (§10.4, §10.6)" begin
        @test y_types(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)) ==
              (out = Float64, velocity = Float64, saturation = Int8)
        # The step's jump carries its own boundary, so both policies leave at
        # 1.05: q = 0.5 - (t - 1.05)² / 2 and v = -(t - 1.05) from there.
        for localized in (true, false)
            sim = Simulation(double_limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = 0.5, v = 0.0) && modes(sim, "li") === Int8(1)
            @test signal(sim, "li", :velocity) === 0.0
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li").q ≈ 0.5 - 0.95^2 / 2 atol = bracket_width
            @test state(sim, "li").v ≈ -0.95 atol = bracket_width
            @test modes(sim, "li") === Int8(0)
            @test signal(sim, "li", :velocity) === state(sim, "li").v
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = -1.0, v = 0.0) && modes(sim, "li") === Int8(-1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        # The derivative reads the mode, so the Jacobian does too.
        double_taps = taps(x = (q = get_state("c", "q"), v = get_state("c", "v")), u = (in = get_input_face(:in),))
        free_rig = Simulation(fed(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(free_rig, set(u = (in = 0.0,)))
        free_linearization = linearize(free_rig, double_taps)
        @test isapprox(free_linearization.A, [0.0 1.0; 0.0 0.0]; atol = 1e-12)
        @test isapprox(free_linearization.B, [0.0; 1.0;;]; atol = 1e-12)
        rig = Simulation(fed(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(rig, set(u = (in = 1.0,)))
        step!(rig; t_plus = 1.5)
        @test state(rig, "c") === (q = 0.5, v = 0.0) && modes(rig, "c") === Int8(1)
        saturated_linearization = linearize(rig, double_taps)
        @test isapprox(saturated_linearization.A, zeros(2, 2); atol = 1e-12)
        @test isapprox(saturated_linearization.B, zeros(2, 1); atol = 1e-12)
        # A `q0` outside the limits is clamped at boundary zero, `v0` zeroed (§10.6).
        clamped = Simulation(fed(LimitedDoubleIntegrator(q0 = 2.0, v0 = 3.0, lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(clamped, set(u = (in = 1.0,)))
        @test state(clamped, "c") === (q = 0.5, v = 0.0) && modes(clamped, "c") === Int8(1)
        clamped_lower = Simulation(fed(LimitedDoubleIntegrator(q0 = -2.0, v0 = -3.0, lower = -1.0, upper = 0.5)); Δt_frame = 1//10)
        init!(clamped_lower, set(u = (in = -1.0,)))
        @test state(clamped_lower, "c") === (q = -1.0, v = 0.0) && modes(clamped_lower, "c") === Int8(-1)
    end

    @testset "the limited double integrator's hit guards read `v` and `u` on the limit, so a return inside the leave's step stops it (§2.3, §10.4, §10.6)" begin
        for localized in (true, false), side in (1, -1)
            limit = side * CASCADE_LIMIT
            code = Int8(side)
            sim = Simulation(cascade_return_model(side, localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.6)
            @test state(sim, "li") === (q = limit, v = 0.0) && modes(sim, "li") === code
            step!(sim; t_plus = 0.4)
            @test state(sim, "li") === (q = limit, v = 0.0) && modes(sim, "li") === code
            # Over a vector, each guard reads its own component.
            for index in (1, 2)
                other = 3 - index
                vector_sim = Simulation(vector_cascade_return_model(side, index, localized); Δt_frame = 1//10)
                init!(vector_sim, set())
                step!(vector_sim; t_plus = 1.0)
                @test state(vector_sim, "li").q[index] === limit && state(vector_sim, "li").v[index] === 0.0
                @test state(vector_sim, "li").q[other] ≈ side * 0.5 atol = 1e-12
                @test state(vector_sim, "li").v[other] ≈ side * 1.0 atol = 1e-12
                @test modes(vector_sim, "li")[index] === code && modes(vector_sim, "li")[other] === Int8(0)
            end
            # A slow departure: `q` rounds back onto the limit, and `v` keeps growing.
            slow = Simulation(slow_departure_model(side, localized); Δt_frame = 1//1000)
            init!(slow, set())
            step!(slow; t_plus = 2.0)
            @test state(slow, "li").v ≈ -side * 5e-11 atol = 1e-13
            @test modes(slow, "li") === Int8(0)
        end
    end

    @testset "a limited double integrator started on a limit follows the first nonzero of `v0` and `u` (§10.6)" begin
        for localized in (true, false), (limit, lower, upper, code) in ((0.5, -1.0, 0.5, Int8(1)), (-1.0, -1.0, 0.5, Int8(-1)))
            side = Float64(code)
            start(v0, input) = begin
                rig = Simulation(fed(LimitedDoubleIntegrator(q0 = limit, v0 = v0, lower = lower, upper = upper, localized = localized)); Δt_frame = 1//10)
                init!(rig, set(u = (in = input,)))
                (state(rig, "c"), modes(rig, "c"))
            end
            @test start(-side, 0.0) === ((q = limit, v = -side), Int8(0))
            @test start(-side, side) === ((q = limit, v = -side), Int8(0))
            @test start(side, 0.0) === ((q = limit, v = 0.0), code)
            @test start(side, -side) === ((q = limit, v = 0.0), Int8(0))
            @test start(0.0, 0.0) === ((q = limit, v = 0.0), code)
            @test start(0.0, side) === ((q = limit, v = 0.0), code)
            @test start(0.0, -side) === ((q = limit, v = 0.0), Int8(0))
        end
    end

    @testset "the limited double integrator stops at its lower limit and frees from it on its input's sign (§10.4, §10.6)" begin
        # Both policies leave at 1.05: q = -0.5 + (t - 1.05)² / 2 and
        # v = t - 1.05 from there.
        for localized in (true, false)
            sim = Simulation(lower_double_limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = -0.5, v = 0.0) && modes(sim, "li") === Int8(-1)
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li").q ≈ -0.5 + 0.95^2 / 2 atol = bracket_width
            @test state(sim, "li").v ≈ 0.95 atol = bracket_width
            @test modes(sim, "li") === Int8(0)
        end
    end

    @testset "the limited double integrator arriving against its input saturates and frees at one boundary (§10.6)" begin
        # q = 2t - t² / 2 reaches 0.5 at 2 - √3 with v = √3 and u = -1: the hit
        # fires in one round and the leave in the next, so the integrator leaves
        # the limit from rest, q = 0.5 - (t - 2 + √3)² / 2.
        for localized in (true, false)
            rig = Simulation(fed(LimitedDoubleIntegrator(v0 = 2.0, lower = -1.0, upper = 0.5, localized = localized)); Δt_frame = 1//10)
            init!(rig, set(u = (in = -1.0,)))
            step!(rig; t_plus = 1.0)
            bracket_width = rig.model.deployment.localization_tol * rig.model.deployment.Δt_frame    # in time (§10.4)
            @test modes(rig, "c") === Int8(0)
            @test state(rig, "c").q ≈ 0.5 - (sqrt(3) - 1)^2 / 2 atol = bracket_width
            @test state(rig, "c").v ≈ 1 - sqrt(3) atol = bracket_width
        end
    end

    @testset "an input of exactly zero at a limit keeps the limited double integrator saturated (§10.4)" begin
        # Freed at the zero, `q` would pass the limit at the return with no edge.
        for (level, lower, upper, limit, saturation) in ((1.0, -1.0, 0.5, 0.5, Int8(1)),
                                                         (-1.0, -0.5, 1.0, -0.5, Int8(-1))),
            localized in (true, false)
            sim = Simulation(zero_input_double_model(level, lower, upper, localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 3.0)
            @test state(sim, "li") === (q = limit, v = 0.0) && modes(sim, "li") === saturation
        end
    end

    @testset "the vector limited double integrator stops and frees each component on its own (§10.4, §10.6)" begin
        # At 0.9 only component 2 is clamped, which tells a handler writing its
        # one component from one writing them all; from 1.05 component 2's input
        # is exactly zero, which tells a leave guard reading its own component
        # from one reading the first.
        for localized in (true, false)
            sim = Simulation(vector_double_limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.9)
            @test state(sim, "li").q[1] ≈ 0.405 atol = 1e-12
            @test state(sim, "li").v[1] ≈ 0.9 atol = 1e-12
            @test state(sim, "li").q[2] == 0.8 && state(sim, "li").v[2] == 0.0
            @test modes(sim, "li") == SVector{2, Int8}(0, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 0.1)
            @test state(sim, "li") === (q = SVector(0.5, 0.8), v = SVector(0.0, 0.0))
            @test modes(sim, "li") == SVector{2, Int8}(1, 1)
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li").q[1] ≈ 0.5 - 0.95^2 / 2 atol = bracket_width
            @test state(sim, "li").v[1] ≈ -0.95 atol = bracket_width
            @test state(sim, "li").q[2] == 0.8 && state(sim, "li").v[2] == 0.0
            @test modes(sim, "li") == SVector{2, Int8}(0, 1)
            @test signal(sim, "li", :velocity) === state(sim, "li").v
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = SVector(-1.0, 0.8), v = SVector(0.0, 0.0))
            @test modes(sim, "li") == SVector{2, Int8}(-1, 1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        # At 0.9 only component 2 is clamped, at its lower limit, while
        # component 1 is free and checked.
        for localized in (true, false)
            sim = Simulation(vector_lower_double_limited_model(localized); Δt_frame = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.9)
            @test state(sim, "li").q[1] ≈ 0.405 atol = 1e-12
            @test state(sim, "li").v[1] ≈ 0.9 atol = 1e-12
            @test state(sim, "li").q[2] == -0.8 && state(sim, "li").v[2] == 0.0
            @test modes(sim, "li") == SVector{2, Int8}(0, -1)
            step!(sim; t_plus = 0.1)
            @test state(sim, "li") === (q = SVector(0.5, -0.8), v = SVector(0.0, 0.0))
            @test modes(sim, "li") == SVector{2, Int8}(1, -1)
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time (§10.4)
            @test state(sim, "li").q[1] ≈ 0.5 - 0.95^2 / 2 atol = bracket_width
            @test state(sim, "li").v[1] ≈ -0.95 atol = bracket_width
            @test state(sim, "li").q[2] ≈ -0.34875 atol = bracket_width
            @test state(sim, "li").v[2] ≈ 0.95 atol = bracket_width
            @test modes(sim, "li") == SVector{2, Int8}(0, 0)
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = SVector(-1.0, 1.0), v = SVector(0.0, 0.0))
            @test modes(sim, "li") == SVector{2, Int8}(-1, 1)
        end
        @test y_types(LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8))) ==
              (out = SVector{2, Float64}, velocity = SVector{2, Float64}, saturation = SVector{2, Int8})
        @test build(double_limited_model(true); activations = (Float64, LinearizeDual)) isa Build
        @test build(vector_double_limited_model(true); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the limited double integrator's departures follow `localized`, and its arrivals are localized (§2.3, §10.4, D-179)" begin
        @test limited_events(double_limited_model(true)).policies ===
              (hit_upper = :localized, hit_lower = :localized, leave_upper = :localized, leave_lower = :localized)
        @test limited_events(double_limited_model(false)).policies ===
              (hit_upper = :localized, hit_lower = :localized, leave_upper = :non_localized, leave_lower = :non_localized)
        @test limited_events(vector_double_limited_model(true)).policies ===
              (hit_upper_1 = :localized, hit_upper_2 = :localized, hit_lower_1 = :localized,
               hit_lower_2 = :localized, leave_upper_1 = :localized, leave_upper_2 = :localized,
               leave_lower_1 = :localized, leave_lower_2 = :localized)
        @test limited_events(vector_double_limited_model(false)).policies ===
              (hit_upper_1 = :localized, hit_upper_2 = :localized, hit_lower_1 = :localized,
               hit_lower_2 = :localized, leave_upper_1 = :non_localized, leave_upper_2 = :non_localized,
               leave_lower_1 = :non_localized, leave_lower_2 = :non_localized)
    end

    @testset "the limited double integrator's non-localized departure offsets `v` by `a δ² / 2` and `q` by `a δ² τ / 2 - a δ³ / 3` (§2.3, §10.4)" begin
        # The input -a (t - t_c) crosses zero at t_c = 1.05 with a = 1, and the
        # non-localized leave fires δ = (1 - θ) h = 0.05 later. Exact from
        # t_c, v = -a τ² / 2 and q = 0.15 - a τ³ / 6, τ = t - t_c; freed at δ,
        # v = -a (τ² - δ²) / 2, and q integrates the constant offset.
        localized_sim = Simulation(ramp_double_limited_model(true); Δt_frame = 1//10)
        init!(localized_sim, set())
        step!(localized_sim; t_plus = 3.0)
        bracket_width = localized_sim.model.deployment.localization_tol * localized_sim.model.deployment.Δt_frame    # in time (§10.4)
        @test state(localized_sim, "li").q ≈ 0.15 - 1.95^3 / 6 atol = bracket_width
        @test state(localized_sim, "li").v ≈ -1.95^2 / 2 atol = bracket_width
        non_localized_sim = Simulation(ramp_double_limited_model(false); Δt_frame = 1//10)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 3.0)
        δ, τ = 0.05, 1.95
        @test state(non_localized_sim, "li").v ≈ -1.9 atol = 1e-12    # RK4 is exact on the cubic
        @test state(non_localized_sim, "li").q ≈ 0.15 - 1.95^3 / 6 + δ^2 * τ / 2 - δ^3 / 3 atol = 1e-12
        @test state(non_localized_sim, "li").v - state(localized_sim, "li").v ≈ δ^2 / 2 atol = bracket_width
    end

    @testset "the relay switches with hysteresis, from boundary zero on (§10.4, §10.6, D-313)" begin
        @test y_types(Relay(lower = 0.0, upper = 1.0)) == Pinned{Float64}    # D-312
        sim = Simulation(relay_model(); Δt_frame = 1//10)
        init!(sim, set())
        # At t = 0.5, 0.9, 1.5 (inside the band, still on) and 1.9.
        for (t_plus, out, relay_state) in ((0.5, 0.0, Int8(0)), (0.4, 1.0, Int8(1)), (0.6, 1.0, Int8(1)),
                                            (0.4, 0.0, Int8(0)))
            step!(sim; t_plus = t_plus)
            @test signal(sim, "r") == out && modes(sim, "r") === relay_state
        end
        for (value, relay_state) in ((1.0, Int8(1)), (0.5, Int8(0)))
            model = Group((; k = Constant(value), r = Relay(lower = 0.2, upper = 0.8));
                          local_wires = ("k/y" => "r/u",))
            constant_sim = Simulation(model; Δt_frame = 1//10)
            init!(constant_sim, set())
            @test modes(constant_sim, "r") === relay_state
        end
    end

    @testset "the vector relay switches each component with its own hysteresis (§10.4, §10.6, D-313)" begin
        @test y_types(Relay(lower = SVector(0.2, 0.2), upper = SVector(0.8, 0.8))) ==
              Pinned{SVector{2, Float64}}    # D-312
        sim = Simulation(vector_relay_model(); Δt_frame = 1//10)
        init!(sim, set())
        # At t = 0.5, 0.9, 1.5 and 1.9; component 2 never reaches 0.8.
        for (t_plus, out, relay_state) in ((0.5, SVector(0.0, 0.0), SVector{2, Int8}(0, 0)),
                                           (0.4, SVector(1.0, 0.0), SVector{2, Int8}(1, 0)),
                                           (0.6, SVector(1.0, 0.0), SVector{2, Int8}(1, 0)),
                                           (0.4, SVector(0.0, 0.0), SVector{2, Int8}(0, 0)))
            step!(sim; t_plus = t_plus)
            @test signal(sim, "r") == out && modes(sim, "r") == relay_state
        end
        model = Group((; k = Constant(SVector(1.0, 0.5)), r = Relay(lower = SVector(0.2, 0.2), upper = SVector(0.8, 0.8)));
                      local_wires = ("k/y" => "r/u",))
        constant_sim = Simulation(model; Δt_frame = 1//10)
        init!(constant_sim, set())
        @test modes(constant_sim, "r") == SVector{2, Int8}(1, 0)
    end

    @testset "the relay's fall is strict: at `lower == upper` an input on the threshold reads on, once (§10.6, D-181)" begin
        h = 1//10
        sim = Simulation(Group((; k = Constant(0.0), r = Relay(lower = 0, upper = 0)); local_wires = ("k/y" => "r/u",));
                         Δt_frame = h)
        init!(sim, set())
        @test modes(sim, "r") === Int8(1) && signal(sim, "r") === 1.0
        step!(sim; t_plus = 3h)
        @test modes(sim, "r") === Int8(1) && signal(sim, "r") === 1.0
        @test isempty(writer_status(latest(sim), "loop").recent)
        vector_sim = Simulation(Group((; k = Constant(SVector(0.0, 0.0)), r = Relay(lower = SVector(0, 0), upper = SVector(0, 0)));
                                      local_wires = ("k/y" => "r/u",)); Δt_frame = h)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 3h)
        @test modes(vector_sim, "r") === SVector{2, Int8}(1, 1)
        @test isempty(writer_status(latest(vector_sim), "loop").recent)
    end

    @testset "the comparator switches at its threshold, holds between `lower` and `upper`, and starts below (§10.4, §10.6, D-179)" begin
        @test y_types(Comparator(threshold = 0.0)) == Pinned{Bool}    # D-312
        h = 1//10
        for localized in (true, false)
            # The plain threshold: on at 0.45, off past 1.55. At 0.5, 1.5 and 1.6.
            sim = Simulation(comparator_model(Comparator(threshold = 0.45, localized = localized)); Δt_frame = h)
            init!(sim, set())
            for (t_plus, out) in ((4h, false), (h, true), (10h, true), (h, false))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "c") === out && modes(sim, "c") === Int8(out)
            end
            # Hysteresis: on at 0.75, off past 1.75. At 0.5, 0.9, 1.5 (inside
            # the band, still on) and 1.9.
            sim = Simulation(comparator_model(Comparator(lower = 0.25, upper = 0.75, localized = localized)); Δt_frame = h)
            init!(sim, set())
            for (t_plus, out) in ((5h, false), (4h, true), (6h, true), (4h, false))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "c") === out && modes(sim, "c") === Int8(out)
            end
            # From boundary zero: above switches on, inside the band stays off.
            for (value, out) in ((1.0, true), (0.5, false))
                constant_sim = Simulation(constant_comparator(value, Comparator(lower = 0.25, upper = 0.75, localized = localized));
                                          Δt_frame = h)
                init!(constant_sim, set())
                @test signal(constant_sim, "c") === out
            end
            # An input exactly on a plain threshold reads above, once: the fall
            # is strict, so the two switches do not re-enable each other.
            on_sim = Simulation(constant_comparator(0.0, Comparator(threshold = 0.0, localized = localized)); Δt_frame = h)
            init!(on_sim, set())
            step!(on_sim; t_plus = h)
            @test signal(on_sim, "c") === true
            @test isempty(writer_status(latest(on_sim), "loop").recent)
        end
    end

    @testset "a comparator feeding a switch lands the jump on its own event, localized or at the boundary (§2.3, §10.4, §13.7, D-179)" begin
        h = 1//10
        localized_sim = Simulation(comparator_switch_model(true); Δt_frame = h)
        init!(localized_sim, set())
        step!(localized_sim; t_plus = 5h)
        bracket_width = localized_sim.model.deployment.localization_tol * localized_sim.model.deployment.Δt_frame    # in time (§10.4)
        @test state(localized_sim, "i") ≈ 0.25 atol = bracket_width    # switched at 0.25
        non_localized_sim = Simulation(comparator_switch_model(false); Δt_frame = h)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 5h)
        @test state(non_localized_sim, "i") ≈ 0.2 atol = 1e-12    # switched at the boundary 0.3
        @test comparator_events(comparator_switch_model(true)).policies ===
              (switch_on = :localized, switch_off = :localized)
        @test comparator_events(comparator_switch_model(false)).policies ===
              (switch_on = :non_localized, switch_off = :non_localized)
        for localized in (true, false)
            @test build(comparator_switch_model(localized); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
    end

    @testset "the vector comparator switches each component on its own thresholds (§10.4, §10.6, D-179)" begin
        @test y_types(Comparator(threshold = SVector(0.0, 1.0))) == Pinned{SVector{2, Bool}}    # D-312
        h = 1//10
        # A vector input exactly on a plain threshold reads above in every
        # component, once: the per-component fall is strict.
        for localized in (true, false)
            on_sim = Simulation(constant_comparator(SVector(0.0, 0.5), Comparator(threshold = SVector(0.0, 0.5), localized = localized));
                                Δt_frame = h)
            init!(on_sim, set())
            step!(on_sim; t_plus = h)
            @test signal(on_sim, "c") === SVector(true, true)
            @test modes(on_sim, "c") === SVector{2, Int8}(1, 1)
            @test isempty(writer_status(latest(on_sim), "loop").recent)
        end
        for localized in (true, false)
            sim = Simulation(vector_comparator_model(localized); Δt_frame = h)
            init!(sim, set())
            # At t = 0.5, 0.7, 0.9, 1.5 and 1.9: component 2 switches at 0.65
            # and past 1.35, component 1 at 0.75 and past 1.75.
            for (t_plus, out) in ((5h, SVector(false, false)), (2h, SVector(false, true)), (2h, SVector(true, true)),
                                  (6h, SVector(true, false)), (4h, SVector(false, false)))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "c") === out && modes(sim, "c") === Int8.(out)
            end
            @test build(vector_comparator_model(localized); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
        policy = (:non_localized, :localized)
        for localized in (true, false)
            @test comparator_events(vector_comparator_model(localized)).policies ===
                  NamedTuple{(:switch_on_1, :switch_on_2, :switch_off_1, :switch_off_2)}(ntuple(_ -> policy[1 + localized], 4))
        end
    end

    @testset "the comparator models' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (comparator_switch_model(true), comparator_switch_model(false),
                      vector_comparator_model(true), vector_comparator_model(false))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the PID's ports follow its two axes, the integral law's marked `NoFeedthrough` (§13.7, §8.2, D-313, D-385)" begin
        @test u_types(PID(Kp = 1.0)) == (r = Float64, y = Float64)
        @test u_types(PID(Kp = 1.0, hold = true)) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool})
        @test u_types(PID(Kp = 1.0, Tt = 1.0, tracking = true)) == (r = Float64, y = Float64, v = NoFeedthrough{Float64})
        @test u_types(PID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true)) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool},
               v = NoFeedthrough{Float64})
        @test u_types(PID(Kp = SVector(1.0, 2.0), hold = true)).engaged === NoFeedthrough{SVector{2, Bool}}
        @test u_types(PID(Kp = AsPort(), Ki = AsPort(), Tt = AsPort())) ==
              (r = Float64, y = Float64, Kp = Float64, Ki = NoFeedthrough{Float64}, Tt = NoFeedthrough{Float64})
        @test u_types(DiscreteLQRTracker(; merge(tracker_gains(), (K_int = AsPort(),))...)).K_int ===
              NoFeedthrough{SMatrix{2, 2, Float64, 4}}
        @test u_types(LQRTracker(; tracker_gains()...)).z === NoFeedthrough{SVector{2, Float64}}
        @test y_types(PID(Kp = 1.0)) == (u = Float64, u_raw = Float64)
        @test PID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true) isa PID{Float64, true, true}
        @test PID(Kp = 1.0, Tt = 1.0, tracking = true) isa PID{Float64, false, true}
        # Tracking follows `v` at rate `1/Tt`, so a fixed infinite `Tt` is refused;
        # the hold alone needs no `Tt`.
        @test_throws ArgumentError PID(Kp = 1.0, tracking = true)
        @test_throws ArgumentError PID(Kp = SVector(1.0, 2.0), Tt = SVector(1.0, Inf), tracking = true)
        @test build(PID(Kp = 1.0, Tt = AsPort(), tracking = true)) isa Build
        @test build(PID(Kp = 1.0, hold = true)) isa Build
        @test u_types(PID(Kp = AsPort(), Ki = 0.5)) == (r = Float64, y = Float64, Kp = Float64)
        @test keys(u_types(PID(Kp = 1.0, Ki = AsPort(), u_min = AsPort(), Tt = 1.0, hold = true, tracking = true))) ==
              (:r, :y, :saturation, :engaged, :v, :Ki, :u_min)
        @test fieldnames(typeof(PID(Kp = AsPort()).fixed)) == (:Ki, :Kd, :τd, :Tt, :u_min, :u_max, :b, :c)
        @test u_types(PID(Kp = AsPort(), Ki = SVector(1.0, 2.0))).Kp === SVector{2, Float64}
    end

    @testset "the PID's law gates the error on the code's sign, falls back to `u` on a free path, and not engaged follows `v` or freezes (§13.7, D-313, D-385)" begin
        # `u_raw = 2.5 + 0.3 - 0.8`, clamped to `u = 1`; `Ki e = 1.25`, and the
        # correction reads `1 - 2` against `u` or `0.7 - 2` against `v`. Not
        # engaged, the error is gated off whatever the code: `0.7 - 2` alone with
        # tracking, and `1 - 2` alone without, the freeze. The second pass
        # schedules `Kp` and `u_min`, their values moved into `u`.
        x = (u_int = 0.3, yf = 0.1)
        y = (u = 1.0, u_raw = 2.0)
        for (hold, tracking, u, u_int_deriv) in
                ((false, false, (r = 3.0, y = 0.5), 0.25),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true), -1.0),    # the gate holds
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true), 0.25),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true), 0.25),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = false), -1.0),    # the freeze
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false), -1.0),    # the flag before the code
                 (false, true, (r = 3.0, y = 0.5, v = 0.7), -0.05),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7), -1.3),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7), 0.25),    # the fallback
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = false, v = 0.7), -1.3),    # not engaged follows `v`
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = false, v = 0.7), -1.3),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false, v = 0.7), -1.3)),    # the flag before the code
                (controller, scheduled_values) in
                ((pid_controller(hold, tracking), (;)),
                 (PID(Kp = AsPort(), Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = AsPort(), u_max = 1.0;
                      hold, tracking), (Kp = 1.0, u_min = -1.0)))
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
              pid_law(pid_controller(false, false), x, (r = 3.0, y = 0.5), y)
    end

    @testset "the PID's four spellings linearize by the law and walk under `Dual` (§13.7, §7.2, D-313)" begin
        # Inside the limits the own correction is zero and the gate passes the
        # error, so only the ungated tracking variant adds the pole `-1/Tt`.
        plain_matrices = (A = [0.0 0.0; 0.0 -10.0], B = [0.5 -0.5; 0.0 10.0], C = [1.0 2.0], D = [1.0 -3.0])
        tracking_matrices = (A = [-1.0 -2.0; 0.0 -10.0], B = [-0.5 2.5 1.0; 0.0 10.0 0.0],
                             C = [1.0 2.0], D = [1.0 -3.0 0.0])
        both_matrices = (A = plain_matrices.A, B = [0.5 -0.5 0.0; 0.0 10.0 0.0],
                         C = plain_matrices.C, D = [1.0 -3.0 0.0])
        for (hold, tracking, inputs, expected) in
                ((false, false, (r = 0.0, y = 0.0), plain_matrices),
                 (true, false, (r = 0.0, y = 0.0, saturation = Int8(0), engaged = true), plain_matrices),
                 (false, true, (r = 0.0, y = 0.0, v = 0.0), tracking_matrices),
                 (true, true, (r = 0.0, y = 0.0, saturation = Int8(0), engaged = true, v = 0.0), both_matrices))
            model = pid_root_model(pid_controller(hold, tracking))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//100)
            init!(sim, set(u = inputs))
            real_inputs = tracking ? (r = get_input_face(:r), y = get_input_face(:y), v = get_input_face(:v)) :
                                     (r = get_input_face(:r), y = get_input_face(:y))
            linearization = linearize(sim, taps(x = (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf)),
                                                u = real_inputs, y = (u = get_output_face(:u),)))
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
        @test build(pid_clamp_loop(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "a scheduled parameter is a port: it carries partials, freezes through `Freeze`, and closes a cycle from the own output (§13.7, §5.4, §14.10)" begin
        # At `r = 1`, `y = 0.25`, `Kp = 1`, `u_raw = 0.75 - 0.2 · 0.25 / 0.1` is
        # inside the limits, so `∂u/∂Kp = b r - y` and the correction is zero.
        controller = PID(; first(pid_gain_sets())..., Kp = AsPort())
        operating_point = (r = 1.0, y = 0.25, Kp = 1.0)
        @test build(scheduled_pid_root(controller); activations = (Float64, LinearizeDual)) isa Build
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
        @test d.wires == ["controller/u" => "gain/u", "gain/y" => "controller/Kp"]
        @test build(scheduled_pid_cycle(:Ki); activations = (Float64, LinearizeDual)) isa Build
        samples = loop_samples(sim -> signal(sim, "", :y), scheduled_pid_loop(), 20)
        plain_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(pid_controller(false, false)), 20)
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
        for (hold, tracking, u1) in
                ((false, false, (r = 3.0, y = 0.5)),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true)),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true)),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true)),
                 (false, true, (r = 3.0, y = 0.5, v = 0.7)),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7)),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7)))
            u2 = merge(u1, (r = 1.0, y = 2.0), tracking ? (v = -0.3,) : (;))
            u = map(SVector, u1, u2)
            for component_type in (PID, DiscretePID)
                first_law = pid_law(component_type(; first_gains..., hold, tracking), x1, u1, y1)
                second_law = pid_law(component_type(; second_gains..., hold, tracking), x2, u2, y2)
                vector_law = pid_law(component_type(; stacked_gains..., hold, tracking), x, u, y)
                for (first_part, second_part, vector_part) in zip(first_law, second_law, vector_law),
                        name in keys(vector_part)
                    @test vector_part[name] isa SVector{2, typeof(first_part[name])}
                    @test vector_part[name][1] ≈ first_part[name] atol = 1e-12
                    @test vector_part[name][2] ≈ second_part[name] atol = 1e-12
                end
            end
        end
        @test build(vector_pid_loop(); activations = (Float64, LinearizeDual)) isa Build
        samples = loop_samples(sim -> signal(sim, "", :y), vector_pid_loop(), 20)
        first_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(pid_controller(false, false)), 20)
        second_samples = loop_samples(sim -> signal(sim, "", :y), pid_single_loop(PID(; second_gains...); level = 3.0), 20)
        @test maximum(abs.(getindex.(samples, 1) .- first_samples)) <= 1e-12
        @test maximum(abs.(getindex.(samples, 2) .- second_samples)) <= 1e-12
    end

    @testset "the bang-bang loop builds with no algebraic loop and cycles between the thresholds (§5.3, §13.7)" begin
        @test build(bang_bang_loop()) isa Build
        @test build(bang_bang_loop(); activations = (Float64, LinearizeDual)) isa Build
        sim = Simulation(bang_bang_loop(); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 5.0)
        bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time, at slope 1
        @test 0.2 - bracket_width ≤ state(sim, "integrator") ≤ 0.8 + bracket_width
    end

    @testset "the servo loop saturates its controller, leaves the limit and settles on its reference (§13.7)" begin
        @test build(servo_loop(true); activations = (Float64, LinearizeDual)) isa Build
        sim = Simulation(servo_loop(true); Δt_frame = 1//100)
        init!(sim, set())
        # To t = 1, 2, 2.5, 4, 5, 10 and 40: the controller hits its upper limit
        # near t = 2.04 and leaves it near t = 3.15.
        for (t_plus, saturation) in ((1.0, Int8(0)), (1.0, Int8(0)), (0.5, Int8(1)), (1.5, Int8(0)),
                                     (1.0, Int8(0)), (5.0, Int8(0)), (30.0, Int8(0)))
            step!(sim; t_plus = t_plus)
            @test state(sim, "controller") ≤ 1.2
            @test modes(sim, "controller") === saturation
        end
        @test signal(sim, "plant") ≈ 1.0 atol = 1e-3
        # Non-localized, the departure moves by up to one step.
        non_localized_sim = Simulation(servo_loop(false); Δt_frame = 1//100)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 40.0)
        @test signal(non_localized_sim, "plant") ≈ 1.0 atol = 1e-3
    end

    @testset "the PID's correction against its own limits stops a single loop's windup (§13.7, D-313)" begin
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, u_min = -1.0, u_max = 1.0)
        @test build(pid_single_loop(PID(; gains..., Tt = 1.0)); activations = (Float64, LinearizeDual)) isa Build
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
        @test build(pid_single_loop(pid_assembly(; gains...)); activations = (Float64, LinearizeDual)) isa Build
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
                ((pid_root_model(pid_controller(false, false)), (u_int = get_state("controller", :u_int), yf = get_state("controller", :yf))),
                 (pid_assembly(; gains...), (u_int = get_state("int"), yf = get_state("lag"))))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//100)
            init!(sim, set(u = (r = 0.0, y = 0.0)))
            linearization = linearize(sim, taps(x = state_taps, u = (r = get_input_face(:r), y = get_input_face(:y)),
                                                y = (u = get_output_face(:u),)))
            @test isapprox(linearization.A, plain_matrices.A; atol = 1e-12)
            @test isapprox(linearization.B, plain_matrices.B; atol = 1e-12)
            @test isapprox(linearization.C, plain_matrices.C; atol = 1e-12)
            @test isapprox(linearization.D, plain_matrices.D; atol = 1e-12)
        end
    end

    @testset "the tracking PID follows a stateful servo, whose `v` from state closes no cycle (§13.7, §5.4, D-313)" begin
        # The positive half of the cycle refusal above.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
        @test build(pid_servo_loop(PID(; gains..., tracking = true, Tt = 1.0)); activations = (Float64, LinearizeDual)) isa Build
        untracked, tracked = (loop_samples(sim -> signal(sim, "", :y), pid_servo_loop(controller), 40)
                              for controller in (PID(; gains...), PID(; gains..., tracking = true, Tt = 1.0)))
        @test maximum(untracked) > 8.5    # 8.71
        @test maximum(tracked) < 6.5      # 5.96
        @test untracked[end] ≈ 5.0 atol = 1e-2
        @test tracked[end] ≈ 5.0 atol = 1e-2
    end

    @testset "in a cascade, ungated tracking couples the loops and the hold's gate removes the coupling (§13.7, D-313)" begin
        # pid_anti_windup.md, section 3: a shorter `Tt` slaves an ungated
        # integrator to the inner loop's transients, and costs a gated one nothing.
        gains = (Kp = 0.5, Ki = 0.1)
        @test build(pid_cascade(PID(; gains..., Tt = 2.0, hold = true, tracking = true); hold = true, tracking = true);
                    activations = (Float64, LinearizeDual)) isa Build
        plain, held, tracking_long, tracking_short, gated_long, gated_short =
            (loop_samples(sim -> signal(sim, "", :y),
                          pid_cascade(PID(; gains..., Tt = Tt, hold = hold, tracking = tracking);
                                      hold = hold, tracking = tracking), 60)
             for (hold, tracking, Tt) in ((false, false, Inf), (true, false, Inf), (false, true, 2.0),
                                          (false, true, 0.5), (true, true, 2.0), (true, true, 0.5)))
        @test maximum(plain) - maximum(held) > 2.0                              # 8.33 against 6.10
        @test maximum(gated_long) < maximum(held) && maximum(gated_short) < maximum(held)
        @test maximum(tracking_short) - maximum(tracking_long) > 1.0            # 7.27 against 6.13
        @test maximum(gated_short) < maximum(gated_long)                        # 5.09 against 5.20
        for outputs in (plain, held, tracking_long, tracking_short, gated_long, gated_short)
            @test outputs[end] ≈ 5.0 atol = 3e-2
        end
    end

    @testset "the discrete PID's law is the continuous one over `s`, with the backward filter and the exact correction step (§13.7, D-313)" begin
        # The continuous law's rows at `Δt = 0.01`: `u_raw = 2.5 + 0.3 - 0.2 · 0.4 / 0.11`,
        # clamped to `u = 1`; `Δt Ki e = 0.0125`, and the correction reads
        # `β (1 - 2)` against `u` or `β (0.7 - 2)` against `v`, `β = 1 - e^{-0.01}`.
        # Not engaged reads `β (0.7 - 2)` alone with tracking and `β (1 - 2)`
        # alone without, as the continuous rows do. `u_raw = 2` is above `u_max`,
        # so the update writes the code `1`.
        # The second pass schedules `Ki` and `Tt`, their values moved into `u`.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, u_min = -1.0, u_max = 1.0)
        s = (u_int = 0.3, yf = 0.1)
        y = (u = 1.0, u_raw = 2.0)
        Δt = 0.01
        for (hold, tracking, u, u_int_next) in
                ((false, false, (r = 3.0, y = 0.5), 0.30254983374916805),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true), 0.29004983374916804),    # the gate holds
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = true), 0.30254983374916805),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true), 0.30254983374916805),
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = false), 0.29004983374916804),    # the freeze
                 (true, false, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false), 0.29004983374916804),    # the flag before the code
                 (false, true, (r = 3.0, y = 0.5, v = 0.7), 0.2995647838739185),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = true, v = 0.7), 0.2870647838739185),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = true, v = 0.7), 0.30254983374916805),    # the fallback
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(0), engaged = false, v = 0.7),
                  0.2870647838739185),    # not engaged follows `v`
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(1), engaged = false, v = 0.7), 0.2870647838739185),
                 (true, true, (r = 3.0, y = 0.5, saturation = Int8(-1), engaged = false, v = 0.7),
                  0.2870647838739185)),    # the flag before the code
                (controller, scheduled_values) in
                ((DiscretePID(; gains..., hold = hold, tracking = tracking), (;)),
                 (DiscretePID(; gains..., Ki = AsPort(), Tt = AsPort(), hold, tracking), (Ki = 0.5, Tt = 1.0)))
            inputs = merge(u, scheduled_values)
            outputs = y_feedthrough(controller, (; s, u = inputs, Δt))
            @test outputs.u_raw ≈ 2.0727272727272723 atol = 1e-12
            @test outputs.u == 1.0
            updated = s_update(controller, (; s, u = inputs, y, Δt))
            @test updated.u_int ≈ u_int_next atol = 1e-12
            @test updated.yf ≈ 0.13636363636363635 atol = 1e-12
            @test updated.saturated === Int8(1)
        end
        # Inside the limits the code is `0`.
        @test s_update(DiscretePID(; gains...), (; s, u = (r = 3.0, y = 0.5), y = (u = 0.5, u_raw = 0.5), Δt)).saturated ===
              Int8(0)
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
        @test u_types(DiscretePID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true)) ==
              (r = Float64, y = Float64, saturation = NoFeedthrough{Int8}, engaged = NoFeedthrough{Bool}, v = NoFeedthrough{Float64})
        @test y_types(DiscretePID(Kp = 1.0)) == (u = Float64, u_raw = Float64, saturated = Int8)
        @test y_state(DiscretePID(Kp = 1.0), (; s = (u_int = 0.0, yf = 0.0, saturated = Int8(-1)))) ==
              (saturated = Int8(-1),)
        @test PID(Kp = 1.0) isa Redstone.Library.AbstractPID{Float64, false, false}
        @test DiscretePID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true) isa Redstone.Library.AbstractPID{Float64, true, true}
        @test DiscretePID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true) isa Redstone.Library.AbstractAntiWindupController{true, true}
        @test Redstone.has_stage(y_feedthrough, DiscretePID(Kp = 1.0))
        @test Redstone.has_stage(y_state, DiscretePID(Kp = 1.0))
    end

    @testset "the discrete PID's loops match the continuous PID's, and `Tt = 0` and `τd = 0` are legal (§13.7, D-313)" begin
        # Peak and settling time beside the continuous PID's at the same gains
        # and limits: 5.327 at 11.3 on the single loop, 5.931 at 23.6 on the servo,
        # 5.202 at 26.9 on the cascade.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, u_min = -1.0, u_max = 1.0)
        @test build(pid_single_loop(DiscretePID(; gains..., Tt = 1.0)); activations = (Float64, LinearizeDual)) isa Build
        for (model, t_end, peak, settled) in
                ((pid_single_loop(DiscretePID(; gains..., Tt = 1.0)), 40, 5.329, 11.3),
                 (pid_single_loop(DiscretePID(; gains..., Tt = Inf)), 40, 8.194, 18.7),
                 (pid_single_loop(DiscretePID(; gains..., Tt = 0.0)), 40, 5.229, 11.4),
                 (pid_single_loop(DiscretePID(; gains..., τd = 0.0, Tt = 1.0)), 40, 5.331, 11.2),
                 (pid_single_loop(DiscretePID(; gains..., Tt = 1.0); plant = DiscreteIntegrator()), 40, 5.329, 11.3),
                 (pid_servo_loop(DiscretePID(; gains..., Tt = 1.0, tracking = true)), 40, 5.935, 23.6),
                 (pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                              hold = true, tracking = true), 60, 5.202, 27.0))
            samples = loop_samples(sim -> signal(sim, "", :y), model, t_end)
            @test maximum(samples) ≈ peak atol = 0.005
            @test settling_time(samples) == settled
        end
        @test build(pid_single_loop(DiscretePID(; gains..., Tt = 1.0); plant = DiscreteIntegrator())) isa Build
        @test build(pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                                hold = true, tracking = true); activations = (Float64, LinearizeDual)) isa Build
        # The hold wired from a discrete limited integrator's stage-1 code.
        @test build(discrete_hold_loop(DiscretePID(; gains..., Tt = 1.0, hold = true))) isa Build
    end

    @testset "a tracking input wired from a clamp of the discrete PID's own output builds, `v` being `NoFeedthrough` (§5.4, §8.2)" begin
        @test build(pid_clamp_loop(DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, tracking = true));
                    activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "a tracking controller not engaged follows the selected command and engages without a bump, and the switch with no delay builds, `v` and `engaged` being `NoFeedthrough` (§13.7, §5.4, §8.2, §13.8, D-385)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # which adds no edge on either tier.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
        discrete_pair = DiscretePID(; gains..., Tt = 0.1, hold = true, tracking = true)
        continuous_pair = PID(; gains..., Tt = 0.1, hold = true, tracking = true)
        # With the marks stripped the edges return, and with them the refusal.
        for (pair, plant) in ((discrete_pair, DiscreteIntegrator()), (continuous_pair, Integrator()))
            @test build(standby_siblings(pair, pair, plant; delay = false); activations = (Float64, LinearizeDual)) isa Build
            stripped = MarksStripped(pair)
            d = only(diagnostics(failure(() -> build(standby_siblings(stripped, stripped, plant; delay = false)))))
            @test d isa AlgebraicCycle
            @test d.wires == ["a/u" => "sel/in1", "sel/y" => "a/v", "sel/y" => "b/v", "b/u" => "sel/in2"]
            @test build(standby_siblings(stripped, stripped, plant; delay = true)) isa Build
        end
        @test build(standby_siblings(continuous_pair, continuous_pair, Integrator(); delay = true)) isa Build
        model = standby_siblings(discrete_pair, discrete_pair, DiscreteIntegrator(); delay = true)
        @test build(model; activations = (Float64, LinearizeDual)) isa Build
        plain = DiscretePID(; gains..., Tt = 0.1)
        @test switchover_bump(model) < 0.01                                                                # 0.0042
        @test switchover_bump(standby_siblings(plain, plain, DiscreteIntegrator(); delay = true)) > 4.0    # 4.76
    end

    @testset "a hold without tracking freezes its integrator while not engaged and back-calculates against its own clamp (§13.7, D-385)" begin
        # The discrete pair of the testset above without tracking, `v` unwired: with
        # `b` in command, `a`'s clamp is free, so its `u_int` holds, and at the
        # switchover its output carries none of the selected command. With limits
        # of its own, `a`'s `u_int` moves on exactly the frames its `u_raw` passes
        # `u_max`, 50 to 86, and holds before and after.
        gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 0.1)
        frozen_pair = DiscretePID(; gains..., hold = true)
        model = standby_siblings(frozen_pair, frozen_pair, DiscreteIntegrator(); delay = false)
        @test build(model; activations = (Float64, LinearizeDual)) isa Build
        sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (mode = false,)))
        u_int0 = state(sim, "a").u_int
        u_ints = [(step!(sim; frames = 1); state(sim, "a").u_int) for _ in 1:200]
        @test all(u_int -> u_int === u_int0, u_ints)
        tracking_pair = DiscretePID(; gains..., hold = true, tracking = true)
        @test switchover_bump(model) -
              switchover_bump(standby_siblings(tracking_pair, tracking_pair, DiscreteIntegrator(); delay = true)) ≈
              2.259898927223488 atol = 1e-9    # 2.264 against 0.0042
        limited_pair = DiscretePID(; gains..., u_min = -1.0, u_max = 1.0, hold = true)
        limited_sim = Simulation(standby_siblings(limited_pair, limited_pair, DiscreteIntegrator(); delay = false);
                                 Δt_frame = 1//100, Δt_base = 1//100)
        init!(limited_sim, set(u = (mode = false,)))
        limited_frames = [(step!(limited_sim; frames = 1);
                           (u_raw = signal(limited_sim, "a", :u_raw), u_int = state(limited_sim, "a").u_int)) for _ in 1:200]
        moved = [limited_frames[k].u_int !== (k == 1 ? 0.0 : limited_frames[k - 1].u_int) for k in 1:200]
        @test findall(moved) == findall(frame -> frame.u_raw > 1.0, limited_frames) == 50:86
        @test limited_frames[end].u_int ≈ -2.9858991837419993 atol = 1e-9
    end

    @testset "the discrete PID's code reaches an outer controller one tick late and stops its integrator (§13.7, §7.3, D-383)" begin
        # The inner PID writes the code at the tick `u_raw` first passes `u_max`
        # and publishes it at the next, where the outer update reads it.
        @test build(discrete_pid_cascade(hold = true); activations = (Float64, LinearizeDual)) isa Build
        free, held = (cascade_frames(discrete_pid_cascade(; hold), 3000) for hold in (false, true))
        first_saturated = findfirst(frame -> frame.u_raw > 1, free)
        @test free[first_saturated].saturated === Int8(0)
        @test free[first_saturated + 1].saturated === Int8(1)
        stretch = findall(frame -> frame.saturated == 1, free)
        @test all(k -> held[k].u_int < free[k].u_int, stretch)
        @test maximum(frame -> frame.u_int, free) - maximum(frame -> frame.u_int, held) ≈ 1.2635695014151755 atol = 1e-9    # 6.26 against 5.00
    end

    @testset "the tracker's ports and parameters follow its sizes and its two axes (§13.7, D-383, D-385)" begin
        signals = (x = SVector{2, Float64}, z = NoFeedthrough{SVector{2, Float64}}, z_ref = SVector{2, Float64})
        @test u_types(LQRTracker(; tracker_gains()...)) == signals
        @test u_types(LQRTracker(; tracker_gains()..., hold = true, tracking = true)) ==
              merge(signals, (saturation = NoFeedthrough{SVector{2, Int8}}, engaged = NoFeedthrough{SVector{2, Bool}}, v = NoFeedthrough{SVector{2, Float64}}))
        @test u_types(DiscreteLQRTracker(; tracker_gains()..., hold = true)) ==
              merge(signals, (saturation = NoFeedthrough{SVector{2, Int8}}, engaged = NoFeedthrough{SVector{2, Bool}}))
        @test y_types(LQRTracker(; tracker_gains()...)) == (u = SVector{2, Float64}, u_raw = SVector{2, Float64})
        @test y_types(DiscreteLQRTracker(; tracker_gains()...)) ==
              (u = SVector{2, Float64}, u_raw = SVector{2, Float64}, saturated = SVector{2, Int8})
        @test LQRTracker(; tracker_gains()...) isa LQRTracker{2, 2, 2, false, false}
        @test DiscreteLQRTracker(; tracker_gains()..., hold = true) isa
              Redstone.Library.AbstractLQRTracker{2, 2, 2, true, false}
        @test LQRTracker(; tracker_gains()..., hold = true, tracking = true) isa Redstone.Library.AbstractAntiWindupController{true, true}
        @test u_types(LQRTracker(; tracker_gains()..., K_fbk = AsPort())).K_fbk === SMatrix{2, 2, Float64, 4}
        @test keys(u_types(LQRTracker(; tracker_gains()..., K_int = AsPort(), u_min = AsPort(),
                                      hold = true, tracking = true))) ==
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
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = Inf, tracking = true)
        @test_throws ArgumentError DiscreteLQRTracker(; tracker_gains()..., Tt = SVector(1.0, Inf), tracking = true)
        @test build(LQRTracker(; tracker_gains()..., Tt = AsPort(), tracking = true)) isa Build
        @test fieldnames(typeof(LQRTracker(; tracker_gains()..., K_int = AsPort()).fixed)) ==
              (:K_fbk, :K_fwd, :x_trim, :u_trim, :z_trim, :Tt, :u_min, :u_max)
        @test LQRTracker(; tracker_gains()..., Tt = SVector(1.0, 2.0)).fixed.Tt === SVector(1.0, 2.0)
        @test LQRTracker(; tracker_gains()...).fixed.u_max === SVector(1.0, 1.0)
        @test LQRTracker(K_fbk = [1.0 0; 0 1], K_fwd = [1.0 -1; 2 4]).fixed.K_int === zero(SMatrix{2, 2, Float64, 4})
    end

    @testset "the tracker's law is the feedforward, the feedback and the gated integral, on both tiers (§13.7, D-383, D-385)" begin
        # `u_raw = u_trim + K_fwd (0.4, -0.4) - (0.2, 0.3) + u_int = (0.95, -0.75)`, clamped
        # to `u = (0.95, -0.7)`; the integrator input `K_int (0.5, -0.5)` is
        # `(0.25, -0.125)`, and the correction reads `(0, 0.05) / Tt` against `u` or
        # `(-0.75, 0.45) / Tt` against `v`. `Tt = 2` and `u_min = -0.7` keep every
        # term apart. The code `(1, 0)` gates channel 1, whose input is positive,
        # `(0, -1)` channel 2, and `(-1, 0)` neither. Not engaged, both inputs are
        # zero: the correction alone, against `v` with tracking and against `u`
        # without, the freeze. The update writes `(0, -1)`.
        # The second pass schedules `K_int` and `u_min`, their values moved into `u`.
        gains = merge(tracker_gains(), (Tt = 2.0, u_min = -0.7))
        signals = (x = SVector(0.3, 0.1), z = SVector(0.4, 0.7), z_ref = SVector(0.9, 0.2))
        v = SVector(0.2, -0.3)
        x = SVector(0.05, -0.05)
        s = (u_int = SVector(0.05, -0.05), saturated = zero(SVector{2, Int8}))
        Δt = 0.01
        engaged, not_engaged = SVector(true, true), SVector(false, false)
        for (hold, tracking, axis_inputs, u_int_deriv, u_int_next) in
                ((false, false, (;), SVector(0.25, -0.1), SVector(0.0525, -0.05100062395963412)),
                 (true, false, (saturation = SVector{2, Int8}(1, 0), engaged), SVector(0.0, -0.1),
                  SVector(0.05, -0.05100062395963412)),    # the gate holds channel 1
                 (true, false, (saturation = SVector{2, Int8}(-1, 0), engaged), SVector(0.25, -0.1),
                  SVector(0.0525, -0.05100062395963412)),
                 (true, false, (saturation = SVector{2, Int8}(0, -1), engaged), SVector(0.25, 0.025),
                  SVector(0.0525, -0.049750623959634116)),    # and channel 2
                 (true, false, (saturation = SVector{2, Int8}(0, 0), engaged = not_engaged), SVector(0.0, 0.025),
                  SVector(0.05, -0.049750623959634116)),    # the freeze
                 (false, true, (; v), SVector(-0.125, 0.1), SVector(0.04875935939451174, -0.049005615636707044)),
                 (true, true, (saturation = SVector{2, Int8}(1, 0), engaged, v), SVector(-0.375, -0.1),
                  SVector(0.046259359394511736, -0.05100062395963412)),    # the fallback in channel 2
                 (true, true, (saturation = SVector{2, Int8}(0, 0), engaged, v), SVector(0.25, -0.1),
                  SVector(0.0525, -0.05100062395963412)),
                 (true, true, (saturation = SVector{2, Int8}(0, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),    # not engaged follows `v`
                 (true, true, (saturation = SVector{2, Int8}(1, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),
                 (true, true, (saturation = SVector{2, Int8}(-1, 0), engaged = not_engaged, v), SVector(-0.375, 0.225),
                  SVector(0.046259359394511736, -0.04775561563670704)),    # the flag before the code
                 (true, true, (saturation = SVector{2, Int8}(0, 0), engaged = SVector(true, false), v), SVector(0.25, 0.225),
                  SVector(0.0525, -0.04775561563670704))),    # a flag per channel
                (scheduled, scheduled_values) in
                (((;), (;)),
                 ((K_int = AsPort(), u_min = AsPort()), (K_int = SMatrix{2, 2}(0.5, 0.0, 0.0, 0.25), u_min = SVector(-0.7, -0.7))))
            u = merge(signals, axis_inputs, scheduled_values)
            controller = LQRTracker(; gains..., scheduled..., hold, tracking)
            outputs = y_feedthrough(controller, (; x, u))
            @test outputs.u_raw ≈ SVector(0.95, -0.75) atol = 1e-12
            @test outputs.u ≈ SVector(0.95, -0.7) atol = 1e-12
            @test x_deriv(controller, (; x, u, y = outputs)) ≈ u_int_deriv atol = 1e-12
            controller = DiscreteLQRTracker(; gains..., scheduled..., hold, tracking)
            outputs = y_feedthrough(controller, (; s, u, Δt))
            @test outputs.u_raw ≈ SVector(0.95, -0.75) atol = 1e-12
            @test outputs.u ≈ SVector(0.95, -0.7) atol = 1e-12
            updated = s_update(controller, (; s, u, y = outputs, Δt))
            @test updated.u_int ≈ u_int_next atol = 1e-12
            @test updated.saturated === SVector{2, Int8}(0, -1)
        end
        @test y_state(DiscreteLQRTracker(; tracker_gains()...), (; s = (u_int = s.u_int, saturated = SVector{2, Int8}(1, -1)))) ==
              (saturated = SVector{2, Int8}(1, -1),)
        @test Redstone.has_stage(y_state, DiscreteLQRTracker(; tracker_gains()...))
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
        # The step lifts `u_raw[1]` to 0.5 at once; the code is written at that
        # tick and published at the next.
        sim = Simulation(tracker_loop(DiscreteLQRTracker(; plain..., u_max = SVector(0.4, Inf))); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        samples = [(step!(sim; frames = 1);
                    (u_raw = signal(sim, "controller", :u_raw), saturated = signal(sim, "controller", :saturated)))
                   for _ in 1:100]
        first_saturated = findfirst(sample -> sample.u_raw[1] > 0.4, samples)
        @test samples[first_saturated].saturated === SVector{2, Int8}(0, 0)
        @test samples[first_saturated + 1].saturated === SVector{2, Int8}(1, 0)
        for component_type in (LQRTracker, DiscreteLQRTracker)
            @test build(tracker_loop(component_type(; integral...)); activations = (Float64, LinearizeDual)) isa Build
        end
    end

    @testset "a reference wired from the tracker's own output closes a cycle on either tier, and a tracking input does not (§5.4, §5.5, §8.2)" begin
        # `z_ref` enters `u_raw` and closes a cycle; `v`, which the integral term
        # alone reads, is `NoFeedthrough`.
        gains = tracker_loop_gains()
        for component_type in (LQRTracker, DiscreteLQRTracker)
            d = only(diagnostics(failure(() -> build(tracker_cycle(component_type(; gains...), :z_ref)))))
            @test d isa AlgebraicCycle
            @test d.wires == ["controller/u" => "feedback/in1", "feedback/y" => "controller/z_ref"]
            @test build(tracker_cycle(component_type(; gains..., tracking = true), :v);
                        activations = (Float64, LinearizeDual)) isa Build
        end
    end

    @testset "a loop from a controller's own output into any one of its marked faces builds, and with the marks stripped is refused, on both families and tiers (§5.4, §5.5, §8.2)" begin
        # The faces are listed here, not read off the marks, so a dropped mark fails.
        anti_windup = (hold = true, tracking = true)
        pid_gains = (Kp = 1.0, Ki = AsPort(), Kd = 0.2, Tt = AsPort(), anti_windup...)
        tracker_scheduled = (tracker_loop_gains()..., K_int = AsPort(), Tt = AsPort(), anti_windup...)
        pid_faces = (:saturation, :engaged, :v, :Ki, :Tt)
        tracker_faces = (:z, :saturation, :engaged, :v, :K_int, :Tt)
        for (controller, faces) in ((PID(; pid_gains...), pid_faces), (DiscretePID(; pid_gains...), pid_faces),
                                    (LQRTracker(; tracker_scheduled...), tracker_faces),
                                    (DiscreteLQRTracker(; tracker_scheduled...), tracker_faces))
            for face in faces
                @test build(face_loop(controller, face); activations = (Float64, LinearizeDual)) isa Build
                d = only(diagnostics(failure(() -> build(face_loop(MarksStripped(controller), face)))))
                @test d isa AlgebraicCycle
                @test d.wires == ["controller/u" => "feedback/u", "feedback/y" => "controller/$face"]
            end
        end
    end

    @testset "tracking trackers switched as siblings with no delay build on either tier, and the standby one follows the selected command (§13.7, §5.4, §8.2, D-385)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # `NoFeedthrough` with `engaged` and `saturation`, so the feedthrough line
        # names the switch's inputs alone. With `b` in command, `a`'s integral
        # term converges on the selected command at `Tt = 1` as the plant settles.
        for component_type in (LQRTracker, DiscreteLQRTracker)
            model = tracker_siblings(component_type(; tracker_loop_gains()..., hold = true, tracking = true))
            built = build(model; activations = (Float64, LinearizeDual))
            @test occursin("feedthrough: a/u → sel/in1, b/u → sel/in2\n", sprint(show, MIME"text/plain"(), built) * "\n")
            sim = Simulation(model; Δt_frame = 1//100, Δt_base = 1//100)
            init!(sim, set(u = (mode = false,)))
            step!(sim; frames = 200)
            @test maximum(abs.(signal(sim, "a", :u) - signal(sim, "sel"))) > 0.5      # 0.549
            step!(sim; frames = 1800)
            @test maximum(abs.(signal(sim, "a", :u) - signal(sim, "sel"))) < 1e-3     # 1.6e-4
        end
    end

    @testset "a cascade of the C172's shape: holding and tracking siblings over a tracker, the tracker's code holding the outer integrators (§13.7, §5.4, D-383, D-385)" begin
        # Each sibling's `u` reaches the switch and the switch's output its `v`,
        # which is `NoFeedthrough`, so the model builds with no delay; the
        # tracker's `u` reaches the plant, whose `out` is stage 1.
        @test build(tracker_cascade(delay = false); activations = (Float64, LinearizeDual)) isa Build
        model = tracker_cascade()
        @test build(model) isa Build
        @test build(model; activations = (Float64, LinearizeDual)) isa Build
        @test switchover_bump(model) < 0.01    # 0.0057
        # With `a` in command from the start, the trims hold channel 2 at its lower
        # limit until the step at 0.5, which lifts `u_raw[1]` to 1.08 at once.
        free, held = (cascade_frames(tracker_cascade(; hold), 300; outer = "a", inputs = (mode = true,))
                      for hold in (false, true))
        first_saturated = findfirst(frame -> frame.u_raw[1] > 0.6, free)
        @test free[first_saturated].saturated === SVector{2, Int8}(0, -1)
        @test free[first_saturated + 1].saturated === SVector{2, Int8}(1, 0)
        stretch = findall(frame -> frame.saturated[1] == 1, free)
        @test all(k -> held[k].u_int < free[k].u_int, stretch)
        @test maximum(k -> free[k].u_int - held[k].u_int, stretch) ≈ 0.21385439553190302 atol = 1e-9
    end

    @testset "every keyword constructor builds a `Float64` component from integer keywords, and a flag keyword or a misfit shape refuses one (§7.2)" begin
        @test Integrator(x0 = 1) isa Integrator{Float64}
        @test Integrator(x0 = 1) isa Integrator{Float64, false}
        @test Integrator(x0 = SVector(1, 2), reset = true) isa Integrator{SVector{2, Float64}, true}
        @test FirstOrderLag(τ = 1, x0 = 1) isa FirstOrderLag{Float64}
        @test Step(t_step = 0.25, before = 0, after = 2) isa Step{Float64, true}
        @test Sequence(times = (1,), values = (0, 2)) isa Sequence{Float64, true}
        @test Sequence(times = [0, 1], values = [SVector(0, 1), SVector(1.0, 2), SVector(3, 4)], localized = false) isa
              Sequence{SVector{2, Float64}, false}
        @test LimitedIntegrator(lower = -1, upper = 1) isa LimitedIntegrator{Float64}
        @test LimitedIntegrator(lower = -1, upper = 1, localized = false) isa LimitedIntegrator{Float64, false}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1) isa LimitedDoubleIntegrator{Float64, true}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1, localized = false) isa LimitedDoubleIntegrator{Float64, false}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1, q0 = 0, v0 = 2).v0 === 2.0
        @test LimitedDoubleIntegrator(lower = -1, upper = 1).q0 === 0.0
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              LimitedDoubleIntegrator{SVector{2, Float64}, true}
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), q0 = SVector(0, 1)).q0 === SVector(0.0, 1.0)
        @test Relay(lower = 0, upper = 1) isa Relay{Float64}
        @test Comparator(threshold = 0) isa Comparator{Float64, true}
        @test Comparator(lower = 0, upper = 1.0, localized = false) isa Comparator{Float64, false}
        @test Comparator(lower = 0, upper = 1).upper === 1.0
        @test Comparator(threshold = SVector(0, 1)) isa Comparator{SVector{2, Float64}, true}
        @test LimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              LimitedIntegrator{SVector{2, Float64}, true}
        @test Delay(K = 2, v0 = 1) isa Delay{Float64, 2}
        @test DiscreteIntegrator(s0 = 1) isa DiscreteIntegrator{Float64}
        @test DiscreteIntegrator(s0 = 1, reset = true) isa DiscreteIntegrator{Float64, true}
        @test DiscreteLimitedIntegrator(lower = -1, upper = 1, reset = true) isa DiscreteLimitedIntegrator{Float64, true}
        @test LimitedIntegrator(lower = -1, upper = 1, reset = true) isa LimitedIntegrator{Float64, true, true}
        @test_throws TypeError LimitedIntegrator(lower = -1, upper = 1, reset = 1)
        @test_throws TypeError DiscreteIntegrator(reset = 1)
        @test DiscreteLimitedIntegrator(lower = -1, upper = 1) isa DiscreteLimitedIntegrator{Float64}
        @test DiscreteLimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              DiscreteLimitedIntegrator{SVector{2, Float64}}
        @test RateLimiter(rising = 1) isa RateLimiter{Float64}
        @test RateLimiter(rising = 3).falling == 3.0
        @test Backlash(width = 1) isa Backlash{Float64}
        @test Backlash(width = 1, s0 = SVector(0, 0)).width === SVector(1.0, 1.0)
        @test Backlash(width = SVector(1, 2)) isa Backlash{SVector{2, Float64}}
        @test PID(Kp = 1) isa PID{Float64, false, false}
        @test DiscretePID(Kp = 1) isa DiscretePID{Float64, false, false}
        @test PID(Kp = 1, Tt = 1, tracking = true) isa PID{Float64, false, true}
        @test DiscretePID(Kp = 1, Tt = 1, tracking = true) isa DiscretePID{Float64, false, true}
        @test PID(Kp = 1, Ki = 1, Kd = 1, τd = 1, Tt = 1, u_min = -1, u_max = 1) isa PID{Float64, false, false}
        @test PID(Kp = SVector(1, 2)) isa PID{SVector{2, Float64}, false, false}
        @test PID(Kp = SVector(1, 2)).fixed.Ki === SVector(0.0, 0.0)
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)) isa DiscretePID{SVector{2, Float64}, false, false}
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)).fixed.Kp === SVector(1.0, 1.0)
        @test u_types(PID(Kp = SVector(1.0, 2.0), hold = true)).saturation === NoFeedthrough{SVector{2, Int8}}
        @test PID(Kp = 1, Ki = AsPort()) isa PID{Float64, false, false, <:NamedTuple}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()) isa PID{Float64}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()).fixed === (;)
        @test u_types(PID(Kp = SVector(1.0, 2.0), Ki = AsPort())).Ki === NoFeedthrough{SVector{2, Float64}}
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa LQRTracker{2, 2, 2, false, false}
        @test DiscreteLQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa DiscreteLQRTracker{2, 2, 2, false, false}
        @test all(v -> eltype(v) === Float64, values(LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]).fixed))
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4], u_max = 1).fixed.u_max === SVector(1.0, 1.0)
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;]) isa StateSpace{1, 1, 1, false}
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;], x0 = 1).x0 === SVector(1.0)
        @test TransferFunction(num = (1,), den = (1, 2)) isa TransferFunction{1, false}
        @test TransferFunction(num = [1], den = [1, 2]) isa TransferFunction{1, false}
        @test DiscreteStateSpace(A = [1;;], B = [1;;], C = [1;;]) isa DiscreteStateSpace{1, 1, 1, false}
        @test DiscreteTransferFunction(num = (1,), den = (2, -1)) isa DiscreteTransferFunction{1, false}
        @test DiscretizedStateSpace(A = [-1;;], B = [1;;], C = [1;;]) isa DiscretizedStateSpace{1, 1, 1, false}
        @test DiscretizedTransferFunction(num = (1,), den = (1, 2)) isa DiscretizedTransferFunction{1, false}
        @test all(v -> v isa Float64, values(PID(Kp = 1).fixed))
        @test all(v -> v isa Float64, values(DiscretePID(Kp = 1).fixed))
        @test_throws TypeError Step(t_step = 0.25, localized = 1)
        @test_throws TypeError LimitedIntegrator(lower = -1, upper = 1, localized = 1)
        @test_throws TypeError LimitedDoubleIntegrator(lower = -1, upper = 1, localized = 1)
        @test_throws TypeError Integrator(reset = 1)
        @test_throws TypeError Sequence(times = (1,), values = (0, 1), localized = 1)
        @test_throws ArgumentError Sequence(times = (0.5, 0.25), values = (0, 1, 2))
        @test_throws ArgumentError Sequence(times = (0.25, 0.25), values = (0, 1, 2))
        @test_throws ArgumentError Sequence(times = (0.25, 0.5), values = (0, 1))
        @test_throws ArgumentError Sequence(times = (0.25,), values = (0, 1, 2))
        # Keywords sharing `V` broadcast to one shape, so a scalar pairs with a
        # vector; two lengths are Julia's `DimensionMismatch`, as on the PID.
        for integrator_type in (LimitedIntegrator, LimitedDoubleIntegrator, DiscreteLimitedIntegrator)
            @test integrator_type(lower = -1, upper = SVector(1, 2)).lower === SVector(-1.0, -1.0)
            @test_throws DimensionMismatch integrator_type(lower = SVector(-1, -1), upper = SVector(1, 1, 1))
        end
        @test LimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), x0 = 0.5).x0 === SVector(0.5, 0.5)
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), q0 = 0.5, v0 = 1).v0 === SVector(1.0, 1.0)
        @test Step(t_step = 0.25, after = SVector(1, 2)).before === SVector(0.0, 0.0)
        @test Sequence(times = (1,), values = (0, SVector(1, 2))) isa Sequence{SVector{2, Float64}, true}
        @test Relay(lower = 0, upper = SVector(1, 2)).on === SVector(1.0, 1.0)
        @test Comparator(lower = 0, upper = SVector(1, 2)).lower === SVector(0.0, 0.0)
        @test GaussianWhiteNoise(seed = 1, μ = 1, σ = SVector(1, 2)).μ === SVector(1.0, 1.0)
        @test_throws DimensionMismatch Relay(lower = SVector(0, 0), upper = SVector(1, 1, 1))
        @test_throws DimensionMismatch Step(t_step = 0.25, before = SVector(0, 0), after = SVector(1, 1, 1))
        @test_throws DimensionMismatch Sequence(times = (1,), values = (SVector(0, 0), SVector(1, 1, 1)))
        for integrator_type in (LimitedIntegrator, LimitedDoubleIntegrator, DiscreteLimitedIntegrator)
            @test_throws ArgumentError integrator_type(lower = 1, upper = -1)
            @test_throws ArgumentError integrator_type(lower = 1, upper = 1)
            @test_throws ArgumentError integrator_type(lower = SVector(-1, 1), upper = SVector(1, 0))
            @test integrator_type(lower = SVector(-1, -1), upper = SVector(1, 1)) isa integrator_type
        end
        @test_throws ArgumentError RateLimiter(rising = 0)
        @test_throws ArgumentError RateLimiter(rising = 1, falling = -1)
        @test RateLimiter(rising = 1, falling = Inf).falling == Inf
        # The rates and `τ` broadcast with the state's keyword and are checked
        # in every component.
        @test RateLimiter(rising = SVector(1, 2)) isa RateLimiter{SVector{2, Float64}}
        @test RateLimiter(rising = 1, s0 = SVector(0, 0)).falling === SVector(1.0, 1.0)
        @test_throws ArgumentError RateLimiter(rising = SVector(1, 0))
        @test_throws ArgumentError RateLimiter(rising = 1, falling = SVector(1, -1))
        @test_throws DimensionMismatch RateLimiter(rising = SVector(1, 2), falling = SVector(1, 2, 3))
        @test_throws ArgumentError Backlash(width = 0)
        @test_throws ArgumentError Backlash(width = -1)
        @test_throws ArgumentError Backlash(width = SVector(1, 0))
        @test_throws DimensionMismatch Backlash(width = SVector(1, 2), s0 = SVector(1, 2, 3))
        @test FirstOrderLag(τ = SVector(1, 2)) isa FirstOrderLag{SVector{2, Float64}}
        @test FirstOrderLag(τ = 1, x0 = SVector(0, 0)).τ === SVector(1.0, 1.0)
        @test_throws ArgumentError FirstOrderLag(τ = 0)
        @test_throws ArgumentError FirstOrderLag(τ = -1)
        @test_throws ArgumentError FirstOrderLag(τ = SVector(1, 0))
        @test_throws DimensionMismatch FirstOrderLag(τ = SVector(1, 2), x0 = SVector(0, 0, 0))
        # A continuous controller refuses a non-positive time constant, and a
        # discrete one a negative, since its zero is a legal limit; a port is
        # the model's to keep so.
        for pid in (PID, DiscretePID)
            @test_throws ArgumentError pid(Kp = 1.0, u_min = 1, u_max = -1)
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), u_min = SVector(-1, 1), u_max = SVector(1, 0))
            @test pid(Kp = 1.0, u_min = 1, u_max = 1) isa pid
            @test pid(Kp = 1.0, u_min = AsPort(), u_max = -1) isa pid
            @test_throws ArgumentError pid(Kp = 1.0, τd = -0.1)
            @test_throws ArgumentError pid(Kp = 1.0, Tt = -1.0)
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), τd = SVector(0.1, -0.1))
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), Tt = SVector(1.0, -1.0))
            @test pid(Kp = 1.0, τd = AsPort(), Tt = AsPort()) isa pid
        end
        @test_throws ArgumentError PID(Kp = 1.0, τd = 0)
        @test_throws ArgumentError PID(Kp = 1.0, Tt = 0)
        @test_throws ArgumentError PID(Kp = SVector(1.0, 1.0), Tt = SVector(1.0, 0.0))
        @test DiscretePID(Kp = 1.0, τd = 0, Tt = 0) isa DiscretePID
        for tracker in (LQRTracker, DiscreteLQRTracker)
            @test_throws ArgumentError tracker(; tracker_gains()..., u_min = 1.0, u_max = -1.0)
            @test_throws ArgumentError tracker(; tracker_gains()..., u_min = SVector(-1.0, 1.0), u_max = SVector(1.0, 0.0))
            @test tracker(; tracker_gains()..., u_min = AsPort(), u_max = -1.0) isa tracker
            @test_throws ArgumentError tracker(; tracker_gains()..., Tt = -1.0)
            @test_throws ArgumentError tracker(; tracker_gains()..., Tt = SVector(1.0, -1.0))
            @test tracker(; tracker_gains()..., Tt = AsPort()) isa tracker
        end
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = 0.0)
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = SVector(1.0, 0.0))
        @test DiscreteLQRTracker(; tracker_gains()..., Tt = 0.0) isa DiscreteLQRTracker
        @test_throws ArgumentError Relay(lower = 1, upper = 0)
        @test_throws ArgumentError Relay(lower = SVector(0, 1), upper = SVector(1, 0))
        @test_throws TypeError Comparator(threshold = 0, localized = 1)
        @test_throws ArgumentError Comparator()
        @test_throws ArgumentError Comparator(lower = 0)
        @test_throws ArgumentError Comparator(upper = 1)
        @test_throws ArgumentError Comparator(threshold = 0, lower = -1)
        @test_throws ArgumentError Comparator(threshold = 0, upper = 1)
        @test_throws ArgumentError Comparator(threshold = 0, lower = -1, upper = 1)
        @test_throws ArgumentError Comparator(lower = 1, upper = 0)
        @test_throws ArgumentError Comparator(lower = SVector(0, 0), upper = SVector(-1, 1))
        @test_throws TypeError PID(Kp = 1, hold = 1)
        @test_throws TypeError PID(Kp = 1, tracking = 1)
        @test_throws TypeError PID(Kp = 1, Tt = 1, tracking = 1)
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5], C = [1 2; 0 1])
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1], x0 = [1, 2, 3])
        @test_throws ArgumentError StateSpace(A = zeros(0, 0), B = zeros(0, 1), C = zeros(1, 0), D = [2.0;;])
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1)
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1, σ = 1.0, psd = 1.0)
    end

    @testset "a keyword is made `Float64`, and an array keyword an `SArray`, on either tier (§7.1, §13.7, D-320)" begin
        # The build admits `Float64` and `SArray`s of it alone, so an array
        # keyword of any kind becomes the `SArray` of its size, one keyword,
        # several, or the PID's shape.
        @test Integrator(x0 = [1.0, 2.0]).x0 === SVector(1.0, 2.0)
        @test DiscreteIntegrator(s0 = zeros(2, 2, 2)) isa DiscreteIntegrator{SArray{Tuple{2, 2, 2}, Float64, 3, 8}}
        @test Delay(K = 1, v0 = MVector(1, 2)).v0 === SVector(1.0, 2.0)
        @test Relay(lower = [0.0, 0.0], upper = MVector(1.0, 1.0)) isa Relay{SVector{2, Float64}}
        @test GaussianWhiteNoise(seed = 1, σ = [1.0, 2.0]) isa GaussianWhiteNoise{SVector{2, Float64}}
        @test PID(Kp = [1.0, 2.0]) isa PID{SVector{2, Float64}}
        @test DiscretePID(Kp = ones(2, 2)).fixed.Ki === zero(SMatrix{2, 2, Float64})
        # A spelled type parameter has no value to convert.
        @test_throws TypeError Freeze{MVector{2, Float64}}
        # Past `STATIC_WARN_LENGTH` elements the conversion warns, once per session.
        @test_logs Integrator(x0 = zeros(Redstone.Library.STATIC_WARN_LENGTH))
        @test_logs (:warn, r"513 elements becomes an `SArray`") Integrator(x0 = zeros(Redstone.Library.STATIC_WARN_LENGTH + 1))
        # A `Float32` converts as an `Int` does, one keyword or several.
        @test Integrator(x0 = 1.5f0).x0 === 1.5
        @test Integrator(x0 = SVector(1.5f0, 2f0)).x0 === SVector(1.5, 2.0)
        @test DiscreteIntegrator(s0 = 1.5f0).s0 === 1.5
        @test Delay(K = 1, v0 = 1.5f0).v0 === 1.5
        @test Relay(lower = 0f0, upper = 1f0) isa Relay{Float64}
    end

    @testset "the loops' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (servo_loop(true), servo_loop(false), bang_bang_loop(),
                      vector_limited_model(true), vector_limited_model(false), vector_relay_model(),
                      double_limited_model(true), double_limited_model(false),
                      vector_double_limited_model(true), vector_double_limited_model(false),
                      lower_double_limited_model(true), lower_double_limited_model(false),
                      vector_lower_double_limited_model(true), vector_lower_double_limited_model(false),
                      pid_single_loop(pid_controller(false, false)), vector_pid_loop(), vector_standby_loop(),
                      scheduled_pid_loop(), pid_single_loop(pid_assembly(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0,
                                                   u_min = -1.0, u_max = 1.0)),
                      pid_servo_loop(PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, tracking = true)),
                      pid_cascade(PID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                                  hold = true, tracking = true),
                      tracker_loop(LQRTracker(; tracker_loop_gains()...)))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "every library component passes the shadowing check from its own module (§8.1, D-246, D-313)" begin
        # The reason `Library` is a submodule: its parent module is `Library`,
        # which reaches the declarations by import alone, as a user's component
        # file does, so a missing import here would surface as
        # `DeclarationShadowed`.
        for comp in (Or{3}(), And{2}(), SumJunction{Float64,2}(), Junction{Float64,Float64,2}(max),
                     Pack{Float64, 2}(), Unpack{Float64, 2}(), Switch{Float64}(),
                     Source(sin), Source{Bool}(t -> t >= 0.5),
                     Constant(1.0), UnitDelay(0.0), Freeze{Float64}(), StopRequest(reason = "x"),
                     Delay(K = 3, v0 = 0.0), Delay(K = 2, v0 = SVector(0.0, 0.0)),
                     DiscreteIntegrator(), DiscreteLimitedIntegrator(lower = -1.0, upper = 1.0),
                     DiscreteLimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     RateLimiter(rising = 1.0), Backlash(width = 1.0),
                     Integrator(), Integrator(reset = true), LimitedIntegrator(lower = 0, upper = 1, reset = true),
                     DiscreteIntegrator(reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, reset = true),
                     FirstOrderLag(τ = 1.0), Step(t_step = 1.0),
                     Step(t_step = 1.0, localized = false), Sequence(times = (1.0,), values = (0.0, 1.0)),
                     Sequence(times = (0.0, 1.0), values = (SVector(0.0), SVector(1.0), SVector(2.0)), localized = false),
                     LimitedIntegrator(lower = -1.0, upper = 1.0),
                     LimitedIntegrator(lower = -1.0, upper = 1.0, localized = false),
                     Relay(lower = 0.2, upper = 0.8),
                     LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0), localized = false),
                     LimitedDoubleIntegrator(lower = -1.0, upper = 1.0),
                     LimitedDoubleIntegrator(lower = -1.0, upper = 1.0, localized = false),
                     LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0), localized = false),
                     Relay(lower = SVector(0.2, 0.2), upper = SVector(0.8, 0.8)),
                     Comparator(threshold = 0.0), Comparator(lower = -1.0, upper = 0.0, localized = false),
                     Comparator(threshold = SVector(0.0, 1.0)), Comparator(threshold = SVector(0.0, 1.0), localized = false),
                     PID(Kp = 1.0), PID(Kp = 1.0, hold = true), PID(Kp = 1.0, Tt = 1.0, tracking = true),
                     PID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [0.0;;]),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]), two_state_system(),
                     lag_form(), lead_lag(), second_order(),
                     DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;]),
                     DiscreteTransferFunction(num = (0.5,), den = (1, -0.5)), scalar_hold(),
                     DiscretizedStateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]),
                     DiscretizedTransferFunction(num = (1,), den = (0.5, 1)),
                     DiscretizedTransferFunction(num = (1, 2), den = (1, 5)),
                     DiscretePID(Kp = 1.0), DiscretePID(Kp = 1.0, hold = true),
                     DiscretePID(Kp = 1.0, Tt = 1.0, tracking = true), DiscretePID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true),
                     DiscretePID(Kp = 1.0, Tt = 0.0, hold = true, tracking = true),
                     PID(Kp = SVector(1.0, 2.0), Tt = 1.0, hold = true, tracking = true),
                     DiscretePID(Kp = SVector(1.0, 2.0), Tt = 1.0, hold = true, tracking = true),
                     PID(Kp = AsPort(), b = 0.5, c = 1.0), DiscretePID(Kp = 1.0, Ki = AsPort(), Tt = AsPort()),
                     LQRTracker(; tracker_gains()..., hold = true, tracking = true),
                     DiscreteLQRTracker(; tracker_gains()..., Tt = 0.0, hold = true, tracking = true),
                     GaussianWhiteNoise(seed = 1, σ = 1.0),
                     GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0)))
            @test parentmodule(typeof(comp)) === Redstone.Library
            @test isempty(foreign_declarations(comp))
            # A bare input is no root input, so the component builds under the
            # rig (D-437).
            @test build(u_types(comp) isa NamedTuple ? comp : fed(comp)) isa Build
        end
    end

    @testset "the rig satisfies an abstract entry with a stub and surfaces the rest (§13.7, §8.2)" begin
        # Alone, the leaf's abstract entry becomes a root input nothing types.
        d = only(diagnostics(failure(() -> build(TerrainGain()))))
        @test d isa AbstractAtRoot && d.face === :terrain
        rig = TerrainRig()
        @test build(rig).structure.root_inputs == [:var"dut.k"]
        sim = Simulation(rig; Δt_frame = 1//100)
        init!(sim, set(u = (var"dut.k" = 2.0,)))
        @test signal(sim, "dut", :h) == rig.stub.value.h0 * 2
    end
end
