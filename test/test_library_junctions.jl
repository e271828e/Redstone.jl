# --- the library's junctions group (§13.7, §6.2) -------------------------------
# The junction's contract and its folds, the pack, the unpack and the switch,
# `Fn`, the select and `Fields`, the stop-gradient and the stop request, each
# built in a model and read off the snapshot. The models are built at top level,
# like the fixtures they reuse: `PinnedEntry` and `requested` are
# test_build.jl's.

# One gate over three `Constant` sources, at the given input values.
gate_model(gate, (a, b, c)) =
    Group((; a = Constant(a), b = Constant(b), c = Constant(c), g = gate);
          local_wires = ("a/y" => "g/in1", "b/y" => "g/in2", "c/y" => "g/in3"))

# A sum over a walking source, a pinned source and a delayed copy of the first.
sum_model() =
    Group((; r = Ramp(1.0), k = Constant(2.0), d = UnitDelay(0.5), s = SumJunction{Float64,3}());
          local_wires = ("r/out" => "s/in1", "k/y" => "s/in2", "d/y" => "s/in3",
                         "r/out" => "d/u"))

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

# The pendulum's angle leaving the root twice, once through a freeze.
freeze_model() = Group((; p = Pendulum(), f = Freeze{Float64}());
                       local_wires = ("p/θ" => "f/u",), input_wires = ("τ" => "p/u",),
                       output_wires = ("p/θ" => "direct", "f/y" => "frozen"))

function test_library_junctions()
    @testset "the stateless junctions' phase bodies, at Float64 and at LinearizeDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (gate_model(Or{3}(), (true, false, true)), gate_model(And{3}(), (true, false, true)),
                      pack_model(Pack{Float64, 2}()), unpack_model(), round_trip_model(), vector_switch_model(),
                      flip_model(), fed_by(Constant(1.0), Freeze{Float64}()),
                      fed_by(Constant(SVector(1.0, -1.0)), Freeze{SVector{2, Float64}}()), requested(true, "x"),
                      fed_by(Constant(2.0), Fn{Float64}(v -> 3v - 1)), fed_by(Constant(2), Fn{Int, Float64}(Float64)),
                      Group((; k = Constant(2), j = Junction{Int, Float64, 1}(Float64)); local_wires = ("k/y" => "j/in1",)),
                      vector_select_model()))...,
                 (switch_root(), (in1 = 1.0, in2 = -1.0, select = true)),
                 (named_round_trip_root(), (h = 1.0, V = 2.0)),
                 (select_root(), (climb = 1.0, cruise = 2.0, descent = 3.0, leg = DESCENT)),
                 (course_model(), (a = 1.5,)),
                 (course_model(Fn{Course{Float64}, Pinned{Course{Float64}}}(strip_partials)), (a = 1.5,)),
                 (nested_course_model(), (a = 1.5,)))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, LinearizeDual))
            quiet_boundaries_allocate_nothing(sim, set(u = inputs))
        end
    end

    @testset "the sum model's phase bodies, at Float64 and at LinearizeDual, allocate nothing (§9.8)" begin
        sim = Simulation(sum_model(); Δt_frame = 1//100, Δt_base = 1//100)
        bodies_allocate_nothing(sim)
        bodies_allocate_nothing(Model(sim.model.deployment, LinearizeDual))
    end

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
end
