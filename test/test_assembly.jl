using InteractiveUtils: methodswith    # the `Group` dispatch check below

# Shared fixture: the container-children, name-transparency and §13.3-primitives
# sections all build a `TupleRoster`.

struct TupleRoster{U <: Tuple} <: AbstractComponent
    units::U
end
local_wires(::TupleRoster)  = ("units/1/out" => "units/2/e",)
input_wires(::TupleRoster)  = ("in" => "units/1/e",)
output_wires(::TupleRoster) = ("units/2/out" => "y",)

# --- class (§8.5) -------------------------------------------------------------
# Class is read off *which* well-known declarations a type defines:
# `local_wires` the assembly marker, any leaf declaration a primitive's.

struct Inert <: AbstractComponent end            # neither family: no class to read at all

struct HoldsComponents <: AbstractComponent      # components, but no class to read
    inner::Gain
end

struct TypoWithInert <: AbstractComponent        # §13.1's worked example, behind a classless child
    g::Gain
    s::Sum
    z::Inert
end
local_wires(::TypoWithInert)  = ("g/ot" => "s/a",)
input_wires(::TypoWithInert)  = ("e" => "g/e", "b" => "s/b")

struct BothFamilies <: AbstractComponent         # assembly marker beside a contract
    inner::Gain
end
local_wires(::BothFamilies) = ()
x_init(::BothFamilies) = nothing
y_types(::BothFamilies) = (a = Float64,)
y_state(::BothFamilies, (; t)) = (a = 1.0,)

struct EmptyStoreOnly <: AbstractComponent end     # an empty store and nothing else
x_init(::EmptyStoreOnly) = nothing

function assembly_class()
    @testset "class is read off the declaration shape (§8.5)" begin
        @test classify("c", Gain(1.0)) === PRIMITIVE
        @test classify("c", feedback_model()) === ASSEMBLY
        @test classify("c", Vehicle()) === ASSEMBLY

        # An empty store alone is a leaf declaration, so it makes a primitive
        # (§8.5, D-263): the fallback and a declared `(;)` are one value, and
        # method existence is what tells them apart.
        @test Declared(EmptyStoreOnly()).names == [:x_init]
        @test classify("c", EmptyStoreOnly()) === PRIMITIVE

        # A component that declares nothing and defines no stage cannot be
        # intentional (D-164) — and now says so as a missing class, naming both
        # families rather than failing later and elsewhere.
        d = carried(@test_throws DiagnosticError{ClassUnreadable} classify("c", Inert()))
        @test d.path == "c" && !d.holds_components && d.type == "Inert"
        @test d.assembly_family == [:local_wires]   # both family lists, in hand
        @test :y_types in d.leaf_family && :x_projection in d.leaf_family
        @test isempty(d.found)                            # and it declares none of them

        # Sharpened when the type holds components: the likely omission, named.
        d = carried(@test_throws DiagnosticError{ClassUnreadable} classify("c", HoldsComponents(Gain(1.0))))
        @test d.holds_components

        # Both families on one type: an assembly owns no state and no contract of
        # its own, so this is a build error too.
        d = carried(@test_throws DiagnosticError{ClassMixed} classify("c", BothFamilies(Gain(1.0))))
        @test d.path == "c" && :y_types in d.declarations

        # D-229: a structural failure is fail-fast; nothing downstream of it can run.
        @test_throws DiagnosticError{ClassUnreadable} build(TypoWithInert(Gain(1.0), Sum(),
                                                                         Inert()))

        # Any component may be the root (D-208): a primitive one flattens to the
        # single leaf at the root path, its `u_types` keys the root inputs.
        leaf_build = build(Plant())
        @test paths(leaf_build.structure) == [""]
        @test leaf_build.structure.root_inputs == [:u]
    end

    @testset "a primitive root is the whole model (§8.2, §9.1, D-208)" begin
        # The bare leaf, deployed and driven: the same second-order plant the
        # feedback model wraps, now with `u` a root input rather than a wired port.
        # Under a step `u` held from `t₀`, ẋ = A x + B u integrates exactly.
        ω, ζ, u = 2.0, 0.1, 0.7
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        exact(t) = exp(A * t) * (A \ (B * u)) - A \ (B * u)

        sim = Simulation(Plant(; ω, ζ); Δt_frame = 1//1000)
        init!(sim, set(u = (u = u,)))
        @test signal(sim, "", :u) === u              # the root input's own cell
        run!(sim; t_end = 2.0)

        @test state(sim, "").q ≈ exact(2.0) rtol = 1e-8
        @test signal(sim, "", :y) ≈ exact(2.0)[1] rtol = 1e-8
        @test signal(sim, "", :power) ≈ u * exact(2.0)[2] rtol = 1e-8

        # Totality reaches it like any other root input, and the condition's own
        # vocabulary composes at the root with no `at` prefix in sight.
        @test_throws DiagnosticError{UninitializedInputs} init!(sim)
        sim2 = Simulation(Plant(; ω, ζ); Δt_frame = 1//1000)
        init!(sim2, combine(condition(Plant(); y = 1.0), set(u = (u = 0.0,))))
        @test state(sim2, "").q === SVector(1.0, 0.0)
    end

    @testset "the forgotten import throws before the class is read (§8.1, D-246)" begin
        # The whole inventory shadowed: without the check this read as
        # `ClassUnreadable`, whose message — "declares neither family" — is false
        # from the author's chair. The kind names the module, the foreign names in
        # family order and, through the message, the import line that fixes them.
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(ForgottenImport.Inventory.Leaf()))
        @test d.path == ""
        @test d.names == [:x_init, :y_types, :y_state, :x_deriv]
        @test d.parent_module == string(ForgottenImport.Inventory)

        # One bare definition on an otherwise sound leaf: the modeling diagnostic
        # this used to raise, `StoreWithoutUpdate`, is not what throws.
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(single(ForgottenImport.Update.Leaf())))
        @test d.path == "c" && d.names == [:x_deriv]
        @test d.parent_module == string(ForgottenImport.Update)

        # The optional declarations are the reason the check runs on every
        # component: a shadowed `state_events` has no absence to notice, and built
        # today with its events silently dropped.
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(single(ForgottenImport.Events.Leaf())))
        @test d.path == "c" && d.names == [:state_events]
        # A shadowed `stop_reason` would read the empty reason (§13.5, D-316).
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(single(ForgottenImport.Reason.Leaf())))
        @test d.path == "c" && d.names == [:stop_reason]

        # The same on the assembly side, and at the root path: the throw names the
        # first component the walk reaches, ahead of the child below it.
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(ForgottenImport.Rates.Assembly(ForgottenImport.Rates.Leaf())))
        @test d.path == "" && d.names == [:sample_times]
        @test d.parent_module == string(ForgottenImport.Rates)

        # A parent whose boundary is computed over the shadowed child (§8.8):
        # `input_passthrough` classifies the child, so the child's own check
        # must come first, at the child's path, or `ClassUnreadable` throws at
        # `""` with the false message.
        d = carried(@test_throws DiagnosticError{DeclarationShadowed} build(PassthroughOverForgotten(ForgottenImport.Inventory.Leaf())))
        @test d.path == "kid" && d.parent_module == string(ForgottenImport.Inventory)
    end
end

# --- container children (§8.5) ------------------------------------------------

struct MixedContainer <: AbstractComponent
    kids::NamedTuple
end
local_wires(::MixedContainer) = ()

struct EmptyRoster <: AbstractComponent          # parametric code needs no special case
    roster::NamedTuple
    src::ModedSource
end
local_wires(::EmptyRoster) = ()

function assembly_container_children()
    @testset "container children are path-named `field/key` and `field/1` (§8.5)" begin
        # A container's elements are children *of the parent*, in declaration order.
        # `Group` names them bare, its `children` being transparent (D-211); the
        # naming rule itself is the undeclared containers' below.
        sim = Simulation(Group((; c1 = TickCounter(), c2 = TickCounter()));
                         Δt_frame = 1//10, Δt_base = 1//10)
        @test paths(sim.model.deployment.build.structure) == ["c1", "c2"]
        @test state(sim, "c2") === (n = 0,)

        # An empty container contributes zero children, and is not an error.
        b = build(EmptyRoster((;), ModedSource()))
        @test paths(b.structure) == ["src"]

        # A container mixing components with anything else is one, by name.
        err = failure(() -> build(single(MixedContainer((a = Gain(1.0), b = 2.0)))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ContainerMixed && d.field === :kids && "Float64" in d.types
        @test d.keys == [:b]                              # the offending element, by name

        # The `Tuple` form: the same rule with index segments, `"field/1"…"field/N"`
        # (§8.5), addressable by the parent's declarations like any child name.
        tuple_sim = Simulation(TupleRoster((Gain(2.0), Gain(3.0))); Δt_frame = 1//10)
        @test paths(tuple_sim.model.deployment.build.structure) == ["units/1", "units/2"]
        init!(tuple_sim, set(u = (in = 1.0,)))
        @test signal(tuple_sim, "units/2", :out) === 6.0
        @test signal(tuple_sim, "", :y) === signal(tuple_sim, "units/2", :out)

        # The mixing rule is form-blind.
        err = failure(() -> build(TupleRoster((Gain(1.0), 2.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ContainerMixed && d.field === :units && "Float64" in d.types
        @test d.keys == [2]                               # the `Tuple` form: an index

        # A container of containers has no direct component element, so it
        # would read as inert data and its components would vanish; §8.5
        # refuses it instead, naming the elements that bear components.
        err = failure(() -> build(TupleRoster(((Gain(1.0), Gain(2.0)), (Gain(3.0),)))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ContainerNested && d.field === :units
        @test d.keys == [1, 2] && d.types == ["Tuple{Gain, Gain}", "Tuple{Gain}"]   # unqualified, with the shape (§13.2)
        # The NamedTuple form, at any depth, and beside inert data: the bearing
        # element alone is named.
        err = failure(() -> build(single(MixedContainer((a = (g = (Gain(1.0),),), b = 2.0)))))
        d = only(diagnostics(err))
        @test d isa ContainerNested && d.field === :kids && d.keys == [:a]
    end
end

# --- name-transparent containers (§8.5, D-211) --------------------------------
# One container field per type may be declared name-transparent, and its
# elements then go by bare key everywhere a child name appears. `Group` is the
# everyday case, exercised throughout these files; below is the rule itself, on
# named types, beside `TupleRoster` — the undeclared container it leaves alone.

struct TransparentRoster{U <: NamedTuple} <: AbstractComponent
    units::U
end
local_wires(::TransparentRoster)     = ("a/out" => "b/e",)
input_wires(::TransparentRoster)     = ("in" => "a/e",)
output_wires(::TransparentRoster)    = ("b/out" => "y",)
transparent_container(::TransparentRoster) = :units

struct Colliding <: AbstractComponent            # a bare key against a sibling field
    kids::NamedTuple
    c1::TickCounter
end
local_wires(::Colliding) = ()
transparent_container(::Colliding) = :kids

struct Pathological <: AbstractComponent         # ...and against another container's element
    kids::NamedTuple
    units::Tuple
end
local_wires(::Pathological) = ()
transparent_container(::Pathological) = :kids

struct SelfNamed <: AbstractComponent            # a bare key equal to its own field's name
    kids::NamedTuple
end
local_wires(::SelfNamed) = ()
transparent_container(::SelfNamed) = :kids

struct Shadowed{K <: NamedTuple, U <: Tuple} <: AbstractComponent
    kids::K                                      # ...and equal to a sibling *container's*
    units::U                                     # — whose own children it would hide
    trim::Gain
end
transparent_container(::Shadowed) = :kids
local_wires(::Shadowed)  = ("trim/out" => "units/e",)
input_wires(::Shadowed)  = ("in" => "trim/e",)
output_wires(::Shadowed) = ("units/out" => "y",)

struct OpaqueDeclared <: AbstractComponent       # the declaration names a component field
    c::TickCounter
end
local_wires(::OpaqueDeclared) = ()
transparent_container(::OpaqueDeclared) = :c

struct AbsentDeclared <: AbstractComponent       # ...and here, no field of the type at all
    kids::NamedTuple
end
local_wires(::AbsentDeclared) = ()
transparent_container(::AbsentDeclared) = :nope

struct TwoDeclared{K <: NamedTuple} <: AbstractComponent    # ...and here, two container fields at once
    kids::K
    spares::K
end
local_wires(::TwoDeclared) = ()
transparent_container(::TwoDeclared) = (:kids, :spares)

function assembly_transparent_containers()
    @testset "a name-transparent container contributes bare keys (§8.5, D-211)" begin
        # Naming is the only thing the declaration changes: the same two children in
        # the same declaration order, addressed without the field segment — wiring
        # endpoints, the flat list and the read path alike.
        sim = Simulation(TransparentRoster((a = Gain(2.0), b = Gain(3.0))); Δt_frame = 1//10)
        @test paths(sim.model.deployment.build.structure) == ["a", "b"]
        init!(sim, set(u = (in = 1.0,)))
        @test signal(sim, "b", :out) === 6.0
        @test signal(sim, "", :y) === signal(sim, "b", :out)

        # The undeclared container keeps its key segment: `TupleRoster` above wires
        # and reads the same topology as `"units/1"`, and the default is `nothing`.
        @test paths(build(TupleRoster((Gain(2.0), Gain(3.0)))).structure) == ["units/1", "units/2"]
        @test transparent_container(TupleRoster((Gain(1.0),))) === nothing
        @test transparent_container(Group((;))) === :children

        # Two children may not share a name, whatever produced them. The check is
        # general — bare keys only make the case reachable — and it names both
        # parties: here a bare key against a sibling field. A bare key cannot
        # spell another container's composite name, which holds `/`, since a key
        # is an identifier: it is refused as a name, and nothing collides.
        err = failure(() -> build(Colliding((c1 = TickCounter(),), TickCounter())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ChildNameCollision && d.reason === :two_children && d.name == "c1"
        @test d.declarations == ["name-transparent container field `kids`, element `c1`",
                                 "field `c1`"]
        err = failure(() -> build(Pathological((var"units/1" = TickCounter(),),
                                               (TickCounter(),))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa IllegalName && d.site === :child && d.name == "units/1" && d.declaration === :kids

        # The family's other two arms, both reachable only by a bare key and neither
        # of them a duplicate *child* name, so the check above can see neither. An
        # element keyed with its own field's name is indistinguishable from
        # `sample_times`' field-name sugar (§8.7)...
        err = failure(() -> build(SelfNamed((kids = TickCounter(),))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ChildNameCollision && d.reason === :sample_times_sugar && d.name == "kids"
        @test d.field === :kids &&
              d.declarations == ["name-transparent container field `kids`, element `kids`"]

        # ...and one equal to a sibling container field's name shadows the
        # `"field/key"` grammar that reaches *its* children: no child bears the bare
        # name, so nothing collides, yet `"units/1/e"` would resolve to the bare
        # child and the one-level rejection would blame the wrong party (§6.1).
        err = failure(() -> build(Shadowed((units = Gain(2.0),), (Gain(3.0),), Gain(3.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa ChildNameCollision && d.reason === :sibling_field && d.name == "units"
        @test d.declarations == ["name-transparent container field `kids`, element `units`"]

        # The exemption, on the same type one instantiation away: an *empty* sibling
        # container reaches no children, so there is no grammar to shadow and the
        # bare key stands. It has to be that way round — an empty `Tuple` is an empty
        # container and empty inert data at once, so reserving its name would refuse
        # over inert data, a false positive where no shadow exists. Legality is
        # per-instantiation, as every wiring judgment already is.
        sim = Simulation(Shadowed((units = Gain(2.0),), (), Gain(3.0)); Δt_frame = 1//10)
        @test paths(sim.model.deployment.build.structure) == ["units", "trim"]     # the bare child, and nothing under it
        init!(sim, set(u = (in = 1.0,)))
        @test signal(sim, "units", :out) === 6.0             # reads resolve `units` bare
        @test signal(sim, "", :y) === 6.0                    # and so does wiring resolution

        # And the declaration must name one container field of the type — a component
        # field, an absent name and a tuple of names are refused alike.
        for (bad, field, candidates) in ((OpaqueDeclared(TickCounter()), :c, Symbol[]),
                                         (AbsentDeclared((; c = TickCounter())), :nope,
                                          [:kids]),
                                         (TwoDeclared((; c = TickCounter()), (; c = TickCounter())),
                                          (:kids, :spares), [:kids, :spares]))
            err = failure(() -> build(bad))
            @test err isa DiagnosticError
            d = only(diagnostics(err))
            @test d isa TransparentContainerUnknown && d.field === field
            @test d.candidates == candidates      # the container fields, the list-in-hand
        end
    end

    @testset "`Group`'s keyword form normalizes a bare `Pair` (§8.5, D-211)" begin
        pair_group = Group((; c = Gain(2.0));
                           input_wires = "in" => "c/e", output_wires = "c/out" => "y")
        @test input_wires(pair_group) == ("in" => "c/e",)
        @test output_wires(pair_group) == ("c/out" => "y",)
        @test local_wires(pair_group) == () && sample_times(pair_group) == (;)

        # A tuple passes through as written, and every unnamed keyword is empty.
        tuple_group = Group((; a = Gain(1.0), b = Gain(2.0)); local_wires = ("a/out" => "b/e",))
        @test local_wires(tuple_group) == ("a/out" => "b/e",)
        @test input_wires(tuple_group) == () && output_wires(tuple_group) == ()

        # The normalized declarations are the ones that build.
        sim = Simulation(pair_group; Δt_frame = 1//10)
        init!(sim, set(u = (in = 2.0,)))
        @test signal(sim, "", :y) === 4.0
    end

    @testset "`Group` is the core's, known to the package through the assembly declarations alone (§8.5, §13.7, D-472)" begin
        @test parentmodule(Group) === Redstone
        @test !isdefined(Redstone.Library, :Group)
        # The functions of the package with a method that takes a `Group`: the
        # five declarations and nothing else, so no build step dispatches on it.
        # A name beginning with `#` is one the compiler generated.
        dispatching = Symbol[]
        for name in names(Redstone; all = true)
            (isdefined(Redstone, name) && !startswith(String(name), "#")) || continue
            fn = getfield(Redstone, name)
            fn isa Function || continue
            isempty(methodswith(Group, fn; supertypes = false)) || push!(dispatching, name)
        end
        @test sort!(dispatching) ==
              [:input_wires, :local_wires, :output_wires, :sample_times, :transparent_container]
        @test isempty(foreign_declarations(Group((; c = Gain(2.0)))))
    end

    @testset "`Group(g; …)` copies a group with the given keywords replaced (§8.5, D-473)" begin
        original = Group((; a = UnitDelay(0.0), b = UnitDelay(0.0));
                         local_wires = "a/y" => "b/u", input_wires = "in" => "a/u",
                         output_wires = "b/y" => "out",
                         sample_times = (a = Absolute(1//10), b = Absolute(1//50)))
        declared(group) = (group.children, local_wires(group), input_wires(group),
                           output_wires(group), sample_times(group))

        # With no keyword the copy holds the five fields of the original.
        @test declared(Group(original)) === declared(original)

        # Each keyword replaces its own field and carries the other four, the
        # rates among them. The five replacements differ from one another and
        # from what they replace, so a field taken from the wrong keyword shows.
        replacements = (children = (; a = UnitDelay(1.0), b = UnitDelay(2.0)),
                        local_wires = ("b/y" => "a/u",), input_wires = ("in" => "b/u",),
                        output_wires = ("a/y" => "out",), sample_times = (a = Absolute(1//4),))
        for (position, keyword) in enumerate(keys(replacements))
            derived = Group(original; keyword => replacements[keyword])
            for (other, (was, is)) in enumerate(zip(declared(original), declared(derived)))
                @test is === (other == position ? replacements[keyword] : was)
            end
        end

        # A bare `Pair` is normalized in a copy as in the keyword form, and the
        # copy builds with the rates it carried.
        rewired = Group(original; output_wires = "a/y" => "mid")
        @test output_wires(rewired) == ("a/y" => "mid",)
        @test sample_times(rewired) === sample_times(original)
        @test output_faces(rewired) == ["mid"]
        @test length(build(rewired).structure.anchors) == 2    # one per `Absolute` rate
    end
end

# --- paths and the one-level rule (§6.1, §8.6) --------------------------------
# The same instance, held two ways. Under D-207 a wiring endpoint names an
# immediate child and one of its faces, so the route is declared level by level
# and the declaration's knowledge of its own field is no longer the question:
# the concrete and the generic holder wire identically, and neither may reach
# past the child it names.

struct ConcreteHold <: AbstractComponent
    inner::SampledLoop
end
local_wires(::ConcreteHold) = ()
input_wires(::ConcreteHold) = ("ref" => "inner/ref",)
output_wires(::ConcreteHold) = ("inner/y" => "y",)

struct GenericHold{L <: AbstractComponent} <: AbstractComponent
    inner::L
end
local_wires(::GenericHold) = ()
input_wires(::GenericHold) = ("ref" => "inner/ref",)
output_wires(::GenericHold) = ("inner/y" => "y",)

struct PastReach <: AbstractComponent            # one segment further: past it
    inner::SampledLoop
end
local_wires(::PastReach) = ()
input_wires(::PastReach) = ("ref" => "inner/sum/a",)
output_wires(::PastReach) = ("inner/y" => "y",)

struct PastGenericReach{L <: AbstractComponent} <: AbstractComponent   # the same, generic
    inner::L
end
local_wires(::PastGenericReach) = ()
input_wires(::PastGenericReach) = ("ref" => "inner/sum/a",)
output_wires(::PastGenericReach) = ("inner/y" => "y",)

function assembly_paths()
    @testset "a wiring endpoint names one child and one of its faces (§6.1, D-207)" begin
        # Routed through the sub-assembly's own face: legal, the routed input is fed
        # exactly once, and the re-exported face aliases the port behind it.
        sim = Simulation(ConcreteHold(SampledLoop()); Δt_frame = 1//50, Δt_base = 1//50)
        init!(sim, set(u = (ref = 1.0,)))
        @test signal(sim, "", :y) === signal(sim, "inner/plant", :y)

        # The identical declarations against the identical instance, held
        # generically: substitutability now holds at *every* boundary, so the
        # generic holder builds too, and the concrete/generic distinction has left
        # this case entirely.
        generic_sim = Simulation(GenericHold(SampledLoop()); Δt_frame = 1//50, Δt_base = 1//50)
        init!(generic_sim, set(u = (ref = 1.0,)))
        @test paths(generic_sim.model.deployment.build.structure) ==
              paths(sim.model.deployment.build.structure)
        @test [level.wires for level in generic_sim.model.deployment.build.structure.levels] ==
              [level.wires for level in sim.model.deployment.build.structure.levels]
        run!(sim; t_end = 0.2)                       # equal wiring, and equal trajectories:
        run!(generic_sim; t_end = 0.2)  # the t₀ table alone would prove nothing
        @test state(generic_sim, "inner/plant").q === state(sim, "inner/plant").q
        @test signal(generic_sim, "", :y) === signal(sim, "", :y)

        # One segment further — the grandchild's own port, bypassing `inner`'s face
        # — is the build error, whatever the field's declared type.
        for bad in (PastReach(SampledLoop()), PastGenericReach(SampledLoop()))
            err = failure(() -> build(bad))
            d = only(filter(x -> x isa PathResolution, diagnostics(err)))
            @test d.reason === :reaches_past && d.level == "inner" && path(d) == ""
        end
    end
end

# --- the three connection declarations (§8.6) ---------------------------------

struct BackwardsWire <: AbstractComponent        # a consumer endpoint on a port
    a::ModedSource
    b::Gain
end
local_wires(::BackwardsWire) = ("a/out" => "b/out",)

struct BackwardsFace <: AbstractComponent        # a producer endpoint on a face
    a::ModedSource
    b::Gain
end
local_wires(::BackwardsFace) = ("a/out" => "b/e",)
output_wires(::BackwardsFace) = ("b/e" => "y",)

struct SlashedFace <: AbstractComponent
    a::ModedSource
end
local_wires(::SlashedFace) = ()
output_wires(::SlashedFace) = ("a/out" => "sensors/out",)

struct RootCollision <: AbstractComponent        # one key in both contracts
end
x_init(::RootCollision) = nothing
u_types(::RootCollision) = (u = Float64,)
y_types(::RootCollision) = (u = Float64, v = Float64)
y_feedthrough(::RootCollision, (; u)) = (u = 2u.u, v = 1.0)

struct DeadFace <: AbstractComponent             # a face routed to nothing at all
    g::Gain
end
local_wires(::DeadFace) = ()
input_wires(::DeadFace) = ("in" => "g/e", "dead" => ())
output_wires(::DeadFace) = ("g/out" => "y",)

struct CollidingFaces <: AbstractComponent
    a::ModedSource
    b::Gain
end
local_wires(::CollidingFaces) = ("a/out" => "b/e",)
input_wires(::CollidingFaces) = ("y" => "b/e",)
output_wires(::CollidingFaces) = ("b/out" => "y",)

struct BarePairWire <: AbstractComponent         # the one-entry tuple's comma forgotten
    a::ModedSource
    b::Gain
end
BarePairWire() = BarePairWire(ModedSource(), Gain(1.0))
local_wires(::BarePairWire) = "a/out" => "b/e"

struct MalformedBoundary <: AbstractComponent    # two of its three declarations at fault
    g::Gain
end
MalformedBoundary() = MalformedBoundary(Gain(1.0))
local_wires(::MalformedBoundary) = ()
input_wires(::MalformedBoundary) = ("e" => "g/e", "g/out")
output_wires(::MalformedBoundary) = nothing

struct VectorWires <: AbstractComponent          # a collection that is no tuple
    a::ModedSource
    b::Gain
end
VectorWires() = VectorWires(ModedSource(), Gain(1.0))
local_wires(::VectorWires) = ["a/out" => "b/e"]
output_wires(::VectorWires) = ["b/out" => "y"]

function assembly_wires()
    @testset "direction is declared by the method, endpoints cross-check it (§8.6)" begin
        err = failure(() -> build(BackwardsWire(ModedSource(), Gain(1.0))))
        d = only(filter(x -> x isa FaceDirectionConflict, diagnostics(err)))
        @test d.wanted === :consumer && d.found === :output
        @test startswith(d.entry, "local_wires")

        err = failure(() -> build(BackwardsFace(ModedSource(), Gain(1.0))))
        d = only(filter(x -> x isa FaceDirectionConflict, diagnostics(err)))
        @test d.wanted === :producer && d.found === :input
        @test startswith(d.entry, "output_wires")
    end

    @testset "face names carry two invariants, an identifier and unique (§8.6)" begin
        err = failure(() -> build(SlashedFace(ModedSource())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa IllegalName && d.site === :face && d.name == "sensors/out" &&
              d.declaration === :output_wires

        # The structure step's barrier reports the whole list, with no cascade suppression
        # (§13.1): the duplicate face `y` names an input route onto `b/e`, which the
        # sibling wire already claims, so the second violation is the consequence
        # and both are shown.
        err = failure(() -> build(CollidingFaces(ModedSource(), Gain(1.0))))
        @test err isa DiagnosticError
        @test length(diagnostics(err)) == 2
        d = only(filter(x -> x isa FaceNameCollision, diagnostics(err)))
        @test d.site === :assembly && d.faces == ["y"]
        @test only(filter(x -> x isa TwoProducers, diagnostics(err))).path == "b"

        # Uniqueness follows the root's class, not its family (D-210): a primitive
        # root's faces are its two contract declarations' keys together, and a
        # shared key would place the root input's cell over the output port's — the
        # authored value read back as the stage's, silently.
        err = failure(() -> build(RootCollision()))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa FaceNameCollision && d.site === :root && d.faces == ["u"] && d.path == ""

        # Below the root the same leaf is untouched: its input face aliases its
        # producer's cell and places nothing, so there is no collision to forbid.
        @test build(fed(RootCollision(), "u")) isa Build

        # Nor does the layout enter that input face, so the output port of the same
        # name keeps its own cell (D-315): the stage reads the authored value through
        # the root input's cell and publishes it doubled on its own.
        collision_build = build(fed(RootCollision(), "u"))
        addr = activation(collision_build, Float64).layout.addr
        @test terminal_producer(collision_build.structure, ("c", :u)) == ("", :in)
        @test addr[("c", :u)] !== addr[("", :in)]
        sim = Simulation(collision_build; Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.5,)))
        step!(sim; frames = 1)
        @test signal(sim, "c", :u) === 3.0
        @test signal(sim, "", :in) === 1.5
    end

    @testset "an `input_wires` entry routes to at least one endpoint (§8.6, D-210)" begin
        # At the root and one level down alike, and at declaration: the entry is
        # named, and the refusal is a declaration error rather than the starvation
        # further down the tree that the shape used to surface as.
        err = failure(() -> build(DeadFace(Gain(1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa UnknownPort && d.endpoint === :connection && d.port === :dead
        @test startswith(d.entry, "input_wires at the root component")

        nested = Group((; sub = DeadFace(Gain(2.0))); input_wires = ("in" => "sub/in",))
        err = failure(() -> build(nested))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa UnknownPort && d.endpoint === :connection && d.path == "sub"
        @test startswith(d.entry, "input_wires at `sub`")

        # The misdiagnosis this closes: the dead face used to build, and a condition
        # addressing it read "declares no input face" — byte-identical to the message
        # a bare typo earns. Authoring one can no longer get that far.
        err = failure(() -> resolve_condition(at("sub", set(u = (dead = 1.0,))),
                                    build(nested)))
        @test only(diagnostics(err)) isa UnknownPort      # never a ConditionResolution
    end

    @testset "a wire declaration that returns no collection of pairs is refused, every one of its level (§8.6, §13.1, D-477)" begin
        # A bare `Pair` names its declaration and the entry, which the message
        # writes back as the one-entry tuple.
        d = only(diagnostics(failure(() -> build(BarePairWire()))))
        @test d isa IllegalWireEntry && d.path == "" && d.declaration === :local_wires &&
              d.reason === :bare_pair && d.spelling == repr("a/out" => "b/e")

        # Below the root the level is named, and both declarations at fault report
        # in one throw. It is thrown at once, so the input `g/e` the level fails to
        # hand up reports no `UnconnectedInput` behind it.
        ds = diagnostics(failure(() -> build(Group((; m = MalformedBoundary());
                                                   input_wires = "x" => "m/e"))))
        @test all(d -> d isa IllegalWireEntry && d.path == "m", ds)
        @test [(d.declaration, d.reason, d.spelling) for d in ds] ==
              [(:input_wires, :not_a_pair, repr("g/out")), (:output_wires, :not_a_collection, "nothing")]

        # A collection that is no tuple is read entry by entry, and a string counts
        # as none, though it iterates.
        @test build(VectorWires()) isa Build
        d = only(diagnostics(failure(() -> build(Group((; g = Gain(1.0)); local_wires = g -> ["e"])))))
        @test d.declaration === :local_wires && d.reason === :not_a_pair && d.spelling == repr("e")
        d = only(diagnostics(failure(() -> build(Group((; g = Gain(1.0)); output_wires = "g/out")))))
        @test d.declaration === :output_wires && d.reason === :not_a_collection

        # So is a pair with a side that is no path, or no face, each named as
        # written, a fan-out read endpoint by endpoint.
        inner(; wires...) = Group((; inner = Group((; a = Gain(1.0), b = Gain(1.0)); wires...)))
        for (declaration, entry) in ((:local_wires, "a/out" => ("b/e",)), (:local_wires, :a => "a/e"),
                                     (:input_wires, "x" => ["a/e"]), (:input_wires, "x" => :a),
                                     (:input_wires, "x" => ("a/e", :b)), (:input_wires, 1 => "a/e"),
                                     (:input_wires, 1 => ("a/e", "b/e")),
                                     (:output_wires, "a/out" => ("p", "q")), (:output_wires, :a => "p"))
            d = only(diagnostics(failure(() -> build(inner(; declaration => (entry,))))))
            @test d isa IllegalWireEntry && d.path == "inner" && d.declaration === declaration &&
                  d.reason === :malformed && d.spelling == repr(entry)
        end

        # Outside a build the face primitive refuses the same way.
        d = only(diagnostics(failure(() -> input_faces(MalformedBoundary()))))
        @test d isa IllegalWireEntry && d.declaration === :input_wires && d.reason === :not_a_pair
    end
end

# --- hierarchy end to end (§8.5, §8.6) ----------------------------------------
# The declarations above are refused or resolved at build; these run values
# through a two-level tree and read them back off its faces.

function assembly_two_level()
    @testset "a two-level assembly runs the sampled loop through its faces" begin
        kI, ω, ζ, Δt, r, k, n_steps = 3.0, 2.0, 0.1, 0.02, 0.7, 2.0, 50
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Ad = exp(A * Δt)
        Bd = A \ ((Ad - I) * B)

        # The vehicle's gain scales the reference before the loop sees it.
        q, s = SVector(0.0, 0.0), 0.0
        for _ in 1:n_steps
            q, s = Ad * q + Bd * s, s + kI * Δt * (k * r - q[1])
        end

        sim = Simulation(Vehicle(; k, kI, ω, ζ); Δt_frame = 1//50, Δt_base = 1//50)
        @test paths(sim.model.deployment.build.structure) == ["loop/plant", "loop/ctl", "loop/sum", "trim"]
        init!(sim, set(u = (ref = r,)))
        run!(sim; t_end = n_steps * Δt)
        @test state(sim, "loop/plant").q ≈ q rtol = 1e-6
        @test signal(sim, "loop", :cmd) ≈ s rtol = 1e-6
    end

    @testset "a face's type and tier are its internal endpoint's (§8.6)" begin
        sim = Simulation(Vehicle(); Δt_frame = 1//50, Δt_base = 1//50)
        init!(sim, set(u = (ref = 1.0,)))
        run!(sim; t_end = 0.1)
        # A face is its endpoint: no cell of its own, at any level of re-export.
        @test signal(sim, "loop", :y) === signal(sim, "loop/plant", :y)
        @test signal(sim, "", :y) === signal(sim, "loop/plant", :y)
        @test signal(sim, "", :cmd) === signal(sim, "loop/ctl", :u)
        # And a two-level chain aliases the one cell all the way down: the vehicle's
        # `power` re-exports the loop's own `power` face, which re-exports the
        # plant's port — one alias per level, no cell of its own at either (D-207).
        @test signal(sim, "", :power) === signal(sim, "loop", :power) ===
              signal(sim, "loop/plant", :power)

        # Tier-neutral, and the tiers are *derived*: at a non-nominal activation the
        # continuous-sourced face walks while the discrete-sourced one stays pinned.
        dual_model = Model(Vehicle(), D8; Δt_frame = 1//50, Δt_base = 1//50)
        @test signal(dual_model, "", :y) isa D8
        @test signal(dual_model, "", :cmd) isa Float64
    end

    @testset "each face routes down to the terminal, at every level (§9.1, §9.2, §13.7, D-257, D-315)" begin
        structure = build(routed_pair()).structure
        # An output face's route: one hop per level, each through the next level's
        # own face, ending at the producing port.
        @test face_routes(structure, ("pair", :y)) == [[("pair/a", :out)]]
        @test face_routes(structure, ("", :y)) == [[("pair", :y), ("pair/a", :out)]]
        # An input face fanning out through a sub-assembly: one route per consumer,
        # the sub-assembly's face its first hop.
        @test face_routes(structure, ("pair", :u)) == [[("pair/a", :e)], [("pair/b", :e)]]
        @test face_routes(structure, ("", :u)) ==
              [[("pair", :u), ("pair/a", :e)], [("pair", :u), ("pair/b", :e)]]
        # The producers at the routes' ends: an output face's is its route's last
        # hop, and every face an input route crosses lands on the one root input.
        @test terminal_producer(structure, ("pair", :y)) == ("pair/a", :out)
        @test terminal_producer(structure, ("", :y)) == ("pair/a", :out)
        for face in (("", :u), ("pair", :u), ("pair/a", :e), ("pair/b", :e))
            @test terminal_producer(structure, face) == ("", :u)
        end
    end
end

# --- the level rows and the wiring's resolution (§9.1, §9.2, §13.7, D-315) -----

"""
    aliased_pair()

One source exported under two faces, `pair`'s `"y"` and `"y_copy"`, and a
sibling fed from the second. The one-level wire `("pair", :y_copy) => ("b", :e)`
is a fact no resolved table holds: both faces resolve to `("pair/a", :out)`.
"""
aliased_pair() =
    Group((; pair = Group((; a = Gain(2.0));
                          input_wires = "u" => "a/e",
                          output_wires = ("a/out" => "y", "a/out" => "y_copy")),
             b = Gain(3.0));
          local_wires = "pair/y_copy" => "b/e",
          input_wires = "u" => "pair/u", output_wires = "b/out" => "out")

# Two sampled loops under one fanned face, as the child-list testset builds them.
twin_loops() = Group((a = SampledLoop(), b = SampledLoop());
                     input_wires = "ref" => ("a/ref", "b/ref"),
                     output_wires = ("a/y" => "a_y", "b/y" => "b_y"))

function assembly_levels()
    @testset "the structure holds one row per level, its children in order and its wires as declared (§9.1, §9.2, D-315)" begin
        pair_model = routed_pair()
        levels = build(pair_model).structure.levels
        @test levels[1].instance === pair_model
        @test [level.path for level in levels] == ["", "pair"]
        # A `Group` contributes its children through its name-transparent field.
        @test [(child.segment, child.field) for child in levels[1].children] ==
              [("pair", :children)]
        @test [(child.segment, child.field) for child in levels[2].children] ==
              [("a", :children), ("b", :children)]
        # The boundary face is the level's own; a fanned entry is one pair per target.
        @test levels[1].wires == [("", :u) => ("pair", :u), ("pair", :y) => ("", :y)]
        @test levels[2].wires == [("pair", :u) => ("pair/a", :e), ("pair", :u) => ("pair/b", :e),
                                  ("pair/a", :out) => ("pair", :y)]

        # Declaration order: the local wire, then the input entry, then the outputs.
        vehicle = Vehicle()
        levels = build(vehicle).structure.levels
        @test levels[1].instance === vehicle
        @test levels[1].wires == [("trim", :out) => ("loop", :ref), ("", :ref) => ("trim", :e),
                                  ("loop", :y) => ("", :y), ("loop", :cmd) => ("", :cmd),
                                  ("loop", :power) => ("", :power)]

        # The wire as the author declared it, through the second of two faces
        # exporting one source.
        aliased = aliased_pair()
        structure = build(aliased).structure
        levels = structure.levels
        @test levels[1].instance === aliased
        @test (("pair", :y_copy) => ("b", :e)) in levels[1].wires
        @test terminal_producer(structure, ("b", :e)) == ("pair/a", :out)

        # The root always has a row: a primitive root's holds no child and no wire.
        plant = Plant()
        structure = build(plant).structure
        levels = structure.levels
        @test length(levels) == 1
        @test only(levels).path == "" && only(levels).instance === plant
        @test isempty(only(levels).children) && isempty(only(levels).wires)
        # Its input face is its own one route.
        @test face_routes(structure, ("", :u)) == [[("", :u)]]
    end

    @testset "container membership is read off the segment and the field (§8.5, D-211, D-315)" begin
        trim_child = only(child for child in build(Vehicle()).structure.levels[1].children
                          if child.segment == "trim")
        @test trim_child.field === :trim
        @test membership(trim_child) === :field

        loop_child = first(build(FannedLoops(2)).structure.levels[1].children)
        @test loop_child.segment == "loops/l1"
        @test loop_child.field === :loops
        @test membership(loop_child) === :container

        roster = TransparentRoster((a = Gain(2.0), b = Gain(3.0)))
        unit_child = first(build(roster).structure.levels[1].children)
        @test unit_child.segment == "a"
        @test unit_child.field === :units
        @test membership(unit_child) === :transparent
    end
end

# --- the structure's rate tables (§9.1, §9.2, D-253, D-261) --------------------
# The sample-time fold's timings are exercised against the deployed divisors in
# `test_discrete.jl`; what is read here is the rate chain the fold records beside
# them on each component's row — who declared each rate, and at which scope.

function assembly_rate_chains()
    @testset "the structure's rows record each component's rate chain and each keyed scope's timing (§9.1, §9.2, D-253, D-261)" begin
        structure = build(MultiRate()).structure
        entry(path) = structure.components[index_of(structure, path)]
        timing(path) = Tuple(entry(path).timing)

        @test paths(structure) == ["src", "fcs/inner", "fcs/outer", "gnss"]
        @test [e.tier for e in structure.components] == [CONTINUOUS, DISCRETE, DISCRETE, DISCRETE]
        @test all(e.instance isa AbstractComponent for e in structure.components)

        # Two relative levels compose; the chain names both declaring scopes.
        @test timing("fcs/inner") == (0, 1, 0)
        @test entry("fcs/inner").rates == [(scope = "", key = :fcs, entry = Relative(1)),
                                           (scope = "fcs", key = :inner, entry = Relative(1))]
        @test timing("fcs/outer") == (0, 5, 2)
        @test entry("fcs/outer").rates == [(scope = "", key = :fcs, entry = Relative(1)),
                                           (scope = "fcs", key = :outer, entry = Relative(5, 2))]
        # An anchor severs and re-seeds, and its one link is the anchor's own; the
        # anchor's row carries its `(Δt(a), τ(a))` with the declaring scope and key.
        @test timing("gnss") == (1, 1, 0)
        @test entry("gnss").rates == [(scope = "", key = :gnss, entry = Absolute(1//50))]
        @test structure.anchors == [Anchor(1//50, 0, "", :gnss)]

        # An unlisted child continues at the enclosing scope and records nothing.
        @test timing("src") == (0, 1, 0)
        @test isempty(entry("src").rates)

        # One row per assembly a key names: `fcs`, at the timing everything under
        # it folds from. `src` and `gnss` are not assemblies, so neither has a row.
        @test structure.scopes == [(path = "fcs", key = :fcs,
                                     rates = [(scope = "", key = :fcs, entry = Relative(1))],
                                     timing = (anchor = 0, D = 1, Φ = 0))]
    end
end

# --- the whole-tree obligation model (§6.1, §9.1) ------------------------------

struct Starved <: AbstractComponent              # an obligation chain that never ends
    g::Gain
end
local_wires(::Starved) = ()

struct DoubleFed <: AbstractComponent            # two producers onto one face
    loop::SampledLoop
    src::ModedSource
    src2::ModedSource
end
local_wires(::DoubleFed) = ("src/out" => "loop/ref", "src2/out" => "loop/ref")

struct Doubler <: AbstractComponent              # its own wire onto the input its face routes to
    s::ModedSource
    g::Gain
end
local_wires(::Doubler) = ("s/out" => "g/e",)
input_wires(::Doubler) = ("in" => "g/e",)
output_wires(::Doubler) = ("g/out" => "y",)

struct DoubleFedSibling <: AbstractComponent     # an ancestor's route onto a wired input
    loop::Doubler
    src::ModedSource
end
local_wires(::DoubleFedSibling) = ("src/out" => "loop/in",)

struct WireTypo <: AbstractComponent             # §13.1's worked example: `out` misspelt
    g::Gain
    s::Sum
end
local_wires(::WireTypo) = ("g/ot" => "s/a",)
input_wires(::WireTypo) = ("e" => "g/e", "b" => "s/b")

function assembly_obligations()
    @testset "every input is fed exactly once, across levels (§6.1)" begin
        err = failure(() -> build(Starved(Gain(1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa UnconnectedInput && d.path == "g" && d.face === :e
        # Nothing handed it up, so the chain is empty.
        @test d.declared === Float64 && isempty(d.handed)

        err = failure(() -> build(DoubleFed(SampledLoop(), ModedSource(), ModedSource())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "loop" && d.port === :ref
        @test d.incumbent_producer == "`src/out`" && d.producer == "`src2/out`"

        # The face the two wires share is named, once, however many inputs it
        # fans out to.
        fan = Group((; a = Gain(1.0), b = Gain(1.0)); input_wires = ("in" => ("a/e", "b/e"),))
        err = failure(() -> build(Group((; s = ModedSource(), t = ModedSource(), fan);
                                        local_wires = ("s/out" => "fan/in", "t/out" => "fan/in"))))
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "fan" && d.port === :in

        # The same rule one level down: the sub-assembly's own wire against its
        # `input_wires` entry onto the same port, refused where both are declared,
        # and the diagnostic names both entries. The parent's wire into the face
        # claims nothing more.
        err = failure(() -> build(DoubleFedSibling(Doubler(ModedSource(), Gain(1.0)),
                                                   ModedSource())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "loop/g" && d.port === :e
        @test startswith(d.incumbent, "local_wires at `loop`") &&
              startswith(d.entry, "input_wires at `loop`")
        @test d.incumbent_producer == "`loop/s/out`" && d.producer == "`loop/in`"

        # The double declaration is refused whether or not a parent wires the face.
        inner = Group((; a = ModedSource(), b = Gain(1.0)); local_wires = ("a/out" => "b/e",),
                      input_wires = ("u" => "b/e",))
        err = failure(() -> build(Group((; inner))))
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "inner/b" && d.port === :e
        @test startswith(d.incumbent, "local_wires at `inner`") &&
              startswith(d.entry, "input_wires at `inner`")
        @test d.incumbent_producer == "`inner/a/out`" && d.producer == "`inner/u`"

        # So is a port the level hands up twice, through one entry or two, and the
        # parent's wires into the faces claim nothing more.
        twice = Group((; a = Gain(1.0)); input_wires = ("f" => ("a/e", "a/e"),))
        err = failure(() -> build(Group((; src = ModedSource(), i = twice);
                                        local_wires = ("src/out" => "i/f",))))
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "i/a" && d.port === :e
        @test d.incumbent == d.entry && startswith(d.entry, "input_wires at `i`")
        @test d.incumbent_producer == d.producer == "`i/f`"
        twice = Group((; a = Gain(1.0)); input_wires = ("f" => "a/e", "g" => "a/e"))
        err = failure(() -> build(Group((; src = ModedSource(), i = twice);
                                        local_wires = ("src/out" => "i/f", "src/out" => "i/g"))))
        d = only(diagnostics(err))
        @test d isa TwoProducers && d.path == "i/a" && d.port === :e
        @test startswith(d.incumbent, "input_wires at `i`, entry `\"f\"") &&
              startswith(d.entry, "input_wires at `i`, entry `\"g\"")
        @test d.incumbent_producer == "`i/f`" && d.producer == "`i/g`"

        # §13.1's worked example (D-229): the typo'd wire is recorded and claims
        # nothing, so the same throw carries the unknown port *and* the input it
        # left unfed — walk order first, the obligation pass after.
        err = failure(() -> build(WireTypo(Gain(1.0), Sum())))
        @test kinds(err) == [UnknownPort, UnconnectedInput]
        d = only(filter(x -> x isa UnknownPort, diagnostics(err)))
        @test d.port === :ot && :out in d.candidates
        d = only(filter(x -> x isa UnconnectedInput, diagnostics(err)))
        @test d.path == "s" && d.face === :a && d.declared === Float64 && isempty(d.handed)

        # A face is resolved once, where it is declared: three parent wires reading
        # a child face whose route is broken report the child's refusal once, not
        # once per wire, and each input the wires left unfed once beside it (D-229).
        inner = Group((; a = Gain(1.0)); input_wires = ("f" => "a/e",),
                      output_wires = ("a/outt" => "y",))
        err = failure(() -> build(Group((; i = inner, g1 = Gain(1.0), g2 = Gain(2.0),
                                          g3 = Gain(3.0));
                                        local_wires = ("i/y" => "g1/e", "i/y" => "g2/e",
                                                 "i/y" => "g3/e"))))
        @test count(d -> d isa UnknownPort, diagnostics(err)) == 1
        d = only(filter(x -> x isa UnknownPort, diagnostics(err)))
        @test d.path == "i/a" && d.port === :outt
        @test [(x.path, x.face) for x in diagnostics(err) if x isa UnconnectedInput] ==
              [("i/a", :e), ("g1", :e), ("g2", :e), ("g3", :e)]
        # The obligation chain: `i/a`'s entry was handed up through `i`'s face and
        # nothing fed it there; the three siblings were never handed up.
        @test [(x.handed, x.declared) for x in diagnostics(err) if x isa UnconnectedInput] ==
              [([("i", :f)], Float64), (Tuple{String,Symbol}[], Float64),
               (Tuple{String,Symbol}[], Float64), (Tuple{String,Symbol}[], Float64)]

        # A chain two faces long, innermost first, ending at the face nobody wired.
        inner = Group((; a = Gain(1.0)); input_wires = ("f" => "a/e",))
        middle = Group((; i = inner); input_wires = ("g" => "i/f",))
        d = only(diagnostics(failure(() -> build(Group((; m = middle))))))
        @test d isa UnconnectedInput && d.path == "m/i/a" && d.face === :e
        @test d.handed == [("m/i", :f), ("m", :g)]

        # A nested assembly's output of the same name as the input does not feed it.
        inner = Group((; a = Gain(1.0), b = ModedSource()); input_wires = ("f" => "a/e",),
                      output_wires = ("b/out" => "f",))
        err = failure(() -> build(Group((; i = inner, c = Gain(1.0)); local_wires = ("i/f" => "c/e",))))
        @test kinds(err) == [FaceNameCollision, UnconnectedInput]
        d = only(filter(x -> x isa UnconnectedInput, diagnostics(err)))
        @test d.path == "i/a" && d.handed == [("i", :f)]

        # The parent's own typo against a child face is still its own refusal, and
        # the candidates are the child's face list.
        good = Group((; a = Gain(1.0)); input_wires = ("f" => "a/e",), output_wires = ("a/out" => "y",))
        err = failure(() -> build(Group((; src = Gain(1.0), inner = good);
                                        local_wires = ("src/out" => "inner/g",),
                                        input_wires = ("u" => "src/e",))))
        d = only(filter(x -> x isa UnknownPort, diagnostics(err)))
        @test d.path == "inner" && d.port === :g && d.candidates == [:f, :y]

        # The one legitimate terminus: the root's own input faces are the root inputs,
        # authored by the init service's condition (§11.3, §14.6).
        sim = Simulation(Group((; c = Gain(2.0)); input_wires = ("in" => "c/e",));
                         Δt_frame = 1//100)
        @test sim.model.deployment.build.structure.root_inputs == [:in]
        init!(sim, set(u = (in = 0.0,)))
        @test signal(sim, "c", :out) == 0.0
        init!(sim, set(u = (in = 3.0,)))
        @test signal(sim, "c", :out) == 6.0
    end
end

# --- §13.3's primitives and §8.8's passthrough pair -----------------------------
# The declaration surface computing its own boundary: `input_wires` and
# `output_wires` are ordinary functions of the instance, so an assembly may
# derive its entries from a child's contract. The helpers are the pass-through
# case, and everything they return is an ordinary pair.

# The child under test: two input faces and two output faces, so both filters
# have something to bite on either side.
faced() = Group((; s = Sum(), g = Gain(2.0));
                local_wires = "s/e" => "g/e",
                input_wires = ("a" => "s/a", "b" => "s/b"),
                output_wires = ("s/e" => "sum", "g/out" => "scaled"))

# `a` is fed here, so it leaves the input face surface; `b` is passed through,
# and `scaled` is re-exported one level up. Nothing else about the two
# declarations is authored.
struct Passed{C <: AbstractComponent} <: AbstractComponent
    inner::C
    trim::Gain
end
local_wires(::Passed) = ("trim/out" => "inner/a",)
input_wires(p::Passed) = (input_passthrough(p, "inner"; except = ("a",))...,
                            "e" => "trim/e")
output_wires(p::Passed) = output_passthrough(p, "inner"; only = ("scaled",))

# The same assembly with both boundaries written out by hand: the twin the
# computed one must match entry for entry.
struct HandWired{C <: AbstractComponent} <: AbstractComponent
    inner::C
    trim::Gain
end
local_wires(::HandWired) = ("trim/out" => "inner/a",)
input_wires(::HandWired) = ("inner_b" => "inner/b", "e" => "trim/e")
output_wires(::HandWired) = ("inner/scaled" => "inner_scaled",)

# `prefix = ""` drops the prefixing, and the bare `b` then collides with the
# hand-written face beside it — the build's own uniqueness check, not the
# helper's business (§8.8).
struct Unprefixed{C <: AbstractComponent} <: AbstractComponent
    inner::C
    trim::Gain
end
local_wires(::Unprefixed) = ("trim/out" => "inner/a",)
input_wires(u::Unprefixed) =
    (input_passthrough(u, "inner"; prefix = "", except = ("a",))..., "b" => "trim/e")

# A face both wired and passed through: `except` is missing `a`, so the wire and
# the route both claim it.
struct DoubleClaimed{C <: AbstractComponent} <: AbstractComponent
    inner::C
    trim::Gain
end
local_wires(::DoubleClaimed) = ("trim/out" => "inner/a",)
input_wires(d::DoubleClaimed) = (input_passthrough(d, "inner")..., "e" => "trim/e")

# The same computed boundary over a name-transparent container: the helper's
# `child_path` is a bare key, and the `Group` it names is a child like any other
# (D-211).
struct PassedGroup{U <: NamedTuple} <: AbstractComponent
    units::U
end
transparent_container(::PassedGroup) = :units
local_wires(::PassedGroup) = ("trim/out" => "inner/a",)
input_wires(p::PassedGroup) = (input_passthrough(p, "inner"; except = ("a",))...,
                                 "e" => "trim/e")
output_wires(p::PassedGroup) = output_passthrough(p, "inner"; only = ("scaled",))

# A child whose input faces are declared out of alphabetical order, under a
# parent whose body sorts the list a primitive handed it before computing its
# boundary. The walk records each assembly's evaluated face lists and the
# primitives read them (§13.3, Appendix C), so what a caller does with the list
# it got must not reach that record.
unsorted_faces() = Group((; p = Gain(1.0), q = Gain(2.0), r = Gain(3.0));
                         input_wires = ("c" => "p/e", "a" => "q/e", "b" => "r/e"),
                         output_wires = ("p/out" => "out",))

struct MutatedFaces{C <: AbstractComponent} <: AbstractComponent
    k::C
end
local_wires(::MutatedFaces) = ()
input_wires(p::MutatedFaces) =
    (sort!(input_faces(resolve(p, "k"))); input_passthrough(p, "k"))
output_wires(p::MutatedFaces) = output_passthrough(p, "k")

# The same producer inside a build: a `select` accepting no face keeps nothing,
# so the warning reaches the `Build` through the channel rather than the log
# (D-250, D-251). The hand-written wire feeds the face the boundary no longer
# exposes, so the model is sound and the build completes.
struct SelectedNothing <: AbstractComponent
    g::Gain
    src::Gain
end
local_wires(::SelectedNothing) = ("src/out" => "g/e",)
input_wires(a::SelectedNothing) = (input_passthrough(a, "g"; select = _ -> false)...,
                                     "in" => "src/e")
output_wires(::SelectedNothing) = ("g/out" => "out",)

# The output side's producer: `except` names the gain's only output face, and
# the hand-written entry beside it exports that face itself.
struct OutputSelectedNothing <: AbstractComponent
    g::Gain
end
local_wires(::OutputSelectedNothing) = ()
input_wires(::OutputSelectedNothing) = ("in" => "g/e",)
output_wires(a::OutputSelectedNothing) =
    (output_passthrough(a, "g"; except = ("out",))..., "g/out" => "out")

# §8.8's feed-list idiom, the spec's sketch against the real helpers. An assembly
# that feeds some of a child's input faces and passes the rest up would restate
# the wire list in every `except` tuple — structure kept in two artifacts, the
# shape §8.1 refuses. Declaration bodies are ordinary code, so the feed list is
# authored once and both declarations compute their share of it.

"""
The sketch's actuator: one command in, five channels out. The fifth is unwired
under the first feed list — an unconnected output, and legal (§6.1, D-084).
"""
struct Actuator <: AbstractComponent end

x_init(::Actuator) = nothing
u_types(::Actuator) = (cmd = Float64,)
y_types(::Actuator) =
    (e = Float64, a = Float64, r = Float64, brake_left = Float64, brake_right = Float64)
y_feedthrough(::Actuator, (; u)) = (e = u.cmd, a = 2 * u.cmd, r = 3 * u.cmd,
                                    brake_left = 4 * u.cmd, brake_right = 5 * u.cmd)

"""
The sketch's aerodynamics: three surfaces fed by the actuator and one face the
level does not feed, `alpha`, which the `except` tuple therefore leaves on the
input face surface.
"""
struct Aero <: AbstractComponent end

x_init(::Aero) = nothing
u_types(::Aero) = (e = Float64, a = Float64, r = Float64, alpha = Float64)
y_types(::Aero) = (wrench = Float64,)
y_feedthrough(::Aero, (; u)) = (wrench = u.e + u.a + u.r + u.alpha,)

# The landing gear, an assembly and not a leaf, so its faces carry the grouped
# names the sketch's destinations use (`"ldg/left_brake"`), slash being the one
# structural separator.
ldg() = Group((; left = Gain(1.0), right = Gain(1.0));
              input_wires = ("left_brake" => "left/e", "right_brake" => "right/e"),
              output_wires = ("left/out" => "left_force", "right/out" => "right_force"))

# The one authored artifact: actuator output face => destination child input
# face. The second list adds a pair, the one edit that creates the wire and
# removes the face from the input surface at once. The third mistypes a
# destination.
const ACT_FEEDS = ("e" => "aero/e", "a" => "aero/a", "r" => "aero/r",
                   "brake_left" => "ldg/left_brake")
const ACT_FEEDS2 = (ACT_FEEDS..., "brake_right" => "ldg/right_brake")
const ACT_FEEDS3 = ("e" => "aero/ee", "a" => "aero/a", "r" => "aero/r",
                    "brake_left" => "ldg/left_brake")

# The face names of `child` the feed list targets — the sketch's own projection.
fed_faces(feeds, child) = Tuple(chopprefix(dst, child * "/")
                                for (_, dst) in feeds
                                if startswith(dst, child * "/"))

# `S` selects the authored list, `L` holds the gear generically. Both
# declarations are projections of the list `S` names, so neither holds the
# shared face names and the two cannot drift.
struct Systems{S,L <: AbstractComponent} <: AbstractComponent
    act::Actuator
    aero::Aero
    ldg::L
end

Systems{S}(l) where {S} = Systems{S,typeof(l)}(Actuator(), Aero(), l)

act_feeds(::Systems{:one}) = ACT_FEEDS
act_feeds(::Systems{:two}) = ACT_FEEDS2
act_feeds(::Systems{:typo}) = ACT_FEEDS3

local_wires(s::Systems) = Tuple(("act/" * src) => dst for (src, dst) in act_feeds(s))
input_wires(s::Systems) =
    (input_passthrough(s, "aero"; except = fed_faces(act_feeds(s), "aero"))...,
     input_passthrough(s, "ldg";  except = fed_faces(act_feeds(s), "ldg"))...,
     "cmd" => "act/cmd")
output_wires(::Systems) = ("aero/wrench" => "wrench",)

function assembly_primitives()
    @testset "the §13.3 primitives resolve one level and list faces in order" begin
        model = feedback_model()
        @test resolve(model, "sum") === model.children.sum
        @test resolve_terminal(model, "sum/a") === (model.children.sum, "a")

        # Declaration order, both classes, and the `T`-independent key set read at
        # the nominal activation.
        @test input_faces(resolve(model, "sum")) == ["a", "b"]
        @test output_faces(resolve(model, "plant")) == ["y", "power"]
        @test input_faces(SampledLoop()) == ["ref"]
        @test output_faces(SampledLoop()) == ["y", "cmd", "power"]
        @test input_faces(faced()) == ["a", "b"] && output_faces(faced()) == ["sum", "scaled"]

        # One level, the same rule wiring resolution runs: a deeper path is a build
        # error naming the child it reaches past, and an unknown segment comes with
        # the sibling list in hand.
        d = carried(@test_throws DiagnosticError{PathResolution} resolve(model, "sum/a"))
        @test d.reason === :reaches_past && d.level == "sum"
        d = carried(@test_throws DiagnosticError{PathResolution} resolve(model, "nope"))
        @test d.reason === :unknown_child &&
              d.candidates == ["plant", "ctl", "sum"]
        # In a declaration body the path is the component's own.
        d = carried(@test_throws DiagnosticError{PathResolution} at_component(() -> resolve(model, "nope"), "a/b"))
        @test d.path == "a/b"
    end

    @testset "the §8.8 passthrough pair computes what a hand-wired twin declares" begin
        passed, wired = Passed(faced(), Gain(3.0)), HandWired(faced(), Gain(3.0))

        # The computed entries are the authored ones, pair for pair.
        @test input_wires(passed) == input_wires(wired)
        @test output_wires(passed) == output_wires(wired)
        @test input_wires(passed) == ("inner_b" => "inner/b", "e" => "trim/e")
        @test output_wires(passed) == ("inner/scaled" => "inner_scaled",)

        # And the two builds are the same model: same root inputs, same exported
        # faces, same schedule, same trajectory.
        passed_build, wired_build = build(passed), build(wired)
        @test passed_build.structure.root_inputs == wired_build.structure.root_inputs ==
              [:inner_b, :e]
        exported(structure) = [face => terminal_producer(structure, face)
                               for (_, face) in first(structure.levels).wires if isempty(first(face))]
        @test exported(passed_build.structure) == exported(wired_build.structure)
        @test paths(passed_build.structure) == paths(wired_build.structure)
        passed_sim, wired_sim = Simulation(passed; Δt_frame = 1//10), Simulation(wired; Δt_frame = 1//10)
        authored = set(u = (inner_b = 1.0, e = 2.0))
        init!(passed_sim, authored); init!(wired_sim, authored)
        @test signal(passed_sim, "", :inner_scaled) ===
              signal(wired_sim, "", :inner_scaled)
        @test signal(passed_sim, "", :inner_scaled) === 2.0 * (3.0 * 2.0 - 1.0)
    end

    @testset "a primitive hands out a copy of the walk's face list (§13.3)" begin
        # The list a primitive returns is the caller's: a body that sorts it
        # must not reorder the walk's own record, which the level's boundary is
        # then computed from. The child's declaration order survives both the
        # standalone call and the build.
        component = MutatedFaces(unsorted_faces())
        @test input_wires(component) ==
              ("k_c" => "k/c", "k_a" => "k/a", "k_b" => "k/b")
        @test build(component).structure.root_inputs == [:k_c, :k_a, :k_b]
    end

    @testset "a `Group`'s wire keyword takes a function of the group, called at each read (§8.5, §8.8, D-473)" begin
        computed = Group((; inner = faced(), trim = Gain(3.0));
                         local_wires = g -> ("trim/out" => "inner/a"),
                         input_wires = g -> (input_passthrough(g, "inner"; except = ("a",))...,
                                             "e" => "trim/e"),
                         output_wires = g -> output_passthrough(g, "inner"; only = ("scaled",)))
        wired = HandWired(faced(), Gain(3.0))

        # The field holds the function, and the declaration returns its entries,
        # a bare `Pair` normalized as the keyword form normalizes one.
        @test computed.input_wires isa Function
        @test local_wires(computed) == local_wires(wired) == ("trim/out" => "inner/a",)
        @test input_wires(computed) == input_wires(wired)
        @test output_wires(computed) == output_wires(wired)

        # The function receives the group itself.
        seen = Ref{Any}(nothing)
        watched = Group((; c = Gain(2.0)); local_wires = g -> (seen[] = g; ()))
        @test local_wires(watched) == () && seen[] === watched

        # And is called at each read, never once and remembered.
        calls = Ref(0)
        counted = Group((; c = Gain(2.0)); local_wires = g -> (calls[] += 1; ()))
        local_wires(counted); local_wires(counted)
        @test calls[] == 2

        # The two builds are the same model.
        computed_build, wired_build = build(computed), build(wired)
        @test computed_build.structure.root_inputs == wired_build.structure.root_inputs ==
              [:inner_b, :e]
        @test paths(computed_build.structure) == paths(wired_build.structure)
        computed_sim = Simulation(computed; Δt_frame = 1//10)
        wired_sim = Simulation(wired; Δt_frame = 1//10)
        authored = set(u = (inner_b = 1.0, e = 2.0))
        init!(computed_sim, authored); init!(wired_sim, authored)
        @test signal(computed_sim, "", :inner_scaled) === signal(wired_sim, "", :inner_scaled)

        # The function runs inside the build. A selector that keeps nothing
        # warns on the build's list, the child named under its owner's path.
        muted = Group(computed; output_wires = g -> output_passthrough(g, "inner"; select = _ -> false))
        nested = Group((; outer = muted); input_wires = g -> input_passthrough(g, "outer"; prefix = ""))
        nested_build = @test_logs match_mode = :any (:warn, r"^EmptyFaceSelection") build(nested)
        empty_selections = [d for d in warnings(nested_build) if d isa EmptyFaceSelection]
        @test only(empty_selections).who == "output_passthrough"
        @test only(empty_selections).path == "outer/inner"

        # A copy computes its entries from its own children.
        other = Group((; s = Sum()); input_wires = ("a" => "s/a", "c" => "s/b"),
                      output_wires = "s/e" => "scaled")
        swapped = Group(computed; children = merge(computed.children, (; inner = other)))
        @test input_wires(swapped) == ("inner_c" => "inner/c", "e" => "trim/e")
        @test input_wires(computed) == input_wires(wired)

        # `sample_times` takes no function.
        @test_throws MethodError Group((; c = Gain(2.0)); sample_times = g -> (;))

        # A throw inside the function is framed as the declaration's (§13.2).
        throwing = Group((; c = Gain(2.0)); local_wires = g -> error("local_wires boom"))
        d = diagnostic(failure(() -> build(Group((; a = throwing)))))
        @test d.fn == "local_wires" && path(d) == "a"
    end

    @testset "the passthrough filters, and refuses what it cannot mean (§8.8)" begin
        component = faced()

        # `except` drops, `only` keeps — in the author's order — and the labelling
        # keywords are independent of both.
        @test input_passthrough(component, "s") == ("s_a" => "s/a", "s_b" => "s/b")
        @test input_passthrough(component, "s"; except = ("a",)) == ("s_b" => "s/b",)
        @test input_passthrough(component, "s"; only = ("b", "a")) == ("s_b" => "s/b", "s_a" => "s/a")
        @test input_passthrough(component, "s"; prefix = "env", sep = "__") ==
              ("env__a" => "s/a", "env__b" => "s/b")
        @test input_passthrough(component, "s"; prefix = "") == ("a" => "s/a", "b" => "s/b")

        # `select` is the third selector (D-251): a predicate over face names,
        # receiving each name as a `String` and keeping the ones it accepts, in
        # declaration order.
        @test input_passthrough(component, "s"; select = n -> n == "b") == ("s_b" => "s/b",)
        @test input_passthrough(component, "s"; select = startswith("a")) ==
              ("s_a" => "s/a",)
        @test output_passthrough(component, "s"; select = n -> n == "e", prefix = "") ==
              ("s/e" => "e",)

        # The output side is the mirror, its pairs reading along the flow.
        @test output_passthrough(component, "g") == ("g/out" => "g_out",)
        @test output_passthrough(component, "s"; only = ("e",), prefix = "") ==
              ("s/e" => "e",)

        # The default `prefix` folds a container element's slash into `sep`, so the
        # blessed `"units/1"` child path labels an identifier by default, and an
        # explicit `sep` and `prefix` are used verbatim.
        roster = TupleRoster((Gain(2.0), Gain(3.0)))
        @test input_passthrough(roster, "units/1") == ("units_1_e" => "units/1/e",)
        @test output_passthrough(roster, "units/2"; sep = "__") == ("units/2/out" => "units__2__out",)
        @test input_passthrough(roster, "units/1"; prefix = "u1") ==
              ("u1_e" => "units/1/e",)
        # The default joins with `_`, so a label stays an identifier, a face's own
        # letters included.
        world = Group((; aircraft = Group((; g = Gain(1.0)); input_wires = ("δe" => "g/e",))))
        @test input_passthrough(world, "aircraft") == ("aircraft_δe" => "aircraft/δe",)

        # Exclusivity is enforced, not documented: one selector per call, and the
        # payload names the ones given (D-251).
        d = carried(@test_throws DiagnosticError{UnknownFaceSelection} input_passthrough(component, "s"; except = ("a",), only = ("b",)))
        @test d.reason === :multiple_selectors && d.names == ["except", "only"] &&
              d.who == "input_passthrough" && d.path == "s"
        d = carried(@test_throws DiagnosticError{UnknownFaceSelection} input_passthrough(component, "s"; except = ("a",), only = ("b",), select = startswith("a")))
        @test d.names == ["except", "only", "select"]
        d = carried(@test_throws DiagnosticError{UnknownFaceSelection} output_passthrough(component, "g"; only = ("out",), select = startswith("o")))
        @test d.names == ["only", "select"]

        # A filter naming a face the child does not have errors with the list in
        # hand, on either side.
        d = carried(@test_throws DiagnosticError{UnknownFaceSelection} input_passthrough(component, "s"; only = ("z",)))
        @test d.reason === :unknown_names &&
              d.names == ["z"] && d.candidates == ["a", "b"]
        d = carried(@test_throws DiagnosticError{UnknownFaceSelection} output_passthrough(component, "g"; except = ("z",)))
        @test d.candidates == ["out"]

        # A selector that keeps nothing is `EmptyFaceSelection`, a warning and not
        # an error (D-251). Standalone the build's channel is unbound, so the
        # helper logs directly (D-250).
        @test (@test_logs (:warn, r"^EmptyFaceSelection") input_passthrough(component, "s"; except = ("a", "b"))) == ()
        @test (@test_logs (:warn, r"^EmptyFaceSelection") input_passthrough(component, "s"; select = _ -> false)) == ()
        # The output side is the same, over its own face list.
        @test (@test_logs (:warn, r"^EmptyFaceSelection") output_passthrough(component, "s"; except = ("e",))) == ()

        # Inside a build the warning lands on the `Build` instead of the log
        # (D-250), and a `select` that accepted nothing has no names to carry.
        b = @test_logs (:warn, r"^EmptyFaceSelection") build(SelectedNothing(Gain(2.0), Gain(3.0)))
        d = only(warnings(b))
        @test d isa EmptyFaceSelection && d.who == "input_passthrough" &&
              d.selector === :select && d.names == String[] && d.candidates == ["e"]
        # The output helper constructs its own `who`.
        b = @test_logs (:warn, r"^EmptyFaceSelection") build(OutputSelectedNothing(Gain(2.0)))
        d = only(warnings(b))
        @test d isa EmptyFaceSelection && d.who == "output_passthrough" &&
              d.selector === :except && d.names == ["out"] && d.candidates == ["out"]

        # A bare call over a faceless child asked for nothing and is silent; the
        # same child under a selector warns, with an empty face list in hand.
        faceless = Group((; kid = Group((; g = Gain(2.0)))))
        @test (@test_logs input_passthrough(faceless, "kid")) == ()
        @test (@test_logs (:warn, r"^EmptyFaceSelection") input_passthrough(faceless, "kid"; select = _ -> true)) == ()

        # A deeper `child_path` meets the one-level rejection like any endpoint.
        d = carried(@test_throws DiagnosticError{PathResolution} input_passthrough(component, "s/a"))
        @test d.reason === :reaches_past && d.level == "s" && path(d) == ""
    end

    @testset "every computed entry meets the build's own checks (§8.8)" begin
        # `prefix = ""` collides with a hand-written face beside it, and the
        # uniqueness check does not care which of the two was computed.
        err = failure(() -> build(Unprefixed(faced(), Gain(3.0))))
        @test err isa DiagnosticError
        d = only(filter(x -> x isa FaceNameCollision, diagnostics(err)))
        @test d.site === :assembly && d.faces == ["b"]

        # A face both wired and passed through is a two-producers error, named at
        # both claimants.
        err = failure(() -> build(DoubleClaimed(faced(), Gain(3.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa TwoProducers && startswith(d.incumbent, "local_wires") &&
              startswith(d.entry, "input_wires")
        # The root's own face is the second producer, and spells as one.
        @test d.incumbent_producer == "`trim/out`" && d.producer == "root input `inner_a`"
    end

    @testset "the helpers address a transparent container's child by bare key (D-211)" begin
        group = PassedGroup((inner = faced(), trim = Gain(3.0)))
        @test input_wires(group) == ("inner_b" => "inner/b", "e" => "trim/e")
        @test output_wires(group) == ("inner/scaled" => "inner_scaled",)

        sim = Simulation(group; Δt_frame = 1//10)
        @test paths(sim.model.deployment.build.structure) == ["inner/s", "inner/g", "trim"]
        init!(sim, set(u = (inner_b = 1.0, e = 2.0)))
        @test signal(sim, "", :inner_scaled) === 2.0 * (3.0 * 2.0 - 1.0)
    end

    @testset "the feed-list idiom: one authored list, two declarations (§8.8, D-251)" begin
        # The two declarations are projections of the authored list, and neither
        # holds the shared names.
        @test fed_faces(ACT_FEEDS, "aero") == ("e", "a", "r")
        @test fed_faces(ACT_FEEDS, "ldg") == ("left_brake",)

        systems = Systems{:one}(ldg())
        @test local_wires(systems) == ("act/e" => "aero/e", "act/a" => "aero/a",
                                             "act/r" => "aero/r",
                                             "act/brake_left" => "ldg/left_brake")
        # What the list does not feed is what the boundary exposes: `alpha`, the
        # right brake, and the actuator's own hand-written `cmd`.
        @test input_wires(systems) == ("aero_alpha" => "aero/alpha",
                                         "ldg_right_brake" => "ldg/right_brake",
                                         "cmd" => "act/cmd")

        one_build = build(systems)
        @test isempty(warnings(one_build))
        @test one_build.structure.root_inputs ==
              [:aero_alpha, :ldg_right_brake, :cmd]
        # The four wires resolved: three actuator channels into `aero`, the fourth
        # into the gear's left brake, and the two unfed faces from the root.
        producers(structure, path, faces) =
            [face => terminal_producer(structure, (path, face)) for face in faces]
        @test producers(one_build.structure, "aero", (:e, :a, :r, :alpha)) ==
              [:e => ("act", :e), :a => ("act", :a), :r => ("act", :r),
               :alpha => ("", :aero_alpha)]
        @test producers(one_build.structure, "ldg/left", (:e,)) == [:e => ("act", :brake_left)]
        @test producers(one_build.structure, "ldg/right", (:e,)) ==
              [:e => ("", :ldg_right_brake)]

        sim = Simulation(systems; Δt_frame = 1//10)
        init!(sim, set(u = (aero_alpha = 0.5, ldg_right_brake = 1.0,
                            cmd = 2.0)))
        @test signal(sim, "", :wrench) === 6 * 2.0 + 0.5
        @test signal(sim, "ldg/left", :out) === 4 * 2.0
        @test signal(sim, "ldg/right", :out) === 1.0
        # `brake_right` is unwired under this list: an unconnected output, legal.
        @test signal(sim, "act", :brake_right) === 5 * 2.0

        # Adding a channel is one edit to the authored list. The new pair creates
        # the wire and removes the face from the input surface at the same time,
        # and the level builds with one root input fewer. The gear now has every
        # input face fed, so the `except` tuple names them all and the selection
        # keeps nothing — a legitimate empty selection, the warning D-251 makes it
        # rather than an error for exactly this case.
        two_build = @test_logs (:warn, r"^EmptyFaceSelection") build(Systems{:two}(ldg()))
        @test two_build.structure.root_inputs == [:aero_alpha, :cmd]
        d = only(warnings(two_build))
        @test d isa EmptyFaceSelection && d.path == "ldg" && d.selector === :except &&
              d.names == ["left_brake", "right_brake"]
        @test producers(two_build.structure, "ldg/right", (:e,)) == [:e => ("act", :brake_right)]

        # A mistyped destination stays loud. The walk evaluates the boundary before
        # the wires, so the `except` entry meets it first, fail-fast, with the
        # child's face list in hand.
        err = failure(() -> build(Systems{:typo}(ldg())))
        @test err isa DiagnosticError{UnknownFaceSelection}
        d = diagnostic(err)
        @test d.who == "input_passthrough" && d.path == "aero" &&
              d.reason === :unknown_names && d.names == ["ee"] &&
              d.candidates == ["e", "a", "r", "alpha"]
        # Nested, the path is the child's full path, not its name in the owner.
        err = failure(() -> build(Group((; sys = Systems{:typo}(ldg())))))
        @test err isa DiagnosticError{UnknownFaceSelection} && diagnostic(err).path == "sys/aero"
    end
end

# --- the walk's child lists (§9.7) ---------------------------------------------

function assembly_child_lists()
    @testset "a build derives each assembly's child list once, whatever its fan-out (§9.7)" begin
        # Every fanned endpoint resolves against the root's children, so a
        # derivation per endpoint would grow with the width. The first two builds
        # keep any one-time work out of the count, and each counted build starts
        # from a reset counter.
        narrow, wide = FannedLoops(4), FannedLoops(64)
        build(narrow); build(wide)
        derivations = map((narrow, wide)) do root
            FANNED_LOOPS_DERIVATIONS[] = 0
            build(root)
            FANNED_LOOPS_DERIVATIONS[]
        end
        @test derivations[1] == derivations[2]
    end

    @testset "value-equal assemblies keep their own paths (§9.7, §13.3)" begin
        # The walk's memo holds the two loops' faces under one key, and each
        # loop's output route still runs through its own children.
        structure = build(twin_loops()).structure
        for loop_path in ("a", "b")
            @test face_routes(structure, (loop_path, :y)) == [[(loop_path * "/plant", :y)]]
            @test face_routes(structure, ("", Symbol(loop_path, "_y"))) ==
                  [[(loop_path, :y), (loop_path * "/plant", :y)]]
        end
    end

    @testset "the structure keeps each assembly's child list, and a service derives none (§9.7, §13.3)" begin
        # One level row per assembly path and none for a primitive, each child
        # with the field that contributed it.
        fanned_build = build(FannedLoops(4))
        levels = fanned_build.structure.levels
        loop_paths = ["loops/l$i" for i in 1:4]
        @test [level.path for level in levels] == ["", loop_paths...]
        @test [child.segment for child in levels[1].children] == loop_paths
        @test [child.field for child in levels[1].children] == fill(:loops, 4)
        @test [child.segment for child in levels[2].children] == ["plant", "ctl", "sum"]

        # The service walk searches those lists, so a condition with a prefix per
        # loop and a mounted read set ask the root for its children no more.
        FANNED_LOOPS_DERIVATIONS[] = 0
        resolve_condition(combine((at(loop_path, at("plant", set(x = (q = SVector(0.1, 0.0),))))
                                   for loop_path in loop_paths)...), fanned_build)
        _compile_reads(at("loops/l2", reads(q = get_state("plant", :q))), fanned_build)
        @test FANNED_LOOPS_DERIVATIONS[] == 0
    end
end

# --- bare contracts (§6.1, §8.6, §8.8, §13.3, D-437) ----------------------------
# A bare input beside a named output, and an empty contract key, which is
# refused as a face name.
struct BareSink <: AbstractComponent end
x_init(::BareSink) = nothing
u_types(::BareSink) = Float64
y_types(::BareSink) = (y = Float64,)
y_feedthrough(::BareSink, (; u)) = (y = u,)

struct EmptyKeyed <: AbstractComponent end
x_init(::EmptyKeyed) = nothing
u_types(::EmptyKeyed) = (var"" = Float64,)
y_types(::EmptyKeyed) = (y = Float64,)
y_feedthrough(::EmptyKeyed, (; u)) = (y = only(u),)

struct SlashKeyed <: AbstractComponent end
x_init(::SlashKeyed) = nothing
u_types(::SlashKeyed) = (var"p/q" = Float64,)
y_types(::SlashKeyed) = (var"r/s" = Float64,)
y_feedthrough(::SlashKeyed, (; u)) = (var"r/s" = only(u),)

# A bare input beside an output its author named `u`: at a root the two collide.
struct UNamedOut <: AbstractComponent end
x_init(::UNamedOut) = nothing
u_types(::UNamedOut) = Float64
y_types(::UNamedOut) = (u = Float64,)
y_feedthrough(::UNamedOut, (; u)) = (u = u,)
# A container whose elements are bare on both sides, wired by their key segments.
struct BareRoster{U <: Tuple} <: AbstractComponent
    units::U
end
local_wires(::BareRoster)  = ("units/1/y" => "units/2/u",)
input_wires(::BareRoster)  = ("in" => "units/1/u",)
output_wires(::BareRoster) = ("units/2/y" => "y",)
# The same, its local wire's consumer the element alone.
struct BareRosterAlone{U <: Tuple} <: AbstractComponent
    units::U
end
local_wires(::BareRosterAlone)  = ("units/1/y" => "units/2",)
input_wires(::BareRosterAlone)  = ("in" => "units/1/u",)
output_wires(::BareRosterAlone) = ("units/2/y" => "y",)

function assembly_bare_contracts()
    @testset "a bare port's endpoint is `path/face`, the face `u` or `y` (§6.1, §8.6, D-437)" begin
        pair = Group((; r = BareRamp(), s = BareScale()); local_wires = ("r/y" => "s/u",),
                     output_wires = ("s/y" => "y",))
        structure = build(pair).structure
        @test only(structure.levels).wires == [("r", :y) => ("s", :u), ("s", :y) => ("", :y)]
        @test resolve_terminal(pair, "s/u") === (pair.children.s, "u")
        @test resolve_terminal(pair, "s") === (pair.children.s, "")
        @test input_faces(BareScale()) == ["u"] && output_faces(BareScale()) == ["y"]
        @test input_faces(BareRamp()) == String[] && output_faces(BareSink()) == ["y"]
        @test input_faces(EmptyKeyed()) == [""]      # the empty key lists as it is
        # A container element's key segment is the child segment, so
        # `units/1/u` is one level and addresses the element's bare input.
        structure = build(BareRoster((BareScale(), BareScale()))).structure
        @test only(structure.levels).wires == [("units/1", :y) => ("units/2", :u),
                                               ("", :in) => ("units/1", :u),
                                               ("units/2", :y) => ("", :y)]
        @test terminal_producer(structure, ("units/1", :u)) == ("", :in)
    end
    @testset "a one-segment endpoint names no port, refused with its side's faces (§8.6, D-437)" begin
        # At a bare child, a named child and an assembly, producer and consumer.
        diags = diagnostics(failure(() -> build(Group((; p = Plant(), s = BareScale());
                                                      local_wires = ("p" => "s/u", "s" => "p/u",
                                                                     "p/y" => "s", "s/y" => "p")))))
        unknown = [d for d in diags if d isa UnknownPort]
        @test Set((d.endpoint, d.path, d.spelling, d.port, d.candidates) for d in unknown) ==
              Set([(:source, "p", "p", nothing, [:y, :power]), (:destination, "s", "s", nothing, [:u]),
                   (:source, "s", "s", nothing, [:y]), (:destination, "p", "p", nothing, [:u])])
        d = first(d for d in diagnostics(failure(() -> build(Group((; l = bare_loop(), s = BareScale());
                                                                   local_wires = ("l" => "s/u",)))))
                  if d isa UnknownPort)
        @test (d.endpoint, d.path, d.port, d.candidates) == (:source, "l", nothing, [:x])
        # A container element's key segment alone names no port either.
        d = first(d for d in diagnostics(failure(() -> build(BareRosterAlone((BareScale(), BareScale())))))
                  if d isa UnknownPort)
        @test (d.endpoint, d.path, d.spelling, d.port, d.candidates) ==
              (:destination, "units/2", "units/2", nothing, [:u])
        # Two segments naming nothing: the list in hand is both sides' faces.
        d = first(d for d in diagnostics(failure(() -> build(Group((; k = BareSink(), s = BareScale());
                                                                   local_wires = ("k/zz" => "s/u",)))))
                  if d isa UnknownPort)
        @test (d.path, d.spelling, d.port, d.candidates) == ("k", "k/zz", :zz, [:u, :y])
        # The input face named as a producer is a direction conflict.
        d = first(d for d in diagnostics(failure(() -> build(Group((; k = BareSink(), s = BareScale());
                                                                   local_wires = ("s/u" => "k/u",)))))
                  if !(d isa UnconnectedInput))
        @test d isa FaceDirectionConflict && d.found === :input && d.wanted === :producer
        # An empty endpoint, or one ending in `/`, names no terminal.
        diags = diagnostics(failure(() -> build(Group((; r = BareRamp(), s = BareScale());
                                                      local_wires = ("r/" => "s/u", "" => "s/u")))))
        @test count(d -> d isa PathResolution && d.reason === :not_a_terminal, diags) == 2
        # Its path is the level that declares the wire, never the spelling.
        diags = diagnostics(failure(() -> build(Group((; inner = Group((; r = BareRamp(), s = BareScale());
                                                                       local_wires = ("r/" => "s/u", "zz/y" => "s/u")))))))
        @test [(path(d), d.spelling, d.reason) for d in diags if d isa PathResolution] ==
              [("inner", "r/", :not_a_terminal), ("inner", "zz/y", :unknown_child)]
    end
    @testset "a face name is never empty, an empty contract key included (§8.6, D-437)" begin
        diags = diagnostics(failure(() -> build(Group((; r = BareRamp(), e = EmptyKeyed());
                                                      local_wires = ("r/y" => "e/",)))))
        @test any(d -> d isa IllegalName && d.path == "e" && d.name == "" && d.site === :contract,
                  diags)
        d = only(diagnostics(failure(() -> build(Group((; s = BareScale()); input_wires = ("" => "s/u",),
                                                       output_wires = ("s/y" => "y",))))))
        @test d isa IllegalName && d.path == "" && d.name == "" && d.site === :face
    end
    @testset "a contract key holds no `/`, at the root and below it (§8.6, D-046)" begin
        for (model, at_path) in ((SlashKeyed(), ""), (single(SlashKeyed()), "c"))
            illegal = filter(d -> d isa IllegalName, diagnostics(failure(() -> build(model))))
            @test [(d.path, d.name, d.site) for d in illegal] ==
                  [(at_path, "p/q", :contract), (at_path, "r/s", :contract)]
        end
    end
    @testset "the passthrough labels a bare face as any other (§8.8, D-437)" begin
        world = Group((; gain = BareScale(), loop = Group((; flow = BareFlow());
                                                          input_wires = ("u" => "flow/u",))))
        @test input_passthrough(world, "gain") == ("gain_u" => "gain/u",)
        @test output_passthrough(world, "gain") == ("gain/y" => "gain_y",)
        @test output_passthrough(world, "gain"; prefix = "k") == ("gain/y" => "k_y",)
        @test input_passthrough(world, "gain"; prefix = "") == ("u" => "gain/u",)
        @test output_passthrough(world, "gain"; prefix = "") == ("gain/y" => "y",)
        @test input_passthrough(world, "loop") == ("loop_u" => "loop/u",)
        # Both helpers over one child bare on both sides collide on nothing.
        rig = Group((; gain = BareScale()); input_wires = input_passthrough(Group((; gain = BareScale())), "gain"),
                    output_wires = output_passthrough(Group((; gain = BareScale())), "gain"))
        @test build(rig).structure.root_inputs == [Symbol("gain_u")]
        rig = Group((; gain = BareScale());
                    input_wires = input_passthrough(Group((; gain = BareScale())), "gain"; prefix = ""),
                    output_wires = output_passthrough(Group((; gain = BareScale())), "gain"; prefix = ""))
        @test build(rig).structure.root_inputs == [:u]
    end
    @testset "at a primitive root, a bare input is the root input `u` and two bare contracts collide on nothing (§8.2, §8.6, D-210, D-437)" begin
        root = build(BareSink())
        @test root.structure.root_inputs == [:u]
        @test haskey(activation(root, Float64).layout.addr, ("", :u))
        root = build(BareScale())
        @test root.structure.root_inputs == [:u]
        @test Set(k for k in keys(activation(root, Float64).layout.addr)) == Set([("", :u), ("", :y)])
        sim = Simulation(root; Δt_frame = 1//100)
        init!(sim, set(u = (u = 1.5,)))
        @test signal(sim, "") == -3.0 && signal(sim, "", :u) == 1.5
        # A named key `u` beside a bare `u_types` collides as any shared key.
        d = only(diagnostics(failure(() -> build(UNamedOut()))))
        @test d isa FaceNameCollision && d.site === :root && d.faces == ["u"]
        # A bare output at the root is legal, its face `y`.
        root = build(BareRamp())
        @test isempty(root.structure.root_inputs) && haskey(activation(root, Float64).layout.addr, ("", :y))
    end
end

# --- every declared name is an identifier (§8.2, §8.5, §8.6) -------------------
# A child name, a face, a contract key and a store key are each a name a path or
# a leaf address mentions, so each is a Julia identifier, `Base.isidentifier` as
# it stands, and the build refuses any other as `IllegalName`, collected with
# the rest of its pass.

struct NameKeyed{K <: NamedTuple} <: AbstractComponent   # a keyed container's keys are child segments
    units::K
end
local_wires(::NameKeyed) = ()

struct VarChild <: AbstractComponent                     # a component field named by `var"..."`
    var"my counter"::TickCounter
end
VarChild() = VarChild(TickCounter())
local_wires(::VarChild) = ()

struct VarRoster <: AbstractComponent                    # ...and a container field
    var"my units"::Tuple{TickCounter,TickCounter}
end
VarRoster() = VarRoster((TickCounter(), TickCounter()))
local_wires(::VarRoster) = ()

struct TransparentTuple{U <: Tuple} <: AbstractComponent  # a tuple declared name-transparent
    units::U
end
local_wires(::TransparentTuple) = ()
transparent_container(::TransparentTuple) = :units

# A transparent field's own name, which the rate declaration's sugar keys on
# (§8.7): one that reads as a path, and one with a space.
struct SlashTransparent{U <: NamedTuple} <: AbstractComponent
    var"a/b"::U
end
local_wires(::SlashTransparent) = ()
transparent_container(::SlashTransparent) = Symbol("a/b")

struct SpacedTransparent{U <: NamedTuple} <: AbstractComponent
    var"my units"::U
end
local_wires(::SpacedTransparent) = ()
transparent_container(::SpacedTransparent) = Symbol("my units")

struct OddContract <: AbstractComponent end
x_init(::OddContract) = nothing
u_types(::OddContract) = (var"a.b" = Float64, var"1" = Float64)
y_types(::OddContract) = (var"true" = Float64, var"a b" = Float64)
y_feedthrough(::OddContract, (; u)) = (var"true" = 1.0, var"a b" = 1.0)

struct OddStores <: AbstractComponent end
s_init(::OddStores) = (var"q r" = 1, var"true" = 2)
y_types(::OddStores) = (n = Int,)
y_state(::OddStores, (; s)) = (n = 1,)
s_update(::OddStores, (; s)) = s

struct OddModes <: AbstractComponent end
x_init(::OddModes) = (var"1" = 0.0,)
m_init(::OddModes) = (var"a/b" = false,)
y_types(::OddModes) = (y = Float64,)
y_state(::OddModes, _) = (y = 0.0,)
x_deriv(::OddModes, _) = (var"1" = 0.0,)

struct WellNamed <: AbstractComponent end                # names `Base.isidentifier` admits
x_init(::WellNamed) = (θ = 0.0, ω_eb_b = 0.0)
m_init(::WellNamed) = (var"x!" = false,)
u_types(::WellNamed) = (var"x′" = Float64,)
y_types(::WellNamed) = (a₊b = Float64,)
y_feedthrough(::WellNamed, (; u)) = (a₊b = u.var"x′",)
x_deriv(::WellNamed, _) = (θ = 0.0, ω_eb_b = 0.0)

function assembly_identifier_names()
    @testset "every declared name is an identifier, refused at build as `IllegalName` (§8.2, §8.5, §8.6)" begin
        # A child name, here a `Group` key, in the cases a path or an address misreads.
        for key in ("a b", "a/b", "a.b", "1", "true")
            d = only(diagnostics(failure(() -> build(Group(NamedTuple{(Symbol(key),)}((TickCounter(),)))))))
            @test d isa IllegalName && (d.path, d.site, d.name, d.declaration) == ("", :child, key, :children)
        end
        # A key of a keyed container, and a component field and a container field
        # named by `var"..."`, each a path segment.
        d = only(diagnostics(failure(() -> build(NameKeyed((var"a.b" = TickCounter(),))))))
        @test d isa IllegalName && (d.site, d.name, d.declaration) == (:child, "a.b", :units)
        for (model, name) in ((VarChild(), "my counter"), (VarRoster(), "my units"))
            d = only(diagnostics(failure(() -> build(model))))
            @test d isa IllegalName && (d.site, d.name, d.declaration) == (:child, name, Symbol(name))
        end
        # A transparent field's name is no path segment, but the rate
        # declaration's sugar keys on it (§8.7), so it is checked as a child's is.
        named_units = (left = TickCounter(), right = TickCounter())
        for (model, name) in ((SlashTransparent(named_units), "a/b"), (SpacedTransparent(named_units), "my units"))
            d = only(diagnostics(failure(() -> build(model))))
            @test d isa IllegalName && (d.path, d.site, d.name, d.declaration) == ("", :child, name, Symbol(name))
        end
        # A tuple container's index is the one segment that is no name, behind its field.
        @test paths(build(TupleRoster((Gain(2.0), Gain(3.0)))).structure) == ["units/1", "units/2"]
        # A transparent tuple would name its children by index alone, so the
        # declaration is refused, the empty tuple too, by its type.
        for units in ((TickCounter(), TickCounter()), ())
            d = only(diagnostics(failure(() -> build(TransparentTuple(units)))))
            @test d isa TransparentContainerUnknown && d.reason === :tuple && d.field === :units &&
                  d.candidates == Symbol[]
        end

        # A face on either side, a root face among them, and one below the root.
        illegal = filter(d -> d isa IllegalName,
                         diagnostics(failure(() -> build(Group((; g = Gain(1.0)); input_wires = ("1st" => "g/e",),
                                                               output_wires = ("g/out" => "g.out",))))))
        @test [(d.path, d.site, d.name, d.declaration) for d in illegal] ==
              [("", :face, "1st", :input_wires), ("", :face, "g.out", :output_wires)]
        nested = Group((; inner = Group((; g = Gain(1.0)); input_wires = ("e" => "g/e",),
                                        output_wires = ("g/out" => "true",)));
                       input_wires = ("e" => "inner/e",))
        d = only(filter(d -> d isa IllegalName, diagnostics(failure(() -> build(nested)))))
        @test (d.path, d.site, d.name, d.declaration) == ("inner", :face, "true", :output_wires)

        # A contract key of `u_types` and of `y_types`, at a primitive root, where
        # the input keys are the root faces, and below it.
        for (model, at_path) in ((OddContract(), ""), (single(OddContract()), "c"))
            illegal = filter(d -> d isa IllegalName, diagnostics(failure(() -> build(model))))
            @test [(d.path, d.site, d.name, d.declaration) for d in illegal] ==
                  [(at_path, :contract, "a.b", :u_types), (at_path, :contract, "1", :u_types),
                   (at_path, :contract, "true", :y_types), (at_path, :contract, "a b", :y_types)]
        end

        # A store key of `x_init`, `s_init` and `m_init`.
        for (model, expected) in ((OddStores(), [("q r", :s_init), ("true", :s_init)]),
                                  (OddModes(), [("1", :x_init), ("a/b", :m_init)]))
            illegal = filter(d -> d isa IllegalName, diagnostics(failure(() -> build(model))))
            @test [(d.site, d.name, d.declaration) for d in illegal] == [(:store, n, s) for (n, s) in expected]
        end

        # What `Base.isidentifier` admits builds at every site.
        well_named = build(Group((; θ = WellNamed()); input_wires = ("x′" => "θ/x′",),
                                 output_wires = ("θ/a₊b" => "end",)))
        @test well_named.structure.root_inputs == [Symbol("x′")] && paths(well_named.structure) == ["θ"]
    end
end

function test_assembly()
    assembly_class()
    assembly_container_children()
    assembly_transparent_containers()
    assembly_identifier_names()
    assembly_paths()
    assembly_wires()
    assembly_two_level()
    assembly_levels()
    assembly_rate_chains()
    assembly_obligations()
    assembly_primitives()
    assembly_child_lists()
    assembly_bare_contracts()
end
