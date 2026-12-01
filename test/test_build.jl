# --- the build pipeline (§9.2, §9.3): what it refuses, and in which order ------
# `build` is the fixed point the rest stands on, so its refusals are the bulk of
# this file: the probe's four, the tier classifier's, the root input's type under
# fan-out, and the activation seam's lazy lurk. The schedule it derives is here
# too, being the one product visible without a deployment.

# Malformed components for the probe tests. Defined at top level, not inside the
# testset: a declaration written in a local scope binds a *new local function*
# of that name rather than adding a method to the global one (D-164), so `build`
# would dispatch on the untouched global and silently see the fallback
# declarations instead.
struct Undeclared <: AbstractComponent end
x_init(::Undeclared) = nothing
y_types(::Undeclared) = (a = Float64,)
y_state(::Undeclared, (; t)) = (a = 1.0, b = 2.0)

struct Unproduced <: AbstractComponent end
x_init(::Unproduced) = nothing
y_types(::Unproduced) = (a = Float64, b = Float64)
y_state(::Unproduced, (; t)) = (a = 1.0,)

struct BadDerivative <: AbstractComponent end
x_init(::BadDerivative) = (q = SVector(0.0, 0.0),)
x_deriv(::BadDerivative, (; x)) = (q = 0.0,)

# The same law at the leaf: an `Int` rate for a `Float64` state, which the leaf
# count the probe used to compare could not see (§9.5, D-235).
struct IntegerRate <: AbstractComponent end
x_init(::IntegerRate) = (q = 0.0,)
x_deriv(::IntegerRate, (; x)) = (q = 0,)

# And the permutation that is no error at all: names are the pairing (§9.5).
struct ScrambledDerivative <: AbstractComponent end
x_init(::ScrambledDerivative) = (a = 1.0, b = 2.0)
x_deriv(::ScrambledDerivative, (; x)) = (b = 0.0, a = 1.0)

struct NoFlow <: AbstractComponent end
x_init(::NoFlow) = (q = 1.0,)

# A stage that returns bare `(;)` (§5.2, §9.3), one per position. Each produces
# every declared port from the *other* stage, so nothing else is wrong:
# `DeclaredNotProduced` stays silent, and only the dead-stage rule sees it.
struct DeadStateStage <: AbstractComponent end
x_init(::DeadStateStage) = (; a = 0.0)
y_types(::DeadStateStage) = (p = Float64,)
y_state(::DeadStateStage, (; x)) = (;)
y_direct(::DeadStateStage, (; x)) = (p = x.a,)
x_deriv(::DeadStateStage, (; x)) = (; a = 0.0)

struct DeadDirectStage <: AbstractComponent end
x_init(::DeadDirectStage) = (; a = 0.0)
y_types(::DeadDirectStage) = (p = Float64,)
y_state(::DeadDirectStage, (; x)) = (p = x.a,)
y_direct(::DeadDirectStage, (; x)) = (;)
x_deriv(::DeadDirectStage, (; x)) = (; a = 0.0)

function build_probe_refusals()
    @testset "the probe rejects malformed components (§9.3)" begin
        d = only(diagnostics(failure(() -> build(single(Undeclared())))))
        @test d isa UndeclaredReturnField && d.name === :b && d.candidates == [:a]
        d = only(diagnostics(failure(() -> build(single(Unproduced())))))
        @test d isa DeclaredNotProduced && d.ports == [:b] && d.products == [:a] &&
              d.state_fields == Symbol[]
        d = only(diagnostics(failure(() -> build(single(BadDerivative())))))
        @test d isa ConformanceFailure && d.what == "x_deriv" && d.reason === :field_type &&
              d.field === :q && d.observed === Float64
        d = only(diagnostics(failure(() -> build(single(IntegerRate())))))
        @test d isa ConformanceFailure && d.what == "x_deriv" &&
              d.reason === :field_type && d.observed === Int64 && d.declared === Float64
        @test failure(() -> build(single(ScrambledDerivative()))) === nothing
        sim = Simulation(single(ScrambledDerivative()); Δt_frame = 1//100)
        @test failure(() -> (init!(sim); run!(sim; t_end = 0.05))) === nothing
        d = only(diagnostics(failure(() -> build(single(NoFlow())))))
        @test d isa StoreWithoutUpdate && d.store === :x_init
    end

    @testset "a stage returning bare `(;)` is dead, whichever position (§5.2, §9.3)" begin
        # The rule is fail-fast and throws alone, beside the shape check, so the
        # carrier is the singular one (D-222).
        err = failure(() -> build(single(DeadStateStage())))
        @test err isa DiagnosticError{DeadStage}
        d = diagnostic(err)
        @test path(d) == "c" && d.stage == "y_state"
        err = failure(() -> build(single(DeadDirectStage())))
        @test err isa DiagnosticError{DeadStage}
        d = diagnostic(err)
        @test path(d) == "c" && d.stage == "y_direct"
    end
end

# --- the feedthrough graph and the schedule (§5.3, §5.5) ----------------------

# Stage 1 returns its two ports in the reverse of the declared order: the product
# is addressed by name, so the `Outputs`' two name lists differ here on purpose.
struct SwappedPorts <: AbstractComponent end
x_init(::SwappedPorts) = (p = 1.0, q = 2.0)
y_types(::SwappedPorts) = (p = Float64, q = Float64)
y_state(::SwappedPorts, (; x)) = (q = x.q, p = x.p)
x_deriv(::SwappedPorts, (; x)) = (p = -x.p, q = -x.q)

function build_schedule()
    @testset "the schedule follows the feedthrough graph (§5.3)" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//1000)
        # sum first (both its inputs are loop-breaking), then ctl, then plant
        order = [e.comp isa Sum ? :sum : e.comp isa Gain ? :ctl : :plant
                 for e in walked(sim.model.exec.bodies.sweep_2)]
        @test order == [:sum, :ctl, :plant]
        @test length(walked(sim.model.exec.bodies.sweep_1)) == 1
        @test length(walked(sim.model.exec.bodies.rhs)) == 1
    end

    @testset "the nominal evaluation's products are names and an order (§9.1, D-253, D-261)" begin
        # The same model, read off the `Outputs` rather than off a compiled
        # executor: one row per component in walk order and the execution order
        # over the rows, fixed by the structure and one nominal evaluation, with
        # no scalar type in sight.
        feedback_build = build(feedback_model())
        outputs = feedback_build.outputs
        plant, control, sum_ci = index_of(feedback_build.structure, "plant"),
                                  index_of(feedback_build.structure, "ctl"),
                                  index_of(feedback_build.structure, "sum")
        # Each row splits the declared ports into the stage-1 names and the
        # stage-2 remainder. `Plant` returns `y` from stage 1 and `power` from
        # stage 2; `Gain` and `Sum` are stage-2 only.
        @test outputs.components[plant].stage1 == [:y] && outputs.components[plant].stage2 == [:power]
        @test isempty(outputs.components[control].stage1) && outputs.components[control].stage2 == [:out]
        @test isempty(outputs.components[sum_ci].stage1) && outputs.components[sum_ci].stage2 == [:e]
        # The products' order, stage 1 then stage 2.
        @test _ports(outputs.components[plant]) == [:y, :power]
        # The order the testset above reads off the compiled sweep, as indices
        # into the rows.
        @test outputs.order == [sum_ci, control, plant]
        @test [outputs.components[ci].path for ci in outputs.order] == ["sum", "ctl", "plant"]

        # The stage-1 list follows the *return*, the port list the declaration,
        # and the two are free to disagree: the product is a value table read by
        # name (§8.3).
        swapped_build = build(single(SwappedPorts()))
        row = swapped_build.outputs.components[index_of(swapped_build.structure, "c")]
        @test row.stage1 == [:q, :p]
        @test isempty(row.stage2)
        @test _ports(row) == [:q, :p]
    end

    @testset "an algebraic loop is a build error (§5.5)" begin
        # `build` alone: rejection needs no deployment, which is the build's
        # split from deployment.
        # One cluster, one diagnostic, and the carrier is the collected one — the
        # policy the stall takes now that a residue can hold several (§13.8).
        err = failure(() -> build(feedback_model(feedback_port = "power")))
        @test err isa DiagnosticError{Vector{Diagnostic}}
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # the walk from the lowest flatten index, and the wires behind it
        @test d.members == ["plant", "sum", "ctl"]
        @test d.wires == ["plant/power" => "sum/b", "sum/e" => "ctl/e", "ctl/out" => "plant/u"]
        # The trace's verdict over this same cluster is asserted below.
    end
end

# --- the algebraic-cycle clusters (§5.5, §13.8, D-012, D-245) ------------------
# The SCC decomposition, then the trace's verdict over it: kind and payload only
# (§13.2). The three message forms are rendered in `test_diagnostics.jl`.

function build_algebraic_cycles()
    @testset "each cluster is one diagnostic and the tail is in none (§13.8, D-012)" begin
        # Two disjoint loops and a tail hanging off `b`. Kahn's residue holds all
        # five, which is the shape D-012 rejects; the decomposition holds two
        # clusters and leaves the innocent tail out of both.
        err = failure(() -> build(Group((a = Gain(1.0), b = Gain(1.0), c = Gain(1.0),
                                         d = Gain(1.0), e = Gain(1.0));
                                        local_wires = ("a/out" => "b/e", "b/out" => "a/e",
                                                 "c/out" => "d/e", "d/out" => "c/e",
                                                 "b/out" => "e/e"))))
        @test err isa DiagnosticError{Vector{Diagnostic}}
        diags = diagnostics(err)
        @test length(diags) == 2
        @test diags[1].members == ["a", "b"]
        @test diags[1].wires == ["a/out" => "b/e", "b/out" => "a/e"]
        @test diags[2].members == ["c", "d"]
        @test diags[2].wires == ["c/out" => "d/e", "d/out" => "c/e"]
        @test all(d -> !("e" in d.members), diags)
    end

    @testset "a self-wire is a one-member cluster with its wire (§13.8)" begin
        # A self-edge is a nontrivial SCC of size one, and the wire is its own.
        d = only(diagnostics(failure(() -> build(
            Group((plant = Plant(),); local_wires = ("plant/power" => "plant/u",))))))
        @test d.members == ["plant"]
        @test d.wires == ["plant/power" => "plant/u"]
    end

    @testset "a tangle is one cluster with every wire among its members (§13.8, D-245)" begin
        # Two loops sharing `s`: one cluster, and every wire among its members,
        # the chord `s/e → i/b` included.
        d = only(diagnostics(failure(() -> build(
            Group((s = Sum(), g = Gain(1.0), i = DerivativeFed());
                  local_wires = ("s/e" => "g/e", "g/out" => "s/a",
                           "s/e" => "i/b", "i/y" => "s/b"),
                  input_wires = "a" => "i/a")))))
        @test d.members == ["s", "g", "i"]
        @test d.wires == ["s/e" => "g/e", "s/e" => "i/b",
                          "g/out" => "s/a", "i/y" => "s/b"]
    end

    @testset "a loop every hop routes is real (§13.8)" begin
        d = only(diagnostics(failure(() -> build(feedback_model(feedback_port = "power")))))
        @test d.classification === :real
        @test isempty(d.dead)
        @test d.traced == ["plant" => :global, "sum" => :global, "ctl" => :global]
        # A self-wire is one hop and the same verdict.
        d = only(diagnostics(failure(() -> build(
            Group((plant = Plant(),); local_wires = ("plant/power" => "plant/u",))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["plant" => :global]
    end

    @testset "a hop stage 2 does not route makes the loop artificial (§5.4, §13.8)" begin
        # `DerivativeFed` consumes `b` in `x_deriv` alone, so the wire
        # closing the loop through `b` is §5.4's false dependency.
        d = only(diagnostics(failure(() -> build(
            Group((d = DerivativeFed(), g = Gain(1.0));
                  local_wires = ("d/y" => "g/e", "g/out" => "d/b"), input_wires = "a" => "d/a")))))
        @test d.classification === :artificial
        @test d.dead == [("d", :b, :y)]
        @test d.traced == ["d" => :global, "g" => :global]
        # The same pair closed through `a`, which stage 2 does route, is real.
        d = only(diagnostics(failure(() -> build(
            Group((d = DerivativeFed(), g = Gain(1.0));
                  local_wires = ("d/y" => "g/e", "g/out" => "d/a"), input_wires = "b" => "d/b")))))
        @test d.classification === :real && isempty(d.dead)
    end

    @testset "a tangle is real through its surviving loop and lists the dead chord (D-245)" begin
        # `s ↔ g` survives the trace, so the cluster is real; the chord through
        # `i` is dead and is listed anyway, being a wire the author can delete.
        d = only(diagnostics(failure(() -> build(
            Group((s = Sum(), g = Gain(1.0), i = DerivativeFed());
                  local_wires = ("s/e" => "g/e", "g/out" => "s/a",
                           "s/e" => "i/b", "i/y" => "s/b"),
                  input_wires = "a" => "i/a")))))
        @test d.classification === :real
        @test d.dead == [("i", :b, :y)]
        @test d.traced == ["s" => :global, "g" => :global, "i" => :global]
    end

    @testset "out-of-cycle inputs come from the prefix and never tag (§13.8)" begin
        # `pre` is placed by Kahn, so `i/a` reads its probe product rather than a
        # synthesized value — untagged either way, and the verdict is unchanged.
        d = only(diagnostics(failure(() -> build(
            Group((s = Sum(), g = Gain(1.0), i = DerivativeFed(), pre = Gain(1.0));
                  local_wires = ("s/e" => "g/e", "g/out" => "s/a", "s/e" => "i/b",
                           "i/y" => "s/b", "pre/out" => "i/a"),
                  input_wires = "a" => "pre/e")))))
        @test d.classification === :real
        @test d.dead == [("i", :b, :y)]
        @test d.members == ["s", "g", "i"]
    end

    @testset "a member that picks an input by a `Bool` or an enum is traced under every value of it (§13.8)" begin
        # `FlagPick` routes `a` only while `flag` holds, and the probe point's
        # `flag` is false: one evaluation would name dead the hop the loop closes
        # through. The classifier evaluates under both values and unites the maps.
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "flag" => "p/flag"))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
        # The same through `b`, the arm the probe point takes.
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/b"),
                  input_wires = ("a" => "p/a", "flag" => "p/flag"))))))
        @test d.classification === :real && isempty(d.dead)
        # Through both at once, each hop routed under one value alone: the map
        # unites every combination's, so neither hop is listed dead.
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "g/out" => "p/b"),
                  input_wires = ("flag" => "p/flag",))))))
        @test d.classification === :real && isempty(d.dead)
        # A `Bool` mode counts as an input does: `ModePick` starts on the arm of `b`.
        d = only(diagnostics(failure(() -> build(
            Group((p = ModePick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = "b" => "p/b")))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
        # Enums count alike, inputs and modes together: `GearPick` routes `a` under
        # one combination of an enum and a `Bool` input and a `Bool` and an enum
        # mode. Each value lands on its own leaf, the inputs' before the modes'.
        d = only(diagnostics(failure(() -> build(
            Group((p = GearPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "gear" => "p/gear", "flag" => "p/flag"))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
    end

    @testset "a `Bool` inside a struct-valued face is traced under both its values (§13.8)" begin
        # `command` enters on the loop, its gain tagged and its `Bool` off at the
        # probe point: the evaluation with it on routes the gain, so the hop holds.
        d = only(diagnostics(failure(() -> build(
            Group((p = CommandPick(), q = CommandPacker());
                  local_wires = ("p/y" => "q/u", "q/y" => "p/command"), input_wires = "b" => "p/b")))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "q" => :global]
    end

    @testset "an enum of one instance adds no combination, and a branch on its value is followed (§13.8)" begin
        # `solo` has nothing to try and stays out of the combinations, while
        # `flag` after it in the walk takes both values: `a` routes under `flag`.
        d = only(diagnostics(failure(() -> build(
            Group((p = SoloPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "solo" => "p/solo", "flag" => "p/flag"))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
    end

    @testset "a branch on a `Symbol` is held at the probe, so its untaken arm reads dead (§13.8)" begin
        # A `Symbol` has no finite set of values, so `phase` keeps the prefix's
        # `:idle` and the arm through `a` is never run: artificial, traced
        # globally. The message's clause speaks for this residue.
        d = only(diagnostics(failure(() -> build(
            Group((p = PhasePick(), g = Gain(1.0), phase = PhaseSelector());
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "phase/phase" => "p/phase"),
                  input_wires = ("b" => "p/b",))))))
        @test d.members == ["p", "g"]
        @test d.classification === :artificial
        @test d.dead == [("p", :a, :y)]
        @test d.traced == ["p" => :global, "g" => :global]
    end

    @testset "a structured face with no synthesis is valued field by field (§9.3, §13.8)" begin
        # Neither `Command` nor a `NamedTuple` has a zero-argument constructor,
        # so `probe_value` has no value for the in-cluster face `s/b`; the trace
        # builds one from the fields and finds the hop through `b` dead.
        for B in (Command{Float64}, CommandTuple)
            d = only(diagnostics(failure(() -> build(
                Group((s = StructuredFed{B}(), p = StructuredPacker{B}());
                      local_wires = ("s/y" => "p/e", "p/out" => "s/b"),
                      input_wires = "a" => "s/a")))))
            @test d.classification === :artificial
            @test d.dead == [("s", :b, :y)]
            @test d.traced == ["s" => :global, "p" => :global]
        end
    end

    @testset "past 65,536 combinations of `Bool` and enum values a member traces structurally (§13.8)" begin
        # Sixteen flags are 65,536 combinations, every one traced, and `a` routes
        # under the last alone. Seventeen are 131,072, past the cap.
        flags_loop(picker) = Group((p = picker, g = Gain(1.0));
            local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
            input_wires = ("b" => "p/b", "flags" => "p/flags"))
        d = only(diagnostics(failure(() -> build(flags_loop(AllFlagsPick{16}())))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
        d = only(diagnostics(failure(() -> build(flags_loop(AllFlagsPick{17}())))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :structural, "g" => :global]
    end

    @testset "a discrete member traces structurally (§13.8)" begin
        # The discrete tier's wholesale-pinned declarations admit no tracer
        # scalar, so every hop is alive by structure alone.
        d = only(diagnostics(failure(() -> build(
            Group((p = DiscreteMap(), q = DiscreteMap());
                  local_wires = ("p/b" => "q/a", "q/b" => "p/a"))))))
        @test d.classification === :real
        @test d.traced == ["p" => :structural, "q" => :structural]
    end

    @testset "a pinned face traces structurally (§13.8, D-245)" begin
        # A continuous declaration with no walking leaf admits no scalar either.
        d = only(diagnostics(failure(() -> build(
            Group((a = PinnedGain(), b = PinnedGain());
                  local_wires = ("a/out" => "b/e", "b/out" => "a/e"))))))
        @test d.classification === :real
        @test d.traced == ["a" => :structural, "b" => :structural]
    end

    @testset "a face or port with no walking leaf keeps its hops beside a traced one (§13.8, D-245)" begin
        # `g/engaged` is a `Bool` port and `p/flag` a `Bool` face, both on the
        # loop beside walking ones. No tag rides either, so their hops are held,
        # never read dead off an empty set.
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = FlaggedGain());
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "g/engaged" => "p/flag"),
                  input_wires = ("b" => "p/b",))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
    end

    @testset "a member whose trace throws traces structurally, and the others keep their maps (§13.8)" begin
        # `TypedGain` asserts a `Float64` its tracer value is not: structure
        # alone is sound, every hop held.
        d = only(diagnostics(failure(() -> build(
            Group((a = TypedGain(), b = TypedGain());
                  local_wires = ("a/out" => "b/e", "b/out" => "a/e"))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["a" => :structural, "b" => :structural]
        @test d.wires == ["a/out" => "b/e", "b/out" => "a/e"]
        # A throw under a value the probe point does not take counts alike, and
        # the member beside it keeps its own dead hop: `DerivativeFed` reads `b`
        # in `x_deriv` alone, so the loop is artificial.
        d = only(diagnostics(failure(() -> build(
            Group((p = ThrowingArm(), d = DerivativeFed());
                  local_wires = ("p/y" => "d/b", "d/y" => "p/a"),
                  input_wires = ("b" => "p/b", "flag" => "p/flag", "a" => "d/a"))))))
        @test d.classification === :artificial
        @test d.dead == [("d", :b, :y)]
        @test d.traced == ["p" => :structural, "d" => :global]
        # `Latched`'s arm under its mode `saturated` takes `sqrt(q - 1)`, which
        # throws at the probe point's `q = 0`: the loop through `b`, which the
        # other arm routes, is real.
        d = only(diagnostics(failure(() -> build(
            Group((p = Latched(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/b"), input_wires = "a" => "p/a")))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :structural, "g" => :global]
        # A throw before any evaluation, while the face's value is made, counts
        # alike: the author's `probe_value` for `MisprobedCommand` raises its own
        # `MethodError` at the tracer's scalar. `s` keeps `b`, and the loop is real.
        d = only(diagnostics(failure(() -> build(
            Group((s = StructuredFed{MisprobedCommand{Float64}}(),
                   p = StructuredPacker{MisprobedCommand{Float64}}());
                  local_wires = ("s/y" => "p/e", "p/out" => "s/b"), input_wires = "a" => "s/a")))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["s" => :structural, "p" => :global]
    end

    @testset "an interrupt or an internal invariant inside a member's trace leaves the build, never the verdict (§13.8)" begin
        # The member's catch and the classifier's guard both rethrow each: drop
        # either and the build returns the cycle instead.
        @test_throws InterruptException build(
            Group((p = InterruptingArm(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "flag" => "p/flag")))
        @test_throws InternalInvariant build(
            Group((p = InvariantArm(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "flag" => "p/flag")))
    end

    @testset "an input-dependent branch falls back to sampled states (§13.8, D-012)" begin
        # `Piecewise` branches on `v`, an in-cycle face: either arm would drop the
        # other's set, so the global tracer refuses and the local one decides on
        # redrawn primals. `F` routes `f` on both arms, so the loop through `g1`
        # survives the sampled map and the cluster is real.
        model = Group((m = Piecewise(), g1 = Gain(1.0), g2 = Gain(1.0));
                      local_wires = ("m/F" => "g1/e", "g1/out" => "m/f", "g1/out" => "m/v",
                               "m/F" => "g2/e", "g2/out" => "m/g"))
        d = only(diagnostics(failure(() -> build(model))))
        @test d.classification === :real
        @test d.traced == ["m" => :sampled, "g1" => :global, "g2" => :global]
        # `v` rides the positive arm's arithmetic, so its hop lives on the sampled
        # paths; `g` is consumed in `x_deriv` alone and stays dead, a
        # chord the real verdict lists anyway.
        @test d.dead == [("m", :g, :F)]

        # The branch decided at the prefix instead: `v` comes from `g1`, which
        # Kahn places, so it is untagged and the global tracer reads it. The
        # cluster is `m ↔ g2` alone and `g` is its only entering face, which no
        # arm routes — artificial at port level, traced globally throughout.
        d = only(diagnostics(failure(() -> build(
            Group((m = Piecewise(), g1 = Gain(1.0), g2 = Gain(1.0));
                  local_wires = ("m/F" => "g2/e", "g2/out" => "m/g", "g1/out" => "m/v"),
                  input_wires = ("r" => "g1/e", "f" => "m/f"))))))
        @test d.members == ["m", "g2"]
        @test d.classification === :artificial
        @test d.dead == [("m", :g, :F)]
        @test d.traced == ["m" => :global, "g2" => :global]

        # The seed is fixed and per member, so two builds of one model agree —
        # `AlgebraicCycle` has no `==`, so the payload is compared field by field.
        initial = only(diagnostics(failure(() -> build(model))))
        repeated = only(diagnostics(failure(() -> build(model))))
        @test (initial.members, initial.wires, initial.classification,
               initial.dead, initial.traced) ==
              (repeated.members, repeated.wires, repeated.classification,
               repeated.dead, repeated.traced)

        # The fallback runs under the combination that met the branch, and the
        # member stays sampled whatever the combinations after it trace:
        # `SampledPick` branches on `a` under one value of `flag`, last for
        # `true` and first for `false`, and routes `a` on that arm alone.
        for picker in (SampledPick{true}(), SampledPick{false}())
            d = only(diagnostics(failure(() -> build(
                Group((p = picker, g = Gain(1.0));
                      local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                      input_wires = ("b" => "p/b", "flag" => "p/flag"))))))
            @test d.classification === :real && isempty(d.dead)
            @test d.traced == ["p" => :sampled, "g" => :global]
        end
    end

    @testset "the tracer unions sets and refuses a tainted branch (§13.8)" begin
        @test (Tracer{true}(1.0, 0b01) + Tracer{true}(2.0, 0b10)).dependencies == 0b11
        # May-depend semantics: a saturated `clamp` still reports its set.
        @test clamp(Tracer{true}(5.0, 0b1), 0.0, 1.0).dependencies == 0b1
        # Either arm would drop the other's set, so the global tracer refuses.
        @test_throws Undecidable Tracer{true}(1.0, 0b1) < Tracer{true}(0.0, UInt64(0))
        @test !(Tracer{true}(1.0, UInt64(0)) < Tracer{true}(0.0, UInt64(0)))
        # The local tracer decides on the primal and reports the taken path.
        @test Tracer{false}(1.0, 0b1) < Tracer{false}(2.0, 0b10)
    end

    @testset "the unary list and the norms carry the set through (§13.8)" begin
        tracer = Tracer{true}(0.5, 0b1)
        @test atan(tracer).dependencies == 0b1
        @test asinh(tracer).dependencies == 0b1
        # Base routes `deg2rad` through `float`, the identity here: without its
        # own method the fallback recurses instead of raising a `MethodError`.
        @test deg2rad(tracer) isa Tracer{true}
        @test deg2rad(tracer).dependencies == 0b1
        # The overflow-scaling guards of `hypot` and `norm` compare their
        # operands, which the global tracer refuses; the union answers instead.
        tracer1, tracer2, tracer3 = Tracer{true}(1.0, 0b1), Tracer{true}(2.0, 0b10),
                                     Tracer{true}(3.0, 0b100)
        @test hypot(tracer1, tracer2, tracer3).dependencies == 0b111
        v = SVector(tracer1, tracer2, tracer3)
        @test norm(v).dependencies == 0b111
        @test norm(v, 1).dependencies == 0b111
        # A plain `Vector` takes the `AbstractArray` method, not StaticArrays' own.
        @test norm([tracer1, tracer2, tracer3]).dependencies == 0b111
        @test norm([tracer1, tracer2, tracer3]).value ≈ sqrt(14.0) atol = 1e-14
        @test norm([tracer1, tracer2, tracer3], 1).value ≈ 6.0 atol = 1e-14
    end

    @testset "every decision the scalar answers is refused on a tainted operand (§13.8)" begin
        tainted, clean, sampled = Tracer{true}(-1.5, 0b1), Tracer{true}(-1.5, UInt64(0)),
                                  Tracer{false}(-1.5, 0b1)
        for f in (iszero, isnan, isfinite, isinf, signbit)
            @test_throws Undecidable f(tainted)
            @test f(clean) === f(-1.5)
            @test f(sampled) === f(-1.5)
        end
        # The two values separate the three rounding modes: 2, 1, 1 and -2, -2, -1.
        for f in (round, floor, trunc), value in (1.5, -1.5)
            @test_throws Undecidable f(Int, Tracer{true}(value, 0b1))
            @test f(Int, Tracer{true}(value, UInt64(0))) === f(Int, value)
            @test f(Int, Tracer{false}(value, 0b1)) === f(Int, value)
        end
        @test_throws Undecidable Int(Tracer{true}(2.0, 0b1))
        @test Int(Tracer{true}(2.0, UInt64(0))) === 2
        @test Int(Tracer{false}(2.0, 0b1)) === 2
        @test_throws Undecidable Bool(Tracer{true}(1.0, 0b1))
        @test Bool(Tracer{true}(1.0, UInt64(0))) === true
        @test Bool(Tracer{false}(0.0, 0b1)) === false
    end

    @testset "a conversion to `Float64` severs the set: sampled keeps the value, global refuses a tagged operand (§13.8)" begin
        @test Float64(Tracer{false}(1.5, 0b1)) === 1.5
        @test_throws Undecidable Float64(Tracer{true}(1.5, 0b1))
        # An empty set has nothing to sever, so the global tracer converts it,
        # as it converts one to `Int` and `Bool`.
        @test Float64(Tracer{true}(1.5, UInt64(0))) === 1.5
    end

    @testset "the scalar's own identities keep the set they were handed (§13.8)" begin
        tracer = Tracer{true}(0.5, 0b101)
        @test Tracer{true}(tracer) === tracer
        @test float(tracer) === tracer
        unit = one(Tracer{true})
        @test unit.value === 1.0 && unit.dependencies == 0
    end
end

# --- the two port classes (§5.3, §8.3, §9.1, D-252) ---------------------------
# The classification alone is here, being what the schedule is built from; the
# runtime properties of the cells it opens belong to the tiers' own files.

function build_port_classes()
    @testset "a state or mode field is exposed by returning it from stage 1 (§5.3, D-252)" begin
        # §8.2's own worked engine: `ω` from `x_init` and `running` from
        # `m_init`, both returned by `y_state`, `M_shaft` the one stage-2
        # product. The products' order is the invariant every downstream reader
        # takes its stage-2 tail off — stage 1, then stage 2.
        motor_build = build(fed(Motor(1.0), "M_load"))
        ci = index_of(motor_build.structure, "c")
        @test Tuple(motor_build.outputs.components[ci].stage1) === (:ω, :running)
        @test keys(activation(motor_build, Float64).products[ci]) ===
              (:ω, :running, :M_shaft)
        # The hand-down carries the stage-1 return, so `y_x` is now in stage 2's
        # bundle.
        @test bundle_names(y_direct, Motor(1.0), CONTINUOUS,
                           tuple(motor_build.outputs.components[ci].stage1...)) ===
              (:x, :m, :u, :y_x, :t)
    end

    @testset "a loop closes through a stage-1 port carrying the state vector (§5.3, §5.5)" begin
        # The port takes no input, so consuming it adds no edge.
        @test failure(() -> build(vector_feedback_model())) === nothing
        # The exemption is that port's alone: the same loop routed through
        # `power`, a genuine stage-2 product, is still an algebraic cycle.
        d = only(diagnostics(failure(() -> build(
            Group((plant = VectorPlant(), fb = StateFeedback(1.0), g = Gain(1.0));
                  local_wires = ("plant/q" => "fb/q", "plant/power" => "g/e",
                           "g/out" => "plant/u"))))))
        @test d.members == ["plant", "g"]
        @test d.wires == ["plant/power" => "g/e", "g/out" => "plant/u"]
    end

    @testset "a declared port no stage returns is refused at every home (§8.3, D-252)" begin
        # One refusal per store home — `s`, then `m`, then `x` — the last of them
        # beside a non-empty product list, so the report tells an unreturned port
        # from a component that produces nothing at all.
        d = only(diagnostics(failure(() -> build(single(UnreturnedCounter())))))
        @test d isa DeclaredNotProduced && d.ports == [:n] && d.products == Symbol[] &&
              d.state_fields == [:n]
        d = only(diagnostics(failure(() -> build(fed(UnreturnedMode(0.315), "sig")))))
        @test d isa DeclaredNotProduced && d.ports == [:tripped] &&
              d.products == Symbol[] && d.state_fields == [:tripped]
        d = only(diagnostics(failure(() -> build(single(ModeNamedProduct())))))
        @test d isa DeclaredNotProduced && d.ports == [:q] && d.products == [:flag] &&
              d.state_fields == [:q, :flag]
    end

    @testset "a port is produced by one stage (§8.3)" begin
        d = carried(@test_throws DiagnosticError{ProducedByTwoStages} build(single(Twice())))
        @test d.ports == [:q]
    end

    @testset "a pinned declaration of a walking field is refused at the stage-1 port check (§9.5, D-263)" begin
        # At the nominal activation the type test is exact; at the walking one
        # the returned port no longer embeds, and taking it stripped would be a
        # stop-gradient the author never wrote.
        pinned_build = build(single(PinnedState()))
        d = only(diagnostics(failure(() -> activation(pinned_build, D8))))
        @test d isa ConformanceFailure && d.what == "y_state" &&
              d.reason === :field_type && d.field === :q &&
              d.observed === D8 && d.declared === Float64
    end
end

# --- the root input's type, under fan-out (§8.2, D-168) -----------------------
# A root input is produced by no component, so its type comes from the consumer
# declarations alone; with several consumers the concrete declaration has to be
# unique among them.

struct RealEntry <: AbstractComponent            # an unpinned entry: follows the activation
end
x_init(::RealEntry) = nothing
u_types(::RealEntry) = (u = Float64,)
y_types(::RealEntry) = (y = Float64,)
y_direct(::RealEntry, (; u)) = (y = u.u,)

struct BoolEntry <: AbstractComponent            # ...against a `Bool` at the same face
end
x_init(::BoolEntry) = nothing
u_types(::BoolEntry) = (u = Bool,)
y_types(::BoolEntry) = (y = Float64,)
y_direct(::BoolEntry, (; u)) = (y = u.u ? 1.0 : 0.0,)

struct PinnedEntry <: AbstractComponent          # ...against a pinned `Float64`
end
x_init(::PinnedEntry) = nothing
u_types(::PinnedEntry) = (u = Pinned{Float64},)
y_types(::PinnedEntry) = (y = Float64,)
y_direct(::PinnedEntry, (; u)) = (y = u.u,)

_fanned_root(a, b) = Group((a = a, b = b);
                           input_wires = ("in" => ("a/u", "b/u"),), output_wires = ("a/y" => "y",))

function build_root_input_type()
    @testset "two consumers of one root input declare one concrete type (§8.2, D-168)" begin
        err = failure(() -> build(_fanned_root(RealEntry(), BoolEntry())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa RootInputTypeConflict && d.face === :in
        @test d.paths == ["a", "b"] && d.declared == [Float64, Bool]
        @test path(d) == ""                        # the face's own path is the root's

        # It is the structure step's wire pass that catches it, ahead of stage-2 probing —
        # so the surfacing this replaces, the second consumer's probe reading the
        # first's cell, is gone: no `WireTypeMismatch` for this model.
        @test !any(x -> x isa WireTypeMismatch, diagnostics(err))

        # A tolerance difference is no conflict (D-168's meet): `T` and a pinned
        # `Float64` are one type at nominal, and they disagree about partials alone.
        @test build(_fanned_root(RealEntry(), PinnedEntry())) isa Build

        # The meet itself, at a seeded activation: one pinning consumer pins the
        # whole root input, whichever order it is declared in, and the tolerant
        # consumer still walks downstream of its own frozen read (D-168, D-236).
        for model in (_fanned_root(RealEntry(), PinnedEntry()),
                      _fanned_root(PinnedEntry(), RealEntry()))
            dual_model = Model(build(model), D8; Δt_frame = 1//100)
            @test signal(dual_model, "", :in) isa Float64
            @test signal(dual_model, "a", :y) isa D8
        end

        # With every consumer tolerant the root input follows the scalar.
        tolerant_model = Model(build(_fanned_root(RealEntry(), RealEntry())),
                               D8; Δt_frame = 1//100)
        @test signal(tolerant_model, "", :in) isa D8
    end
end

# --- the two wire clauses in the structure step (§6.1, §9.1, D-236) -----------
# Both clauses are one relation, decided by reading declarations: the bound
# clause at `Float64`, the walk clause at the marker scalar. Fixtures at top
# level, each under the rule it exercises.

# §4.4's substitutability: several concrete producer types behind one stable
# abstract face. Both fields are isbits and made of `Float64`, so they lay out.
abstract type AbstractField end

struct FieldA <: AbstractField
    a::Float64
end

struct FieldB <: AbstractField
    b::SVector{2,Float64}
end

field_scalar(f::FieldA) = f.a
field_scalar(f::FieldB) = sum(f.b)

# Stage-1 sources naming the concrete type. The value is a constant: a `Dual`
# `t` would not convert into the pinned field.
struct FieldSourceA <: AbstractComponent end
x_init(::FieldSourceA) = nothing
y_types(::FieldSourceA) = (fld = FieldA,)
y_state(::FieldSourceA, (; t)) = (fld = FieldA(2.0),)

struct FieldSourceB <: AbstractComponent end
x_init(::FieldSourceB) = nothing
y_types(::FieldSourceB) = (fld = FieldB,)
y_state(::FieldSourceB, (; t)) = (fld = FieldB(SVector(1.0, 2.0)),)

struct FieldReader <: AbstractComponent end
x_init(::FieldReader) = nothing
u_types(::FieldReader) = (f = AbstractField,)
y_types(::FieldReader) = (out = Float64,)
y_direct(::FieldReader, (; u)) = (out = field_scalar(u.f),)

# An abstract *numeric* entry: `Real` admits the activation scalar and a frozen
# `Float64` alike, and it has no leaves to enumerate.
struct RealReader <: AbstractComponent end
x_init(::RealReader) = nothing
u_types(::RealReader) = (u = Real,)
y_types(::RealReader) = (out = Float64,)
y_direct(::RealReader, (; u)) = (out = 2 * u.u,)

# An abstract container entry against a walking and a pinned producer.
struct VecReader <: AbstractComponent end
x_init(::VecReader) = nothing
u_types(::VecReader) = (v = AbstractVector{Float64},)
y_types(::VecReader) = (n = Float64,)
y_direct(::VecReader, (; u)) = (n = sum(u.v),)

struct VecSource <: AbstractComponent end
x_init(::VecSource) = nothing
y_types(::VecSource) = (v = SVector{3,Float64},)
y_state(::VecSource, (; t)) = (v = SVector(1.0, 2.0, 3.0),)

struct PinnedVecSource <: AbstractComponent end
x_init(::PinnedVecSource) = nothing
y_types(::PinnedVecSource) = (v = Pinned{SVector{3,Float64}},)
y_state(::PinnedVecSource, (; t)) = (v = SVector(1.0, 2.0, 3.0),)

# The concrete co-consumers the abstract container entry fans out beside.
struct SVecEntry <: AbstractComponent end
x_init(::SVecEntry) = nothing
u_types(::SVecEntry) = (v = SVector{3,Float64},)
y_types(::SVecEntry) = (y = Float64,)
y_direct(::SVecEntry, (; u)) = (y = sum(u.v),)

struct PinnedSVecEntry <: AbstractComponent end
x_init(::PinnedSVecEntry) = nothing
u_types(::PinnedSVecEntry) = (v = Pinned{SVector{3,Float64}},)
y_types(::PinnedSVecEntry) = (y = Float64,)
y_direct(::PinnedSVecEntry, (; u)) = (y = sum(u.v),)

# A pin written at an entry its producer walks (§8.2's failure asymmetry).
struct FrozenEntry <: AbstractComponent end
x_init(::FrozenEntry) = nothing
u_types(::FrozenEntry) = (u = Pinned{Float64},)
y_types(::FrozenEntry) = (y = Float64,)
y_direct(::FrozenEntry, (; u)) = (y = u.u,)

# The same one leaf deep. Only type parameters walk, so a walking struct leaf has
# to be parametric; `Pinned{Frame{Float64}}` freezes what `Frame{Float64}` walks to.
struct Frame{T}
    p::SVector{3,T}
    n::Int
end

struct FrameSource <: AbstractComponent end
x_init(::FrameSource) = nothing
y_types(::FrameSource) = (f = Frame{Float64},)
y_state(::FrameSource, (; t)) = (f = Frame(SVector(1.0, 2.0, 3.0), 7),)

struct FrameReader <: AbstractComponent end
x_init(::FrameReader) = nothing
u_types(::FrameReader) = (f = Pinned{Frame{Float64}},)
y_types(::FrameReader) = (y = Float64,)
y_direct(::FrameReader, (; u)) = (y = sum(u.f.p),)

_fanned_v(a, b) = Group((a = a, b = b); input_wires = ("in" => ("a/v", "b/v"),))

# A bundle's field names are type parameters, not leaves (D-238): these two
# declarations carry one `T` leaf each and name it differently.
struct BundleB <: AbstractComponent end
x_init(::BundleB) = nothing
y_types(::BundleB) = (q = @NamedTuple{b::Float64},)
y_state(::BundleB, (; t)) = (q = (b = 1.0 + t,),)

struct BundleA <: AbstractComponent end
x_init(::BundleA) = nothing
u_types(::BundleA) = (q = @NamedTuple{a::Float64},)
y_types(::BundleA) = (y = Float64,)
y_direct(::BundleA, (; u)) = (y = u.q.a,)

# An abstract entry spelled as an open tuple: its `Vararg` tail is no type, so
# the activation walk lifts the type it carries (§8.2).
struct VariadicReader <: AbstractComponent end
x_init(::VariadicReader) = nothing
u_types(::VariadicReader) = (pair = Tuple{Vararg{Float64}},)
y_types(::VariadicReader) = (n = Float64,)
y_direct(::VariadicReader, (; u)) = (n = sum(u.pair),)

function build_wire_clauses()
    @testset "an abstract entry takes any concrete producer below it (§4.4, §8.2, D-236)" begin
        for (src, want) in ((FieldSourceA(), 2.0), (FieldSourceB(), 3.0))
            model = Group((; s = src, r = FieldReader()); local_wires = ("s/fld" => "r/f",))
            field_build = build(model)
            @test field_build isa Build
            sim = Simulation(field_build; Δt_frame = 1//100)
            init!(sim)
            run!(sim; t_end = 0.02)
            # the bundle field carried the concrete type, not the bound
            @test signal(sim, "r", :out) == want
            # and likewise at the walking activation, two frames standing for
            # `run!` to `0.02` at `h = 1//100`
            dual_model = Model(field_build, D8; Δt_frame = 1//100)
            init!(dual_model)
            frames!(dual_model, 2)
            @test signal(dual_model, "r", :out) == want
        end

        # An abstract numeric entry: `Real` takes the activation scalar, and the
        # consumer's own math promotes behind it.
        real_build = build(Group((; src = NomSource(), r = RealReader());
                                 local_wires = ("src/val" => "r/u",)))
        @test real_build isa Build
        @test signal(Model(real_build, D8; Δt_frame = 1//100), "r", :out) isa D8

        # An abstract container entry: the walking producer matches as declared,
        # the pinned one through the lifted candidate. Its `Float64` sum embeds at
        # the write into a cell declared `T` (D-235).
        for src in (VecSource(), PinnedVecSource())
            model = Group((; s = src, r = VecReader()); local_wires = ("s/v" => "r/v",))
            dual_model = Model(build(model), D8; Δt_frame = 1//100)
            @test signal(dual_model, "r", :n) isa D8
        end

        # An open tuple entry follows the scalar through its `Vararg` tail, so a
        # walking tuple producer feeds it at both scalars.
        variadic_build = build(Group((; s = TupleOut(), r = VariadicReader());
                                     local_wires = ("s/out" => "r/pair",)))
        @test variadic_build isa Build
        @test signal(Model(variadic_build, D8; Δt_frame = 1//100), "r", :n) isa D8
    end

    @testset "a root input with no concrete entry is refused (§8.2, D-236)" begin
        err = failure(() -> build(Group((; r = FieldReader()); input_wires = ("f" => "r/f",))))
        @test err isa DiagnosticError          # not the raw `ArgumentError` from `leaf_types`
        d = only(diagnostics(err))
        @test d isa AbstractAtRoot && d.face === :f
        @test d.paths == ["r"] && d.declared == [AbstractField]
        @test path(d) == ""                    # the face's own path is the root's

        # Two such faces in one model report together: the pass collects (§13.1).
        err = failure(() -> build(Group((; r = FieldReader(), q = RealReader());
                                        input_wires = ("f" => "r/f", "u" => "q/u"))))
        diags = diagnostics(err)
        @test all(x -> x isa AbstractAtRoot, diags)
        @test Set(x.face for x in diags) == Set([:f, :u])
    end

    @testset "an abstract co-consumer votes but does not type a root input (§8.2, D-236)" begin
        # The concrete entry fixes the type; the abstract one is checked against
        # it and takes part in the meet, so no `RootInputTypeConflict`.
        vec_build = build(_fanned_v(VecReader(), SVecEntry()))
        @test vec_build isa Build
        @test signal(Model(vec_build, D8; Δt_frame = 1//100), "", :in) isa SVector{3,D8}

        # Beside a pinning co-consumer the whole root input pins (D-168's meet).
        pinned_model = Model(build(_fanned_v(VecReader(), PinnedSVecEntry())),
                             D8; Δt_frame = 1//100)
        @test signal(pinned_model, "", :in) isa SVector{3,Float64}

        # An abstract co-consumer whose bound fails is the bound clause's, named
        # against the root input rather than a producing component.
        err = failure(() -> build(Group((a = FieldReader(), b = RealEntry());
                                        input_wires = ("in" => ("a/f", "b/u"),))))
        d = only(diagnostics(err))
        @test d isa WireTypeMismatch && d.path == "a" && d.face === :f
        @test d.producer_path == "" && d.producer_port === :in
        @test d.declared === AbstractField && d.observed === Float64
    end

    @testset "the walk clause fails at the first nominal build (§8.2, D-236)" begin
        # A pinned entry fed by a walking producer fails here, with both
        # endpoints named, not at the first `Dual` activation.
        err = failure(() -> build(Group((; src = NomSource(), c = FrozenEntry());
                                        local_wires = ("src/val" => "c/u",))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa WalkingFaceAtFrozenEntry && d.path == "c" && d.face === :u
        @test d.producer_path == "src" && d.producer_port === :val
        @test d.leaf == "" && d.declared === Float64 && d.observed === Marker

        # One leaf deep the offending leaf is named by its dotted spelling.
        err = failure(() -> build(Group((; s = FrameSource(), r = FrameReader());
                                        local_wires = ("s/f" => "r/f",))))
        d = only(diagnostics(err))
        @test d isa WalkingFaceAtFrozenEntry && d.leaf == "p[1]"
        @test d.declared === Float64 && d.observed === Marker

        # A walking handle into a pinned handle entry: the opaque leaf is one leaf
        # with no scalar pair, and it is named with both whole types.
        err = failure(() -> build(Group((; src = OffsetAtT(), q = PinnedOffsetQuery());
                                        local_wires = ("src/terrain" => "q/terrain",))))
        d = only(diagnostics(err))
        @test d isa WalkingFaceAtFrozenEntry && d.path == "q" && d.face === :terrain
        @test d.leaf == "" && d.declared === OffsetField{Float64}
        @test d.observed === OffsetField{Marker}

        # The other direction is admitted (D-264): a frozen handle, from a `Pinned`
        # producer or a discrete one, arrives at a tolerant handle entry as the
        # producer's cell, and the consumer's own arithmetic promotes what it reads.
        for src in (PinnedOffsetSource(), DiscreteOffsetSource())
            frozen_build = build(offset_model(src))
            @test frozen_build isa Build
            frozen_model = Model(frozen_build, D8; Δt_frame = 1//100, Δt_base = 1//100)
            @test signal(frozen_model, "src", :terrain) isa OffsetField{Float64}
            @test signal(frozen_model, "q", :h) isa D8
        end

        # The habit that used to fail now walks: a bare `Float64` entry fed by a
        # walking producer builds clean, and its cell follows the activation (D-263).
        walked_build = build(Group((; src = NomSource(), c = RealEntry());
                                   local_wires = ("src/val" => "c/u",)))
        @test walked_build isa Build
        @test signal(Model(walked_build, D8; Δt_frame = 1//100), "c", :y) isa D8

        # D-263's tier scope: a discrete consumer takes the bound clause alone, so
        # a continuous producer feeding a pinned discrete entry stays legal.
        @test build(Group((; src = NomSource(), rd = FrozenReader());
                          local_wires = ("src/val" => "rd/in",))) isa Build
    end

    @testset "the wire pass collects to the structure step's barrier (§13.1, D-229, D-236)" begin
        # The bound clause, both endpoints named.
        err = failure(() -> build(Group((; src = NomSource(), c = BoolEntry());
                                        local_wires = ("src/val" => "c/u",))))
        d = only(diagnostics(err))
        @test d isa WireTypeMismatch && d.path == "c" && d.face === :u
        @test d.producer_path == "src" && d.producer_port === :val
        @test d.declared === Bool && d.observed === Float64

        # Two bad wires in one model are two diagnostics in one throw.
        err = failure(() -> build(Group((; src = NomSource(), c = BoolEntry(), e = BoolEntry());
                                        local_wires = ("src/val" => "c/u", "src/val" => "e/u"))))
        diags = diagnostics(err)
        @test length(diags) == 2 && all(x -> x isa WireTypeMismatch, diags)
        @test Set(x.path for x in diags) == Set(["c", "e"])

        # A bound failure, a walk failure and an abstract-at-root face merge.
        err = failure(() -> build(Group((; src = NomSource(), c = BoolEntry(),
                                            z = FrozenEntry(), r = FieldReader());
                                         local_wires = ("src/val" => "c/u", "src/val" => "z/u"),
                                         input_wires = ("f" => "r/f",))))
        @test Set(kinds(err)) ==
              Set([WireTypeMismatch, WalkingFaceAtFrozenEntry, AbstractAtRoot])

        # The dependency rule: the wire pass reads the wiring, which a dirty walk
        # never produced, so an unfed input beside a bad wire reports the walk's
        # kinds alone.
        err = failure(() -> build(Group((; src = NomSource(), c = BoolEntry(), lone = RealEntry());
                                        local_wires = ("src/val" => "c/u",))))
        @test Set(kinds(err)) == Set([UnconnectedInput])
    end

    @testset "a bundle's field names are part of the entry's type (§6.1, D-238)" begin
        # Same leaf list, different face: the leafwise relation passed this wire
        # the consumer's stage then failed on the missing field at the probe.
        d = only(diagnostics(failure(() -> build(Group((; p = BundleB(), c = BundleA());
                                                       local_wires = ("p/q" => "c/q",))))))
        @test d isa WireTypeMismatch
        @test d.path == "c" && d.face === :q
        @test d.producer_path == "p" && d.producer_port === :q
        @test d.declared === @NamedTuple{a::Float64}
        @test d.observed === @NamedTuple{b::Float64}
    end
end

# --- the port type the walk cannot lay out (§4.3, §4.4, D-237) ----------------
# `IllegalPortType`'s other two arms, both raised by `cell_layout`: a mutable
# type anywhere the walk visits, and a handle-typed face surfacing as a root
# input, which has no producer and no synthesis. The fixtures are in
# `fixtures.jl`, shared with `test_store.jl`.

# A product-type root input with `Real` leaves and no zero-argument constructor
# (§9.3, D-051): it passes the handle check and reaches the synthesis chain's
# last arm, `P()`. `WithProbe` is the same shape with the remedy the message names.
struct NoDefault{T}
    a::T
    b::T
end
struct Unsynthesized <: AbstractComponent end
x_init(::Unsynthesized) = nothing
u_types(::Unsynthesized) = (q = NoDefault{Float64},)
y_types(::Unsynthesized) = (s = Float64,)
y_direct(::Unsynthesized, (; u)) = (s = u.q.a + u.q.b,)

struct WithProbe{T}
    a::T
    b::T
end
probe_value(::Type{WithProbe{T}}) where {T} = WithProbe(zero(T), one(T))
struct Synthesized <: AbstractComponent end
x_init(::Synthesized) = nothing
u_types(::Synthesized) = (q = WithProbe{Float64},)
y_types(::Synthesized) = (s = Float64,)
y_direct(::Synthesized, (; u)) = (s = u.q.a + u.q.b,)

# An override that is itself broken: its `MethodError` is the author's, not a
# missing synthesis, and propagates as itself.
struct BrokenProbe{T}
    a::T
end
probe_value(::Type{BrokenProbe{T}}) where {T} = BrokenProbe(sqrt("one"))
struct Misprobed <: AbstractComponent end
x_init(::Misprobed) = nothing
u_types(::Misprobed) = (q = BrokenProbe{Float64},)
y_types(::Misprobed) = (s = Float64,)
y_direct(::Misprobed, (; u)) = (s = u.q.a,)

# A stop request out of place (§13.5, D-316): a `StopFlag` nested in a port of
# another type, and a consumer whose `StopFlag` input surfaces as a root input.
struct NestedRequest <: AbstractComponent end
x_init(::NestedRequest) = nothing
y_types(::NestedRequest) = (status = @NamedTuple{flag::StopFlag, x::Float64},)
y_state(::NestedRequest, _) = (status = (flag = NO_STOP, x = 0.0),)

struct FlagReader <: AbstractComponent end
x_init(::FlagReader) = nothing
u_types(::FlagReader) = (flag = StopFlag,)
y_types(::FlagReader) = (stopped = Bool,)
y_direct(::FlagReader, (; u)) = (stopped = u.flag === STOP_REQUESTED,)

# A consumer whose input nests a `StopFlag`, surfacing as a root input.
struct NestedReader <: AbstractComponent end
x_init(::NestedReader) = nothing
u_types(::NestedReader) = (status = @NamedTuple{flag::StopFlag, x::Float64},)
y_types(::NestedReader) = (stopped = Bool,)
y_direct(::NestedReader, (; u)) = (stopped = u.status.flag === STOP_REQUESTED,)

function build_port_type_refusals()
    @testset "a mutable port, a handle at root and a misplaced stop request are refused (§4.4, §13.5, D-237, D-316)" begin
        d = only(diagnostics(failure(() -> build(Group((; c = MutableSource()))))))
        @test d isa IllegalPortType
        @test d.site === :port && d.reason === :mutable && d.name === :c
        @test d.declared === Cache && d.position == ""      # the port type itself

        # A handle at a root input is refused ahead of `probe_value`, so the
        # surfacing this replaces — a raw `MethodError` from `HeightField()` —
        # is gone.
        err = failure(() -> build(Group((; q = Query()); input_wires = ("terrain" => "q/terrain",))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa IllegalPortType
        @test d.site === :root_input && d.reason === :handle_at_root
        @test d.name === :terrain && d.declared === HeightField
        @test path(d) == ""                                 # the face's own path is the root's

        # A mutable root type is a mutable type first, not a handle: its leaves
        # are not all `Real`, and the reason must still be `:mutable`.
        err = failure(() -> build(Group((; e = MatrixEntry()); input_wires = ("m" => "e/m",))))
        d = only(diagnostics(err))
        @test d isa IllegalPortType && d.site === :root_input
        @test d.reason === :mutable && d.position == "" && d.declared === Matrix{Float64}

        # Placement collects, so one model reports both and throws once.
        err = failure(() -> build(Group((; c = MutableSource(), q = Query());
                                        input_wires = ("terrain" => "q/terrain",))))
        @test err isa DiagnosticError
        diags = diagnostics(err)
        @test length(diags) == 2 && all(d -> d isa IllegalPortType, diags)
        @test Set(d.reason for d in diags) == Set([:mutable, :handle_at_root])

        # The roster is per port, so a `StopFlag` inside another port type is
        # refused, and a request at a root input would be an operator's.
        d = only(diagnostics(failure(() -> build(Group((; c = NestedRequest()))))))
        @test d isa IllegalPortType && d.reason === :stop_flag_nested
        @test d.site === :port && path(d) == "c" && d.name === :status
        @test d.declared === @NamedTuple{flag::StopFlag, x::Float64}
        d = only(diagnostics(failure(() -> build(Group((; r = FlagReader());
                                                       input_wires = ("stop" => "r/flag",))))))
        @test d isa IllegalPortType && d.reason === :stop_flag_at_root
        @test d.site === :root_input && path(d) == "" && d.name === :stop && d.declared === StopFlag
        # A root input nesting the flag is the operator's request too, refused
        # at the root rather than as a nested port.
        d = only(diagnostics(failure(() -> build(Group((; r = NestedReader());
                                                       input_wires = ("st" => "r/status",))))))
        @test d isa IllegalPortType && d.reason === :stop_flag_at_root
        @test d.site === :root_input && path(d) == "" && d.name === :st
        @test d.declared === @NamedTuple{flag::StopFlag, x::Float64}
    end

    @testset "a root input the synthesis chain cannot value is `MissingProbeValue`, collected (§9.3, D-051)" begin
        # The chain's last arm is `P()`, and `NoDefault` has no zero-argument
        # constructor.
        err = failure(() -> build(Group((; c = Unsynthesized()); input_wires = ("in" => "c/q",))))
        d = only(diagnostics(err))
        @test d isa MissingProbeValue
        @test d.face === :in && d.declared === NoDefault{Float64} && path(d) == ""

        # The remedy the message names: an override, and the value it returns is
        # the one the layout carries.
        synth_build = build(Group((; c = Synthesized()); input_wires = ("in" => "c/q",)))
        @test (:in, WithProbe(0.0, 1.0)) in
              activation(synth_build, Float64).layout.root_inputs

        # Collected: two unsynthesizable faces are one throw carrying both.
        err = failure(() -> build(Group((; a = Unsynthesized(), b = Unsynthesized());
                                        input_wires = ("in1" => "a/q", "in2" => "b/q"))))
        diags = diagnostics(err)
        @test length(diags) == 2 && all(d -> d isa MissingProbeValue, diags)
        @test Set(d.face for d in diags) == Set([:in1, :in2])

        # An override's own `MethodError` is not a missing synthesis: it
        # propagates as itself, never as this kind.
        err = failure(() -> build(Group((; c = Misprobed()); input_wires = ("in" => "c/q",))))
        @test err isa MethodError
    end

    @testset "an opaque leaf is accepted by identity alone (D-237)" begin
        # Built at `T`, the handle's cell follows the activation and the query
        # carries partials.
        dual_model = Model(offset_model(OffsetAtT()), D8; Δt_frame = 1//10)
        init!(dual_model)
        @test signal(dual_model, "src", :terrain) isa OffsetField{D8}
        @test signal(dual_model, "q", :h) isa D8

        # Built from a literal, the nominal build runs and the `Dual` activation
        # is refused at the probe with both types named, where the tip before
        # D-237's identity rule died in a raw `MethodError` from the embedding.
        model = offset_model(OffsetAtLiteral())
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        @test signal(sim, "q", :h) == 2.0
        d = only(diagnostics(failure(() -> Model(model, D8; Δt_frame = 1//10))))
        @test d isa ConformanceFailure && d.reason === :field_type && d.field === :terrain
        @test d.observed === OffsetField{Float64} && d.declared === OffsetField{D8}
    end
end

# --- the stop-request roster (§9.7, §13.5, D-316) -------------------------------

# A component publishing a request directly, with no `stop_reason`.
struct DirectRequester <: AbstractComponent end
x_init(::DirectRequester) = nothing
y_types(::DirectRequester) = (halt = StopFlag,)
y_state(::DirectRequester, _) = (halt = NO_STOP,)

# A `StopRequest` fed by a constant, as one subtree.
requested(value, reason) = Group((; src = Constant(value), stop = StopRequest(reason = reason));
                                 local_wires = ("src/y" => "stop/u",))

function build_stop_roster()
    @testset "the layout rosters every `StopFlag` port, aligned with its buffer, with its reason (§9.7, §13.5, D-316)" begin
        # Two `StopRequest`s in two subtrees and a direct publisher:
        # build order, each entry at its own offset, their reasons and
        # the default `""`.
        model = Group((; a = requested(true, "a fell"), b = requested(false, "b done"),
                         d = DirectRequester()))
        layout = activation(build(model), Float64).layout
        @test [(r.path, r.port, r.reason) for r in layout.requesters] ==
              [("a/stop", :y, "a fell"), ("b/stop", :y, "b done"), ("d", :halt, "")]
        for (i, r) in enumerate(layout.requesters)
            @test layout.addr[(r.path, r.port)].offsets == (i - 1,)
        end
        @test (StopFlag => 3) in layout.sizes

        # The same type at two paths: one entry each, alike but for the path.
        layout = activation(build(Group((; p = DirectRequester(), q = DirectRequester()))), Float64).layout
        @test [r.path for r in layout.requesters] == ["p", "q"]
        @test all(r -> r.port === :halt && r.reason == "", layout.requesters)
        @test [layout.addr[(r.path, r.port)].offsets for r in layout.requesters] == [(0,), (1,)]
    end
end

# --- the layout's aliases (§9.2, D-261, D-315) ----------------------------------

function build_layout_aliases()
    @testset "the layout aliases every assembly output face onto its producer's cell, and a primitive input face reads through its terminal producer (§9.2, D-210, D-261, D-315)" begin
        vehicle_build = build(Vehicle())
        structure = vehicle_build.structure
        addr = activation(vehicle_build, Float64).layout.addr
        @test addr[("loop", :y)] === addr[("loop/plant", :y)]
        # A sibling's port and a root input, each reached through a level's face.
        @test addr[terminal_producer(structure, ("loop/sum", :a))] === addr[("trim", :out)]
        @test addr[terminal_producer(structure, ("trim", :e))] === addr[("", :ref)]
        # A primitive's input face enters nothing: below the root it may share a
        # key with an output port, whose cell it would overwrite (D-210).
        @test !haskey(addr, ("loop/sum", :a))
    end
end

# --- the user-code frame at the build (§13.2, D-248) --------------------------
# The framing coverage set: a throw out of each probed function and out of each
# kind of declaration, the seven bundle-law classes, the type match's negative,
# and the two throws that pass through the frame unwrapped.

# A stage that throws: the plain frame names the method, the bundle and the
# probe's inputs.
struct Thrower <: AbstractComponent end
x_init(::Thrower) = (; a = 0.0)
y_types(::Thrower) = (p = Float64,)
y_state(::Thrower, (; x)) = error("boom")
x_deriv(::Thrower, (; x)) = (; a = 0.0)

# The same throw with a non-empty `u`: one input face, fed from a root input, so
# the frame carries the synthesized inputs as a spelling.
struct ThrowingDirect <: AbstractComponent end
x_init(::ThrowingDirect) = nothing
u_types(::ThrowingDirect) = (in = Float64,)
y_types(::ThrowingDirect) = (p = Float64,)
y_direct(::ThrowingDirect, (; u)) = error("direct boom")

# A throw out of each other probed function, one fixture each.
struct ThrowingDerivative <: AbstractComponent end
x_init(::ThrowingDerivative) = (; a = 0.0)
y_types(::ThrowingDerivative) = (p = Float64,)
y_state(::ThrowingDerivative, (; x)) = (p = x.a,)
x_deriv(::ThrowingDerivative, (; x)) = error("derivative boom")

struct ThrowingGuard <: AbstractComponent end
x_init(::ThrowingGuard) = (; a = 0.0)
y_types(::ThrowingGuard) = (p = Float64,)
y_state(::ThrowingGuard, (; x)) = (p = x.a,)
x_deriv(::ThrowingGuard, (; x)) = (; a = 0.0)
throwing_guard(::ThrowingGuard, (; x)) = error("guard boom")
throwing_guard_handler(::ThrowingGuard, (; x)) = (x = (; a = 0.0),)
state_events(::ThrowingGuard) = (e = StateEvent(throwing_guard, throwing_guard_handler),)

struct ThrowingHandler <: AbstractComponent end
x_init(::ThrowingHandler) = (; a = 0.0)
y_types(::ThrowingHandler) = (p = Float64,)
y_state(::ThrowingHandler, (; x)) = (p = x.a,)
x_deriv(::ThrowingHandler, (; x)) = (; a = 0.0)
# A sign-form guard, so the probe reaches the handler with a policy in hand.
throwing_handler_guard(::ThrowingHandler, (; x)) = x.a - 1.0
throwing_handler(::ThrowingHandler, (; x)) = error("handler boom")
state_events(::ThrowingHandler) = (e = StateEvent(throwing_handler_guard, throwing_handler),)

struct ThrowingProjection <: AbstractComponent end
x_init(::ThrowingProjection) = (; a = 0.0)
y_types(::ThrowingProjection) = (p = Float64,)
y_state(::ThrowingProjection, (; x)) = (p = x.a,)
x_deriv(::ThrowingProjection, (; x)) = (; a = 0.0)
x_projection(::ThrowingProjection, x) = error("projection boom")

# Declarations that throw: the frame names the declaration and the walk's path.
# One by value, one by type, one by allocation, one assembly declaration.
# `BadInit` is taken (`test_devices.jl`), so the four read `Throwing*`.
struct ThrowingInit <: AbstractComponent end
x_init(::ThrowingInit) = error("init boom")
x_deriv(::ThrowingInit, (; x)) = (; a = 0.0)

struct ThrowingInputTypes <: AbstractComponent end
x_init(::ThrowingInputTypes) = (; a = 0.0)
u_types(::ThrowingInputTypes) = error("u_types boom")
y_types(::ThrowingInputTypes) = (p = Float64,)
y_state(::ThrowingInputTypes, (; x)) = (p = x.a,)
x_deriv(::ThrowingInputTypes, (; x)) = (; a = 0.0)

struct ThrowingWorkspace <: AbstractComponent end
x_init(::ThrowingWorkspace) = (; a = 0.0)
ws_init(::ThrowingWorkspace, ::Type{T}) where {T <: Real} = error("workspace boom")
y_types(::ThrowingWorkspace) = (p = Float64,)
y_state(::ThrowingWorkspace, (; x)) = (p = x.a,)
x_deriv(::ThrowingWorkspace, (; x)) = (; a = 0.0)

struct ThrowingChildren <: AbstractComponent
    inner::ScrambledDerivative
end
ThrowingChildren() = ThrowingChildren(ScrambledDerivative())
local_wires(::ThrowingChildren) = error("local_wires boom")

# Bundle-law misses, one per class and per direction (§5.2): the continuous
# `y_state` reading `m` with no `m_init` (undeclared), `u` (illegal for
# the family), `s` (wrong tier); a discrete `y_state` reading `x` (wrong
# tier); a `x_deriv` reading `y_x` (illegal: that is `y_direct`'s
# name) and `foo` (illegal, a name from nowhere); a guard reading `s`.
struct ReadsM <: AbstractComponent end
x_init(::ReadsM) = (; a = 0.0)
y_types(::ReadsM) = (p = Float64,)
y_state(::ReadsM, (; x, m)) = (p = x.a,)
x_deriv(::ReadsM, (; x)) = (; a = 0.0)

struct ReadsU <: AbstractComponent end
x_init(::ReadsU) = (; a = 0.0)
y_types(::ReadsU) = (p = Float64,)
y_state(::ReadsU, (; x, u)) = (p = x.a,)
x_deriv(::ReadsU, (; x)) = (; a = 0.0)

struct ReadsS <: AbstractComponent end
x_init(::ReadsS) = (; a = 0.0)
y_types(::ReadsS) = (p = Float64,)
y_state(::ReadsS, (; x, s)) = (p = x.a,)
x_deriv(::ReadsS, (; x)) = (; a = 0.0)

struct DiscreteReadsX <: AbstractComponent end
s_init(::DiscreteReadsX) = (n = 0,)
y_types(::DiscreteReadsX) = (p = Int,)
y_state(::DiscreteReadsX, (; s, x)) = (p = s.n,)
s_update(::DiscreteReadsX, (; s)) = (n = s.n + 1,)

struct DerivativeReadsYx <: AbstractComponent end
x_init(::DerivativeReadsYx) = (; a = 0.0)
y_types(::DerivativeReadsYx) = (p = Float64,)
y_state(::DerivativeReadsYx, (; x)) = (p = x.a,)
x_deriv(::DerivativeReadsYx, (; x, y_x)) = (; a = 0.0)

struct ReadsFoo <: AbstractComponent end
x_init(::ReadsFoo) = (; a = 0.0)
y_types(::ReadsFoo) = (p = Float64,)
y_state(::ReadsFoo, (; x)) = (p = x.a,)
x_deriv(::ReadsFoo, (; x, foo)) = (; a = 0.0)

struct GuardReadsS <: AbstractComponent end
x_init(::GuardReadsS) = (; a = 0.0)
y_types(::GuardReadsS) = (p = Float64,)
y_state(::GuardReadsS, (; x)) = (p = x.a,)
x_deriv(::GuardReadsS, (; x)) = (; a = 0.0)
guard_reads_s(::GuardReadsS, (; s)) = s.n > 0
guard_reads_s_handler(::GuardReadsS, (; x)) = (x = (; a = 0.0),)
state_events(::GuardReadsS) = (e = StateEvent(guard_reads_s, guard_reads_s_handler),)

# The type match's negative: a `FieldError` on the author's own struct inside
# a stage is not a bundle miss, and frames as the plain frame with the
# `FieldError` as cause.
struct Own; a::Float64; end
struct OwnFieldMiss <: AbstractComponent end
x_init(::OwnFieldMiss) = (; a = 0.0)
y_types(::OwnFieldMiss) = (p = Float64,)
y_state(::OwnFieldMiss, (; x)) = (p = Own(x.a).b,)
x_deriv(::OwnFieldMiss, (; x)) = (; a = 0.0)

# The pass-through: a carrier a framework call inside the stage threw, and an
# interrupt, both leave the frame unwrapped.
struct CarrierInside <: AbstractComponent end
x_init(::CarrierInside) = (; a = 0.0)
y_types(::CarrierInside) = (p = Float64,)
y_state(::CarrierInside, (; x)) = (set(u = nothing); (p = x.a,))
x_deriv(::CarrierInside, (; x)) = (; a = 0.0)

struct InterruptInside <: AbstractComponent end
x_init(::InterruptInside) = (; a = 0.0)
y_types(::InterruptInside) = (p = Float64,)
y_state(::InterruptInside, (; x)) = throw(InterruptException())
x_deriv(::InterruptInside, (; x)) = (; a = 0.0)

# The lateness pair for the runtime arm (§13.4, exercised in `test_failures.jl`):
# the probe only ever takes the early branch, so the build passes and the miss
# surfaces at the frame loop.

# A destructure the probe never sees: `m` is read only past t = 0.05.
struct LateRead <: AbstractComponent end
x_init(::LateRead) = (; a = 0.0)
y_types(::LateRead) = (p = Float64,)
y_state(::LateRead, bundle) =
    bundle.t > 0.05 ? (p = bundle.m.phase,) : (p = bundle.x.a,)
x_deriv(::LateRead, (; x)) = (; a = 1.0)

# The same lateness on the author's own struct: stays a raw `FieldError`.
struct LateOwnMiss <: AbstractComponent end
x_init(::LateOwnMiss) = (; a = 0.0)
y_types(::LateOwnMiss) = (p = Float64,)
y_state(::LateOwnMiss, bundle) =
    bundle.t > 0.05 ? (p = Own(bundle.x.a).b,) : (p = bundle.x.a,)
x_deriv(::LateOwnMiss, (; x)) = (; a = 1.0)

function build_user_code_framing()
    @testset "a throw out of a probed function is framed with the method, the bundle and the inputs (§13.2, D-248)" begin
        err = failure(() -> build(single(Thrower())))
        @test err isa DiagnosticError{UserCodeFraming}
        d = diagnostic(err)
        @test path(d) == "c" && d.fn == "y_state"
        @test d.bundle == [:x, :t] && d.inputs == ""
        @test d.cause isa ErrorException

        # A fed face puts the synthesized inputs in the frame.
        d = diagnostic(failure(() -> build(fed(ThrowingDirect(), :in))))
        @test d.fn == "y_direct" && :u in d.bundle
        @test d.inputs == sprint(show, (in = 0.0,); context = :compact => true)

        @test diagnostic(failure(() -> build(single(ThrowingDerivative())))).fn ==
              "x_deriv"
        # The event bundle is the update law's view (§5.2): `x`, the table `y`, `t`.
        d = diagnostic(failure(() -> build(single(ThrowingGuard()))))
        @test d.fn == "guard" && d.bundle == [:x, :y, :t]
        d = diagnostic(failure(() -> build(single(ThrowingHandler()))))
        @test d.fn == "handler" && d.bundle == [:x, :y, :t]
        # `x_projection` takes `x` positionally, so it frames as a declaration.
        @test diagnostic(failure(() -> build(single(ThrowingProjection())))).fn ==
              "x_projection"
    end

    @testset "a throw out of a declaration is framed with the walk's path (§13.2, D-248)" begin
        err = failure(() -> build(single(ThrowingInit())))
        @test err isa DiagnosticError{UserCodeFraming}
        d = diagnostic(err)
        @test d.fn == "x_init" && path(d) == "c" && isempty(d.bundle)
        d = diagnostic(failure(() -> build(single(ThrowingInputTypes()))))
        @test d.fn == "u_types" && path(d) == "c"
        d = diagnostic(failure(() -> build(single(ThrowingWorkspace()))))
        @test d.fn == "ws_init" && path(d) == "c"
        d = diagnostic(failure(() -> build(Group((; a = ThrowingChildren())))))
        @test d.fn == "local_wires" && path(d) == "a"
    end

    @testset "a bundle field the bundle lacks is `BundleFieldError`, classified (§13.2)" begin
        err = failure(() -> build(single(ReadsM())))
        @test err isa DiagnosticError{BundleFieldError}
        d = diagnostic(err)
        @test (d.family, d.field, d.reason) == ("y_state", :m, :undeclared)
        @test d.legal == [:x, :t] && path(d) == "c" && d.tier === :continuous
        for (c, family, field, reason) in
                ((ReadsU(), "y_state", :u, :illegal_for_family),
                 (ReadsS(), "y_state", :s, :wrong_tier),
                 (DerivativeReadsYx(), "x_deriv", :y_x, :illegal_for_family),
                 (ReadsFoo(), "x_deriv", :foo, :illegal_for_family),
                 (GuardReadsS(), "guard", :s, :wrong_tier))
            err = failure(() -> build(single(c)))
            @test err isa DiagnosticError{BundleFieldError}
            @test (diagnostic(err).family, diagnostic(err).field, diagnostic(err).reason) ==
                  (family, field, reason)
        end
        err = failure(() -> build(single(DiscreteReadsX())))
        @test err isa DiagnosticError{BundleFieldError}
        d = diagnostic(err)
        @test (d.family, d.field, d.reason) == ("y_state", :x, :wrong_tier)
        @test d.tier === :discrete
    end

    @testset "the match is by the bundle's own type (§13.2)" begin
        err = failure(() -> build(single(OwnFieldMiss())))
        @test err isa DiagnosticError{UserCodeFraming}
        @test diagnostic(err).cause isa FieldError
    end

    @testset "a carrier and an interrupt pass through the frame unwrapped (§13.2, D-248)" begin
        @test failure(() -> build(single(CarrierInside()))) isa
              DiagnosticError{ConditionNodeMisuse}
        @test failure(() -> build(single(InterruptInside()))) isa InterruptException
    end

    @testset "`classify_bundle_field`'s three classes (§5.2, Appendix B)" begin
        @test classify_bundle_field(:y_state, CONTINUOUS, :m) === :undeclared
        @test classify_bundle_field(:y_state, CONTINUOUS, :u) === :illegal_for_family
        @test classify_bundle_field(:y_state, CONTINUOUS, :Δt) === :wrong_tier
        @test classify_bundle_field(:s_update, DISCRETE, :x) === :wrong_tier
        @test classify_bundle_field(:guard, CONTINUOUS, :foo) === :illegal_for_family
    end

    @testset "the legal sets are Appendix B's eight rows (§5.2)" begin
        @test length(LEGAL_BUNDLE) == 8
    end
end

# --- tier classification (§8.2) -----------------------------------------------
# Tier is declared by the store every leaf declares. `DiscreteCounter` and
# `DiscreteMap` are the two shapes the classifier has to separate (`fixtures.jl`,
# shared with the bundle law in `test_declare.jl`); these are the ways a
# declaration set can disagree or leave the tier unread.

struct BothUpdates <: AbstractComponent       # `x_deriv` and `s_update` on one component
end
x_init(::BothUpdates) = (q = 1.0,)
y_types(::BothUpdates) = (a = Float64,)
y_state(::BothUpdates, (; x)) = (a = x.q,)
x_deriv(::BothUpdates, (; x)) = (q = 0.0,)
s_update(::BothUpdates, (; x)) = (q = x.q,)

struct BothStores <: AbstractComponent        # an empty `x_init` beside `s_init` and `s_update`
end
x_init(::BothStores) = nothing
s_init(::BothStores) = (n = 0,)
y_types(::BothStores) = (a = Float64,)
y_state(::BothStores, (; s)) = (a = 1.0,)
s_update(::BothStores, (; s)) = (n = s.n,)

struct ModesOnDiscrete <: AbstractComponent   # `m_init` is continuous-only
end
s_init(::ModesOnDiscrete) = (n = 0,)
m_init(::ModesOnDiscrete) = (phase = :idle,)
y_types(::ModesOnDiscrete) = (a = Int,)
y_state(::ModesOnDiscrete, (; s)) = (a = s.n,)
s_update(::ModesOnDiscrete, (; s)) = (n = s.n,)

struct PinnedOnDiscrete <: AbstractComponent  # `Pinned` where every leaf pins
end
s_init(::PinnedOnDiscrete) = nothing
y_types(::PinnedOnDiscrete) = (a = Pinned{Float64},)
y_state(::PinnedOnDiscrete, (; t)) = (a = 1.0,)

# The marker below the top of an entry (D-265): under an output, under an input,
# on a discrete leaf, and as the parameter-position pin D-263 rejected.
struct NestedPinSource <: AbstractComponent
end
x_init(::NestedPinSource) = nothing
y_types(::NestedPinSource) = (v = SVector{2,Pinned{Float64}},)
y_state(::NestedPinSource, (; t)) = (v = SVector(1.0, 2.0),)

struct NestedPinEntry <: AbstractComponent
end
x_init(::NestedPinEntry) = nothing
u_types(::NestedPinEntry) = (v = SVector{2,Pinned{Float64}},)
y_types(::NestedPinEntry) = (s = Float64,)
y_direct(::NestedPinEntry, (; u)) = (s = sum(u.v),)

struct DiscreteNestedPin <: AbstractComponent
end
s_init(::DiscreteNestedPin) = nothing
y_types(::DiscreteNestedPin) = (v = SVector{2,Pinned{Float64}},)
y_state(::DiscreteNestedPin, (; t)) = (v = SVector(1.0, 2.0),)

struct MixedParams{A,B}
    a::A
    b::B
end

struct MixedPinSource <: AbstractComponent
end
x_init(::MixedPinSource) = nothing
y_types(::MixedPinSource) = (m = MixedParams{Float64,Pinned{Float64}},)
y_state(::MixedPinSource, (; t)) = (m = MixedParams(1.0, 2.0),)

# A contract entry that is no type (§8.2): a tuple of types and a number, named
# and bare, under an output and under an input, and on a discrete leaf.
struct TupleEntrySource <: AbstractComponent
end
x_init(::TupleEntrySource) = nothing
y_types(::TupleEntrySource) = (v = (Float64, Int),)
y_state(::TupleEntrySource, (; t)) = (v = 1.0,)

struct NumberEntrySource <: AbstractComponent
end
x_init(::NumberEntrySource) = nothing
y_types(::NumberEntrySource) = (v = 1.0,)
y_state(::NumberEntrySource, (; t)) = (v = 1.0,)

struct BareTupleSource <: AbstractComponent
end
x_init(::BareTupleSource) = nothing
y_types(::BareTupleSource) = (Float64, Int)
y_state(::BareTupleSource, (; t)) = 1.0

struct TupleEntryConsumer <: AbstractComponent
end
x_init(::TupleEntryConsumer) = nothing
u_types(::TupleEntryConsumer) = (v = (Float64, Int),)
y_types(::TupleEntryConsumer) = (s = Float64,)
y_direct(::TupleEntryConsumer, (; u)) = (s = first(u.v),)

struct BareNumberConsumer <: AbstractComponent
end
x_init(::BareNumberConsumer) = nothing
u_types(::BareNumberConsumer) = 1.0
y_types(::BareNumberConsumer) = Float64
y_direct(::BareNumberConsumer, (; u)) = u

struct DiscreteTupleEntry <: AbstractComponent
end
s_init(::DiscreteTupleEntry) = nothing
y_types(::DiscreteTupleEntry) = (v = (Float64, Int),)
y_state(::DiscreteTupleEntry, (; t)) = (v = 1.0,)

# A contract declared `nothing` (§8.2), under an output and under an input, and
# on a discrete leaf; `(;)` beside them is an empty contract.
struct NothingContractSource <: AbstractComponent
end
x_init(::NothingContractSource) = nothing
y_types(::NothingContractSource) = nothing
y_state(::NothingContractSource, (; t)) = 1.0

struct NothingContractConsumer <: AbstractComponent
end
x_init(::NothingContractConsumer) = nothing
u_types(::NothingContractConsumer) = nothing
y_types(::NothingContractConsumer) = Float64
y_direct(::NothingContractConsumer, (; u)) = u

struct DiscreteNothingContract <: AbstractComponent
end
s_init(::DiscreteNothingContract) = nothing
y_types(::DiscreteNothingContract) = nothing
y_state(::DiscreteNothingContract, (; t)) = 1.0

struct EmptyContractInputs <: AbstractComponent
end
x_init(::EmptyContractInputs) = 0.0
u_types(::EmptyContractInputs) = (;)
y_types(::EmptyContractInputs) = Float64
y_state(::EmptyContractInputs, (; x)) = x
x_deriv(::EmptyContractInputs, (; x)) = zero(x)

struct EmptyNoOutputs <: AbstractComponent    # an empty store and no contract
end
x_init(::EmptyNoOutputs) = nothing
y_state(::EmptyNoOutputs, (; t)) = (;)

# --- enum- and Symbol-valued ports (§4.1, §4.3, §8.2, §9.3) --------------------
# The fixtures are in `fixtures.jl`: a discrete producer, a consumer and a
# public mode for each of the two label types.

function build_label_ports()
    @testset "an enum port is one pinned leaf of its own eltype (§4.1, §8.2)" begin
        model = Group((; sel = GearSelector(), rd = GearReader());
                      local_wires = ("sel/gear" => "rd/gear",), input_wires = ("x" => "rd/x",))
        gear_build = build(model)
        sim = Simulation(gear_build; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (x = 1.0,)))
        @test signal(sim, "sel", :gear) === up
        @test signal(sim, "rd", :code) == 1
        # The producer's tick moves the store, and the cell follows it whole.
        run!(sim; t_end = 0.1)
        @test signal(sim, "sel", :gear) === down
        @test signal(sim, "rd", :code) == 2
        # At the walking activation the real walks and the enum pins; the
        # discrete producer is outside that activation's executable set (D-052),
        # so its cell holds the nominal probe's product.
        dual_model = Model(gear_build, D8; Δt_frame = 1//10, Δt_base = 1//10)
        init!(dual_model, set(u = (x = 1.0,)))
        @test signal(dual_model, "rd", :drag) isa D8
        @test signal(dual_model, "sel", :gear) === up
    end

    @testset "an enum root input is synthesized as the first instance (§9.3, D-051)" begin
        model = Group((; rd = GearReader()); input_wires = ("gear" => "rd/gear", "x" => "rd/x"))
        gear_root_build = build(model)
        @test activation(gear_root_build, Float64).products[
                  index_of(gear_root_build.structure, "rd")].code == 1
        # Probe values are probe-scoped: the run's value is the one the fragment
        # authored, and an enum converts through the condition apply as itself.
        sim = Simulation(gear_root_build; Δt_frame = 1//10)
        init!(sim, set(u = (gear = down, x = 1.0)))
        @test signal(sim, "", :gear) === down
        @test signal(sim, "rd", :code) == 2
    end

    @testset "an enum mode is returned from stage 1 (§11.2)" begin
        gear_mode_build = build(single(GearMode()))
        ci = index_of(gear_mode_build.structure, "c")
        stage1 = Tuple(gear_mode_build.outputs.components[ci].stage1)
        @test activation(gear_mode_build, Float64).products[ci][stage1] ===
              (gear = up, y = 0.0)
        @test keys(activation(gear_mode_build, D8).products[ci][stage1]) === (:gear, :y)
        dual_model = Model(gear_mode_build, D8; Δt_frame = 1//10)
        @test signal(dual_model, "c", :gear) === up
    end

    @testset "a Symbol port is one opaque leaf, with no synthesis at a root (§4.3, §8.2, D-243)" begin
        model = Group((; sel = PhaseSelector(), rd = PhaseReader());
                      local_wires = ("sel/phase" => "rd/phase",))
        sim = Simulation(build(model); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set())
        @test signal(sim, "sel", :phase) === :idle && !signal(sim, "rd", :armed)
        run!(sim; t_end = 0.1)
        @test signal(sim, "sel", :phase) === :armed && signal(sim, "rd", :armed)

        # The mode label is returned (§11.2's remedy on the idiomatic label).
        mode_build = build(single(PhaseMode()))
        ci = index_of(mode_build.structure, "c")
        @test activation(mode_build, Float64).products[ci][
                  Tuple(mode_build.outputs.components[ci].stage1)] ===
              (phase = :idle, y = 0.0)

        # At a root input the leaf has no synthesis, so the refusal is the
        # opaque leaf's, ahead of `probe_value`.
        d = only(diagnostics(failure(() -> build(fed(PhaseReader(), "phase")))))
        @test d isa IllegalPortType && d.site === :root_input
        @test d.reason === :handle_at_root && d.declared === Symbol
    end
end

function build_tier()
    @testset "tier is read off the store (§8.2, D-263)" begin
        # The update law decides beside a non-empty store.
        diags = Diagnostic[]
        @test classify_tier("c", Plant(), diags) === CONTINUOUS
        @test classify_tier("c", DiscreteCounter(), diags) === DISCRETE
        @test isempty(diags)

        # A stateless leaf's empty store decides alone, and owes no update law:
        # `Gain` declares no `x_deriv` and records nothing (D-263).
        diags = Diagnostic[]
        @test classify_tier("c", Gain(1.0), diags) === CONTINUOUS
        @test classify_tier("c", ZOH(), diags) === DISCRETE
        @test classify_tier("c", DiscreteMap(), diags) === DISCRETE
        @test isempty(diags)

        # Disagreement names the offending declaration and the tier the rest
        # announce (§8.2). The classifier records and returns no tier.
        for (c, offender) in ((BothUpdates(), :s_update), (ModesOnDiscrete(), :m_init))
            diags = Diagnostic[]
            @test classify_tier("c", c, diags) === nothing
            # The vote loop collects: every declaration off the announced tier is
            # reported, and the one this case is written around is among them.
            @test all(d -> d isa DeclarationOnWrongTier && d.reason === :tier_form, diags)
            @test offender in [d.declaration for d in diags]
        end

        # Both stores on one leaf: the update law announces discrete, and the
        # empty `x_init` beside it is the one declaration off that tier.
        diags = Diagnostic[]
        @test classify_tier("c", BothStores(), diags) === nothing
        d = only(diags)
        @test d isa DeclarationOnWrongTier && d.reason === :tier_form
        @test d.declaration === :x_init && d.announced === :discrete

        # A `Pinned` entry on a discrete leaf says nothing there (§8.2, §8.5, D-263).
        diags = Diagnostic[]
        @test classify_tier("c", PinnedOnDiscrete(), diags) === nothing
        d = only(diags)
        @test d isa DeclarationOnWrongTier && d.reason === :pinned_entry && d.entry === :a
        @test d.declaration === :y_types && d.announced === :discrete

        # Below the top of an entry the marker is `IllegalPortType` on both tiers
        # (§8.2, D-265), named with the declaration's site and the entry; a
        # discrete leaf reports that kind alone, since its top carries no marker.
        for (comp, site, entry) in ((NestedPinSource(), :port, :v), (NestedPinEntry(), :face, :v),
                                    (DiscreteNestedPin(), :port, :v), (MixedPinSource(), :port, :m))
            diags = Diagnostic[]
            @test classify_tier("c", comp, diags) === nothing
            d = only(diags)
            @test d isa IllegalPortType && d.reason === :nested_marker
            @test d.site === site && d.name === entry
            @test d.declared === (site === :face ? u_types(comp) : y_types(comp))[entry]
        end
        # The walk collects it and the barrier throws before any wire is read.
        err = failure(() -> build(Group((; src = NestedPinSource(), c = NestedPinEntry());
                                        local_wires = ("src/v" => "c/v",))))
        @test Set(kinds(err)) == Set([IllegalPortType])
        @test length(diagnostics(err)) == 2

        # An entry that is no type, a tuple of types, a number or `nothing`, named
        # or bare, is `IllegalPortType` `:not_a_type` on both tiers (§8.2),
        # the value itself in the type's place, and the walk reads that entry no
        # further.
        for (comp, site, entry, value) in ((TupleEntrySource(), :port, :v, (Float64, Int)),
                                           (NumberEntrySource(), :port, :v, 1.0),
                                           (BareTupleSource(), :port, :y, (Float64, Int)),
                                           (TupleEntryConsumer(), :face, :v, (Float64, Int)),
                                           (BareNumberConsumer(), :face, :u, 1.0),
                                           (DiscreteTupleEntry(), :port, :v, (Float64, Int)),
                                           (NothingContractSource(), :port, :y, nothing),
                                           (NothingContractConsumer(), :face, :u, nothing),
                                           (DiscreteNothingContract(), :port, :y, nothing))
            diags = Diagnostic[]
            @test classify_tier("c", comp, diags) === nothing
            d = only(diags)
            @test d isa IllegalPortType && d.reason === :not_a_type
            @test d.site === site && d.name === entry && d.declared == value
        end
        # The walk collects it, a wire into the entry and a root primitive's own
        # contract included, and the barrier throws before any entry is read as
        # a type.
        err = failure(() -> build(Group((; src = TupleEntrySource(), c = TupleEntryConsumer(),
                                          n = BareNumberConsumer());
                                        local_wires = ("src/v" => "c/v", "src/v" => "n/u"))))
        @test Set(kinds(err)) == Set([IllegalPortType])
        @test Set((d.path, d.site, d.name, d.reason) for d in diagnostics(err)) ==
              Set([("src", :port, :v, :not_a_type), ("c", :face, :v, :not_a_type),
                   ("n", :face, :u, :not_a_type)])
        d = only(diagnostics(failure(() -> build(BareNumberConsumer()))))
        @test d isa IllegalPortType && d.reason === :not_a_type
        @test d.site === :face && d.name === :u && path(d) == ""
        # A contract declared `nothing` is refused where it is written, ahead of
        # the stage conformance and the bundle law that met it before (§8.2). It
        # has no entry to wire to, so the wire reports beside it, and `(;)` builds.
        for comp in (NothingContractSource(), NothingContractConsumer(), DiscreteNothingContract())
            d = only(diagnostics(failure(() -> build(comp))))
            @test d isa IllegalPortType && d.reason === :not_a_type && d.declared === nothing
        end
        err = failure(() -> build(Group((; src = NothingContractSource(), c = NothingContractConsumer());
                                        local_wires = ("src/y" => "c/u",))))
        @test Set(kinds(err)) == Set([IllegalPortType, UnknownPort])
        @test Set((d.path, d.site, d.name) for d in diagnostics(err) if d isa IllegalPortType) ==
              Set([("src", :port, :y), ("c", :face, :u)])
        @test build(EmptyContractInputs()) isa Build

        # A store with no update law is §8.2's sibling of the classless component.
        diags = Diagnostic[]
        @test classify_tier("c", NoFlow(), diags) === nothing
        @test only(diags) isa StoreWithoutUpdate

        # The tier twin of `ClassUnreadable` (§8.2, D-263): a primitive declaring
        # neither store. `m_init` is no store, so the payload carries what the
        # component does declare, in inventory order.
        diags = Diagnostic[]
        @test classify_tier("c", ModesNoContract(), diags) === nothing
        d = only(diags)
        @test d isa TierUnreadable && path(d) == "c" && d.type == "ModesNoContract"
        @test d.declarations == [:m_init, :x_deriv]

        # An empty store and no `y_types`: a leaf that produces nothing and
        # stores nothing (§8.2, D-263).
        diags = Diagnostic[]
        @test classify_tier("c", EmptyNoOutputs(), diags) === nothing
        d = only(diags)
        @test d isa StatelessWithoutOutputs && path(d) == "c" && d.type == "EmptyNoOutputs"
        @test d.declarations == [:x_init, :y_state]

        # The base tick period is deployment's, not the build's: the same `Build`
        # deploys at any admissible grid, and the executor cannot exist before one
        # binds because `Δt`, `D₀` and `Φ₀` are entry-field data (§9.1, §9.7).
        counter_build = build(single(DiscreteCounter()))
        @test counter_build isa Build
        d = only(diagnostics(failure(() -> Simulation(counter_build; Δt_base = 1//10))))
        @test d isa DeploymentInvalid
        @test d.parameter === :Δt_frame && d.reason === :missing
        @test Simulation(counter_build; Δt_frame = 1//10, Δt_base = 1//10) isa Simulation
    end
end

# --- The structure step's one barrier (§13.1, D-229) --------------------------

# One failure from each of the step's passes, in one model: a wire typo'd on
# the producer's port, the input it leaves unfed, a store with no update law, an
# event missing its handler and a store spelled `(;)`. `HalfEvent`
# is `test_events.jl`'s, which this file precedes, so the children are a
# `Group`'s values rather than a struct's declared fields.
merged_failures() = Group((; g = Gain(1.0), s = Sum(), n = NoFlow(), h = HalfEvent(),
                             f = TupleState());
                          local_wires = ("g/ot" => "s/a",),
                          input_wires = ("e" => "g/e", "b" => "s/b"))

# A bare store (§8.2): one value, checked as one leaf against its tier's
# vocabulary. `BareVector` is the value that segfaulted the generated
# `reconstruct` before any check; `BareLabel` holds text in a bare `s`, and
# `BareModeLabel` in a bare `m`. `BareState`, `BareDiscrete` and `BareModes`
# are lawful bare stores, one per letter.
struct BareState <: AbstractComponent end
x_init(::BareState) = zeros(SVector{3})
x_deriv(::BareState, (; x)) = zeros(SVector{3})

struct BareVector <: AbstractComponent end
x_init(::BareVector) = [1.0]
x_deriv(::BareVector, (; x)) = [0.0]

struct BareDiscrete <: AbstractComponent end
s_init(::BareDiscrete) = 0.0
y_types(::BareDiscrete) = (a = Float64,)
y_state(::BareDiscrete, (; s)) = (a = s,)
s_update(::BareDiscrete, (; s)) = s

struct BareModes <: AbstractComponent end
x_init(::BareModes) = 0.0
m_init(::BareModes) = 1
x_deriv(::BareModes, (; x)) = 0.0

struct BareLabel <: AbstractComponent end
s_init(::BareLabel) = "armed"
y_types(::BareLabel) = (a = Int,)
y_state(::BareLabel, _) = (a = 0,)
s_update(::BareLabel, (; s)) = s

struct BareModeLabel <: AbstractComponent end
x_init(::BareModeLabel) = 1
m_init(::BareModeLabel) = "idle"
x_deriv(::BareModeLabel, _) = 0

# The return laws against a bare declaration (§9.5): the declared shape, never
# the return's, picks the law, so a `NamedTuple` against a bare state, a
# successor off the store's type and a mode of the wrong type are each one
# wrong type with no field.
struct BareNamedDeriv <: AbstractComponent end
x_init(::BareNamedDeriv) = 0.0
x_deriv(::BareNamedDeriv, _) = (q = 0.0,)

struct BareWrongUpdate <: AbstractComponent end
s_init(::BareWrongUpdate) = 0
y_types(::BareWrongUpdate) = (a = Int,)
y_state(::BareWrongUpdate, (; s)) = (a = s,)
s_update(::BareWrongUpdate, _) = 0.5

struct BareWrongModes <: AbstractComponent end
x_init(::BareWrongModes) = 0.0
m_init(::BareWrongModes) = false
x_deriv(::BareWrongModes, _) = 1.0
bare_wrong_guard(::BareWrongModes, (; x)) = x - 0.5
bare_wrong_handler(::BareWrongModes, _) = (x = (q = 0.0,), m = 1)
state_events(::BareWrongModes) = (flip = StateEvent(bare_wrong_guard, bare_wrong_handler),)

# `(;)`, the retired spelling of the empty store, one per store. `TupleModes`
# carries a vocabulary fault in its other store: the only finding is still the
# spelling, because the field checks do not read a primitive the form refused.
struct TupleState <: AbstractComponent end
x_init(::TupleState) = (;)
y_types(::TupleState) = (a = Float64,)
y_state(::TupleState, _) = (a = 0.0,)

struct TupleDiscrete <: AbstractComponent end
s_init(::TupleDiscrete) = (;)
y_types(::TupleDiscrete) = (a = Float64,)
y_state(::TupleDiscrete, _) = (a = 0.0,)

struct TupleModes <: AbstractComponent end
x_init(::TupleModes) = (gear_count = 3,)     # `IllegalStateLeaf`, were it read
m_init(::TupleModes) = (;)
x_deriv(::TupleModes, (; x)) = (gear_count = 0,)

struct LabelInStore <: AbstractComponent end   # a `String` in `s_init` (D-231)
s_init(::LabelInStore) = (n = 0, phase = :armed, label = "armed")
y_types(::LabelInStore) = (a = Int,)
y_state(::LabelInStore, (; s)) = (a = s.n,)
s_update(::LabelInStore, (; s)) = (n = s.n, phase = s.phase, label = s.label)

struct LabelInModes <: AbstractComponent end   # a `String` in `m_init`
x_init(::LabelInModes) = (q = 1.0,)
m_init(::LabelInModes) = (phase = :idle, label = "x")
y_types(::LabelInModes) = (a = Float64,)
y_state(::LabelInModes, (; x)) = (a = x.q,)
x_deriv(::LabelInModes, (; x)) = (q = 0.0,)

# `x_init` fields outside §7.1's closed vocabulary, one per arm. `UnitVec` is
# D-094's rejected shape: a normalizing inner constructor that would run on
# every view. The derivatives exist so the tier reads clean and the vocabulary
# check is the only finding.
struct UnitVec
    v::SVector{2,Float64}
    UnitVec(v) = new(v / norm(v))
end

struct ModeInState <: AbstractComponent end
x_init(::ModeInState) = (gear_count = 3, armed = true, ω = 0.0)
x_deriv(::ModeInState, (; x)) = (gear_count = 0, armed = false, ω = 0.0)

struct NarrowState <: AbstractComponent end
x_init(::NarrowState) = (q = 1.0f0, v = SVector{2,Int}(1, 2))
x_deriv(::NarrowState, (; x)) = (q = 0.0f0, v = SVector{2,Int}(0, 0))

struct ShapedState <: AbstractComponent end
x_init(::ShapedState) = (pose = (x = 0.0, v = 0.0), u = UnitVec(SVector(3.0, 4.0)), ω = 0.0)
x_deriv(::ShapedState, (; x)) = (pose = (x = 0.0, v = 0.0), u = x.u, ω = 0.0)

# --- bare contracts (§8.2, §9.3, §9.5, D-437) ----------------------------------
# The return laws and the bookkeeping against a contract declared as one type:
# the declared shape picks the law, so a `NamedTuple` against a bare port is one
# wrong type with no field, and a bare port two stages return, or none, is named
# by its component alone.
struct BareWrongPort <: AbstractComponent end
x_init(::BareWrongPort) = nothing
y_types(::BareWrongPort) = Float64
y_state(::BareWrongPort, _) = (y = 1.0,)

struct BareTwice <: AbstractComponent end
x_init(::BareTwice) = nothing
u_types(::BareTwice) = Float64
y_types(::BareTwice) = Float64
y_state(::BareTwice, _) = 1.0
y_direct(::BareTwice, (; u)) = u

struct BareUnproduced <: AbstractComponent end
x_init(::BareUnproduced) = 0.0
y_types(::BareUnproduced) = Float64
x_deriv(::BareUnproduced, _) = 0.0

# A stage 2 that reads no input: a loop through it is artificial, its one hop dead.
struct BareMute <: AbstractComponent end
x_init(::BareMute) = nothing
u_types(::BareMute) = Float64
y_types(::BareMute) = Float64
y_direct(::BareMute, _) = 1.0

function build_bare_contracts()
    @testset "a bare contract is one port keyed by its default face in every pair (§8.2, §9.1, D-437)" begin
        built = build(bare_ports_world(); activations = (Float64, ProbeDual, LinearizeDual))
        @test built isa Build
        structure = built.structure
        loop_row = only(level for level in structure.levels if level.path == "plant/loop")
        @test loop_row.wires == [("plant/loop/flow", :y) => ("plant/loop/scale", :u),
                                 ("plant/loop/scale", :y) => ("plant/loop/flow", :u),
                                 ("plant/loop/scale", :y) => ("plant/loop/echo", :u),
                                 ("plant/loop/flow", :y) => ("plant/loop", :x)]
        @test terminal_producer(structure, ("plant/summer", :u)) == ("", :u)
        @test terminal_producer(structure, ("plant/spin", :u)) == ("plant/loop/flow", :y)
        row(path) = built.outputs.components[index_of(structure, path)]
        @test row("plant/loop/flow").stage1 == [:y] && isempty(row("plant/loop/flow").stage2)
        @test isempty(row("plant/loop/scale").stage1) && row("plant/loop/scale").stage2 == [:y]
        # Stage 2 on stage 2 is the one dependence: `scale` runs before `echo`.
        order = [structure.components[ci].path for ci in built.outputs.order]
        @test findfirst(==("plant/loop/scale"), order) < findfirst(==("plant/loop/echo"), order)
        for T in (Float64, ProbeDual, LinearizeDual)
            act = activation(built, T)
            @test haskey(act.layout.addr, ("plant/loop/flow", :y))
            @test act.layout.addr[("plant", :total)] === act.layout.addr[("plant/summer", :y)]
            # The declared shape is kept, the keyed form read off it (D-437).
            spin = act.decls[index_of(structure, "plant/spin")]
            @test spin.outs === SVector{2,T} && is_bare(spin.outs) && is_bare(spin.ins)
            @test keyed_outs(spin) == (y = SVector{2,T},) && keyed_ins(spin) == (u = T,)
            @test keys(act.products[index_of(structure, "plant/loop/flow")]) == (:y,)
            @test act.layout.bare_outputs ⊇ Set(["plant/loop/flow", "plant/spin", "ramp"])
        end
        # The run: `ẋ = -2x` from 1, the summer counting `u` per tick.
        sim = Simulation(built; Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (u = 0.5,)))
        run!(sim; t_end = 1.0)
        @test signal(sim, "plant/loop/flow") ≈ exp(-2.0) rtol = 1e-8
        @test signal(sim, "plant/loop/flow", :y) === signal(sim, "plant/loop/flow")
        @test signal(sim, "plant/loop/echo") ≈ 4 * signal(sim, "plant/loop/flow") rtol = 1e-12
        @test signal(sim, "", :total) === signal(sim, "plant/summer")
        @test state(sim, "plant/summer") ≈ signal(sim, "plant/summer") + 0.5
    end
    @testset "a bare port's return is its value, held to its type alone (§9.3, §9.5, D-437)" begin
        d = only(diagnostics(failure(() -> build(BareWrongPort()))))
        @test d isa ConformanceFailure && d.reason === :field_type && d.shape === :ports &&
              d.field === :y && d.observed === @NamedTuple{y::Float64} && d.declared === Float64
        d = diagnostic(failure(() -> build(fed(BareTwice()))))
        @test d isa ProducedByTwoStages && d.path == "c" && d.ports == [:y]
        d = only(diagnostics(failure(() -> build(BareUnproduced()))))
        @test d isa DeclaredNotProduced && d.path == "" && d.ports == [:y] &&
              isempty(d.products) && d.state_fields == [:x]
    end
    @testset "the shape, never the key, picks the law: a named `y` is the author's (D-437, D-438)" begin
        # `Negator` declares `(y = Float64,)` and returns a `NamedTuple`; keyed
        # alike, the two shapes differ in the declared value alone.
        named, bare = build(fed(Negator())), build(BareRamp())
        @test keyed_outs(only(activation(named, Float64).decls)) ==
              keyed_outs(only(activation(bare, Float64).decls))
        @test !is_bare(only(activation(named, Float64).decls).outs)
        @test isempty(activation(named, Float64).layout.bare_outputs)
        @test activation(bare, Float64).layout.bare_outputs == Set([""])
    end
    @testset "a loop through bare ports is traced on the default faces (§13.8, D-437)" begin
        d = only(diagnostics(failure(() -> build(Group((; a = BareScale(), b = BareScale());
                                                       local_wires = ("a/y" => "b/u", "b/y" => "a/u"))))))
        @test d isa AlgebraicCycle && d.wires == ["a/y" => "b/u", "b/y" => "a/u"] &&
              d.classification === :real
        d = only(diagnostics(failure(() -> build(Group((; a = BareScale(), m = BareMute());
                                                       local_wires = ("a/y" => "m/u", "m/y" => "a/u"))))))
        @test d.classification === :artificial && d.dead == [("m", :u, :y)]
    end
end

function build_state_leaves()
    @testset "an x_init field is a Float64 or an SArray of them, flat (§7.1, §8.2, D-094)" begin
        # One throw for the whole model, every offending field named with the
        # arm that says where the value belongs; the `Float64` leaves pass.
        err = failure(() -> build(Group((; a = ModeInState(), b = NarrowState(),
                                          c = ShapedState()))))
        diags = diagnostics(err)
        @test all(d -> d isa IllegalStateLeaf, diags)
        @test Set((d.path, d.name, d.declared, d.reason) for d in diags) ==
              Set([("a", :gear_count, Int, :mode_value), ("a", :armed, Bool, :mode_value),
                   ("b", :q, Float32, :eltype), ("b", :v, SVector{2,Int}, :mode_value),
                   ("c", :pose, typeof((x = 0.0, v = 0.0)), :nested),
                   ("c", :u, UnitVec, :wrapper)])
    end
end

function build_store_values()
    @testset "a store field is isbits or a Symbol, checked field by field (§7.3, D-231)" begin
        # The `String` fields are refused, one throw for both stores; the `Symbol`
        # modes beside them pass.
        err = failure(() -> build(Group((; a = LabelInStore(), b = LabelInModes()))))
        diags = diagnostics(err)
        @test all(d -> d isa IllegalStoreField, diags)
        @test Set((d.path, d.store, d.name, d.declared) for d in diags) ==
              Set([("a", :s_init, :label, String), ("b", :m_init, :label, String)])
    end
end

function build_store_form()
    @testset "a bare store is one leaf, checked against its tier's vocabulary (§7.1, §7.3, §8.2)" begin
        # One lawful bare store per letter builds, and a bare value outside the
        # vocabulary is refused by the field checks on the field `x`, `s` or `m`.
        @test build(Group((; a = BareState(), b = BareDiscrete(), c = BareModes()))) isa Build
        err = failure(() -> build(Group((; a = BareVector(), b = BareLabel(),
                                          c = BareModeLabel()))))
        diags = diagnostics(err)
        @test Set(kinds(err)) == Set([IllegalStateLeaf, IllegalStoreField])
        @test Set((d.path, d.name, d.declared, d.reason)
                  for d in diags if d isa IllegalStateLeaf) ==
              Set([("a", :x, Vector{Float64}, :wrapper), ("c", :x, Int, :mode_value)])
        @test Set((d.path, d.store, d.name, d.declared)
                  for d in diags if d isa IllegalStoreField) ==
              Set([("b", :s_init, :s, String), ("c", :m_init, :m, String)])
    end
    @testset "a bare declaration's return is held to its own type (§9.5)" begin
        diags = diagnostics(failure(() -> build(Group((; a = BareNamedDeriv(), b = BareWrongUpdate())))))
        @test all(d -> d isa ConformanceFailure && d.reason === :field_type, diags)
        @test Set((d.path, d.what, d.shape, d.field, d.observed, d.declared) for d in diags) ==
              Set([("a", "x_deriv", :x_init, :x, @NamedTuple{q::Float64}, Float64),
                   ("b", "s_update", :s_init, :s, Float64, Int)])
        @test Set((d.path, d.what, d.shape, d.observed, d.declared) for d in diags) ==
              Set([("a", "x_deriv", :x_init, @NamedTuple{q::Float64}, Float64),
                   ("b", "s_update", :s_init, Float64, Int)])
        diags = diagnostics(failure(() -> build(single(BareWrongModes()))))
        @test Set((d.what, d.shape, d.field, d.observed, d.declared) for d in diags) ==
              Set([("handler `x`", :state, :x, @NamedTuple{q::Float64}, Float64),
                   ("handler `m`", :mode, :m, Int, Bool)])
    end
    @testset "`(;)` is no store spelling, refused before the stores are read (§8.2, §9.1)" begin
        # One throw for the model, each store named. `TupleModes`' `gear_count`
        # raises no `IllegalStateLeaf`: the form check refused the primitive.
        err = failure(() -> build(Group((; a = TupleState(), b = TupleDiscrete(),
                                          c = TupleModes()))))
        diags = diagnostics(err)
        @test Set(kinds(err)) == Set([EmptyStore])
        @test Set((d.path, d.store) for d in diags) ==
              Set([("a", :x_init), ("b", :s_init), ("c", :m_init)])
    end
end

function build_carrier_structure()
    @testset "a carrier leaving the door past the structure step holds the complete structure (§13.2, §13.9, D-434)" begin
        # A loop is found by the nominal evaluation, so the structure is complete.
        model = feedback_model(feedback_port = "power")
        err = failure(() -> build(model))
        @test err isa DiagnosticError{Vector{Diagnostic}}
        @test err.structure isa Structure
        @test paths(err.structure) == paths(build(feedback_model(feedback_port = "y")).structure)
        # A probe throw too, fail-fast.
        err = failure(() -> build(single(Thrower())))
        @test err isa DiagnosticError{UserCodeFraming} && err.structure isa Structure
        # A structure-step failure carries nothing: the step never completed.
        err = failure(() -> build(merged_failures()))
        @test err.structure === nothing
        # A throw from a requested activation runs past the step and carries it:
        # `TypedGain` passes the nominal probe and throws at the dual.
        @test build(fed(TypedGain(), "e")).structure isa Structure
        err = failure(() -> build(fed(TypedGain(), "e"); activations = (ProbeDual,)))
        @test err isa DiagnosticError && err.structure isa Structure
        # The rewrap keeps the warnings and the structure together.
        err = failure(() -> build(Group((s = SelectedNothing(Gain(2.0), Gain(3.0)), t = Thrower());
                                        input_wires = ("in" => "s/in",))))
        @test err isa DiagnosticError{UserCodeFraming}
        @test only(err.warnings) isa EmptyFaceSelection && err.structure isa Structure
        # The two-argument constructors still default the field.
        @test DiagnosticError(UnknownPort(entry = "e", endpoint = :source)).structure === nothing
        @test DiagnosticError(Diagnostic[], Diagnostic[]).structure === nothing
    end
end

function build_barrier()
    @testset "every structure-step pass that ran merges into one throw (§13.1, D-229)" begin
        # The wiring walk, the obligation check, tier classification, the event
        # declarations and the store form each read a result the others did not
        # spoil, so all five run and the model is refused once.
        err = failure(() -> build(merged_failures()))
        @test Set(kinds(err)) ==
              Set([UnknownPort, UnconnectedInput, StoreWithoutUpdate, EventHalfMissing,
                   EmptyStore])
    end
end

# --- the activation seam (§9.4, D-238, D-263) ----------------------------------------
# Shared fixture: the embed-accept and activation sections both build a
# `PinnedGetsDual`.

# A `Dual` arriving at a deliberately pinned leaf: the one honest cause, and the
# one that earns the didactic hint.
struct PinnedGetsDual <: AbstractComponent end
x_init(::PinnedGetsDual) = nothing
y_types(::PinnedGetsDual) = (frozen = Pinned{Float64},)
y_state(::PinnedGetsDual, (; t)) = (frozen = t,)

# The constant-branch idiom (D-238): a literal `Float64` returned into a
# walking port is a lawful arrival, embedded as a zero-partial.
struct ConstantBranch <: AbstractComponent end
x_init(::ConstantBranch) = nothing
u_types(::ConstantBranch) = (in = Float64,)
y_types(::ConstantBranch) = (out = Float64, vec = SVector{2,Float64})
y_direct(::ConstantBranch, (; u)) = (out = u.in > 0 ? u.in : 0.0, vec = SVector(0.0, 1.0))

function build_embed_accept()
    @testset "a mixed-leaf port embeds leaf by leaf (§4.1, §9.4, D-238)" begin
        # The enum leaf is pinned and passes through; the `Float64` beside it
        # lifts to the activation scalar as a zero-partial.
        gear_state_build = build(Group((; c = GearStateSource())))
        v = activation(gear_state_build, D8).products[
                index_of(gear_state_build.structure, "c")].gs
        @test v isa GearState{D8} && v.gear === down && ForwardDiff.value(v.h) == 1.0
    end

    @testset "embed-accept keeps the constant branch legal (D-238)" begin
        # Both ports return literal `Float64`s at a `Dual` activation — the scalar
        # through a branch not taken, the `SVector` wholesale.
        dual_model = Model(Group((; c = ConstantBranch()); input_wires = ("in" => "c/in",)),
                           D8; Δt_frame = 1//100)
        init!(dual_model, set(u = (in = 0.0,)))
        # What the table holds is the cell's type, the constant embedded into it.
        @test signal(dual_model, "c", :out) isa D8
        @test signal(dual_model, "c", :vec) isa SVector{2,D8}
        @test ForwardDiff.value(signal(dual_model, "c", :vec)[2]) == 1.0

        # The converse is not accepted: a `Dual` at a pinned leaf is an error, with
        # the hint that names the one honest cause. It fails at the `Dual`
        # activation's own lazy derivation, not at `build` (§9.4's lazy lurk).
        dual_build = build(single(PinnedGetsDual()))
        err = failure(() -> activation(dual_build, D8))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ConformanceFailure && d.shape === :ports && d.reason === :field_type
        @test d.declared === Float64 && d.observed === D8 && d.activation === D8
    end
end

# The activation seam (§9.1, §9.4): the nominal activation runs at build, any
# other is a cached activation derived from the nominal one, and a frozen
# component's products are carried across from the nominal activation rather
# than probed or synthesized.
struct NomSource <: AbstractComponent end
x_init(::NomSource) = nothing
y_types(::NomSource) = (val = Float64,)
y_state(::NomSource, (; t)) = (val = 3.0 + t,)

struct FrozenReader <: AbstractComponent end
s_init(::FrozenReader) = nothing
u_types(::FrozenReader) = (in = Float64,)
y_types(::FrozenReader) = (out = Float64,)
y_direct(::FrozenReader, (; u)) = (out = 2.0 * u.in,)

struct ClockStamp <: AbstractComponent end
s_init(::ClockStamp) = nothing
y_types(::ClockStamp) = (stamp = Float64,)
y_state(::ClockStamp, (; t)) = (stamp = t,)

# A discrete allocator recording the scalar it receives (§8.2, D-263).
const DISCRETE_SCRATCH_SCALAR = Ref{Any}(nothing)
struct DiscreteScratch <: AbstractComponent end
s_init(::DiscreteScratch) = nothing
y_types(::DiscreteScratch) = (y = Float64,)
ws_init(::DiscreteScratch, ::Type{T}) where {T} =
    (DISCRETE_SCRATCH_SCALAR[] = T; (tmp = Vector{T}(undef, 1),))
y_state(::DiscreteScratch, (; ws)) = (ws.tmp[1] = 1.0; (y = ws.tmp[1],))

function build_activations()
    @testset "a non-nominal activation is derived from the nominal one; frozen products carry (§9.4)" begin
        pair() = Group((; src = NomSource(), rd = FrozenReader());
                       local_wires = ("src/val" => "rd/in",))

        # The nominal activation runs at build and *is* the Float64 activation; a
        # non-nominal one materializes at first request and is cached on the Build.
        pair_build = build(pair())
        @test activation(pair_build, Float64) === pair_build.activations[Float64]
        @test activation(pair_build, D8) === activation(pair_build, D8)

        # The frozen reader's cells hold what the *nominal* probe computed from its
        # real upstream value — 2·(3.0 + 0.0) — not a value synthesized off its
        # declaration. Its cell pins while its producer's walks.
        dual_model = Model(pair_build, D8; Δt_frame = 1//100, Δt_base = 1//100)
        @test signal(dual_model, "src", :val) isa D8
        @test signal(dual_model, "rd", :out) === 6.0

        # A discrete stage is never probed at a non-nominal activation (§9.4's
        # executable set): `t` in a discrete bundle is lawful, because it is a
        # `Float64` whenever the stage actually runs — so this must not detonate
        # as a `Dual` arriving at a pinned declaration.
        stamp_model = Model(single(ClockStamp()), D8; Δt_frame = 1//100, Δt_base = 1//100)
        @test signal(stamp_model, "c", :stamp) === 0.0

        # The same world holds for scratch: a discrete allocator receives
        # `Float64` at every activation (§7.3, D-263).
        scratch_build = build(single(DiscreteScratch()))
        DISCRETE_SCRATCH_SCALAR[] = nothing
        activation(scratch_build, ProbeDual)
        @test DISCRETE_SCRATCH_SCALAR[] === Float64

        # The framework's canonical probe scalar (§9.4): concrete, so it can key
        # an activation, and one partial wide, because what CI pins is genericity
        # and not any particular Jacobian.
        @test isconcretetype(ProbeDual)
        @test ProbeDual <: ForwardDiff.Dual && ForwardDiff.npartials(ProbeDual) == 1
        @test haskey(build(pair(); activations = (Float64, ProbeDual)).activations, ProbeDual)

        # §9.4's opt-in exhaustive mode: the listed activations materialize at
        # build time, which is where CI catches a lurking pinned leaf. D-099's
        # CI pin is spelled with `ProbeDual`; `D8` stands in for a trim's or a
        # user's own activation elsewhere in the suite.
        err = failure(() -> build(single(PinnedGetsDual());
                                  activations = (Float64, ProbeDual)))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ConformanceFailure && d.declared === Float64 &&
              d.activation === ProbeDual
    end

    @testset "concurrent first requests share one activation (§9.4's torn-state guarantee)" begin
        # Several tasks race for the same non-nominal activation on a fresh
        # build: the cache is guarded, so every caller gets the one object the
        # first writer stored and the cache holds a single entry. Under one
        # thread the tasks serialize and the test pins the contract at no cost.
        pair_build = build(Group((; src = NomSource(), rd = FrozenReader());
                                 local_wires = ("src/val" => "rd/in",)))
        acts = fetch.([Threads.@spawn activation(pair_build, D8) for _ in 1:8])
        @test all(a -> a === first(acts), acts)
        @test first(acts) === activation(pair_build, D8)
        # Two entries: the nominal `Float64` one the build inserted, and the
        # single `D8` one the race produced.
        @test length(pair_build.activations) == 2
    end
end

# --- what a build compiles per type (§9.7, D-289) -----------------------------
# The declaration layer runs once per build, so it takes components, assemblies
# and the root unspecialized, and a new component type or a new root compiles
# none of it again. Each function below keeps a count of its specializations,
# and a function compiled per type gains one at each new type. Only a type
# compiled for the first time can show it, which is why the tests build types
# no other test builds, and the count is read just before and after one build.

# The functions of the layer the builds below run, each of which compiled again
# per type before the layer was unspecialized. `at_component` is among them
# because every closure created per component passes through it.
const DECLARATION_LAYER = (
    build, flatten_tree!, _walk!, StructureDraft, at_component,
    invoke_declaration, invoke_probed, declarations, classify, classify_tier,
    check_store_form, check_stores, check_state_leaves, _check_root_faces, _check_wire_shape,
    leaf_declarations, declarations_found, foreign_declarations,
    has_stage, _declares, _declares_workspace, declared_at, bundle_names,
    event_bundle_names, children, _children, _walked_children, _contract,
    resolve_terminal, resolve_source, _workspace, _check_handler,
    resolve_dest, _check_transparent, _container_fields, _elements, _element_keys,
    _is_container, terminal_producer, face_routes, membership, LevelEntry, Child)

# The layer's functions that take no scalar: the list less those that take one
# in an argument, a `::Type{T}` parameter (`declarations`, `declared_at`,
# `_workspace`) or a closure or vararg that carries it (`at_component`,
# `invoke_declaration`). Those compile once per activation scalar by design.
const SCALAR_FREE_LAYER = Tuple(fn for fn in DECLARATION_LAYER
                                if fn ∉ (declarations, declared_at, _workspace,
                                         at_component, invoke_declaration))

specialization_counts(fns = DECLARATION_LAYER) =
    [nameof(fn) => sum(count(Returns(true), Base.specializations(m))
                       for m in methods(fn))
     for fn in fns]

# `build` of a model whose type the caller cannot infer. A call the enclosing
# function could infer would compile `build` for the model's type when that
# function compiles, ahead of the first count.
build_opaque(model; kw...) = build(Base.inferencebarrier(model); kw...)

# An activation scalar no other test uses, so its activation compiles first here.
struct FreshTag end
const FreshDual = ForwardDiff.Dual{FreshTag,Float64,1}

function build_specializations()
    @testset "a new component type compiles none of the declaration layer (§9.7, D-289)" begin
        # The two types differ in their name alone. The first build compiles
        # what the layer compiles once. The second compiles the type's own
        # methods and the declaration fallbacks it reaches, none of them on the
        # list.
        build_opaque(FreshSawtoothA(1.0))
        counts = specialization_counts()
        build_opaque(FreshSawtoothB(1.0))
        @test specialization_counts() == counts
    end

    @testset "nor does a new root type (§9.7, D-289)" begin
        # A `Group`'s type spells its children, so two widths over one known type
        # are two root types. The output face takes each build through endpoint
        # resolution at the root.
        build_opaque(Group((; a = FreshSawtoothA(1.0), b = FreshSawtoothA(2.0));
                           output_wires = "a/q" => "q"))
        counts = specialization_counts()
        build_opaque(Group((; a = FreshSawtoothA(1.0), b = FreshSawtoothA(2.0),
                              c = FreshSawtoothA(3.0));
                           output_wires = "a/q" => "q"))
        @test specialization_counts() == counts
    end

    @testset "nor does a root that fans an input (§9.7, D-289)" begin
        # The fan resolves each endpoint against the root.
        build_opaque(Group((; a = SampledLoop(), b = SampledLoop());
                           input_wires = "ref" => ("a/ref", "b/ref")))
        counts = specialization_counts()
        build_opaque(Group((; a = SampledLoop(), b = SampledLoop(), c = SampledLoop());
                           input_wires = "ref" => ("a/ref", "b/ref", "c/ref")))
        @test specialization_counts() == counts
    end

    @testset "nor does a new activation scalar, for the functions that take none (§9.7, D-289, D-315)" begin
        # The second build repeats the first and activates at a scalar new to the
        # process. Its layout, root-input meet and probe resolve faces through
        # `terminal_producer` at that scalar, and the call compiles nothing again.
        build_opaque(Vehicle())
        counts = specialization_counts(SCALAR_FREE_LAYER)
        build_opaque(Vehicle(); activations = (Float64, FreshDual))
        @test specialization_counts(SCALAR_FREE_LAYER) == counts
    end
end

# --- every component at `ProbeDual` (§9.4, D-099) -----------------------------
# The CI policy: every component the suite defines gets a `Dual` activation. The
# sweep reads the types off the live module, never off the files, so a fixture
# a test file rebinds is swept as the suite sees it.

# The fixtures pinned on purpose, which `ProbeDual` must refuse (D-263).
const DUAL_PINNED = (:OffsetAtLiteral, :PinnedGetsDual, :PinnedState, :TypedGain)

# The fixtures whose nominal build throws past the diagnostic channel on
# purpose: an interrupt and an author's own `MethodError` pass through
# unwrapped (§13.2).
const NOMINAL_PASSTHROUGH = (:InterruptInside, :Misprobed)

# The refusal a pinned leaf earns at the probe scalar, or a non-generic leaf
# whose own math rejects the `Dual` (§9.4, D-263).
dual_refusal(d::ConformanceFailure) = d.activation === ProbeDual
dual_refusal(d::UserCodeFraming) = d.cause isa Union{TypeError,MethodError}
dual_refusal(::Diagnostic) = false

carried_diagnostics(err::DiagnosticError{Vector{Diagnostic}}) = diagnostics(err)
carried_diagnostics(err::DiagnosticError) = [diagnostic(err)]

function build_dual_sweep()
    @testset "every component gets a `Dual` activation in CI (§9.4, D-099)" begin
        suite = @__MODULE__
        component_types = DataType[]
        for name in sort(names(suite; all = true))
            isdefined(suite, name) || continue
            T = getfield(suite, name)
            T isa DataType && isconcretetype(T) && T <: AbstractComponent &&
                parentmodule(T) === suite && nameof(T) === name &&
                push!(component_types, T)
        end

        covered = Symbol[]         # zero-argument constructor, nominal build succeeds
        skipped = Symbol[]         # the constructor takes arguments
        refused = Symbol[]         # a diagnostic at nominal, tested elsewhere
        passed_through = Symbol[]  # a non-diagnostic throw at nominal
        dual_refusals = Pair{Symbol,Vector{Diagnostic}}[]  # name => what `ProbeDual` raised
        sweep_seconds = @elapsed Test.collect_test_logs() do
            for T in component_types
                name = nameof(T)
                comp = try
                    T()
                catch err
                    err isa MethodError || rethrow()
                    push!(skipped, name)
                    continue
                end
                try
                    build(comp)
                catch err
                    # a real interrupt stops the sweep; only the fixture's own passes
                    err isa InterruptException && name !== :InterruptInside && rethrow()
                    push!(err isa DiagnosticError ? refused : passed_through, name)
                    continue
                end
                push!(covered, name)
                try
                    build(comp; activations = (Float64, ProbeDual))
                catch err
                    err isa DiagnosticError || rethrow()
                    push!(dual_refusals, name => carried_diagnostics(err))
                end
            end
        end
        println("  Dual sweep: $(length(covered)) covered, $(length(skipped)) skipped, ",
                "$(length(refused)) refused at nominal, in ", round(sweep_seconds; digits = 1), " s")

        # The refusers are the pinned list exactly, each refused as a pin.
        @test Tuple(first.(dual_refusals)) == DUAL_PINNED
        @test all(diags -> !isempty(diags) && all(dual_refusal, diags), last.(dual_refusals))
        @test Tuple(passed_through) == NOMINAL_PASSTHROUGH
        # 90 covered on 2026-09-30, the 4 pinned fixtures among them; a floor, so
        # a new zero-argument fixture joins without an edit.
        @test length(covered) ≥ 90
        # 63 argument-taking fixtures on 2026-11-15: a new one is classified
        # here on purpose, by raising the count. A parametric fixture such as
        # `BareRoster{U}` is a `UnionAll` the sweep never sees, so it adds none.
        @test length(skipped) == 63
    end
end

# --- the build's warnings (§9.1, §13.2, D-250) --------------------------------
# The channel is exercised by a test-local warning kind and two assemblies whose
# declaration bodies raise it: a synthetic kind tests the channel without the
# producer's own selection logic, so what these tests prove stays theirs while
# `EmptyFaceSelection`'s own testset below covers the producer. The body is a
# boundary declaration because that is where the real producer sits, and the
# walk reads each boundary declaration once: one evaluation feeds both the
# face-name check and the face pass, so a warning raised inside one fires once
# per call (Appendix C).

struct SyntheticWarning <: Diagnostic
    note::String
end
severity(::SyntheticWarning) = :warning
message(d::SyntheticWarning) = d.note

# An assembly whose declaration body warns through the channel, and whose model
# is otherwise sound: the build completes and carries the warning.
struct WarningWires <: AbstractComponent
    c::Gain
end
local_wires(::WarningWires) = ()
input_wires(::WarningWires) = (_warn!(SyntheticWarning("synthetic")); ("in" => "c/e",))
output_wires(::WarningWires) = ("c/out" => "out",)

# The same warning under a model that cannot build: nothing feeds the gain's
# input, so the structure step throws and the warning travels with it.
struct WarningUnfed <: AbstractComponent
    c::Gain
end
local_wires(::WarningUnfed) = ()
# The empty tuple declares no input face, so the gain stays unfed.
input_wires(::WarningUnfed) = (_warn!(SyntheticWarning("unfed")); ())
output_wires(::WarningUnfed) = ("c/out" => "out",)

# The shapes that ask a child for its face lists (§13.3, Appendix C). A parent
# computing its whole boundary off `WarningWires` asks the primitives for the
# child's lists, and a grandparent asks again one level up; without the walk's
# memo each asker re-evaluates the child's `input_wires` and the warning
# fires once per level.
struct WarningPassthrough <: AbstractComponent
    w::WarningWires
end
local_wires(::WarningPassthrough) = ()
input_wires(a::WarningPassthrough) = input_passthrough(a, "w")
output_wires(a::WarningPassthrough) = output_passthrough(a, "w")

struct WarningGrandparent <: AbstractComponent
    p::WarningPassthrough
end
local_wires(::WarningGrandparent) = ()
input_wires(a::WarningGrandparent) = input_passthrough(a, "p")
output_wires(a::WarningGrandparent) = output_passthrough(a, "p")

# The did-you-mean path: the wire names a face the child does not have, so
# endpoint resolution asks the child for both face lists to build the candidate
# list. The step throws, and the warning still travels with it once.
struct WarningTypo <: AbstractComponent
    w::WarningWires
    g::Gain
end
local_wires(::WarningTypo) = ("w/nope" => "g/e",)
input_wires(::WarningTypo) = ("in" => "w/in",)
output_wires(::WarningTypo) = ("g/out" => "out",)

# §8.8's producer: `except` naming every input face of the child keeps nothing,
# so the helper warns, while the hand-written wire feeds the face the boundary no
# longer exposes and the build completes (D-251).
struct EmptySelection <: AbstractComponent
    g::Gain
    src::Gain
end
local_wires(::EmptySelection) = ("src/out" => "g/e",)
input_wires(a::EmptySelection) = (input_passthrough(a, "g"; except = ("e",))...,
                                    "in" => "src/e")
output_wires(::EmptySelection) = ("g/out" => "out",)

# The same shape with one anchored discrete child, so that the build warns and
# the deployment warns too: `warnings(sim)` is the concatenation of both lists
# (§9.2, D-250), and each artifact holds its own.
struct EmptySelectionRated <: AbstractComponent
    g::Gain
    src::Gain
    c::TickCounter
end
local_wires(::EmptySelectionRated) = ("src/out" => "g/e",)
input_wires(a::EmptySelectionRated) = (input_passthrough(a, "g"; except = ("e",))...,
                                         "in" => "src/e")
output_wires(::EmptySelectionRated) = ("g/out" => "out",)
sample_times(::EmptySelectionRated) = (; c = Absolute(1//50, 1//100))

# One passthrough level above it, which asks the child for its face lists: the
# walk's memo keeps the warning's count at one (§13.3, Appendix C).
struct EmptySelectionParent <: AbstractComponent
    kid::EmptySelection
end
local_wires(::EmptySelectionParent) = ()
input_wires(a::EmptySelectionParent) = input_passthrough(a, "kid")
output_wires(a::EmptySelectionParent) = output_passthrough(a, "kid")

function build_warnings()
    @testset "a warning raised inside a declaration body lands on the Build and is logged once at return (§9.1, D-250)" begin
        # A declaration body has no artifact in hand, so it appends through the
        # channel `build` binds. The completed build carries the record and the
        # entry point logs it once at return — logging is presentation, never a
        # home — and the binding is gone once `build` returns.
        leaf_build = @test_logs (:warn, r"^SyntheticWarning: synthetic") build(
            WarningWires(Gain(1.0)))
        @test only(warnings(leaf_build)) isa SyntheticWarning
        @test only(warnings(leaf_build)).note == "synthetic"
        @test BUILD_WARNINGS[] === nothing
        # One level down the count is still one: the parent's wiring names the
        # child's faces without evaluating the child's declaration bodies.
        wrapped_build = @test_logs (:warn, r"^SyntheticWarning: synthetic") build(
            Group((; w = WarningWires(Gain(1.0)));
                  input_wires = ("in" => "w/in",), output_wires = ("w/out" => "out",)))
        @test only(warnings(wrapped_build)) isa SyntheticWarning
        # A passthrough level asks the child for its face lists, and a second
        # level asks again: the count stays one because the walk records each
        # assembly's evaluated lists and the primitives read them (§13.3,
        # Appendix C).
        passthrough_build = @test_logs (:warn, r"^SyntheticWarning: synthetic") build(
            WarningPassthrough(WarningWires(Gain(1.0))))
        @test length(warnings(passthrough_build)) == 1
        @test only(warnings(passthrough_build)) isa SyntheticWarning
        grandparent_build = @test_logs (:warn, r"^SyntheticWarning: synthetic") build(
            WarningGrandparent(WarningPassthrough(WarningWires(Gain(1.0)))))
        @test length(warnings(grandparent_build)) == 1
        # The memo is the walk's, and the binding is gone once `build` returns.
        @test WALK_FACES[] === nothing
    end

    @testset "a step that throws carries its warnings beside the collection (§9.1, D-250)" begin
        # The artifact that would have carried the warning never returned, so
        # the throw renders it beside the collection. Nothing is logged: the log
        # line at return belongs to a build that completed. `failure` returns the
        # throw rather than propagating it, so `@test_logs` sees the whole call.
        err = @test_logs failure(() -> build(WarningUnfed(Gain(1.0))))
        @test kinds(err) == [UnconnectedInput]
        @test length(err.warnings) == 1
        # A warning joins no collection (Appendix C): the accessors never see it.
        @test only(diagnostics(err)) isa UnconnectedInput
        # The did-you-mean path asks the child for both face lists, after the
        # walk recorded them: the throw carries one warning, not one per asker.
        err = @test_logs failure(() -> build(WarningTypo(WarningWires(Gain(1.0)),
                                                         Gain(1.0))))
        @test UnknownPort in kinds(err)
        @test length(err.warnings) == 1
    end

    @testset "the empty selection lands on the Build (§8.8, D-251)" begin
        # The helper inside a declaration body has no artifact in hand, so the
        # warning reaches the `Build` through the channel and the entry point logs
        # it once at return. The model is sound, so the build completes.
        leaf_build = @test_logs (:warn, r"^EmptyFaceSelection") build(
            EmptySelection(Gain(2.0), Gain(3.0)))
        d = only(warnings(leaf_build))
        @test d isa EmptyFaceSelection
        @test d.who == "input_passthrough" && d.path == "g" && d.selector === :except
        @test d.names == ["e"] && d.candidates == ["e"]
        # One passthrough level above, the parent asks the child for its face
        # lists and the count stays one: the walk evaluated the body once.
        parent_build = @test_logs (:warn, r"^EmptyFaceSelection") build(
            EmptySelectionParent(EmptySelection(Gain(2.0), Gain(3.0))))
        @test length(warnings(parent_build)) == 1 &&
              only(warnings(parent_build)) isa EmptyFaceSelection
        # Nested, the path is the child's full path, not its name in the owner.
        @test only(warnings(parent_build)).path == "kid/g"
    end

    @testset "warnings(sim) concatenates its artifacts' lists (§9.2, D-250)" begin
        # The empty selection on the build, logged once at return, and the
        # deployment's own list, which no diagnostic fills (D-485): derivation
        # raises nothing, though the offset drives the grid twice as fine as the
        # one discrete child's own period.
        sim = @test_logs (:warn, r"^EmptyFaceSelection") Simulation(
            EmptySelectionRated(Gain(2.0), Gain(3.0), TickCounter()); Δt_frame = 1//500)
        @test only(warnings(sim.model.deployment.build)) isa EmptyFaceSelection
        @test warnings(sim.model.deployment) == Diagnostic[]
        @test [typeof(w) for w in warnings(sim)] == [EmptyFaceSelection]
    end

    @testset "outside a build the helper logs directly (D-250)" begin
        # Unbound channel, no artifact to append to, and a log line is the honest
        # fallback.
        @test_logs (:warn, r"^SyntheticWarning") _warn!(SyntheticWarning("x"))
    end

    @testset "the helper refuses an error-severity kind (D-250)" begin
        # An error-severity kind is collected or thrown, never warned.
        @test_throws InternalInvariant _warn!(UnconnectedInput(path = "a", face = :v,
                                                               declared = Float64))
    end
end

function test_build()
    build_probe_refusals()
    build_user_code_framing()
    build_schedule()
    build_algebraic_cycles()
    build_port_classes()
    build_root_input_type()
    build_wire_clauses()
    build_port_type_refusals()
    build_stop_roster()
    build_layout_aliases()
    build_label_ports()
    build_tier()
    build_store_values()
    build_store_form()
    build_bare_contracts()
    build_state_leaves()
    build_barrier()
    build_carrier_structure()
    build_embed_accept()
    build_activations()
    build_specializations()
    build_dual_sweep()
    build_warnings()
end
