# --- the signal table (§9.7, §8.2, §7.3, D-162, D-263) ------------------------
# Cells are flattened by the §7.1 leaf walk into one contiguous block per
# element type, so what this file asserts is which blocks a model ends up with
# and what an address into them costs. Two routes make a cell span several: a
# leaf whose eltype is not the activation scalar, and a leaf deliberately pinned
# off it. The offsets live in the address's fields, which is what lets instances
# of one component type share one compiled body. The workspace (§7.3) is here
# too, by contrast: it is the one home deliberately *not* a store.

# A deliberately pinned leaf (D-263): `frozen` is declared `Pinned{Float64}`, so
# it must not follow the activation scalar.
struct PinnedLeaf <: AbstractComponent end
x_init(::PinnedLeaf) = nothing
y_types(::PinnedLeaf) = (a = Float64, frozen = Pinned{Float64})
y_state(::PinnedLeaf, (; t)) = (a = t, frozen = 2.0)

# The eltypes a model's cells sit under. Every table holds the common eltypes'
# blocks, empty or not (§9.7).
filled(model) = Set(key for (key, block) in pairs(model.exec.table.blocks) if !isempty(block))
filled(sim::Simulation) = filled(sim.model)

function table_pinned_leaf()
    @testset "a pinned leaf lives in its own block (D-162, D-263)" begin
        # Nominally the pin and the activation scalar coincide: one block.
        sim = Simulation(single(PinnedLeaf()); Δt_frame = 1//100)
        @test filled(sim) == Set([_cell_key(Float64)])
        # Off nominal the pin keeps a `Float64` block of its own beside the `Dual`
        # one, rather than being flattened into it as a zero-partial.
        dual_model = Model(single(PinnedLeaf()), D8; Δt_frame = 1//100)
        @test filled(dual_model) == Set([_cell_key(D8), _cell_key(Float64)])
        init!(dual_model)
        @test signal(dual_model, "c", :a) isa D8
        @test signal(dual_model, "c", :frozen) isa Float64
        @test signal(dual_model, "c", :frozen) == 2.0  # a stored constant, not a computed product
    end
end

# Mixed-leaf cells (§8.2's leaf walk): the ordinary route, an `Int` leaf
# beside `T` leaves, and a pinned `Float64` a declared struct fixes as a field
# type, which the walk never reaches (D-263). The cell spans one block per
# leaf eltype; its address carries one cursor per eltype as an `NTuple` field
# (D-162's C2M point).
struct TaggedValue{T}
    v::T
    n::Int
end
struct MixedCell <: AbstractComponent end
x_init(::MixedCell) = nothing
y_types(::MixedCell) = (out = TaggedValue{Float64},)
y_state(::MixedCell, (; t)) = (out = TaggedValue(t, 1),)

struct PinnedPair{T}
    a::T
    ref::Float64
end
struct PinnedInside <: AbstractComponent end
x_init(::PinnedInside) = nothing
y_types(::PinnedInside) = (out = PinnedPair{Float64},)
y_state(::PinnedInside, (; t)) = (out = PinnedPair(t, 2.0),)

function table_mixed_cell()
    @testset "a mixed-leaf cell lays out across its eltypes' blocks (§8.2, D-162)" begin
        # The Int leaf beside T: mixed at every activation. The tag must come back
        # as a stored `Int`, not a converted double in the `T` block.
        sim = Simulation(single(MixedCell()); Δt_frame = 1//100)
        @test filled(sim) == Set([_cell_key(Float64), _cell_key(Int)])
        init!(sim)
        out = signal(sim, "c", :out)
        @test out isa TaggedValue{Float64} && out.n === 1
        integrate!(sim.model, 1e-2)
        @test allocated_bytes(integrate!, sim.model, 1e-2) == 0

        # The pinned leaf inside a declared struct (D-263): homogeneous at nominal
        # (K = 1), mixed off it — same declaration, and at `Dual` the `T` half
        # walks while `ref` stays a pinned `Float64` in its own block.
        sim = Simulation(single(PinnedInside()); Δt_frame = 1//100)
        @test filled(sim) == Set([_cell_key(Float64)])
        dual_model = Model(single(PinnedInside()), D8; Δt_frame = 1//100)
        @test filled(dual_model) == Set([_cell_key(D8), _cell_key(Float64)])
        init!(dual_model)
        out = signal(dual_model, "c", :out)
        @test out isa PinnedPair{D8}
        @test out.a isa D8 && out.ref === 2.0
    end
end

# --- the discrete tier's own cells (§7.3) -------------------------------------

function table_discrete_cells()
    @testset "discrete state and modes live outside the buffer (§7.3)" begin
        sim = Simulation(Group((; counter = TickCounter(), moded = ModedSource()));
                         Δt_frame = 1//10, Δt_base = 1//10)
        # The flat buffer is continuous state only; the counter's `Int` is in its
        # own store, and no store mirrors another.
        @test isempty(sim.model.exec.xbuf)
        @test state(sim, "counter") === (n = 0,)
        @test modes(sim, "moded") === (phase = IDLE,)

        # `Int` and `Bool` cells force their own blocks, first exercised here.
        # The field names are the eltypes' fully-qualified spellings
        # (`_cell_key`), which is the one spelling a `@generated` gather and a
        # plain `compile` agree on.
        @test filled(sim) ==
              Set([_cell_key(Int), _cell_key(Bool), _cell_key(Float64)])

        init!(sim)
        @test state(sim, "counter") === (n = 1,)   # boundary zero is a tick
        @test signal(sim, "counter", :n) === 0       # the cell holds what it published
        @test signal(sim, "counter", :even) === true
        run!(sim; t_end = 0.5)
        # Six boundaries: zero, then one per step. The store leads the cell by one,
        # the update having run after the output stage at each of them.
        @test state(sim, "counter") === (n = 6,)
        @test signal(sim, "counter", :n) === 5
    end
end

# --- the reads on a bad path (§7.3, Appendix B, D-440) --------------------------

function table_read_refusals()
    @testset "a value read refuses an unknown path as `PathResolution` and an unknown name as an unlabeled `ReadResolution` (D-440, D-488)" begin
        sim = Simulation(Group((; counter = TickCounter(), moded = ModedSource())); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim)
        snapshot = latest(sim)
        for read in (() -> signal(sim, "counterr", :n), () -> state(sim, "counterr"),
                     () -> modes(sim, "counterr"), () -> signal(snapshot, "counterr", :n),
                     () -> signal(sim.model, "counterr"))
            err = try read(); nothing catch e; e end
            @test err isa DiagnosticError
            d = diagnostic(err)
            @test d isa PathResolution && d.reason === :unknown_child
            @test d.spelling == "counterr" && d.segment == "counterr"
            @test d.owner == "the root component" && d.candidates == ["counter", "moded"]
        end
        # `state` refuses the path under its own name.
        @test diagnostic(failure(() -> state(sim, "counterr"))).entry == "`state`"
        # A deep typo stops at the longest known prefix and lists its children.
        err = try state(sim, "counter/n"); nothing catch e; e end
        @test diagnostic(err).owner == "`counter`" && diagnostic(err).candidates == String[]
        # An unknown name on a known component lists the signals the table holds there.
        for read in (() -> signal(sim, "counter", :m), () -> signal(snapshot, "counter", :m))
            d = diagnostic(failure(read))
            @test d isa ReadResolution && d.label === nothing && d.reason === :undeclared
            @test d.declares === :signal && d.field === :m && :even in d.candidates
            @test d.selector == "signal(\"counter\", :m)"
        end
        d = diagnostic(failure(() -> signal(sim, "", :m)))     # the root has no root input `m`
        @test d isa ReadResolution && d.reason === :undeclared && d.path == ""
        # A component with no store of the kind reads `nothing`, never a `MethodError`.
        @test modes(sim, "counter") === nothing
        @test state(sim, "moded") === nothing
        @test modes(sim, "moded") === (phase = IDLE,)
    end
end

# A primitive that only consumes, so the signal table holds no port of its own.
struct PortlessSink <: AbstractComponent end
s_init(::PortlessSink) = (n = 0,)
u_types(::PortlessSink) = (a = Float64,)
s_update(::PortlessSink, (; s)) = (n = s.n + 1,)

function table_portless_reads()
    @testset "a real component with no port or store is named as such, never as an unknown path (Appendix B, D-440)" begin
        faceless = Group((; k = Constant(1.0), g = Gain(2.0)); local_wires = ("k/y" => "g/e",))
        root = Group((; inner = faceless, sink = PortlessSink());
                     input_wires = ("in" => "sink/a",))
        sim = Simulation(root; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        snapshot = latest(sim)
        # The names in hand are the path's inputs, which `signal` reads (D-516).
        for (path, inputs) in (("inner", Symbol[]), ("sink", [:a])),
                read in (() -> signal(sim, path, :nope), () -> signal(snapshot, path, :nope),
                         () -> signal(sim.model, path, :nope))
            d = diagnostic(failure(read))
            @test d isa ReadResolution && d.reason === :undeclared && d.candidates == inputs
        end
        # A name left out at a component with no bare output is the shape's refusal.
        @test [(d.reason, d.declares) for d in (diagnostic(failure(() -> signal(sim, path)))
                                                for path in ("inner", "sink"))] ==
              [(:port_shape, :assembly_face), (:port_shape, :signal)]
        # An assembly is a component with no store of either kind.
        @test state(sim, "inner") === nothing && modes(sim, "inner") === nothing
        @test state(sim, "") === nothing && modes(sim, "") === nothing
        @test modes(sim, "sink") === nothing && state(sim, "sink") == (n = 1,)
        @test state(sim, "inner/g") === nothing
        # A typo below an assembly stops at the assembly, whose children it lists
        # as declared.
        for read in (() -> signal(sim, "inner/zz", :y), () -> state(sim, "inner/zz"),
                     () -> modes(sim, "inner/zz"), () -> signal(snapshot, "inner/zz", :y))
            d = diagnostic(try read(); nothing catch e; e end)
            @test d isa PathResolution && d.reason === :unknown_child && d.segment == "zz"
            @test d.owner == "`inner`" && d.candidates == ["k", "g"]
        end
        # A sibling of a portless component lists it among the root's children.
        d = diagnostic(try signal(snapshot, "sinkk", :y); nothing catch e; e end)
        @test d isa PathResolution && d.owner == "the root component" &&
              d.candidates == ["inner", "sink"]
    end
end

# --- the workspace, the home that is not a store (§7.3) -----------------------

function table_workspace()
    @testset "the workspace is scratch, on both tiers (§7.3)" begin
        sim = Simulation(Group((; sm = Smoother(0.5), src = ModedSource(), wg = WorkGain(2.0));
                               local_wires = ("src/out" => "sm/a",
                                        "src/out" => "sm/b",
                                        "src/out" => "wg/in"));
                         Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim)
        @test signal(sim, "wg", :out) == 0.0      # 2 × the idle-phase constant
        run!(sim; t_end = 0.3)
        @test state(sim, "sm").v isa SVector{2,Float64}

        # Allocation is what the idiom is for: in-place math on scratch, an isbits
        # snapshot into the store, and nothing on the measured path.
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(1)
            @test allocated_bytes(body) == 0
            @test allocated_bytes(body, 1) == 0
        end
    end
end


# --- the capture past Base's tuple-`map` threshold (§9.8, D-289) ---------------

function table_wide_capture()
    @testset "a capture past 32 blocks keeps its concrete type (§9.8, D-289)" begin
        # `map` over a tuple of 32 or more returns a type that is not concrete
        # and dispatches per element, so the capture is a generated unroll.
        wide = SignalTable(NamedTuple{ntuple(k -> Symbol(:e, k), 33)}(
            ntuple(k -> [zero(SVector{k, Float64})], 33)))
        captured = @inferred capture_table(wide)
        @test typeof(captured) === typeof(wide)
        @test all(captured.blocks[k] == wide.blocks[k] &&
                  captured.blocks[k] !== wide.blocks[k] for k in 1:33)
    end
end

# --- one compiled body per component type (D-162) -----------------------------

function table_shared_bodies()
    @testset "instances of one component type share one compiled body (D-162)" begin
        # Two independent loops, each a sub-assembly of one root: eight components,
        # still one entry type per stage per component type — the table's addressing
        # keeps offsets in fields. The root's one face fans out to both.
        two = Group((; a = feedback_model(), b = feedback_model(k = 3.0));
                    input_wires = ("ref" => ("a/ref", "b/ref"),))
        sim = Simulation(two; Δt_frame = 1//100)
        types(body) = unique(typeof(e) for e in walked(body))
        @test length(types(sim.model.exec.bodies.sweep_1)) == 1     # two Plants, one y_state body
        @test length(types(sim.model.exec.bodies.sweep_2)) == 3    # Plant, Gain, Sum
        @test length(types(sim.model.exec.bodies.rhs)) == 1

        # The discrete tier keeps the property: a state store is a `Ref` whose
        # *type* every instance of a component type shares, so the store lives in a
        # field and two counters still compile to one `s_update` body.
        counters = Simulation(Group((; c1 = TickCounter(), c2 = TickCounter()));
                              Δt_frame = 1//10, Δt_base = 1//10)
        @test length(walked(counters.model.exec.bodies.ticks)) == 2
        @test length(types(counters.model.exec.bodies.ticks)) == 1
        @test length(types(counters.model.exec.bodies.sweep_1)) == 1
        # And one table type over the common eltypes, whichever a model uses
        # (D-162), an enum stored as its integer.
        geared = Simulation(single(Constant(up)); Δt_frame = 1//100)
        @test typeof(counters.model.exec.table) === typeof(sim.model.exec.table) ===
              typeof(geared.model.exec.table)
        @test filled(geared) == Set([_cell_key(Int32)])
        # `Gear` has no instance at zero, and its cell holds one before `init!`.
        @test signal(geared, "c") === up
    end
end

# A `s_update` that widens its own store: the discrete world is pinned, so
# this is an error rather than a silent conversion at the store assignment.
struct WidenedUpdate <: AbstractComponent end
s_init(::WidenedUpdate) = (n = 0,)
y_types(::WidenedUpdate) = (n = Int,)
y_state(::WidenedUpdate, (; s)) = (n = s.n,)
s_update(::WidenedUpdate, (; s)) = (n = s.n + 0.5,)

# A `s_update` that drops a field, and one that spells them in another order on
# the branch the probe does not take.
struct ShortUpdate <: AbstractComponent end
s_init(::ShortUpdate) = (n = 0, v = 0.0)
y_types(::ShortUpdate) = (n = Int,)
y_state(::ShortUpdate, (; s)) = (n = s.n,)
s_update(::ShortUpdate, (; s)) = (n = s.n,)

struct PermutedUpdate <: AbstractComponent end
s_init(::PermutedUpdate) = (n = 0, v = 0.0)
y_types(::PermutedUpdate) = (n = Int,)
y_state(::PermutedUpdate, (; s)) = (n = s.n,)
s_update(::PermutedUpdate, (; s)) =
    iseven(s.n) ? (n = s.n + 1, v = s.v + 0.5) : (v = s.v + 0.5, n = s.n + 1)

function table_successor_type()
    @testset "a discrete successor holds the store's fields at its own types (§9.5)" begin
        d = only(diagnostics(failure(() -> build(single(WidenedUpdate())))))
        @test d isa ConformanceFailure && d.what == "s_update" && d.reason === :field_type &&
              d.shape === :s_init && d.field === :n && d.observed === Float64 &&
              d.declared === Int
        d = only(diagnostics(failure(() -> build(single(ShortUpdate())))))
        @test d isa ConformanceFailure && d.what == "s_update" && d.reason === :field_set &&
              d.shape === :s_init && d.observed_fields == [:n] && d.declared_fields == [:n, :v]
    end

    @testset "a discrete successor's fields pair by name, in any order (§9.5, D-151)" begin
        sim = Simulation(single(PermutedUpdate()); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim)
        step!(sim; frames = 3)
        @test state(sim, "c") === (n = 4, v = 2.0)
        ticks = phase_bodies(sim).ticks
        ticks(0)
        @test allocated_bytes(ticks, 0) == 0
    end
end

# The table holds isbits values alone (§4.1, §9.7, D-518): bulk data lives on
# the instance of each consumer, and an enum's block starts at its first
# instance, so no block starts uninitialized.
function table_bits_only()
    @testset "bulk data lives on the instance of each consumer, and the table holds numbers alone (§4.4, §9.7, D-518)" begin
        grid = height_field()
        sim = Simulation(grid_model(grid); Δt_frame = 1//10, Δt_base = 1//10)
        @test filled(sim) == Set([_cell_key(Float64)])

        # The build copies no instance: both consumers hold the one grid the
        # function that builds the tree loaded.
        held = [entry.instance.terrain for entry in sim.model.deployment.build.structure.components
                if entry.instance isa Query]
        @test length(held) == 2 && all(field -> field === grid && field.z === grid.z, held)

        # Each joins the varying datum it receives with the grid it holds.
        init!(sim)
        @test signal(sim, "src", :terrain) === OffsetField(1.0, 0.5)
        @test signal(sim, "left", :h) == signal(sim, "right", :h) == 1.0 + 1.0 + 2

        # The datum follows the scalar, and the grid is read as loaded, so the
        # consumer's output carries the datum's partials.
        dual_model = Model(build(grid_model(grid)), D8; Δt_frame = 1//10, Δt_base = 1//10)
        init!(dual_model)
        @test signal(dual_model, "src", :terrain) isa OffsetField{D8}
        @test signal(dual_model, "left", :h) isa D8

        # The sweeps allocate nothing, the stage that wraps the grid included.
        bodies_allocate_nothing(sim)

        # A replay of the trace reproduces the consumer's output, the grid read
        # off the instances the twin holds.
        run!(sim; t_end = 0.5)
        trc = trace(sim)
        twin = Simulation(grid_model(grid); Δt_frame = 1//10, Δt_base = 1//10)
        init!(twin)
        replay!(twin, trc)
        @test signal(twin, "left", :h) == signal(sim, "left", :h)
    end

    @testset "a real's block starts at zero and an enum's at its first instance (§9.7, D-518)" begin
        # `Gear` numbers its instances from 1, so a zeroed block would hold no
        # instance at all.
        @test Int(first(instances(Gear))) == 1
        blocks = initial_blocks([Float64 => 2, Gear => 3, Int => 1, StopFlag => 2])
        @test blocks[_cell_key(Float64)] == [0.0, 0.0] && blocks[_cell_key(Int)] == [0]
        @test blocks[_cell_key(Gear)] == [up, up, up]
        @test blocks[_cell_key(StopFlag)] == [NO_STOP, NO_STOP]
    end
end

function test_table()
    table_pinned_leaf()
    table_mixed_cell()
    table_discrete_cells()
    table_read_refusals()
    table_portless_reads()
    table_workspace()
    table_wide_capture()
    table_shared_bodies()
    table_successor_type()
    table_bits_only()
end
