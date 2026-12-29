# --- the library's continuous dynamics (§13.7) ---------------------------------
# The integrator, the lag and the two limited integrators, each built in a model
# and read off the snapshot. The models are built at top level, like the
# fixtures they reuse.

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

# A reset-form integrator in unit feedback from `1`, its `reset` held low.
reset_feedback_loop(integrator) =
    Group((; r = Constant(1.0), f = Constant(false), e = Junction{Float64, Float64, 2}(-), p = integrator);
          local_wires = ("r/y" => "e/in1", (integrator isa DiscreteLimitedIntegrator || integrator isa LimitedIntegrator ? "p/out" : "p/y") => "e/in2",
                         "e/y" => "p/u", "f/y" => "p/reset"))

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

# A component's one-state linearization through the root input `in`.
component_linearization(comp) =
    (sim = Simulation(fed(comp); h_max = 1//100);
     init!(sim, set(u = (in = 0.0,)));
     linearize(sim, taps(x = (q = get_state("c"),), u = (in = get_input("", :in),))))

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

function library_continuous_allocations()
    @testset "the reset model's phase bodies, at Float64 and at ServiceDual, and its quiet boundary allocate nothing (§9.8)" begin
        vector_limits = (lower = SVector(0, 0), upper = SVector(1, 1), x0 = SVector(0.5, 0.5))
        for localized in (true, false),
            (integrator, input) in ((Integrator(x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true, localized = false), 1.0),
                               (Integrator(x0 = SVector(0.5, 0.5), reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true, localized = false), SVector(1.0, -1.0)))
            sim = Simulation(pulse_reset_model(localized; integrator = integrator, input = input); h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the lag models' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (lag_model(SVector(1.0, -1.0)), vector_lag_model())
            @test build(model; activations = (Float64, ServiceDual)) isa Build
            sim = Simulation(model; h_max = 1//100)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the limited integrator models' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (servo_loop(true), servo_loop(false), vector_limited_model(true), vector_limited_model(false),
                      double_limited_model(true), double_limited_model(false), vector_double_limited_model(true),
                      vector_double_limited_model(false), lower_double_limited_model(true),
                      lower_double_limited_model(false), vector_lower_double_limited_model(true),
                      vector_lower_double_limited_model(false))
            sim = Simulation(model; h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end
end

function library_integrator_and_lag()
    @testset "the integrator integrates its input, scalar or vector, and linearizes to A = 0, B = 1 (§13.7, §7.2)" begin
        sim = Simulation(integrator_model(1.0, 2.0); h_max = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 0.5)
        @test state(sim, "i") ≈ 2.0 atol = 1e-12
        @test signal(sim, "i") == state(sim, "i")
        vector_sim = Simulation(integrator_model(SVector(0.0, 1.0), SVector(1.0, -1.0)); h_max = 1//100)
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
            @test build(pulse_reset_model(localized); activations = (Float64, ServiceDual, ProbeDual)) isa Build
        end
    end

    @testset "a rising `reset` writes `x0` once, on the boundary the step's event makes, and again at the next rise (§3.1, §5.3, §10.6, D-141)" begin
        h = 1//10
        bracket_width = Simulation(pulse_reset_model(true); h_max = h).model.deployment.localization_reltol * h    # in time (§10.4)
        # At t = 0.2, 0.3, 0.5, 0.8 and 1.0: the localized steps reset at 0.25
        # and 0.85, the non-localized ones at the boundaries 0.3 and 0.9.
        for (localized, expected, atol) in ((true, (0.7, 0.55, 0.75, 1.05, 0.65), bracket_width),
                                            (false, (0.7, 0.5, 0.7, 1.0, 0.6), 1e-12))
            sim = Simulation(pulse_reset_model(localized); h_max = h)
            init!(sim, set())
            for (t_plus, x) in zip((2h, h, 2h, 3h, 2h), expected)
                step!(sim; t_plus = t_plus)
                @test state(sim, "i") ≈ x atol = atol
            end
        end
        # A `reset` holding at t₀ fires at boundary zero, over the condition's
        # state, and only there.
        held = Simulation(Group((; k = Constant(1.0), r = Constant(true), i = Integrator(x0 = 0.5, reset = true));
                                local_wires = ("k/y" => "i/u", "r/y" => "i/reset")); h_max = h)
        init!(held, at("i", set(x = 2.0)))
        @test state(held, "i") === 0.5
        step!(held; t_plus = 3h)
        @test state(held, "i") ≈ 0.8 atol = 1e-12
    end

    @testset "the reset form linearizes as the plain one about a held `reset`, which no tap can seed (§14.10, D-168)" begin
        sim = Simulation(reset_root_model(); h_max = 1//100)
        init!(sim, set(u = (in = 0.0, reset = false)))
        linearization = linearize(sim, taps(x = (q = get_state("c"),), u = (in = get_input("", :in),)))
        @test isapprox(linearization.A, [0.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (q = get_state("c"),),
                                                              u = (in = get_input("", :in), r = get_input("", :reset)))))))
        @test d isa TapResolution && d.reason === :unseedable && d.tap === :u && d.declared === Bool
    end

    @testset "the limited integrator's reset lands `x0` with its code: inside free, on or beyond a limit saturated (§3.1, §5.3, §10.6, D-141)" begin
        integrator = LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true)
        @test u_types(integrator) == (u = Float64, reset = Bool)
        policies = only(row for row in build(pulse_reset_model(true; integrator = integrator)).events.components if row.path == "i").policies
        @test length(policies) == 5 && policies.reset === :non_localized
        h = 1//10
        bracket_width = Simulation(pulse_reset_model(true; integrator = integrator); h_max = h).model.deployment.localization_reltol * h
        # At t = 0.2, 0.3, 0.5, 0.8 and 1.0: the resets land as the integrator's,
        # the integrator saturates at 0.8, and the second reset frees it from
        # the limit.
        for (localized, expected, atol) in ((true, (0.7, 0.55, 0.75, 1.0, 0.65), bracket_width),
                                            (false, (0.7, 0.5, 0.7, 1.0, 0.6), 1e-12)),
            leaves_localized in (true, false)
            limited = LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true, localized = leaves_localized)
            sim = Simulation(pulse_reset_model(localized; integrator = limited); h_max = h)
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
            held = Simulation(held_reset_model(LimitedIntegrator(lower = 0, upper = 1, x0 = x0, reset = true), 1.0); h_max = h)
            init!(held, at("i", set(x = 0.2)))
            @test state(held, "i") === 1.0 && modes(held, "i") === Int8(1)
            step!(held; t_plus = 3h)
            @test state(held, "i") === 1.0 && modes(held, "i") === Int8(1)
        end
        # A reset arriving while the integrator sits saturated from t₀ lands
        # `x0` clamped with its code: no hit event follows to repair either,
        # since the hit guard held already.
        for x0 in (1.0, 2.0)
            saturated = Simulation(pulse_reset_model(true; integrator = LimitedIntegrator(lower = 0, upper = 1, x0 = x0, reset = true)); h_max = h)
            init!(saturated, set())
            step!(saturated; t_plus = 3h)
            @test state(saturated, "i") === 1.0 && modes(saturated, "i") === Int8(1)
        end
        for leaves_localized in (true, false)
            vector_integrator = LimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1), x0 = SVector(0.5, 2.0),
                                             reset = true, localized = leaves_localized)
            @test build(held_reset_model(vector_integrator, SVector(1.0, 1.0)); activations = (Float64, ServiceDual, ProbeDual)) isa Build
            # Component 2 lands on its limit under an outward input, so it stays there.
            vector_sim = Simulation(held_reset_model(vector_integrator, SVector(1.0, 1.0)); h_max = h)
            init!(vector_sim, at("i", set(x = SVector(0.2, 0.2))))
            @test state(vector_sim, "i") === SVector(0.5, 1.0) && modes(vector_sim, "i") === SVector{2, Int8}(0, 1)
            step!(vector_sim; t_plus = h)
            @test isapprox(state(vector_sim, "i"), SVector(0.6, 1.0); atol = 1e-12) && modes(vector_sim, "i") === SVector{2, Int8}(0, 1)
            # An inward input frees the component its reset landed on the limit.
            inward = Simulation(held_reset_model(vector_integrator, SVector(1.0, -1.0)); h_max = h)
            init!(inward, at("i", set(x = SVector(0.2, 0.2))))
            @test modes(inward, "i") === SVector{2, Int8}(0, 0)
        end
        # The reset forms keep their output from stage 1, so they break a loop.
        for form in (integrator, DiscreteIntegrator(reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, reset = true))
            @test !Redstone.has_stage(y_feedthrough, form)
            @test build(reset_feedback_loop(form)) isa Build
        end
    end

    @testset "the lag relaxes to its input at 1/τ, and linearizes to A = -1/τ, B = 1/τ (§13.7, §7.2)" begin
        sim = Simulation(lag_model(1.0); h_max = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1.0)
        @test state(sim, "l") ≈ 1 - exp(-2) rtol = 1e-7
        @test signal(sim, "l") == state(sim, "l")
        vector_sim = Simulation(lag_model(SVector(1.0, -2.0)); h_max = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1.0)
        @test isapprox(state(vector_sim, "l"), (1 - exp(-2)) * SVector(1.0, -2.0); rtol = 1e-7)
        # `τ` broadcasts with `x0`, so each component relaxes at its own rate.
        rates_sim = Simulation(vector_lag_model(); h_max = 1//100)
        init!(rates_sim, set())
        step!(rates_sim; t_plus = 1.0)
        @test isapprox(state(rates_sim, "l"), SVector(1 - exp(-2), -2 * (1 - exp(-4))); rtol = 1e-7)
        linearization = component_linearization(FirstOrderLag(τ = 0.5))
        @test isapprox(linearization.A, [-2.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [2.0;;]; atol = 1e-12)
        # The time constant is made `Float64` whatever the keyword's type.
        @test FirstOrderLag(τ = 1) isa FirstOrderLag{Float64}
    end
end

function library_limited_integrator()
    @testset "the limited integrator saturates exactly, frees on its input's sign, and linearizes by its mode (§10.4, §10.6, D-313)" begin
        @test y_types(LimitedIntegrator(lower = -1.0, upper = 0.5)) == (out = Float64, saturation = Int8)
        # The step's jump carries its own boundary, so the non-localized
        # departure fires there too.
        for localized in (true, false)
            sim = Simulation(limited_model(localized); h_max = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.7)
            @test state(sim, "li") == 0.5 && modes(sim, "li") === Int8(1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.3)
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
            @test state(sim, "li") ≈ -0.45 atol = bracket_width
            @test modes(sim, "li") === Int8(0)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") == -1.0 && modes(sim, "li") === Int8(-1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        # The derivative reads the mode, so the Jacobian does too.
        @test isapprox(component_linearization(LimitedIntegrator(lower = -1.0, upper = 0.5)).B, [1.0;;]; atol = 1e-12)
        rig = Simulation(fed(LimitedIntegrator(lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(rig, set(u = (in = 1.0,)))
        step!(rig; t_plus = 0.7)
        @test state(rig, "c") == 0.5 && modes(rig, "c") === Int8(1)
        linearization = linearize(rig, taps(x = (q = get_state("c"),), u = (in = get_input("", :in),)))
        @test isapprox(linearization.B, [0.0;;]; atol = 1e-12)
        # An `x0` outside the limits is clamped at boundary zero (§10.6).
        clamped = Simulation(fed(LimitedIntegrator(x0 = 2.0, lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(clamped, set(u = (in = 1.0,)))
        @test state(clamped, "c") == 0.5 && modes(clamped, "c") === Int8(1)
        clamped_lower = Simulation(fed(LimitedIntegrator(x0 = -2.0, lower = -1.0, upper = 0.5)); h_max = 1//10)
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
            sim = Simulation(zero_input_model(level, lower, upper, localized); h_max = 1//10)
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
            sim = Simulation(vector_limited_model(localized); h_max = 1//10)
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
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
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
        @test build(vector_limited_model(true); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "the vector limited integrator linearizes each component by its own mode (§7.2, §14.10, D-276, D-313)" begin
        # At 0.7 component 1 is clamped at its upper limit and component 2 is free.
        rig = Simulation(fed(LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(0.5, 0.8))); h_max = 1//10)
        init!(rig, set(u = (in = SVector(1.0, 0.0),)))
        step!(rig; t_plus = 0.7)
        linearization = linearize(rig, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                            u = (in1 = get_input("", "in[1]"), in2 = get_input("", "in[2]"))))
        @test isapprox(linearization.A, zeros(2, 2); atol = 1e-12)
        @test isapprox(linearization.B, diagm([0.0, 1.0]); atol = 1e-12)
    end

    @testset "the limited integrator's hit guards read `u` on the limit, so a return after a leave stops it (§2.3, §10.4, §10.6)" begin
        for localized in (true, false), side in (1, -1)
            limit = side * 0.02
            code = Int8(side)
            for model in (dip_across_boundary_model(side, localized), dip_across_boundary_model(side, localized; reset = true))
                sim = Simulation(model; h_max = 1//2)
                init!(sim, set())
                step!(sim; t_plus = 1.0)
                @test state(sim, "li") === limit && modes(sim, "li") === code
                step!(sim; t_plus = 1.0)
                @test state(sim, "li") === limit && modes(sim, "li") === code
            end
            split = Simulation(dip_in_split_step_model(side, localized); h_max = 1//1)
            init!(split, set())
            step!(split; t_plus = 1.0)
            @test state(split, "li") === limit && modes(split, "li") === code
            # Over a vector, each guard reads its own component.
            for index in (1, 2)
                other = 3 - index
                vector_sim = Simulation(vector_dip_model(side, index, localized); h_max = 1//2)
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
                leaving = Simulation(vector_leave_model(side, index, localized); h_max = 1//10)
                init!(leaving, set())
                step!(leaving; t_plus = 2.0)
                bracket_width = leaving.model.deployment.localization_reltol * leaving.model.deployment.h_max    # in time (§10.4)
                @test state(leaving, "li")[index] ≈ side * (0.02 - 0.95) atol = bracket_width
                @test state(leaving, "li")[other] ≈ side * 2.0 atol = bracket_width
                @test modes(leaving, "li") == SVector{2, Int8}(0, 0)
            end
            # A slow departure: `x` rounds back onto the limit and keeps leaving.
            slow = Simulation(slow_single_departure_model(side, localized); h_max = 1//1000)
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
                rig = Simulation(fed(LimitedIntegrator(x0 = limit, lower = lower, upper = upper, localized = localized)); h_max = 1//10)
                init!(rig, set(u = (in = input,)))
                (state(rig, "c"), modes(rig, "c"))
            end
            @test start(side) === (limit, code)
            @test start(0.0) === (limit, code)
            @test start(-side) === (limit, Int8(0))
        end
    end

    @testset "the limited integrator's departures follow `localized`, and its arrivals are localized (§2.3, §10.4, D-566)" begin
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
        localized_sim = Simulation(ramp_limited_model(true); h_max = 1//10)
        init!(localized_sim, set())
        step!(localized_sim; t_plus = 3.0)
        bracket_width = localized_sim.model.deployment.localization_reltol * localized_sim.model.deployment.h_max    # in time (§10.4)
        @test state(localized_sim, "li") ≈ 0.4 - 1.95^2 / 2 atol = bracket_width
        non_localized_sim = Simulation(ramp_limited_model(false); h_max = 1//10)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 3.0)
        @test state(non_localized_sim, "li") ≈ -1.5 atol = 1e-12    # RK4 is exact on the quadratic
        @test 0 < state(non_localized_sim, "li") - state(localized_sim, "li") ≤ 0.1^2 / 2
    end
end

function library_limited_double_integrator()
    @testset "the limited double integrator stops exactly, at rest, frees on its input's sign, and linearizes by its mode (§10.4, §10.6)" begin
        @test y_types(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)) ==
              (out = Float64, velocity = Float64, saturation = Int8)
        # The step's jump carries its own boundary, so both policies leave at
        # 1.05: q = 0.5 - (t - 1.05)² / 2 and v = -(t - 1.05) from there.
        for localized in (true, false)
            sim = Simulation(double_limited_model(localized); h_max = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = 0.5, v = 0.0) && modes(sim, "li") === Int8(1)
            @test signal(sim, "li", :velocity) === 0.0
            @test signal(sim, "li", :saturation) === modes(sim, "li")
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
            @test state(sim, "li").q ≈ 0.5 - 0.95^2 / 2 atol = bracket_width
            @test state(sim, "li").v ≈ -0.95 atol = bracket_width
            @test modes(sim, "li") === Int8(0)
            @test signal(sim, "li", :velocity) === state(sim, "li").v
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = -1.0, v = 0.0) && modes(sim, "li") === Int8(-1)
            @test signal(sim, "li", :saturation) === modes(sim, "li")
        end
        # The derivative reads the mode, so the Jacobian does too.
        double_taps = taps(x = (q = get_state("c", "q"), v = get_state("c", "v")), u = (in = get_input("", :in),))
        free_rig = Simulation(fed(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(free_rig, set(u = (in = 0.0,)))
        free_linearization = linearize(free_rig, double_taps)
        @test isapprox(free_linearization.A, [0.0 1.0; 0.0 0.0]; atol = 1e-12)
        @test isapprox(free_linearization.B, [0.0; 1.0;;]; atol = 1e-12)
        rig = Simulation(fed(LimitedDoubleIntegrator(lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(rig, set(u = (in = 1.0,)))
        step!(rig; t_plus = 1.5)
        @test state(rig, "c") === (q = 0.5, v = 0.0) && modes(rig, "c") === Int8(1)
        saturated_linearization = linearize(rig, double_taps)
        @test isapprox(saturated_linearization.A, zeros(2, 2); atol = 1e-12)
        @test isapprox(saturated_linearization.B, zeros(2, 1); atol = 1e-12)
        # A `q0` outside the limits is clamped at boundary zero, `v0` zeroed (§10.6).
        clamped = Simulation(fed(LimitedDoubleIntegrator(q0 = 2.0, v0 = 3.0, lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(clamped, set(u = (in = 1.0,)))
        @test state(clamped, "c") === (q = 0.5, v = 0.0) && modes(clamped, "c") === Int8(1)
        clamped_lower = Simulation(fed(LimitedDoubleIntegrator(q0 = -2.0, v0 = -3.0, lower = -1.0, upper = 0.5)); h_max = 1//10)
        init!(clamped_lower, set(u = (in = -1.0,)))
        @test state(clamped_lower, "c") === (q = -1.0, v = 0.0) && modes(clamped_lower, "c") === Int8(-1)
    end

    @testset "the limited double integrator's hit guards read `v` and `u` on the limit, so a return inside the leave's step stops it (§2.3, §10.4, §10.6)" begin
        for localized in (true, false), side in (1, -1)
            limit = side * CASCADE_LIMIT
            code = Int8(side)
            sim = Simulation(cascade_return_model(side, localized); h_max = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 0.6)
            @test state(sim, "li") === (q = limit, v = 0.0) && modes(sim, "li") === code
            step!(sim; t_plus = 0.4)
            @test state(sim, "li") === (q = limit, v = 0.0) && modes(sim, "li") === code
            # Over a vector, each guard reads its own component.
            for index in (1, 2)
                other = 3 - index
                vector_sim = Simulation(vector_cascade_return_model(side, index, localized); h_max = 1//10)
                init!(vector_sim, set())
                step!(vector_sim; t_plus = 1.0)
                @test state(vector_sim, "li").q[index] === limit && state(vector_sim, "li").v[index] === 0.0
                @test state(vector_sim, "li").q[other] ≈ side * 0.5 atol = 1e-12
                @test state(vector_sim, "li").v[other] ≈ side * 1.0 atol = 1e-12
                @test modes(vector_sim, "li")[index] === code && modes(vector_sim, "li")[other] === Int8(0)
            end
            # A slow departure: `q` rounds back onto the limit, and `v` keeps growing.
            slow = Simulation(slow_departure_model(side, localized); h_max = 1//1000)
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
                rig = Simulation(fed(LimitedDoubleIntegrator(q0 = limit, v0 = v0, lower = lower, upper = upper, localized = localized)); h_max = 1//10)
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
            sim = Simulation(lower_double_limited_model(localized); h_max = 1//10)
            init!(sim, set())
            step!(sim; t_plus = 1.0)
            @test state(sim, "li") === (q = -0.5, v = 0.0) && modes(sim, "li") === Int8(-1)
            step!(sim; t_plus = 1.0)
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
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
            rig = Simulation(fed(LimitedDoubleIntegrator(v0 = 2.0, lower = -1.0, upper = 0.5, localized = localized)); h_max = 1//10)
            init!(rig, set(u = (in = -1.0,)))
            step!(rig; t_plus = 1.0)
            bracket_width = rig.model.deployment.localization_reltol * rig.model.deployment.h_max    # in time (§10.4)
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
            sim = Simulation(zero_input_double_model(level, lower, upper, localized); h_max = 1//10)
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
            sim = Simulation(vector_double_limited_model(localized); h_max = 1//10)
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
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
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
            sim = Simulation(vector_lower_double_limited_model(localized); h_max = 1//10)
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
            bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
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
        @test build(double_limited_model(true); activations = (Float64, ServiceDual)) isa Build
        @test build(vector_double_limited_model(true); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "the limited double integrator's departures follow `localized`, and its arrivals are localized (§2.3, §10.4, D-566)" begin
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
        localized_sim = Simulation(ramp_double_limited_model(true); h_max = 1//10)
        init!(localized_sim, set())
        step!(localized_sim; t_plus = 3.0)
        bracket_width = localized_sim.model.deployment.localization_reltol * localized_sim.model.deployment.h_max    # in time (§10.4)
        @test state(localized_sim, "li").q ≈ 0.15 - 1.95^3 / 6 atol = bracket_width
        @test state(localized_sim, "li").v ≈ -1.95^2 / 2 atol = bracket_width
        non_localized_sim = Simulation(ramp_double_limited_model(false); h_max = 1//10)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 3.0)
        δ, τ = 0.05, 1.95
        @test state(non_localized_sim, "li").v ≈ -1.9 atol = 1e-12    # RK4 is exact on the cubic
        @test state(non_localized_sim, "li").q ≈ 0.15 - 1.95^3 / 6 + δ^2 * τ / 2 - δ^3 / 3 atol = 1e-12
        @test state(non_localized_sim, "li").v - state(localized_sim, "li").v ≈ δ^2 / 2 atol = bracket_width
    end
end

function library_servo_loop()
    @testset "the servo loop saturates its controller, leaves the limit and settles on its reference (§13.7)" begin
        @test build(servo_loop(true); activations = (Float64, ServiceDual)) isa Build
        sim = Simulation(servo_loop(true); h_max = 1//100)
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
        non_localized_sim = Simulation(servo_loop(false); h_max = 1//100)
        init!(non_localized_sim, set())
        step!(non_localized_sim; t_plus = 40.0)
        @test signal(non_localized_sim, "plant") ≈ 1.0 atol = 1e-3
    end
end

function test_library_continuous()
    library_continuous_allocations()
    library_integrator_and_lag()
    library_limited_integrator()
    library_limited_double_integrator()
    library_servo_loop()
end
