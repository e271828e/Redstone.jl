# --- the library's discontinuities (§13.7) -------------------------------------
# The relay and the comparator, each built in a model and read off the snapshot.
# The models are built at top level, like the fixtures they reuse.

# A relay reading an integrator that a step drives up, then down.
relay_model() =
    Group((; s = Step(t_step = 1.0, before = 1.0, after = -1.0), i = Integrator(),
             r = Relay(lower = 0.2, upper = 0.8));
          local_wires = ("s/y" => "i/u", "i/y" => "r/u"))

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

# The bang-bang loop: a relay switching an integrator's input on its output.
bang_bang_loop() =
    Group((; integrator = Integrator(), relay = Relay(lower = 0.2, upper = 0.8, off = 1.0, on = -1.0));
          local_wires = ("relay/y" => "integrator/u", "integrator/y" => "relay/u"))

function test_library_discontinuities()
    @testset "the comparator models' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (comparator_switch_model(true), comparator_switch_model(false),
                      vector_comparator_model(true), vector_comparator_model(false))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the relay models' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (bang_bang_loop(), vector_relay_model())
            sim = Simulation(model; Δt_frame = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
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

    @testset "the comparator switches at its threshold, holds between `lower` and `upper`, and starts below (§10.4, §10.6, D-566)" begin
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

    @testset "an infinite input reaches an infinite threshold (§10.4, D-566)" begin
        for threshold in (Inf, -Inf), localized in (true, false)
            sim = Simulation(Comparator(; threshold, localized); Δt_frame = 1//10)
            init!(sim, set(u = (u = threshold,)))
            @test signal(sim, "", :y) === true
        end
    end

    @testset "a comparator feeding a switch lands the jump on its own event, localized or at the boundary (§2.3, §10.4, §13.7, D-566)" begin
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
            @test build(comparator_switch_model(localized); activations = (Float64, ServiceDual, ProbeDual)) isa Build
        end
    end

    @testset "the vector comparator switches each component on its own thresholds (§10.4, §10.6, D-566)" begin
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
            @test build(vector_comparator_model(localized); activations = (Float64, ServiceDual, ProbeDual)) isa Build
        end
        policy = (:non_localized, :localized)
        for localized in (true, false)
            @test comparator_events(vector_comparator_model(localized)).policies ===
                  NamedTuple{(:switch_on_1, :switch_on_2, :switch_off_1, :switch_off_2)}(ntuple(_ -> policy[1 + localized], 4))
        end
    end

    @testset "the bang-bang loop builds with no algebraic loop and cycles between the thresholds (§5.3, §13.7)" begin
        @test build(bang_bang_loop()) isa Build
        @test build(bang_bang_loop(); activations = (Float64, ServiceDual)) isa Build
        sim = Simulation(bang_bang_loop(); Δt_frame = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 5.0)
        bracket_width = sim.model.deployment.localization_tol * sim.model.deployment.Δt_frame    # in time, at slope 1
        @test 0.2 - bracket_width ≤ state(sim, "integrator") ≤ 0.8 + bracket_width
    end
end
