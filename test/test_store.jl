# --- the signal table (§9.7, §8.2, §7.3, D-162, D-263) ------------------------
# Cells are flattened by the §7.1 leaf walk into one contiguous buffer per
# element type, so what this file asserts is which buffers a model ends up with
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

function store_pinned_leaf()
    @testset "a pinned leaf lives in its own store (D-162, D-263)" begin
        # Nominally the pin and the activation scalar coincide: one buffer.
        sim = Simulation(single(PinnedLeaf()); Δt_frame = 1//100)
        @test keys(sim.model.exec.store.stores) === (_cell_key(Float64),)
        # Off nominal the pin keeps a `Float64` buffer of its own beside the `Dual`
        # one, rather than being flattened into it as a zero-partial.
        dual_model = Model(single(PinnedLeaf()), D8; Δt_frame = 1//100)
        @test Set(keys(dual_model.exec.store.stores)) == Set([_cell_key(D8), _cell_key(Float64)])
        init!(dual_model)
        @test signal(dual_model, "c", :a) isa D8
        @test signal(dual_model, "c", :frozen) isa Float64
        @test signal(dual_model, "c", :frozen) == 2.0  # a stored constant, not a computed product
    end
end

# Mixed-leaf cells (§8.2's leaf walk): the ordinary route, an `Int` leaf
# beside `T` leaves, and a pinned `Float64` a declared struct fixes as a field
# type, which the walk never reaches (D-263). The cell spans one buffer per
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

function store_mixed_cell()
    @testset "a mixed-leaf cell lays out across its eltypes' buffers (§8.2, D-162)" begin
        # The Int leaf beside T: mixed at every activation. The tag must come back
        # as a stored `Int`, not a converted double in the `T` buffer.
        sim = Simulation(single(MixedCell()); Δt_frame = 1//100)
        @test Set(keys(sim.model.exec.store.stores)) == Set([_cell_key(Float64), _cell_key(Int)])
        init!(sim)
        out = signal(sim, "c", :out)
        @test out isa TaggedValue{Float64} && out.n === 1
        integrate!(sim, 1e-2)
        @test @ballocated(integrate!($sim, 1e-2)) == 0

        # The pinned leaf inside a declared struct (D-263): homogeneous at nominal
        # (K = 1), mixed off it — same declaration, and at `Dual` the `T` half
        # walks while `ref` stays a pinned `Float64` in its own buffer.
        sim = Simulation(single(PinnedInside()); Δt_frame = 1//100)
        @test keys(sim.model.exec.store.stores) === (_cell_key(Float64),)
        dual_model = Model(single(PinnedInside()), D8; Δt_frame = 1//100)
        @test Set(keys(dual_model.exec.store.stores)) == Set([_cell_key(D8), _cell_key(Float64)])
        init!(dual_model)
        out = signal(dual_model, "c", :out)
        @test out isa PinnedPair{D8}
        @test out.a isa D8 && out.ref === 2.0
    end
end

# --- the discrete tier's own cells (§7.3) -------------------------------------

function store_discrete_cells()
    @testset "discrete state and modes live outside the buffer (§7.3)" begin
        sim = Simulation(Group((; counter = TickCounter(), moded = ModedSource()));
                         Δt_frame = 1//10, Δt_base = 1//10)
        # The flat buffer is continuous state only; the counter's `Int` is in its
        # own store, and no store mirrors another.
        @test isempty(sim.model.exec.xbuf)
        @test state(sim, "counter") === (n = 0,)
        @test modes(sim, "moded") === (phase = :idle,)

        # `Int` and `Bool` cells force their own buffers — the plural in
        # "per-eltype stores", first exercised here. The field names are the
        # eltypes' fully-qualified spellings (`_cell_key`), which is the one
        # spelling a `@generated` gather and a plain `compile` agree on.
        @test Set(keys(sim.model.exec.store.stores)) ==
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

function store_read_refusals()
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
        @test modes(sim, "moded") === (phase = :idle,)
    end
end

# A primitive that only consumes, so the signal table holds no port of its own.
struct PortlessSink <: AbstractComponent end
s_init(::PortlessSink) = (n = 0,)
u_types(::PortlessSink) = (a = Float64,)
s_update(::PortlessSink, (; s)) = (n = s.n + 1,)

function store_portless_reads()
    @testset "a real component with no port or store is named as such, never as an unknown path (Appendix B, D-440)" begin
        faceless = Group((; k = Constant(1.0), g = Gain(2.0)); local_wires = ("k/y" => "g/e",))
        root = Group((; inner = faceless, sink = PortlessSink());
                     input_wires = ("in" => "sink/a",))
        sim = Simulation(root; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        snapshot = latest(sim)
        for path in ("inner", "sink"), read in (() -> signal(sim, path, :nope), () -> signal(snapshot, path, :nope),
                                                () -> signal(sim.model, path, :nope))
            d = diagnostic(failure(read))
            @test d isa ReadResolution && d.reason === :undeclared && d.candidates == Symbol[]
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
        # A typo below an assembly stops at the assembly, whose children it lists.
        for read in (() -> signal(sim, "inner/zz", :y), () -> state(sim, "inner/zz"),
                     () -> modes(sim, "inner/zz"), () -> signal(snapshot, "inner/zz", :y))
            d = diagnostic(try read(); nothing catch e; e end)
            @test d isa PathResolution && d.reason === :unknown_child && d.segment == "zz"
            @test d.owner == "`inner`" && d.candidates == ["g", "k"]
        end
        # A sibling of a portless component lists it among the root's children.
        d = diagnostic(try signal(snapshot, "sinkk", :y); nothing catch e; e end)
        @test d isa PathResolution && d.owner == "the root component" &&
              d.candidates == ["inner", "sink"]
    end
end

# --- the workspace, the home that is not a store (§7.3) -----------------------

function store_workspace()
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
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end
    end
end


# --- the capture past Base's tuple-`map` threshold (§9.8, D-289) ---------------

function store_wide_capture()
    @testset "a capture past 32 eltype stores keeps its concrete type (§9.8, D-289)" begin
        # `map` over a tuple of 32 or more returns a type that is not concrete
        # and dispatches per element, so the capture is a generated unroll.
        wide = StoreBundle(NamedTuple{ntuple(k -> Symbol(:e, k), 33)}(
            ntuple(k -> CellStore([zero(SVector{k, Float64})]), 33)))
        captured = @inferred capture_stores(wide)
        @test typeof(captured) === typeof(wide)
        @test all(captured.stores[k].buffer == wide.stores[k].buffer &&
                  captured.stores[k].buffer !== wide.stores[k].buffer for k in 1:33)
    end
end

# --- one compiled body per component type (D-162) -----------------------------

function store_shared_bodies()
    @testset "instances of one component type share one compiled body (D-162)" begin
        # Two independent loops, each a sub-assembly of one root: eight components,
        # still one entry type per stage per component type — the store's addressing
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
        # And one bundle type per model, whatever the eltype count (D-162).
        @test counters.model.exec.store isa StoreBundle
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

function store_successor_type()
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
        @test @ballocated($ticks(0)) == 0
    end
end

# D-237's opaque leaf in the table: a handle type is its own leaf eltype, so it
# gets one homogeneous `CellStore` beside the numeric ones, and the gather and
# the scatter are one load and one store of the whole struct.
# An immutable `Real` over heap data with no `zero` method, an opaque leaf (D-513).
struct HeapReal <: Real
    digits::Vector{Float64}
end

function store_opaque_leaf()
    @testset "a handle type is its own cell store (§9.7, D-237)" begin
        sim = Simulation(handle_model(); Δt_frame = 1//10, Δt_base = 1//10)
        @test Set(keys(sim.model.exec.store.stores)) ==
              Set([_cell_key(Float64), _cell_key(HeightField)])

        init!(sim)
        @test signal(sim, "src", :terrain) isa HeightField
        @test signal(sim, "q", :h) == 3.0

        # The cell hands out the one reference: the bulk data is shared, never
        # rebuilt, which is what makes the handle a handle.
        @test signal(sim, "src", :terrain).z === signal(sim, "src", :terrain).z

        # A `Real` that is not isbits is an opaque leaf, so its store starts
        # unfilled and its type needs no `zero` (D-513).
        @test failure(() -> zero(HeapReal)) isa MethodError
        for value in (HeapReal([1.5]), big"1.5", big(1) // 3)
            heap_sim = Simulation(Group((; k = Constant(value))); Δt_frame = 1//10)
            @test _cell_key(typeof(value)) in keys(heap_sim.model.exec.store.stores)
            init!(heap_sim)
            run!(heap_sim; t_end = 0.2)
            @test signal(heap_sim, "k", :y) === value
        end

        # The handle's declaration carries no `T`, so its cell is the same type
        # at every activation while the numeric ports follow the scalar.
        dual_model = Model(build(handle_model()), D8; Δt_frame = 1//10, Δt_base = 1//10)
        init!(dual_model)
        @test _cell_key(HeightField) in keys(dual_model.exec.store.stores)
        @test signal(dual_model, "src", :terrain) isa HeightField
        @test signal(dual_model, "q", :h) isa D8

        # One load and one store: the sweep that gathers and scatters a handle
        # allocates nothing (§9.7's canary, `test_executor.jl`).
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end

        # The log and the trace: a snapshot copies the buffer whole, so the
        # handle cell is one struct copy sharing the bulk reference (§9.7).
        run!(sim; t_end = 0.5)
        @test signal(latest(sim), "src", :terrain) isa HeightField
        trc = trace(sim)
        twin = Simulation(handle_model(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(twin)
        replay!(twin, trc)
        @test signal(twin, "q", :h) == 3.0

        # The abstract entry admits the handle by the bound clause (D-236).
        abstract_model = Group((; src = Terrain(), q = AbstractTerrainQuery());
                               local_wires = ("src/terrain" => "q/terrain",))
        abstract_sim = Simulation(abstract_model; Δt_frame = 1//10, Δt_base = 1//10)
        init!(abstract_sim)
        @test signal(abstract_sim, "q", :h) == 3.0
    end
end

function test_store()
    store_pinned_leaf()
    store_mixed_cell()
    store_discrete_cells()
    store_read_refusals()
    store_portless_reads()
    store_workspace()
    store_wide_capture()
    store_shared_bodies()
    store_successor_type()
    store_opaque_leaf()
end
