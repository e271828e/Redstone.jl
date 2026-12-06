# --- every declared name is an identifier (§7.3, §8.5, §8.6) -------------------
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
    @testset "every declared name is an identifier, refused at build as `IllegalName` (§7.3, §8.5, §8.6)" begin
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

