# --- the condition algebra and `init!` (§14.1–§14.6; increment 18) ---------------
# The inert lazy tree, its resolution against a build, root-input totality, and
# the service that puts all three together. The fixtures live at top level for
# `code_rules.md`'s local-scope reason.

# Every store a condition can address, and two root inputs in declaration order:
# a continuous `x` (the plant's `q`), a discrete `s` (the integrator's `acc`), a
# mode set (the trigger's), and the `u`, `e` root inputs whose ordering is what
# `UninitializedInputs` has to report.
tri() = Group((; plant = Plant(), ctl = DiscreteAccumulator(3.0), trig = Trigger(0.5));
              local_wires = ("plant/y" => "trig/sig",),
              input_wires = ("u" => "plant/u", "e" => "ctl/e"))

# A named assembly one level down, its input face fed from the root's: the
# per-level `at` addressing D-207's total face graph makes resolvable.
nested() = Group((; loop = SampledLoop()); input_wires = ("in" => "loop/ref",),
                 output_wires = ("loop/y" => "y",))

# A workspace declarer, for the "never workspace" half of §14.1's rule.
scratchy() = Group((; sm = Smoother(0.5));
                   input_wires = ("a" => "sm/a", "b" => "sm/b"))

# An offset pair, one stage shape each, both at `Relative(2, 1)` so neither is
# due at boundary zero: `hold` samples the root input through `y_feedthrough`,
# `off` publishes its own `s` through `y_state` and accumulates in
# `s_update`. What D-205 rules on is exactly what these two read at `t₀`.
offset_pair() = Group((; hold = ZOH(), off = DiscreteAccumulator(1.0));
                      local_wires = ("hold/out" => "off/e",),
                      input_wires = ("in" => "hold/in",),
                      output_wires = ("hold/out" => "held", "off/u" => "acc"),
                      sample_times = (; hold = Relative(2, 1),
                                 off = Relative(2, 1)))

function conditions_algebra()
    @testset "composition is inert and lazy: no path arithmetic, no lookup (§14.2)" begin
        # A deep tree over a path that resolves against nothing. Constructing it
        # performs no lookup, concatenates no string and checks no field.
        composition = combine(at("nowhere", set(x = (q = 1.0,))),
                              at("children", combine(at("plant", set(x = (q = 2.0,))),
                                                     set(s = (acc = 3.0,)))))
        @test composition isa Combined
        @test composition.nodes[1] isa Scoped && composition.nodes[1].prefix == "nowhere"
        @test composition.nodes[1].node isa Fragment
        @test composition.nodes[2].node isa Combined         # `at` stores, never applies
        @test composition.nodes[2].node.nodes[1].prefix ==
              "plant"                              # unconcatenated with "children"
        # Every node is isbits but for the prefix strings (§14.2), and a prefix
        # is a reference to the author's literal, so rebuilding the tree per
        # trim iteration allocates nothing.
        @test isbits(set(x = (q = 1.0,), u = (u = 2.0,)))
        @test isbits(combine(set(), set()))
        @test (@ballocated tri_tree(SVector(9.0, 8.0), 7.0, :armed, 6.0, 5.5)) == 0
        @test (@ballocated ledger_tree(3.0, 4.0)) == 0
        # It fails at resolution, where the build is finally in hand.
        @test failure(() -> resolve_condition(composition, build(tri()))) isa
              DiagnosticError
    end

    @testset "a condition method extends the framework's generic (§14.2, Appendix B)" begin
        # The suite extends the framework's `condition`, not a module-local one:
        # that is what lets an owner's pull reach a child across a package seam.
        @test condition === Redstone.condition
        @test parentmodule(condition) === Redstone
        # A leaf's method and an owner's both land on the one generic.
        @test hasmethod(condition, Tuple{Pendulum})
        @test hasmethod(condition, Tuple{Vehicle})
        # No fallback: a component shipping none fails at the pull by name.
        @test failure(() -> condition(Voiceless(); θ = 1.0)) isa MethodError
        @test condition(Pendulum(); θ = 0.5) isa Fragment
    end

    @testset "a `combine` collision names both origins and the layering combinator (§14.2)" begin
        b = build(tri())
        err = failure(() -> resolve_condition(combine(at("plant", condition(Plant(); y = 1.0)),
                                          at("plant",
                                             set(x = (q = SVector(2.0, 0.0),)))), b))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa DuplicateConditionLeaf
        @test d.path == "plant" && d.store === :x && d.field === :q      # the leaf, by coordinates
        @test d.origins == ["combine[1] → at(\"plant\") → set(x).q",
                            "combine[2] → at(\"plant\") → set(x).q"]
    end

    @testset "`override` layers: the patch wins, untouched leaves pass through (§14.6)" begin
        tri_build = build(tri())
        base = combine(at("plant", set(x = (q = SVector(1.0, 2.0),))),
                       set(u = (u = 1.0, e = 2.0)))
        input(p, f) = only(v for (face, (_, v)) in zip(p.faces, p.inputs) if face === f)

        plan = resolve_condition(override(base, set(u = (u = 9.0,))), tri_build)
        @test input(plan, :u) === 9.0                  # the patch wins on the shared leaf
        @test input(plan, :e) === 2.0                  # untouched leaves pass through
        @test only(v for (_, v) in plan.xs) === SVector(1.0, 2.0)
        @test length(plan.inputs) == 2                  # the overridden leaf is replaced, not doubled

        # Layering is variadic, and the last layer wins.
        plan = resolve_condition(override(base, set(u = (u = 9.0,)),
                                       set(u = (u = 7.0,))), tri_build)
        @test input(plan, :u) === 7.0

        # The origin records both layers: the patch's own chain, and the base's
        # beside it — surfaced here through a violation on the overridden leaf.
        err = failure(() -> resolve_condition(override(set(u = (u = 1.0,)),
                                           set(u = (u = "high",))), tri_build))
        @test only(diagnostics(err)).origin ==
              "override[patch 1] → set(u).u (overrode override[base] → set(u).u)"

        # A collision *within* one layer is still an error (§14.6).
        err = failure(() -> resolve_condition(
                  override(combine(set(u = (u = 1.0,)),
                                   set(u = (u = 2.0,))),
                           set(u = (u = 3.0,))), tri_build))
        @test any(d -> d isa DuplicateConditionLeaf, diagnostics(err))

        # §14.6's central use case: a full-coverage baseline authored at the root,
        # under a patch a component's own `condition` method ships against its own
        # face. Two spellings of one root input are one leaf, so they layer.
        plan = resolve_condition(override(set(u = (u = 1.0, e = 2.0)),
                              at("plant", set(u = (u = 9.0,)))), tri_build)
        @test input(plan, :u) === 9.0 && input(plan, :e) === 2.0
        @test length(plan.inputs) == 2

        # The same two spellings under `combine` still collide — and with layering
        # no longer reaching this branch, its directive is advice that works.
        err = failure(() -> resolve_condition(combine(set(u = (u = 1.0,)),
                                          at("plant",
                                             set(u = (u = 9.0,)))), tri_build))
        d = only(diagnostics(err))
        @test d isa DuplicateConditionLeaf && d.face === :u   # the resolved root input is the leaf
    end

    @testset "blending a node with a bare NamedTuple is a directive error method (§14.2)" begin
        # Raised at composition time, before any resolution pass runs or any
        # origin exists — which is why it carries its own kind. No build in hand.
        for case in (() -> combine(set(), (q = 1.0,)),     # node × NamedTuple
                     () -> combine((q = 1.0,), set()),        # and the other order
                     () -> combine(set(), set(), (q = 1.0,)),   # at any arity
                     () -> at("plant", (q = 1.0,)),
                     () -> override(set(), (q = 1.0,)),
                     () -> set(u = nothing))                  # and a `u` payload of `nothing`
            err = failure(case)
            @test err isa DiagnosticError && diagnostic(err) isa ConditionNodeMisuse
        end
        d = carried(@test_throws DiagnosticError{ConditionNodeMisuse} combine(set(), (q = 1.0,)))
        @test d.observed === NamedTuple{(:q,),Tuple{Float64}} && d.in_hand == [:Fragment]
        d = carried(@test_throws DiagnosticError{ConditionNodeMisuse} set(u = nothing))
        @test d.reason === :set_payload && d.payload === :u && d.observed === Nothing
        # `nothing` as a store payload would set nothing, and is refused at the call.
        d = carried(@test_throws DiagnosticError{ConditionNodeMisuse} set(m = nothing))
        @test d.reason === :set_payload && d.payload === :m && d.observed === Nothing
        # A store payload may be bare, its shape checked against a build (§14.3).
        @test set(x = 3.0) isa Fragment && set(s = 1, m = :idle) isa Fragment
        # And the service entry point itself: a bare NamedTuple where a condition
        # belongs gets the directive, never a `MethodError`.
        @test_throws DiagnosticError{ConditionNodeMisuse} init!(Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10), (u = 1.0, e = 2.0))
    end

    @testset "an empty `at` prefix is refused at composition, at the root and below (§14.2, D-278)" begin
        d = carried(@test_throws DiagnosticError{ConditionNodeMisuse} at("", set()))
        @test d.reason === :empty_prefix
        d = carried(@test_throws DiagnosticError{ConditionNodeMisuse} at("inner", at("", set(x = (q = 1.0,)))))
        @test d.reason === :empty_prefix
    end

    @testset "resolution collects every violation into one throw (§14.3, §13.1)" begin
        tri_build = build(tri())
        bad = combine(at("nope", set(x = (q = 1.0,))),         # unknown segment
                      at("plant", set(x = (nope = 1.0,))),     # undeclared field
                      at("ctl", set(s = (acc = "high",))),     # unconvertible
                      at("trig", set(u = (sig = 1.0,))),       # never a root input
                      set(u = (u = 1.0,)),
                      at("plant", set(u = (u = 2.0,))))        # one root input, twice
        err = failure(() -> resolve_condition(bad, tri_build))
        @test err isa DiagnosticError
        @test length(diagnostics(err)) == 5                     # the full list, one throw
        # The path itself is the walk's refusal, one case over (§13.3), with
        # the sibling list in hand; the entry's own kind keeps what lies beyond it.
        path_resolution = only(d for d in diagnostics(err) if d isa PathResolution)
        @test path_resolution.reason === :unknown_child &&
              path_resolution.segment == "nope" &&
              path_resolution.candidates == ["plant", "ctl", "trig"]
        condition_resolutions = [d for d in diagnostics(err) if d isa ConditionResolution]
        @test Set(d.reason for d in condition_resolutions) ==
              Set([:undeclared_field, :unconvertible, :internally_wired])
        u = only(d for d in condition_resolutions if d.reason === :undeclared_field)
        @test u.path == "plant" && u.store === :x && u.field === :nope && u.candidates == [:q]
        duplicate = only(d for d in diagnostics(err) if d isa DuplicateConditionLeaf)
        @test duplicate.face === :u

        # An assembly path owns no state, and saying so beats "no such path".
        err = failure(() -> resolve_condition(at("loop", set(x = (q = 1.0,))), build(Vehicle())))
        @test only(diagnostics(err)).reason === :assembly_path

        # A tier's own state letter: `s` on a continuous component is not a typo
        # the resolver should guess at.
        d = only(diagnostics(failure(() -> resolve_condition(at("plant", set(s = (q = 1.0,))), tri_build))))
        @test d.reason === :no_store && d.store === :s && d.tier === :continuous
    end

    @testset "a condition names state, modes and root inputs — never outputs, never workspace (§14.1)" begin
        d = only(diagnostics(failure(() -> resolve_condition(at("plant", set(x = (y = 1.0,))),
                                                 build(tri())))))
        @test d.reason === :undeclared_field && d.field === :y && d.role === :output_port
        d = only(diagnostics(failure(() -> resolve_condition(at("sm", set(s = (tmp = 1.0,))),
                                                 build(scratchy())))))
        @test d.reason === :undeclared_field && d.field === :tmp && d.role === :workspace
    end

    @testset "input faces resolve through the export chain to a root input (§14.2)" begin
        tri_build = build(tri())
        # The authoring level names a face of its own contract; resolution walks
        # the chain and lands on the root input the obligation ends at.
        p = resolve_condition(combine(at("plant", set(u = (u = 1.0,))),
                            set(u = (e = 2.0,))), tri_build)
        @test Set(p.faces) == Set([:u, :e])
        # An internally wired input reaches no root input: writing it would be
        # meaningless, the first sweep overwriting it. Unexported stays unpokeable.
        @test only(diagnostics(failure(() -> resolve_condition(at("trig",
                           set(u = (sig = 1.0,))), tri_build)))).reason ===
              :internally_wired
        @test only(diagnostics(failure(() -> resolve_condition(at("plant",
                           set(u = (nope = 1.0,))), tri_build)))).reason ===
              :no_input_face
        # A prefix naming no level of this build never reaches the face lookup: the
        # `at` is walked at its authoring level first, so the refusal is the walk's
        # and carries the sibling list the face-typo arm above has no use for (§13.3).
        d = only(diagnostics(failure(() -> resolve_condition(at("nope",
                           set(u = (dead = 1.0,))), tri_build))))
        @test d isa PathResolution && d.reason === :unknown_child && d.segment == "nope"
        @test only(diagnostics(failure(() -> resolve_condition(set(u = (nope = 1.0,)),
                                                   tri_build)))).reason === :unexported_face
    end

    @testset "an `at` prefix stopping at an assembly resolves its faces (§14.2, D-207)" begin
        nested_build = build(nested())
        # The face graph is total, so a prefix may stop at *any* child's faces: the
        # sub-assembly's own `ref` is looked up at that level and followed to the
        # root input the chain ends at. The plan is the one the root spelling
        # produces, entry for entry — two spellings of one root input.
        nested_plan = resolve_condition(at("loop", set(u = (ref = 1.0,))),
                                        nested_build)
        direct_plan = resolve_condition(set(u = (in = 1.0,)), nested_build)
        @test nested_plan.inputs == direct_plan.inputs &&
              nested_plan.faces == direct_plan.faces == [:in]

        # A component-fed face is still unpokeable, at an assembly prefix as at a
        # primitive's: `Vehicle` feeds the loop's `ref` from its own `trim`.
        @test only(diagnostics(failure(() -> resolve_condition(at("loop", set(u = (ref = 1.0,))),
                           build(Vehicle()))))).reason === :internally_wired

        # A face the level does not declare, with the level's face list in hand.
        d = only(diagnostics(failure(() -> resolve_condition(at("loop",
                           set(u = (nope = 1.0,))), nested_build))))
        @test d.reason === :no_input_face && d.field === :nope && d.candidates == [:ref]

        # State at an assembly prefix stays refused: assemblies own no state, and
        # only the `u` payload gained a level to resolve at.
        d = only(diagnostics(failure(() -> resolve_condition(at("loop",
                           set(x = (q = 1.0,))), nested_build))))
        @test d.reason === :assembly_path && d.path == "loop"
    end

    @testset "root-input totality is checked pre-write, and a rejection changes nothing (§14.6, D-068)" begin
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (u = 1.0, e = 2.0)))
        snapshot, q = latest(sim), state(sim, "plant").q
        acc, initial_lifecycle = state(sim, "ctl").acc, lifecycle(sim)

        d = carried(@test_throws DiagnosticError{UninitializedInputs} init!(sim, combine(at("plant",
                                                set(x = (q = SVector(5.0, 5.0),))),
                                             set(u = (u = 3.0,)))))
        @test d.op === :init!
        @test d.faces == [:e]                                     # only the uncovered face
        # All-or-nothing: the plan's x write and its root-input write both stayed home.
        @test state(sim, "plant").q === q
        @test state(sim, "ctl").acc === acc
        @test signal(sim, "", :u) === 1.0
        @test lifecycle(sim) === initial_lifecycle && latest(sim) === snapshot

        # Every uncovered face, in declaration order (§14.6).
        fresh = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{UninitializedInputs} init!(fresh))
        @test d.faces == [:u, :e]
        @test lifecycle(fresh) === :built
    end

    @testset "`init!(sim)` is legal exactly where the build has no root inputs (§14.6)" begin
        free = Simulation(single(Sawtooth(1.0)); Δt_frame = 1//10)
        init!(free)                                    # nothing to cover: total by construction
        @test lifecycle(free) === :initialized
        @test isempty(free.model.deployment.build.structure.root_inputs)
    end

    @testset "a sparse overlay lands on the declared defaults (§14.1, §14.3)" begin
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, combine(at("ctl", set(s = (acc = 4.0,))),
                           at("trig", set(m = (count = 7,))),
                           set(u = (u = 1.0, e = 0.0))))
        # Authored fields land; the fields no fragment named hold their declared
        # defaults, the overlay being `merge(defaults, overlay)` and nothing more.
        @test signal(sim, "ctl", :u) === 4.0              # `s`, published before `s_update`
        @test state(sim, "plant").q === SVector(0.0, 0.0)
        @test modes(sim, "trig") === (state = :armed, count = 7)
        @test signal(sim, "", :u) === 1.0
    end

    @testset "fresh run: `init!` restarts from the declared defaults, not the trajectory (D-063)" begin
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (u = 4.0, e = 1.0)))
        run!(sim; t_end = 2.0)
        @test lifecycle(sim) === :stopped
        @test state(sim, "plant").q !== SVector(0.0, 0.0)
        @test state(sim, "ctl").acc != 0.0
        @test modes(sim, "trig").state === :fired        # the run moved every store

        # The overlay base is always the declared defaults, never the last
        # trajectory's final state: bitwise the `*_init` values again.
        init!(sim, set(u = (u = 0.0, e = 0.0)))
        @test state(sim, "plant").q === SVector(0.0, 0.0)
        @test signal(sim, "ctl", :u) === 0.0
        @test modes(sim, "trig") === (state = :armed, count = 0)
    end

    @testset "boundary zero publishes every output stage, due or not (§14.5, D-205)" begin
        # Neither component is due at boundary zero — first tick at Φ₀·Δt_base — and
        # both publish there all the same, evaluated from the authored world: the
        # ZOH from the condition's root-input value, the integrator from its authored `s`.
        # The probe's synthesized 0.0 reaches no published cell.
        total = combine(at("off", set(s = (acc = 7.0,))),
                        set(u = (in = 3.0,)))
        sim = Simulation(offset_pair(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, total)
        @test signal(sim, "", :held) === 3.0             # u(t₀), not the probe's 0.0
        @test signal(sim, "", :acc) === 7.0              # the authored `s`, published
        @test signal(latest(sim), "", :held) === 3.0     # and the t₀ snapshot carries both
        @test signal(latest(sim), "", :acc) === 7.0

        # `s_update` stays gated by Φ₀ (§6.3): the evaluation above is establishment, not a
        # scheduled sample, so the authored `s` survives boundary zero untouched and
        # the first sample `off` *consumes* is its own tick's, at Φ₀·Δt_base.
        @test state(sim, "off").acc === 7.0
        step!(sim)                                     # base tick 1 = Φ₀·Δt_base: the first tick
        @test state(sim, "off").acc ≈ 7.0 + 0.02 * 3.0    # one period, one sample

        # Cold and warm are the same world: the authored condition determines the
        # `t₀` table outright, so a restart after a run reproduces it exactly.
        run!(sim; t_end = 0.5)
        @test state(sim, "off").acc > 7.0     # the run moved the store
        init!(sim, total)
        @test signal(sim, "", :held) === 3.0 && signal(sim, "", :acc) === 7.0
        @test state(sim, "off").acc === 7.0
    end

    @testset "an authored state fires its guard at t₀ (§14.5, §10.6)" begin
        # A condition landing a predicate in holding territory — authored, not
        # staged: boundary zero establishes every prior as not-holding, so the
        # event fires visibly at t₀ rather than one step later.
        model = tri()
        sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, combine(at("plant", condition(model.children.plant; y = 1.0)),
                           set(u = (u = 0.0, e = 0.0))))
        @test modes(sim, "trig") === (state = :fired, count = 1)
        @test signal(sim, "trig", :on) === true
        @test latest(sim).t == 0.0 && sim.run.frame == 0
    end

    @testset "the condition-method idiom composes by pull across two levels (§14.2)" begin
        vehicle = Vehicle(; k = 2.0)
        sim = Simulation(vehicle; Δt_frame = 1//50, Δt_base = 1//50)
        init!(sim, condition(vehicle; ref = 1.0, y = 0.3, v = -0.2, cmd = 2.0))
        # Deep paths are compiled derivatives of the nesting `at` recorded: the
        # owner wrote "loop", the loop wrote "plant", and nothing wrote "loop/plant".
        @test state(sim, "loop/plant").q === SVector(0.3, -0.2)
        @test signal(sim, "loop", :cmd) === 2.0
        @test signal(sim, "", :ref) === 1.0

        # And the baseline-plus-tweak spelling the same function supports (§14.6).
        init!(sim, override(condition(vehicle; ref = 1.0), set(u = (ref = 5.0,))))
        @test signal(sim, "", :ref) === 5.0
        @test state(sim, "loop/plant").q === SVector(0.0, 0.0)   # the baseline's own defaults
    end
end

# --- the service walk (§13.3, §14.2, D-414) --------------------------------------
# Every `at` prefix is resolved at the level its enclosing `at`s compiled, along
# the structure's children: a deep path resolves wherever the structure has it,
# whatever the declared field types along it. The holders live in
# `test_assembly.jl`, which is included first.

function conditions_service_walk()
    @testset "a deep `at` path resolves wherever the structure has it (§13.3, §14.2, D-414)" begin
        q = SVector(0.3, 0.1)
        deep = at("inner/plant", set(x = (q = q,)))

        # Held in a concretely declared field: the walk admits the two-segment
        # path, and the value lands at the leaf it addressed.
        concrete_build = build(ConcreteHold(SampledLoop()))
        @test resolve_condition(deep, concrete_build) isa ConditionPlan
        concrete_sim = Simulation(ConcreteHold(SampledLoop()); Δt_frame = 1//50, Δt_base = 1//50)
        init!(concrete_sim, combine(deep, set(u = (ref = 1.0,))))
        @test state(concrete_sim, "inner/plant").q == q

        # The identical instance held through a type parameter: the declaration
        # promises substitutability below `inner`, and the path resolves all the
        # same, since no check refuses traversal past a generically held child.
        generic_build = build(GenericHold(SampledLoop()))
        @test resolve_condition(deep, generic_build) isa ConditionPlan
        generic_sim = Simulation(GenericHold(SampledLoop()); Δt_frame = 1//50, Δt_base = 1//50)
        init!(generic_sim, combine(deep, set(u = (ref = 1.0,))))
        @test state(generic_sim, "inner/plant").q === state(concrete_sim, "inner/plant").q

        # §14.2's pull-composition idiom spells the same write as a nest: `inner`
        # resolves *to* a child, then `plant` from that child's own level.
        nest = at("inner", at("plant", set(x = (q = q,))))
        @test resolve_condition(nest, generic_build) isa ConditionPlan
        nested_sim = Simulation(GenericHold(SampledLoop()); Δt_frame = 1//50, Δt_base = 1//50)
        init!(nested_sim, combine(nest, set(u = (ref = 1.0,))))
        @test state(nested_sim, "inner/plant").q === state(generic_sim, "inner/plant").q

        # One refusal per node, not per leaf: the offender is the path, and the
        # subtree under it is dropped before any leaf reaches the duplicate check.
        twice = at("inner/plnt", combine(set(x = (q = q,)),
                                         set(x = (q = SVector(1.0, 2.0),))))
        @test length(diagnostics(failure(() -> resolve_condition(twice, generic_build)))) ==
              1

        # An unknown segment mid-path is the walk's other refusal, attributed to
        # the level that owns the siblings rather than to the authoring root.
        d = only(diagnostics(failure(() -> resolve_condition(at("inner/plnt",
                           set(x = (q = q,))), concrete_build))))
        @test d isa PathResolution && d.reason === :unknown_child && d.segment == "plnt"
        @test d.owner == "`inner`" && d.candidates == ["plant", "ctl", "sum"]

        # A `Group` holds its children through one type parameter, so every
        # child of one is generically held, and a two-segment path from a `Group`
        # root resolves as the nested spelling does.
        nested_build = build(nested())
        @test resolve_condition(at("loop/plant", set(x = (q = q,))), nested_build) isa ConditionPlan
        @test resolve_condition(at("loop", at("plant", set(x = (q = q,)))),
                                nested_build) isa ConditionPlan

        # The refusal's entry is the origin down to the `at`, so a path
        # authored under a combinator says where in the tree it was written.
        d = only(diagnostics(failure(() -> resolve_condition(
                    combine(at("x", set(x = (q = 1.0,))),
                            at("ctl", set(s = (acc = 1.0,)))), build(tri())))))
        @test d isa PathResolution && d.entry == "combine[1] → at(\"x\")"
        @test d.reason === :unknown_child && d.candidates == ["plant", "ctl", "trig"]

        # The walk stops at a primitive, whatever that primitive's struct holds: a
        # component-typed field of a leaf is inert parameter data to the
        # composition — the flatten pass never descends into it, so nothing below
        # it has a path — and the refusal is an unknown child with no list to
        # offer, not a level of the build (§8.5, §13.3).
        opaque_build = build(OpaqueHold(OpaqueLeaf(Gain(2.0))))
        @test paths(opaque_build.structure) == ["c"]
        d = only(diagnostics(failure(() -> resolve_condition(at("c/hidden",
                           set(x = (z = 1.0,))), opaque_build))))
        @test d isa PathResolution && d.reason === :unknown_child
        @test d.segment == "hidden" && d.owner == "`c`" && d.candidates == String[]
    end
end

# --- the specialized `apply!` (§14.3, §14.4, D-066) ------------------------------
# The other way over the same checks: a plan compiled from a tree's shape,
# applied to every later tree of that shape. The fixtures stay at top level for
# `code_rules.md`'s local-scope reason.

# A discrete component with two `s` fields. The composite store merge needs one
# store whose fields two layers can author separately, and no coverage component
# declares one — a single-field store lets `override` hide the property behind
# its own last-wins.
struct Ledger <: AbstractComponent end

s_init(::Ledger) = (a = 0.0, b = 0.0)
y_types(::Ledger) = (total = Float64,)

y_state(::Ledger, (; s)) = (total = s.a + s.b,)
s_update(::Ledger, (; s)) = (a = s.a, b = s.b)

# One shape over `tri()`'s four homes, its values the parameters: the `at`
# literals sit at one source location, which is what makes the `===` prefix
# sweep a pointer compare rather than a string compare (§14.4).
tri_tree(q, acc, trig_state, u, e) =
    combine(at("plant", set(x = (q = q,))),
            at("ctl", set(s = (acc = acc,))),
            at("trig", set(m = (state = trig_state,))),
            set(u = (u = u, e = e)))

# The composite a service compiles from: a baseline authoring one field of the
# store and the per-iteration layer authoring the other (§14.3's fork).
ledger_tree(a, b) = override(at("led", set(s = (a = a,))),
                             at("led", set(s = (b = b,))))

# Everything an `apply!` can land in, for the comparisons below.
landed(sim) = (copy(sim.model.exec.xbuf),
               [s === nothing ? nothing : s[] for s in sim.model.exec.sstores],
               [m === nothing ? nothing : m[] for m in sim.model.exec.mstores],
               [signal(sim, "", f) for f in sim.model.deployment.build.structure.root_inputs])

function conditions_specialized_apply()
    @testset "a shape-compiled plan lands what the dynamic walk lands (§14.4, D-066)" begin
        specialized = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        dynamic = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        # Compiled from one tree, applied to a second of the same shape with other
        # values everywhere: the plan holds lenses, not the values it was shown.
        plan = compile_plan(tri_tree(SVector(1.0, 2.0), 3.0, :fired, 4.0, 5.0), specialized.model.deployment.build)
        later = tri_tree(SVector(9.0, 8.0), 7.0, :armed, 6.0, 5.5)

        apply!(specialized.model.exec, plan, later)
        apply!(dynamic.model.exec, resolve_condition(later, dynamic.model.deployment.build))
        @test landed(specialized) == landed(dynamic)

        # And what it landed is the second tree's values, in all four homes.
        @test specialized.model.exec.xbuf == [9.0, 8.0]
        @test state(specialized, "ctl") === (acc = 7.0,)
        @test modes(specialized, "trig") === (state = :armed, count = 0)
        @test signal(specialized, "", :u) === 6.0 && signal(specialized, "", :e) === 5.5

        # The tree type is the plan's own type parameter, and the positions the
        # flattening recorded are the step tuples down to the authored values.
        @test plan isa SpecializedPlan{Float64,typeof(later)}   # activation, then shape
        @test only(plan.xs).authored isa Authored{(:nodes, (1,), :node, :x, :q),SVector{2,Float64}}
    end

    @testset "the specialized `apply!` writes without allocating (§14.4, §9.8)" begin
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        plan = compile_plan(tri_tree(SVector(1.0, 2.0), 3.0, :fired, 4.0, 5.0), sim.model.deployment.build)
        tree = tri_tree(SVector(9.0, 8.0), 7.0, :armed, 6.0, 5.5)
        # The whole path: the prefix sweep, the flat-buffer write, both stores as
        # whole values, and the two root-input scatters. The tree is handed in
        # already built; its construction is measured on its own above.
        @test (@ballocated apply!($(sim.model.exec), $plan, $tree)) == 0
    end

    @testset "the specialized `apply!` stays allocation-free past 32 writes (§14.4, §9.8)" begin
        # 64 `at` nodes over 64 components: 64 `x` writes and 64 prefixes to sweep.
        sim = Simulation(sawtooth_bank(); Δt_frame = 1//10)
        bank_tree(v) = combine((at("s$i", set(x = (q = v + i,))) for i in 1:64)...)
        plan = compile_plan(bank_tree(0.0), sim.model.deployment.build)
        tree = bank_tree(0.25)
        @test length(plan.xs) == 64 && length(plan.prefixes) == 64
        apply!(sim.model.exec, plan, tree)
        @test sim.model.exec.xbuf == [0.25 + i for i in 1:64]
        @test (@ballocated apply!($(sim.model.exec), $plan, $tree)) == 0

        # One store of 64 fields: one write, its overlay 64 authored values.
        wide_sim = Simulation(Group((; w = WideStore())); Δt_frame = 1//10, Δt_base = 1//10)
        authored = NamedTuple{ntuple(i -> Symbol(:f, i), 64)}(ntuple(i -> 0.5i, 64))
        wide_tree = at("w", set(s = authored))
        wide_plan = compile_plan(wide_tree, wide_sim.model.deployment.build)
        @test length(wide_plan.stores) == 1
        apply!(wide_sim.model.exec, wide_plan, wide_tree)
        @test state(wide_sim, "w") === authored
        @test (@ballocated apply!($(wide_sim.model.exec), $wide_plan, $wide_tree)) == 0
    end

    @testset "the store merge is the composite's, not one layer's (§14.3)" begin
        sim = Simulation(Group((; led = Ledger())); Δt_frame = 1//10, Δt_base = 1//10)
        # The plan is compiled from the whole composite tree a service builds, so
        # the two layers' fields meet in one `merge(defaults, overlay)`. A plan over
        # the patch alone would write `(a = 0.0, b = 4.0)` — the baseline's `a`
        # replaced by the declared default, which is the trap the composite avoids.
        plan = compile_plan(ledger_tree(1.0, 2.0), sim.model.deployment.build)
        apply!(sim.model.exec, plan, ledger_tree(3.0, 4.0))
        @test state(sim, "led") === (a = 3.0, b = 4.0)
        @test (@ballocated apply!($(sim.model.exec), $plan, $(ledger_tree(3.0, 4.0)))) == 0
    end

    @testset "shape drift is a structured error, and nothing is written (§14.4, §9.5)" begin
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        plan = compile_plan(tri_tree(SVector(1.0, 2.0), 3.0, :fired, 4.0, 5.0), sim.model.deployment.build)
        before = landed(sim)

        # A tree of another type never reaches a write: the shape is proven by
        # dispatch, and the fallback method names both types.
        d = carried(@test_throws DiagnosticError{ConditionShapeDrift} apply!(sim.model.exec, plan, at("plant", set(x = (q = SVector(1.0, 2.0),)))))
        @test d.reason === :tree_type
        @test d.compiled === typeof(tri_tree(SVector(1.0, 2.0), 3.0, :fired, 4.0, 5.0))
        @test d.observed <: Scoped                        # the observed tree's own type
        @test landed(sim) == before

        # The prefixes are runtime fields the type cannot carry, so the `===` sweep
        # closes the remainder — and it runs before any write.
        drifted = combine(at("plant", set(x = (q = SVector(9.0, 8.0),))),
                          at("plant", set(s = (acc = 7.0,))),   # was "ctl"
                          at("trig", set(m = (state = :armed,))),
                          set(u = (u = 6.0, e = 5.5)))
        d = carried(@test_throws DiagnosticError{ConditionShapeDrift} apply!(sim.model.exec, plan, drifted))
        @test d.reason === :prefix
        @test d.position == (:nodes, (2,), :prefix)           # the position, as a tree-step tuple
        @test d.compiled == "ctl" && d.observed == "plant"
        @test landed(sim) == before
    end

    @testset "the prefix sweep compares content, so a computed prefix passes (§14.4)" begin
        # `===` on `String` is *content* equality, not pointer identity — `egal` is
        # specialized for it — so a prefix built afresh on every call passes the
        # sweep whenever it still spells the same path. That is the property a
        # service rebuilding its tree per evaluation actually needs, and it is both
        # stronger and truer than "equal literals are one object".
        sim = Simulation(tri(); Δt_frame = 1//10, Δt_base = 1//10)
        plan = compile_plan(tri_tree(SVector(1.0, 2.0), 3.0, :fired, 4.0, 5.0), sim.model.deployment.build)

        prefix_words = split("plant ctl trig")       # the prefixes as data, not literals
        fresh(i) = String(prefix_words[i])           # a new `String` object per call
        @test pointer(fresh(1)) != pointer(fresh(1))
        @test fresh(1) === "plant"                  # and `===` still says yes: content, not pointer

        computed = combine(at(fresh(1), set(x = (q = SVector(9.0, 8.0),))),
                           at(fresh(2), set(s = (acc = 7.0,))),
                           at(fresh(3), set(m = (state = :armed,))),
                           set(u = (u = 6.0, e = 5.5)))
        apply!(sim.model.exec, plan, computed)             # other objects, same paths: the sweep passes
        @test sim.model.exec.xbuf == [9.0, 8.0]
        @test state(sim, "ctl") === (acc = 7.0,)
        @test signal(sim, "", :u) === 6.0
    end

    @testset "the converters are baked per leaf, at the activation (§14.3)" begin
        dual_model = Model(tri(), D8; Δt_frame = 1//10, Δt_base = 1//10)
        build = dual_model.deployment.build

        # A plain `Float64` leaf against a seeded activation: the zero-partial
        # embedding, which is semantically exact for a value held at the operating
        # point and in no other case.
        held = at("plant", set(x = (q = SVector(1.0, 2.0),)))
        apply!(dual_model.exec, compile_plan(held, build, D8), held)
        @test dual_model.exec.xbuf == D8[1.0, 2.0]
        @test all(iszero, ForwardDiff.partials(dual_model.exec.xbuf[1]))

        # A leaf already at the activation's scalar — decision-descended — takes the
        # type's own methods, partials flowing through untouched.
        seed = ForwardDiff.Dual{Nothing}(2.5, ntuple(i -> i == 1 ? 1.0 : 0.0, 8)...)
        seeded = at("plant", set(x = (q = SVector(seed, zero(seed)),)))
        apply!(dual_model.exec, compile_plan(seeded, build, D8), seeded)
        @test ForwardDiff.value(dual_model.exec.xbuf[1]) === 2.5
        @test ForwardDiff.partials(dual_model.exec.xbuf[1])[1] === 1.0

        # And the one case no converter covers: a discrete `s` is frozen at a
        # non-nominal activation (§9.4), so a decision variable authored into it is
        # refused at resolution, with the clause that says why.
        err = failure(() -> compile_plan(at("ctl", set(s = (acc = seed,))), build, D8))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ConditionResolution && d.reason === :unconvertible
        @test d.path == "ctl" && d.store === :s && d.field === :acc && d.declared === Float64
        @test d.activation === D8      # the clause naming the seeded activation's own refusal
        # The nominal activation's own refusals are unchanged: no clause where the
        # value is simply the wrong kind of thing.
        d = only(diagnostics(failure(() -> compile_plan(at("ctl", set(s = (acc = :nope,))), build))))
        @test d.reason === :unconvertible && d.activation === nothing
    end

    @testset "a container root input takes a condition leaf by leaf, at a seeded activation too (§9.3, §14.3)" begin
        # Each `Float64` leaf embeds at the activation's scalar; the enum leaf is
        # pinned and lands as written.
        knob = set(u = (in = (z = 1.5 + 0.5im, gear = down),))
        dual_model = Model(knob_lag(), D8; Δt_frame = 1//10)
        apply!(dual_model.exec, compile_plan(knob, dual_model.deployment.build, D8), knob)
        @test read_knob(dual_model) === (knob = (z = Complex(D8(1.5), D8(0.5)), gear = down), re = D8(1.5))
        model = Model(knob_lag(); Δt_frame = 1//10)
        init!(model, knob)
        @test read_knob(model) === (knob = (z = 1.5 + 0.5im, gear = down), re = 1.5)
    end
end

function conditions_bare_stores()
    @testset "a bare store takes a bare payload whole, at either way of applying it (§14.1, §14.3, §14.4)" begin
        model = Model(bare_world(); Δt_frame = 1//10, Δt_base = 1//10)
        roots = set(u = (u = 0.0, p = 0.0))
        tree = combine(roots, at("acc", set(x = 2.5)), at("tick", set(s = 7)),
                       at("latch", set(x = SVector(0.5, 2.0), m = true)))
        init!(model, tree)
        @test state(model, "acc") === 2.5
        @test state(model, "tick") === 8                  # `t₀`'s boundary ticks once
        @test state(model, "latch") === SVector(0.5, 2.0) && modes(model, "latch") === true
        # A payload that converts is converted, as a named leaf's is.
        init!(model, combine(roots, at("acc", set(x = 1)), at("tick", set(s = Int8(3)))))
        @test state(model, "acc") === 1.0 && state(model, "tick") === 4
        @test modes(model, "latch") === false             # `init!` starts from the defaults
        # The specialized apply writes the same stores through its lenses, a bare
        # mode store replaced whole, with no allocation.
        plan = compile_plan(tree, model.deployment.build)
        apply!(model.exec, plan, tree)
        @test state(model, "acc") === 2.5 && state(model, "tick") === 7
        @test modes(model, "latch") === true
        @test @allocated(apply!(model.exec, plan, tree)) == 0
    end

    @testset "a bare payload names the bare store's letter, and a named one names it too (§14.3, D-438)" begin
        model = Model(bare_world(); Δt_frame = 1//10, Δt_base = 1//10)
        roots = set(u = (u = 0.0, p = 0.0))
        init!(model, combine(roots, at("acc", set(x = (x = 3.5,))), at("tick", set(s = (s = 2,))),
                             at("latch", set(m = (m = true,)))))
        @test state(model, "acc") === 3.5 && state(model, "tick") === 3 && modes(model, "latch") === true
        # The two spellings of one leaf are one leaf, written twice.
        d = only(diagnostics(failure(() -> resolve_condition(
            combine(at("acc", set(x = 1.0)), at("acc", set(x = (x = 2.0,)))), model.deployment.build))))
        @test d isa DuplicateConditionLeaf && d.path == "acc" && d.store === :x && d.field === :x
        @test d.origins == ["combine[1] → at(\"acc\") → set(x)", "combine[2] → at(\"acc\") → set(x).x"]
    end

    @testset "a bare payload against a named store, or a named one against a bare store, is refused (§14.3, D-438)" begin
        world_build = build(bare_world())
        err = failure(() -> resolve_condition(
            combine(at("plant", set(x = SVector(1.0, 0.0))), at("acc", set(x = (q = 1.0,))),
                    at("latch", set(m = (latched = true,)))), world_build))
        diags = diagnostics(err)
        @test Set((d.reason, d.path, d.store, d.field, d.candidates) for d in diags) ==
              Set([(:store_shape, "plant", :x, nothing, [:q]),
                   (:undeclared_field, "acc", :x, :q, [:x]),
                   (:undeclared_field, "latch", :m, :latched, [:m])])
        # The origin spells a bare payload without a field.
        @test only(d.origin for d in diags if d.path == "plant") ==
              "combine[1] → at(\"plant\") → set(x)"
        # A bare payload for a store the component lacks is the store's refusal.
        d = only(diagnostics(failure(() -> resolve_condition(at("neg", set(x = 1.0)), world_build))))
        @test d.reason === :no_store && d.field === nothing
        # And one that does not convert is the converter's, on the letter.
        d = only(diagnostics(failure(() -> resolve_condition(at("acc", set(x = "a")), world_build))))
        @test d.reason === :unconvertible && d.field === :x && d.declared === Float64
    end

    @testset "a bare `u` payload names a bare input's face `u` (§14.2, D-437)" begin
        world_build = build(bare_ports_world())
        model = Model(world_build; Δt_frame = 1//100, Δt_base = 1//100)
        init!(model, at("plant/summer", set(u = 0.75)))
        @test signal(model, "", :u) === 0.75
        init!(model, at("plant/summer", set(u = (u = 0.25,))))
        @test signal(model, "", :u) === 0.25
        # At the root primitive the bare payload is the root input `u` itself.
        root = Model(BareScale(); Δt_frame = 1//10)
        init!(root, set(u = 1.5))
        @test signal(root, "", :u) === 1.5 && signal(root, "") === -3.0
        # A bare payload at a named level or an assembly is the shape's refusal;
        # a named one at a bare input is the ordinary missing face.
        diags = diagnostics(failure(() -> resolve_condition(
            combine(at("plant", set(u = 1.0)), set(u = 2.0), at("plant/summer", set(u = (zz = 1.0,)))),
            world_build)))
        @test Set((d.reason, d.path, d.field, d.candidates) for d in diags) ==
              Set([(:port_shape, "plant", nothing, [:u]), (:port_shape, "", nothing, [:u]),
                   (:no_input_face, "plant/summer", :zz, [:u])])
        # The role tells the assembly from the named primitive.
        @test Set((d.path, d.role) for d in diags if d.reason === :port_shape) ==
              Set([("plant", :assembly_face), ("", :assembly_face)])
        d = only(diagnostics(failure(() -> resolve_condition(at("neg", set(u = 1.0)), build(bare_world())))))
        @test (d.reason, d.path, d.candidates, d.origin) == (:port_shape, "neg", [:u], "at(\"neg\") → set(u)")
        @test d.role === nothing
        # `nothing` alone sets nothing, for `u` as for the stores.
        @test diagnostic(failure(() -> set(u = nothing))) isa ConditionNodeMisuse
        @test diagnostic(failure(() -> set(u = nothing))).payload === :u
        @test set(u = 1.0) isa Redstone.ConditionNode
    end
end

function test_conditions()
    conditions_algebra()
    conditions_service_walk()
    conditions_specialized_apply()
    conditions_bare_stores()
end
