# --- the read-selector family and the compiled reader (§14.4; increment 21) ------
# The five deferred reads, their resolution against a build in §13.1's
# collecting form, and the gather twin of `apply!` over an executor. The fixtures
# live at top level for `code_rules.md`'s local-scope reason; `lin_vector`
# and `lin_vector_point` are test_linearize.jl's.

# Every home a read can come from, and nothing that fires: a continuous `x`
# (the plant's `q`) with its derivative, a discrete `s` (the integrator's
# `acc`), a mode store no event transitions (`ModedSource`, §8.2), two root
# inputs and one root-exported output face.
readable() = Group((; plant = Plant(), ctl = DiscreteAccumulator(3.0), src = ModedSource());
                   input_wires = ("u" => "plant/u", "e" => "ctl/e"),
                   output_wires = ("plant/y" => "y",))

# The read world, authored: every store off its declared default, and `e` at
# zero so the integrator's `s_update` is stationary and boundary zero leaves
# `acc` as authored (§14.5).
readable_condition(q = SVector(0.3, -0.2), acc = 4.0) =
    combine(at("plant", set(x = (q = q,))),
            at("ctl", set(s = (acc = acc,))),
            at("src", set(m = (phase = RUNNING,))),
            set(u = (u = 1.5, e = 0.0)))

# The read set the two activations share.
readable_reads() = reads(q = get_state("plant", :q), v = get_state("plant", "q[2]"),
                         acc = get_state("ctl", :acc), q̇ = get_deriv("plant", :q),
                         a = get_deriv("plant", "q[2]"), phase = get_mode("src", :phase),
                         y = get_output("plant", :y), u = get_input("", :u),
                         face = get_output("", :y))

# A struct port holding a vector and a matrix, over a vector state: the leaf
# address's `.name`, `[k]` and `[k,l]` steps (§14.4, D-276). Every leaf is
# distinct, so a read of the wrong one shows.
struct LeafPose{T}
    v::SVector{3,T}
    m::SMatrix{2,2,T,4}
end
# The probe a root input of this type takes (§9.3), for test_linearize.jl's
# struct-typed root input.
probe_value(::Type{LeafPose{T}}) where {T} = LeafPose(zero(SVector{3,T}), zero(SMatrix{2,2,T,4}))

# Bare on all three declarations: a `LeafPose` store and input, a matrix output,
# for the headless address's steps (§14.4, D-437, D-438).
struct BarePoseHold <: AbstractComponent end
s_init(::BarePoseHold) = LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(5.0, 6.0, 7.0, 8.0))
u_types(::BarePoseHold) = LeafPose{Float64}
y_types(::BarePoseHold) = SMatrix{2,2,Float64,4}
y_state(::BarePoseHold, (; s)) = s.m
s_update(::BarePoseHold, (; s)) = s

struct PoseSource <: AbstractComponent end
x_init(::PoseSource) = (q = SVector(0.5, -0.25),)
y_types(::PoseSource) = (pose = LeafPose{Float64},)
y_state(::PoseSource, (; x)) =
    (pose = LeafPose(SVector(x.q[1], x.q[2], 3.0), SMatrix{2,2}(1.0, 2.0, x.q[1], 4.0)),)
x_deriv(::PoseSource, (; x)) = (q = -x.q,)

pose_model() = single(PoseSource())

# Modes holding a struct and a vector beside a label. A mode is any isbits value,
# so `get_mode` takes the full leaf address (§7.3, §14.4, D-490, D-518).
struct PoseModes <: AbstractComponent end
x_init(::PoseModes) = (q = 0.5,)
m_init(::PoseModes) = (phase = IDLE, pose = LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(5.0, 6.0, 7.0, 8.0)),
                       gains = SVector(2, 3))
y_types(::PoseModes) = (q = Float64,)
y_state(::PoseModes, (; x)) = (q = x.q,)
x_deriv(::PoseModes, (; x)) = (q = -x.q,)

# Each step kind into a mode, and the mode whole in both spellings.
pose_mode_reads() = reads(v2 = get_mode("c", "pose.v[2]"), m12 = get_mode("c", "pose.m[1,2]"),
                          g2 = get_mode("c", "gains[2]"), whole = get_mode("c", "pose"),
                          short = get_mode("c", :pose), phase = get_mode("c", :phase))

# Each step kind, the port whole in both spellings, and an index on the state.
pose_reads() = reads(v2 = get_output("c", "pose.v[2]"), m12 = get_output("c", "pose.m[1,2]"),
                     m3 = get_output("c", "pose.m[3]"), whole = get_output("c", "pose"),
                     short = get_output("c", :pose), q2 = get_state("c", "q[2]"))

# A discrete store holding a struct and a nested vector. Only the continuous
# tier is flat, so `get_state` on an `s` field takes the full address (§14.4, D-276).
struct PoseStore <: AbstractComponent end
s_init(::PoseStore) = (pose = LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(5.0, 6.0, 7.0, 8.0)),
                       w = SVector(SVector(1.0, 2.0), SVector(3.0, 4.0)))
y_types(::PoseStore) = (v1 = Float64,)
y_state(::PoseStore, (; s)) = (v1 = s.pose.v[1],)
s_update(::PoseStore, (; s)) = s

# A discrete store holding a tuple, read through the store's chain: a tuple's
# index step on an `s` field (§14.4).
struct TupleStore <: AbstractComponent end
s_init(::TupleStore) = (t = (1, (2.5, true)),)
y_types(::TupleStore) = (n = Int,)
y_state(::TupleStore, (; s)) = (n = s.t[1],)
s_update(::TupleStore, (; s)) = s

# Faces grouped by `_`, and `pose` exported beside `v`, a struct face beside a
# face named like its field: an address's head is parsed at an assembly's faces
# as at a primitive's ports, so `"pose.v"` is `pose`'s field and `"v"` the other
# face (§14.4, D-276).
struct ParsedFaces <: AbstractComponent end
x_init(::ParsedFaces) = (q = SVector(0.5, -0.25),)
u_types(::ParsedFaces) = (u = SVector{2,Float64},)
y_types(::ParsedFaces) = (θ = Float64, pose = LeafPose{Float64}, v = SVector{3,Float64})
y_state(::ParsedFaces, (; x)) =
    (θ = x.q[1], pose = LeafPose(SVector(x.q[1], x.q[2], 3.0), SMatrix{2,2}(1.0, 2.0, x.q[1] + 2.5, 4.0)),
     v = SVector(7.0, 8.0, 9.0))   # the matrix follows `T` too, so the build's Dual sweep admits it
x_deriv(::ParsedFaces, (; x, u)) = (q = u.u - x.q,)

parsed_model() = Group((; c = ParsedFaces()); input_wires = ("left_brake" => "c/u",),
                       output_wires = ("c/θ" => "att_theta", "c/pose" => "pose", "c/v" => "v"))
parsed_condition() = set(u = (left_brake = SVector(1.5, 2.5),))

# `readable()` one level down, its two root inputs and its face re-exported under
# the holder's own names, so a mounted read crosses a renaming export chain
# (§14.9, D-277). The field is declared concretely, as `ConcreteHold`'s is
# (test_assembly.jl).
struct ReadableHold <: AbstractComponent
    inner::typeof(readable())
end
local_wires(::ReadableHold) = ()
input_wires(::ReadableHold) = ("drive" => "inner/u", "gap" => "inner/e")
output_wires(::ReadableHold) = ("inner/y" => "lift",)

wrapped_readable() = ReadableHold(readable())

# `parsed_model()` one level down: its root input re-exported under a longer
# name, and its faces `pose` and `v` under their own.
wrapped_parsed() = Group((; inner = parsed_model());
                         input_wires = ("outer_left_brake" => "inner/left_brake",),
                         output_wires = ("inner/pose" => "pose", "inner/v" => "v"))

# `tri()`'s shape (test_conditions.jl): `trig/sig` is fed by its sibling's
# `plant/y`, so no root input holds it. With `q₀ = SVector(0.4, -0.2)` and the
# root input at 1.0, `plant/y` holds 0.4 and `plant/power` -0.2, so a read
# shows which cell it reached.
sibling_fed(; q₀ = SVector(0.0, 0.0)) =
    Group((; plant = Plant(; q₀), trig = Trigger(0.5));
          local_wires = ("plant/y" => "trig/sig",), input_wires = ("u" => "plant/u",))

# A tuple port, a `NamedTuple` port and a struct whose leaves mix eltypes, each
# leaf distinct, for the tuple's index step and a leaf's location among leaves
# of other eltypes: a place counted in walk order, where the rank within the
# leaf's eltype is due, reads another slot (§14.4).
@enum Detent DETENT_A DETENT_B
struct MixedLeaves{T}
    n::Int
    a::T
    on::Bool
    t::Tuple{Int,T,NamedTuple{(:g, :z),Tuple{Detent,T}}}
    b::SVector{2,T}
    h::Detent
end
mixed_leaves(q) = MixedLeaves(7, q, true, (9, 2q, (g = DETENT_B, z = 3q)), SVector(4q, 5q), DETENT_A)
struct TupleSource <: AbstractComponent end
x_init(::TupleSource) = (q = 0.5,)
y_types(::TupleSource) = (t = Tuple{Int,Float64,Tuple{Bool,Float64}},
                          nt = @NamedTuple{n::Int, v::SVector{2,Float64}}, mixed = MixedLeaves{Float64})
y_state(::TupleSource, (; x)) = (t = (3, x.q, (true, 2 * x.q)), nt = (n = 4, v = SVector(x.q, -x.q)),
                                 mixed = mixed_leaves(x.q))
x_deriv(::TupleSource, (; x)) = (q = -x.q,)

# A port type no other test reads, so the gathers compiled for it are this
# file's alone (§14.4).
struct LocatedOnly{T}
    a::SVector{3,T}
    b::T
end
struct LocatedSource <: AbstractComponent end
x_init(::LocatedSource) = (q = 0.5,)
y_types(::LocatedSource) = (l = LocatedOnly{Float64},)
y_state(::LocatedSource, (; x)) = (l = LocatedOnly(SVector(x.q, 2 * x.q, 3 * x.q), 4 * x.q),)
x_deriv(::LocatedSource, (; x)) = (q = -x.q,)

# A value written into a fresh table at offsets past zero in every eltype's
# buffer, and its whole cell's address there, for the location's agreement with
# the generated gather (§14.4).
function located_table(value)
    P = typeof(value)
    eltypes = leaf_eltypes(P)
    blocks = Tuple(Vector{L}(undef, 3 + count(==(L), cell_types(P))) for L in eltypes)
    table = SignalTable(NamedTuple{Tuple(_cell_key(L) for L in eltypes)}(blocks))
    addr = CellAddr{P,length(eltypes)}(ntuple(Returns(3), length(eltypes)))
    scatter_cell!(table, addr, value)
    table, addr
end

# Every store, the root inputs and the clock, read straight out of an executor.
world(model::Model) = (copy(model.executor.xbuf),
                       [s === nothing ? nothing : s[] for s in model.executor.sstores],
                       [m === nothing ? nothing : m[] for m in model.executor.mstores],
                       [signal(model, "", f) for f in model.deployment.build.structure.root_inputs],
                       model.executor.clock.t)
world(sim::Simulation) = world(sim.model)

function readers_selectors()
    @testset "the five selectors read what they name, at either activation (§14.4)" begin
        for T in (Float64, D8)
            model = Model(readable(), T; h_max = 1//10, Δt_base = 1//10)
            init!(model, readable_condition())
            evaluate!(model.executor)                     # `ẋ` is integrator scratch: fill it first
            r = _compile_reads(readable_reads(), model.deployment.build, T)
            v = gather_reads(r, model.executor)

            @test keys(v) === (:q, :v, :acc, :q̇, :a, :phase, :y, :u, :face)
            @test v.q == SVector{2,T}(0.3, -0.2)     # the whole leaf, out of `xbuf`
            @test v.v === v.q[2]                     # an index step reads one component
            @test v.acc === 4.0                      # the discrete store, pinned Float64
            @test v.q̇[1] === v.q[2]                  # `x_deriv`'s own output, out of `ẋbuf`
            @test v.a === v.q̇[2]
            @test v.phase === RUNNING                # the `m` store, as the condition set it
            @test v.y === v.q[1]                     # the stage-1 port's cell
            @test v.u === T(1.5)                     # the root input cell
            @test v.face === v.y                     # the exported face is its producer's cell

            # The leaf types are the activation's, so a `Dual` world reads `Dual`s
            # and the frozen discrete store stays pinned (§9.4, D-263).
            @test v.q isa SVector{2,T} && v.q̇ isa SVector{2,T} && v.y isa T
            @test v.acc isa Float64

            # The leaf address steps into a struct port (§14.4, D-276): a field and
            # a component, a matrix entry by its indices and by its linear place.
            posed_model = Model(pose_model(), T; h_max = 1//10)
            init!(posed_model)
            pose = gather_reads(_compile_reads(pose_reads(), posed_model.deployment.build, T), posed_model.executor)
            @test pose.whole isa LeafPose{T} && pose.short === pose.whole  # `:pose` is `"pose"`
            @test pose.v2 === pose.whole.v[2] === T(-0.25)
            @test pose.m12 === pose.whole.m[1, 2] === T(0.5)
            @test pose.m3 === pose.m12                                        # `[3]` is `[1,2]`, column-major
            @test pose.q2 === T(-0.25)
        end

        # A discrete `s` field takes a `.name` step and a chain of two index steps.
        store_sim = Simulation(single(PoseStore()); h_max = 1//10, Δt_base = 1//10)
        init!(store_sim)
        stored = gather_reads(_compile_reads(reads(m12 = get_state("c", "pose.m[1,2]"),
                                                   w21 = get_state("c", "w[2][1]")),
                                             store_sim.model.deployment.build), store_sim.model.executor)
        @test stored.m12 === 7.0 && stored.w21 === 3.0
        # A tuple's index step on an `s` field, compiled and by hand.
        tuple_sim = Simulation(single(TupleStore()); h_max = 1//10, Δt_base = 1//10)
        init!(tuple_sim)
        tuple_reads = reads(n = get_state("c", "t[1]"), x = get_state("c", "t[2][1]"),
                            inner = get_state("c", "t[2]"))
        @test gather_reads(_compile_reads(tuple_reads, tuple_sim.model.deployment.build),
                           tuple_sim.model.executor) === (n = 1, x = 2.5, inner = (2.5, true))
        @test gather(tuple_sim, tuple_reads) === (n = 1, x = 2.5, inner = (2.5, true))
    end

    @testset "a read set of any width reads by its labels, the empty one nothing (§14.4)" begin
        bank_sim = Simulation(sawtooth_bank(); h_max = 1//10)
        init!(bank_sim)
        bank = gather(bank_sim, reads(; (Symbol(:q, i) => get_state("s$i", :q) for i in 1:64)...))
        @test collect(bank) == bank_sim.model.executor.xbuf && keys(bank)[64] === :q64
        @test gather(bank_sim, reads()) === (;)
    end

    @testset "a tuple of names gives one selector per name, each labeled by it, and a read set or a tap list takes the lot (§14.4, §14.7)" begin
        @test get_state("plant", (:q,)) === (q = get_state("plant", :q),)
        @test get_output("c", (:y, :power)) === (y = get_output("c", :y), power = get_output("c", :power))
        @test get_deriv("c", (:q,)) === (q = get_deriv("c", :q),)
        @test get_mode("c", (:phase,)) === (phase = get_mode("c", :phase),)
        @test get_state("c", ()) === (;)
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        @test gather(sim, reads(get_input("", (:u, :e)))) === (u = 1.5, e = 0.0) ===
              gather(sim, reads(; get_input("", (:u, :e))...))
        tap_set = taps(x = get_state("plant", (:q,)), u = get_input("", (:u, :e)))
        @test gather(sim, tap_set) === (x = (q = SVector(0.3, -0.2),), u = (u = 1.5, e = 0.0), y = (;))
        d = diagnostic(failure(() -> reads((a = 1.0,))))
        @test d isa ReadSetMisuse && d.reason === :not_a_selector && d.label === :a
    end

    @testset "a read set of other labels and addresses compiles nothing but its result (§14.4, D-488)" begin
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        layer = (_resolve_reads, _resolve_read, _rebase, _resolve_address, _gather_entries)
        gather(sim, reads(first_label = get_state("plant", "q[1]"), next_label = get_output("", :y)))
        counts = specialization_counts(layer)
        @test gather(sim, reads(other_label = get_state("plant", "q[2]"), last_label = get_input("", :u))) ===
              (other_label = -0.2, last_label = 1.5)
        @test specialization_counts(layer) == counts
    end
end

function readers_leaf_addresses()
    @testset "every name `leaf_names` prints resolves as a leaf address, and the read at its location is the leaf the whole cell holds under it (§14.4, §7.1, D-276)" begin
        # Structs in structs, mixed eltypes, tuples, `NamedTuple`s, a static array
        # that is a struct, an `SArray` of tuples, and every constructor kind.
        for value in Any[LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(4.0, 5.0, 6.0, 7.0)),
                         mixed_leaves(0.5), (1.0, (2, 3.0), SVector(4.0, 5.0)),
                         (a = 1, b = (c = 2.0, d = true)), SVector((1.0, 2), (3.0, 4)),
                         Pose3(1.0, 2.0, 3.0), CountedPair(1.0, 2.0), BoundedPair(1.0, 2.0),
                         reconstruct(Normalized{Float64}, [1.0, 2.0, 3.0, 4.0], 0),
                         reconstruct(UnitFV, [1.0, 2.0, 3.0], 0), deep_input()]
            table, addr = located_table(value)
            whole = gather_cell(table, addr)
            @test whole === value
            for name in leaf_names(typeof(value))
                parsed = parse_leaf("h" * (isempty(name) || startswith(name, "[") ? name : "." * name))
                resolved = resolve_leaf(typeof(value), last(parsed))
                @test resolved isa Tuple
                chain = first(resolved)
                @test gather_cell(table, _location(addr, chain)) === _walk_steps(whole, chain)
            end
        end
        # A sub-value has an address of its own: per eltype, the cell's offset
        # plus the leaves of that eltype before it; the empty one gathers nothing.
        value = mixed_leaves(0.5)
        table, addr = located_table(value)
        for chain in ((:t,), (:t, (3,)), (:t, (3,), :z), (:b,), (:h,), ())
            @test gather_cell(table, _location(addr, chain)) === _walk_steps(value, chain)
        end
        @test _location(addr, (:t, (3,))) === CellAddr{NamedTuple{(:g, :z),Tuple{Detent,Float64}},2}((3, 5))
        @test _location(CellAddr{Tuple{Float64,Tuple{}},1}((4,)), ((2,),)) === CellAddr{Tuple{},0}(())
    end

    @testset "a tuple takes one index step within its length and a `NamedTuple` a `.name` step, on every reader (§14.4)" begin
        model = Model(single(TupleSource()); h_max = 1//10)
        init!(model)
        selectors = reads(t2 = get_output("c", "t[2]"), t32 = get_output("c", "t[3][2]"),
                          t3 = get_output("c", "t[3]"), v2 = get_output("c", "nt.v[2]"),
                          z = get_output("c", "mixed.t[3].z"), b2 = get_output("c", "mixed.b[2]"),
                          g = get_output("c", "mixed.t[3].g"), on = get_output("c", "mixed.on"))
        expected = (t2 = 0.5, t32 = 1.0, t3 = (true, 1.0), v2 = -0.5, z = 1.5, b2 = 2.5, g = DETENT_B,
                    on = true)
        @test gather_reads(_compile_reads(selectors, model.deployment.build), model.executor) === expected
        @test gather(model, selectors) === expected
        sim = Simulation(single(TupleSource()); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 0.2)
        column = series(sim, reads(t32 = get_output("c", "t[3][2]"))).t32
        @test column isa Vector{Float64} && column[1] === 1.0
        err = failure(() -> _compile_reads(reads(a = get_output("c", "t[4]"), b = get_output("c", "t[1,1]"),
                                                 c = get_output("c", "t.x"), d = get_output("c", "t[1][1]")),
                                           model.deployment.build))
        by_label = Dict(d.label => d for d in diagnostics(err))
        port_type = Tuple{Int,Float64,Tuple{Bool,Float64}}
        @test by_label[:a].reason === :index_bounds && by_label[:a].step == "[4]" && by_label[:a].declared === port_type
        @test by_label[:b].reason === :index_arity && by_label[:b].step == "[1,1]" && by_label[:b].declared === port_type
        @test by_label[:c].reason === :no_such_field && by_label[:c].step == ".x" && isempty(by_label[:c].candidates)
        @test by_label[:d].reason === :not_indexable && by_label[:d].step == "[1]" && by_label[:d].declared === Int
    end

    @testset "a read resolves to a location and gathers that sub-value's leaves alone (§14.4)" begin
        # A table entry holds its sub-value's own address, a state entry its offset.
        model = Model(single(TupleSource()); h_max = 1//10)
        cell = activation(model.deployment.build, Float64).layout.addr[("c", :t)]   # eltypes `Int`, `Float64`, `Bool`
        entries = _compile_reads(reads(t2 = get_output("c", "t[2]"), t3 = get_output("c", "t[3]"),
                                       q = get_state("c", :q)), model.deployment.build).entries
        @test entries[1] === CellRead(CellAddr{Float64,1}((cell.offsets[2],)))
        @test entries[2] === CellRead(CellAddr{Tuple{Bool,Float64},2}((cell.offsets[3], cell.offsets[2] + 1)))
        plant_reads = _compile_reads(reads(q = get_state("plant", :q), q2 = get_state("plant", "q[2]")),
                                     build(readable())).entries
        @test plant_reads[1].type === SVector{2,Float64} && !plant_reads[1].deriv
        @test plant_reads[2] === BufferRead(Float64, plant_reads[1].offset + 1, false)
        # Read by hand at a leaf, a cell no reader takes whole is never gathered
        # whole: the gather compiled is the leaf's. The leaf's gather is compiled
        # ahead, so the leaf reads compile nothing, on a second run too.
        located = Model(single(LocatedSource()); h_max = 1//10)
        init!(located)
        cell = activation(located.deployment.build, Float64).layout.addr[("c", :l)]
        gather_cell(located.executor.table, _location(cell, (:b,)))
        counts = specialization_counts((gather_cell,))
        @test gather(located, get_output("c", "l.a[2]")) === 1.0 && gather(located, get_output("c", "l.b")) === 2.0
        @test specialization_counts((gather_cell,)) == counts
        @test gather(located, get_output("c", "l")) === LocatedOnly(SVector(0.5, 1.0, 1.5), 2.0)
    end
end

function readers_resolution()
    @testset "resolution collects every violation into one refusal (§14.4, §13.1)" begin
        readable_build = build(readable())
        err = failure(() -> _compile_reads(reads(a = get_state("plnt", :q),
                                                 b = get_output("plant", :thrust),
                                                 c = get_deriv("ctl", :acc),
                                                 d = get_output("", :nope)), readable_build))
        @test err isa DiagnosticError && length(diagnostics(err)) == 4              # the full list, one throw
        (a, b_, c, d) = diagnostics(err)
        # The path itself is the walk's refusal, one case over, and the one
        # path arm that now carries a list in hand (§13.3).
        @test a isa PathResolution && a.reason === :unknown_child && a.segment == "plnt" &&
              a.candidates == ["plant", "ctl", "src"]
        @test startswith(a.entry, "the read labeled `a`")
        @test all(x -> x isa ReadResolution, (b_, c, d))
        @test b_.reason === :undeclared && b_.declares === :output_port &&
              b_.field === :thrust && b_.candidates == [:y, :power]            # the list in hand
        @test c.selector == "get_deriv(\"ctl\", :acc)" && c.reason === :discrete_deriv
        @test d.reason === :undeclared && d.declares === :output_face && d.field === :nope && d.candidates == [:y]
        @test [x.label for x in (b_, c, d)] == [:b, :c, :d]                     # each read, by label

        # A store selector at an assembly, a root input asked with `get_output`, an
        # index on a scalar leaf, and a state field the component does not declare.
        err = failure(() -> _compile_reads(reads(a = get_state("", :q), b = get_output("", :u),
                                                 c = get_output("plant", "y[1]"),
                                                 d = get_state("plant", :ω),
                                                 e = get_input("", "u[1]"), f = get_output("", "y[1]")),
                                     readable_build))
        (a, b_, c, d, e, f) = diagnostics(err)
        @test a.reason === :assembly_path && a.path == ""
        @test b_.reason === :input_not_output && b_.field === :u && isempty(b_.candidates)
        @test c.reason === :not_indexable && c.step == "[1]" && c.declared === Float64 &&
              c.leaf == "y[1]" && c.field === :y
        @test d.reason === :undeclared && d.declares === :state_field && d.field === :ω &&
              d.candidates == [:q]
        # The two table selectors check their steps as the others do (D-276).
        @test e.reason === :not_indexable && e.step == "[1]" && e.declared === Float64
        @test f.reason === :not_indexable && f.step == "[1]" && f.declared === Float64
        # The selector as authored: a `Symbol` leaf with its colon, a string one quoted.
        @test b_.selector == "get_output(\"\", :u)" && c.selector == "get_output(\"plant\", \"y[1]\")"

        # Every step the leaf address cannot take, each checked against the type
        # resolved so far and named as spelled (§14.4, D-276).
        err = failure(() -> _compile_reads(reads(a = get_output("c", "pose.v["),
                                                 b = get_output("c", "pose.q"),
                                                 c = get_output("c", "pose.v.x"),
                                                 d = get_output("c", "pose[2]"),
                                                 e = get_output("c", "pose.m[1,2,1]"),
                                                 f = get_output("c", "pose.v[4]"),
                                                 g = get_state("c", "q.x")),
                                           build(pose_model())))
        by_label = Dict(d.label => d for d in diagnostics(err))
        @test length(by_label) == 7 && all(d -> d isa ReadResolution, values(by_label))
        @test by_label[:a].reason === :leaf_syntax && by_label[:a].step == "[" &&
              by_label[:a].declared === nothing && by_label[:a].leaf == "pose.v["
        @test by_label[:b].reason === :no_such_field && by_label[:b].step == ".q" &&
              by_label[:b].declared === LeafPose{Float64} && by_label[:b].candidates == [:v, :m]
        @test by_label[:c].reason === :no_such_field && by_label[:c].step == ".x" &&
              by_label[:c].declared === SVector{3,Float64} && isempty(by_label[:c].candidates)
        @test by_label[:d].reason === :not_indexable && by_label[:d].step == "[2]" &&
              by_label[:d].declared === LeafPose{Float64}
        @test by_label[:e].reason === :index_arity && by_label[:e].step == "[1,2,1]" &&
              by_label[:e].declared === SMatrix{2,2,Float64,4}
        @test by_label[:f].reason === :index_bounds && by_label[:f].step == "[4]" &&
              by_label[:f].declared === SVector{3,Float64}
        # The state is flat (§7.1): a `.name` step on a store selector finds no field.
        @test by_label[:g].reason === :no_such_field && by_label[:g].step == ".x" &&
              by_label[:g].declared === SVector{2,Float64} && isempty(by_label[:g].candidates)
        # A parametric field is isbits, so a step enters it as it enters any
        # struct (§4.4, D-518).
        field_model = Model(single(OffsetAtT()); h_max = 1//10)
        init!(field_model)
        @test gather(field_model, reads(h = get_output("c", "terrain.h0"), s = get_output("c", "terrain.slope"))) ===
              (h = 1.0, s = 0.5)
        # Every static array but an `SArray` is a struct: a `FieldVector` takes a
        # `.name` step and no index step, and an `SArray` no `.name` step, its
        # storage field included (§14.4, D-507).
        fielded_model = Model(single(PoseOut()); h_max = 1//10)
        init!(fielded_model)
        @test gather_reads(_compile_reads(reads(z = get_output("c", "pose.z")),
                                          fielded_model.deployment.build), fielded_model.executor) === (z = 3.0,)
        d = only(diagnostics(failure(() -> _compile_reads(reads(z = get_output("c", "pose[3]")),
                                                          fielded_model.deployment.build))))
        @test d.reason === :not_indexable && d.step == "[3]" && d.declared === Pose3
        d = only(diagnostics(failure(() -> _compile_reads(reads(v = get_output("c", "pose.v.data")),
                                                          build(pose_model())))))
        @test d.reason === :no_such_field && d.step == ".data" && d.declared === SVector{3,Float64}

        # The read set is a type, not a NamedTuple: the bare spelling is refused
        # with a directive, not a `MethodError` (§14.2's rule, one case over).
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} _compile_reads((q = get_state("plant", :q),), readable_build))
        @test d.reason === :not_a_read_set
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} reads(q = 2.0))                    # nor is 2.0 a selector
        @test d.reason === :not_a_selector && d.label === :q
    end

    @testset "a read selector's path resolves wherever the structure has it (§13.3, §14.7, D-414)" begin
        # A root-authored selector path is walked from the root in full, along
        # the structure's children: a segment past a generically held one
        # resolves as one past an owned one does. A mounted one is walked from
        # its mount level, below. `ConcreteHold`/`GenericHold` hold the same
        # instance two ways (`test_assembly.jl`).
        deep = reads(q = get_state("inner/plant", :q))
        for holder in (ConcreteHold(SampledLoop()), GenericHold(SampledLoop()))
            sim = Simulation(holder; h_max = 1//50, Δt_base = 1//50)
            init!(sim, combine(at("inner/plant", set(x = (q = SVector(0.3, 0.1),))),
                               set(u = (ref = 1.0,))))
            evaluate!(sim.model.executor)
            @test gather_reads(_compile_reads(deep, sim.model.deployment.build), sim.model.executor).q == SVector(0.3, 0.1)
        end

        # D-125's face remedy, the one that survives substitution: the seam
        # publishes a face, which is what a read meant to outlive the build binds to.
        for holder in (ConcreteHold(SampledLoop()), GenericHold(SampledLoop()))
            @test _compile_reads(reads(y = get_output("", :y)), build(holder)) isa Reader
        end

        # The walk stops at a primitive here too: a leaf's component-typed field is
        # no level of the build, so the segment past it names no child and the
        # refusal has no list to offer (§8.5, §13.3).
        opaque_build = build(OpaqueHold(OpaqueLeaf(Gain(2.0))))
        d = only(diagnostics(failure(() ->
                _compile_reads(reads(z = get_state("c/hidden", :z)), opaque_build))))
        @test d isa PathResolution && d.reason === :unknown_child
        @test d.segment == "hidden" && d.path == "c" && d.candidates == String[]
        @test startswith(d.entry, "the read labeled `z`")

        # A mount *to* a generic child is legal, and the authored path below it
        # is walked from the mount level: the read `deep` names resolves mounted
        # at `inner` as it does at the root (§13.3, D-277).
        generic_sim = Simulation(GenericHold(SampledLoop()); h_max = 1//50, Δt_base = 1//50)
        init!(generic_sim, combine(at("inner", at("plant", set(x = (q = SVector(0.3, 0.1),)))),
                                   set(u = (ref = 1.0,))))
        evaluate!(generic_sim.model.executor)
        generic_build = generic_sim.model.deployment.build
        @test gather_reads(_compile_reads(at("inner", reads(q = get_state("plant", :q))), generic_build),
                           generic_sim.model.executor).q == SVector(0.3, 0.1)
        # Each prefix is walked from the level the one before it reached, and a
        # chain of two reads what the joined prefix reads (D-277, D-414).
        @test gather_reads(_compile_reads(at("inner", at("plant", reads(q = get_state("", :q)))),
                                          generic_build), generic_sim.model.executor).q == SVector(0.3, 0.1)
        @test gather_reads(_compile_reads(at("inner/plant", reads(q = get_state("", :q))),
                                          generic_build), generic_sim.model.executor).q == SVector(0.3, 0.1)
        # An unknown prefix is the walk's refusal at the level it was walked from,
        # with that level's children in hand.
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", at("nope", reads(q = get_state("plant", :q)))),
                               generic_build))))
        @test d isa PathResolution && d.reason === :unknown_child && d.segment == "nope" &&
              d.candidates == ["plant", "ctl", "sum"] &&
              d.entry == "the read set at(\"inner\") → at(\"nope\")"
    end
end

function readers_mounts()
    @testset "a mounted read set reads what its root-authored twin reads (§14.9, D-277)" begin
        # Composition is inert: `at` prepends to the set's own chain, joins no
        # string and wraps nothing, since a read set is no condition node.
        root_set = reads(q = get_state("p", :q))
        mounted_set = at("a", at("b", root_set))
        @test root_set.prefixes == [] && mounted_set.prefixes == ["a", "b"]
        @test mounted_set isa Reads && mounted_set.selectors === root_set.selectors
        @test only(mounted_set.selectors).path == "p"
        # An empty prefix names no child, and `at` refuses it (D-278).
        for refused in (() -> at("", root_set), () -> at("a", at("", root_set)))
            d = diagnostic(failure(refused))
            @test d isa ReadSetMisuse && d.reason === :empty_prefix
        end

        for T in (Float64, D8)
            model = Model(wrapped_readable(), T; h_max = 1//10, Δt_base = 1//10)
            init!(model, at("inner", readable_condition()))
            evaluate!(model.executor)
            wrapped_build = model.deployment.build
            mounted = gather_reads(_compile_reads(at("inner", readable_reads()), wrapped_build, T),
                                   model.executor)
            # Every path carries `inner/`, `get_input("", :u)` is the root input the
            # chain lands on, and `get_output("", :y)` the face the root re-exports.
            twin = gather_reads(_compile_reads(
                reads(q = get_state("inner/plant", :q), v = get_state("inner/plant", "q[2]"),
                      acc = get_state("inner/ctl", :acc), q̇ = get_deriv("inner/plant", :q),
                      a = get_deriv("inner/plant", "q[2]"), phase = get_mode("inner/src", :phase),
                      y = get_output("inner/plant", :y), u = get_input("", :drive),
                      face = get_output("", :lift)), wrapped_build, T), model.executor)
            @test mounted === twin                                # field by field, labels included
            @test mounted.q == SVector{2,T}(0.3, -0.2) && mounted.u === T(1.5)
            @test mounted.v === mounted.q[2]                      # the leaf address carried through
            @test mounted.face === mounted.y                      # the producer's cell

            # A primitive as the mount: the empty path is the plant itself, its
            # face its own port, its input the root input feeding it.
            at_plant = gather_reads(_compile_reads(
                at("inner/plant", reads(q = get_state("", :q), y = get_output("", :y), u = get_input("", :u))),
                wrapped_build, T), model.executor)
            @test at_plant === (q = twin.q, y = twin.y, u = twin.u)
        end

        # Parsed faces behind a mount: the head is a face of the mount level, as at
        # the root, and the steps ride through the rebase to a renamed root input.
        parsed_sim = Simulation(wrapped_parsed(); h_max = 1//10)
        init!(parsed_sim, at("inner", parsed_condition()))
        parsed_build = parsed_sim.model.deployment.build
        parsed = gather_reads(_compile_reads(at("inner", reads(b = get_input("", "left_brake[2]"),
                                                               v = get_output("", "v[2]"),
                                                               pv = get_output("", "pose.v[2]"),
                                                               m = get_output("", "pose.m[1,2]"))),
                                             parsed_build), parsed_sim.model.executor)
        @test parsed === (b = 2.5, v = 8.0, pv = -0.25, m = 3.0)
        @test gather_reads(_compile_reads(reads(b = get_input("", "outer_left_brake[2]")), parsed_build),
                           parsed_sim.model.executor).b === parsed.b
    end

    @testset "two read sets are equal when their mounts, labels and selectors are (§14.7, §14.9)" begin
        both() = reads(q = get_state("p", :q), y = get_output("p", "y[1]"))
        @test both() == both() && hash(both()) == hash(both())
        @test at("a", both()) == at("a", both()) && hash(at("a", both())) == hash(at("a", both()))
        for other in (reads(q = get_state("p", :q)),
                      reads(y = get_output("p", "y[1]"), q = get_state("p", :q)),
                      reads(r = get_state("p", :q), y = get_output("p", "y[1]")),
                      reads(q = get_deriv("p", :q), y = get_output("p", "y[1]")), at("a", both()))
            @test other != both()
        end
        @test at("a", both()) != at("b", both())
        @test length(unique([both(), both(), at("a", both())])) == 2
    end

    @testset "a mounted input face reads the cell its export chain lands on, a root input or the feeding port (§14.9, D-277, D-516)" begin
        sim = Simulation(sibling_fed(q₀ = SVector(0.4, -0.2)); h_max = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        for source in (sim, sim.model, latest(sim))
            @test gather(source, at("trig", reads(s = get_input("", :sig)))) === (s = 0.4,)
            @test gather(source, at("plant", reads(u = get_input("", :u)))) === (u = 1.0,)
        end
        # A refusal after the rebase to the feeding port still describes the
        # read as authored: the mount, the face, never `plant/y`.
        d = only(diagnostics(failure(() -> gather(sim, at("trig", reads(s = get_input("", "sig[1]")))))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.mount == "trig" &&
              d.path == "trig" && d.field === :sig && d.selector == "get_input(\"\", \"sig[1]\")"
    end

    @testset "a refusal at a mount spells the read as authored and names the mount (§14.9, D-277)" begin
        fed_build = build(sibling_fed())
        d = only(diagnostics(failure(() ->
                _compile_reads(at("plant", reads(n = get_input("", :nope))), fed_build))))
        @test d isa ReadResolution && d.reason === :undeclared && d.declares === :input_port &&
              d.mount == "plant" && d.field === :nope && d.candidates == [:u]
        d = only(diagnostics(failure(() -> _compile_reads(reads(n = get_input("", :nope)), fed_build))))
        @test d isa ReadResolution && d.reason === :undeclared && d.declares === :input_face &&
              d.mount == "" && d.field === :nope && d.candidates == [:u]

        # The faces at a mount are the level's own, and an input face asked with
        # `get_output` is refused at every level as at the root (D-517).
        wrapped_build = build(wrapped_readable())
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(f = get_output("", :nope))), wrapped_build))))
        @test d isa ReadResolution && d.reason === :undeclared && d.declares === :output_face &&
              d.mount == "inner" && d.field === :nope && d.candidates == [:y]
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(f = get_output("", :u))), wrapped_build))))
        @test d isa ReadResolution && d.reason === :input_not_output && d.mount == "inner" &&
              d.path == "inner" && d.field === :u

        # A refusal raised after the rebase still describes the read as authored:
        # the path is the mount, the field the face, never the producer's
        # path and port (`inner/c`, `θ`) or the root input (`outer_left_brake`).
        parsed_build = build(wrapped_parsed())
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(a = get_output("", "att_theta[1]"))), parsed_build))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.mount == "inner" &&
              d.path == "inner" && d.field === :att_theta
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(b = get_input("", "left_brake[3]"))), parsed_build))))
        @test d isa ReadResolution && d.reason === :index_bounds && d.mount == "inner" &&
              d.path == "inner" && d.field === :left_brake

        # Collecting: a bad path, an unknown input and an unknown output in one
        # mounted set are one refusal with three diagnostics, each naming the
        # mount. At a primitive the missed output is its undeclared port.
        err = failure(() -> _compile_reads(at("trig", reads(a = get_state("nope", :q),
                                                            b = get_input("", :nope),
                                                            c = get_output("", :nope))), fed_build))
        @test err isa DiagnosticError && length(diagnostics(err)) == 3
        (a, b_, c) = diagnostics(err)
        @test a isa PathResolution && a.reason === :unknown_child && a.segment == "nope" &&
              a.entry == "the read labeled `a`, get_state(\"nope\", :q), mounted at `trig`"
        @test b_ isa ReadResolution && b_.reason === :undeclared && b_.declares === :input_port &&
              b_.mount == "trig" && b_.candidates == [:sig]
        @test c isa ReadResolution && c.reason === :undeclared && c.declares === :output_port &&
              c.mount == "trig" && c.candidates == [:on]
    end
end

function readers_sources()
    @testset "`signal` reads a whole port off a snapshot free of the resolver's garbage, and reads what the resolver reads (§9.8, §11.2)" begin
        sim = Simulation(Group((; p = VectorPlant(), fb = StateFeedback(2.0), tank = Integrator(; x0 = 0.5));
                               local_wires = ("fb/u" => "p/u",), input_wires = ("qin" => "fb/q", "rate" => "tank/u"),
                               output_wires = ("p/q" => "q",)); h_max = 1//10)
        init!(sim, combine(at("p", set(x = (q = SVector(0.1, 0.2),))), set(u = (qin = SVector(0.5, 0.0), rate = 1.0))))
        snapshot = latest(sim)
        # An output by a `Symbol` and by a string, a component's input, a root input, an
        # assembly's output, a bare port named and not.
        for (path, name) in (("p", :q), ("p", "power"), ("fb", :q), ("", :qin), ("", :q), ("tank", :y), ("tank", ""))
            @test signal(snapshot, path, name) === gather(snapshot, ReadSelector(:signal, path, name))
            @test allocated_bytes(signal, snapshot, path, name) ≤ 128     # the resolver's read takes over 2 kB
        end
        @test signal(snapshot, "p", "q[2]") === 0.2                       # a leaf step takes the resolver
    end

    @testset "the source rule: a snapshot-bound reader may not name a store selector (§14.4)" begin
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        d = only(diagnostics(failure(() -> attach!(sim, Pad("t"), Readout(q = get_state("plant", :q))))))
        @test d isa ReadResolution && d.reason === :store_selector && d.label === :q &&
              d.selector == "get_state(\"plant\", :q)"
        # The family is the state's, so the message gives the state's remedy, not a mode's.
        @test d.declares === :state_field && occursin("declare the field public", message(d)) &&
              !occursin("mode", message(d))
        @test isempty(sim.data_plane.roster)              # the rejection left the roster untouched

        # Every table member takes a leaf address, and a binding gather is the
        # family's baked read over the snapshot (§14.4, D-276).
        vector_sim = Simulation(lin_vector(); h_max = 1//10)
        handle = attach!(vector_sim, Pad("t"), Readout(q2 = get_output("p", "q[2]"),
                                                       qin1 = get_input("", "qin[1]"),
                                                       face2 = get_output("", "q[2]")))
        init!(vector_sim, lin_vector_point())
        snapshot = latest(vector_sim)
        @test gather(handle, snapshot) === (q2 = signal(snapshot, "p", :q)[2],
                                            qin1 = signal(snapshot, "", :qin)[1],
                                            face2 = signal(snapshot, "", :q)[2])
        @test gather(handle, snapshot) === (q2 = 0.2, qin1 = 0.5, face2 = 0.2)
        # The handle's type carries its gatherer's and its table's, so a
        # device's take-then-gather is static and allocates nothing.
        take_then_gather(handle) = gather(handle, latest(handle))
        take_then_gather(handle)
        @test allocated_bytes(take_then_gather, handle) == 0

        # A `.name` step into a struct port, and a matrix entry by its indices.
        pose_sim = Simulation(pose_model(); h_max = 1//10)
        handle = attach!(pose_sim, Pad("t"), Readout(v = get_output("c", "pose.v"),
                                                     m12 = get_output("c", "pose.m[1,2]")))
        init!(pose_sim)
        snapshot = latest(pose_sim)
        pose = signal(snapshot, "c", :pose)
        @test gather(handle, snapshot) === (v = pose.v, m12 = pose.m[1, 2])
        gatherer = handle.gatherer
        gather_reads(gatherer, snapshot)
        @test allocated_bytes(gather_reads, gatherer, snapshot) == 0      # `pose.m[1,2]` is two steps

        # A device reading 64 outputs: the gather walks a tuple of 64 entries.
        bank_sim = Simulation(sawtooth_bank(); h_max = 1//10)
        bank_handle = attach!(bank_sim, Pad("t"),
                              Readout(; (Symbol(:q, i) => get_output("s$i", "q") for i in 1:64)...))
        init!(bank_sim)
        bank_gatherer, bank_snapshot = bank_handle.gatherer, latest(bank_sim)
        gather_reads(bank_gatherer, bank_snapshot)
        @test allocated_bytes(gather_reads, bank_gatherer, bank_snapshot) == 0
        @test isconcretetype(only(Base.return_types(gather_reads,
                                                    (typeof(bank_gatherer), typeof(bank_snapshot)))))

        # A step the address cannot take is refused at attach with the family's
        # reason, the step named as spelled.
        built_sim = Simulation(pose_model(); h_max = 1//10)
        d = only(diagnostics(failure(() -> attach!(built_sim, Pad("t"), Readout(q = get_output("c", "pose.q"))))))
        @test d isa ReadResolution && d.reason === :no_such_field && d.step == ".q" &&
              d.candidates == [:v, :m] && d.declared === LeafPose{Float64} &&
              d.leaf == "pose.q" && d.field === :pose
        d = only(diagnostics(failure(() -> attach!(built_sim, Pad("t"), Readout(v = get_output("c", "pose.v[4]"))))))
        @test d isa ReadResolution && d.reason === :index_bounds && d.step == "[4]" &&
              d.declared === SVector{3,Float64}
        @test isempty(built_sim.data_plane.roster)        # the two rejections left the roster as it was
    end
end

function readers_heads_and_activations()
    @testset "an address's head is parsed the same way at an assembly's faces as at a primitive's ports (§14.4, D-276, D-511)" begin
        sim = Simulation(parsed_model(); h_max = 1//10)
        init!(sim, parsed_condition())
        v = gather_reads(_compile_reads(reads(brake = get_input("", "left_brake"),
                                              short = get_input("", :left_brake),
                                              brake2 = get_input("", "left_brake[2]"),
                                              theta = get_output("", "att_theta"),
                                              face_v = get_output("", "v"),
                                              pose_v = get_output("", "pose.v"),
                                              pose_v2 = get_output("", "pose.v[2]"),
                                              symbol_v2 = get_output("", Symbol("pose.v[2]")),
                                              m12 = get_output("", "pose.m[1,2]")),
                                        sim.model.deployment.build), sim.model.executor)
        @test v.brake === v.short === SVector(1.5, 2.5)
        @test v.brake2 === 2.5
        @test v.theta === 0.5
        # `pose.v` is `pose`'s field: no face can shadow a leaf, and `v` is the other face.
        @test v.face_v === SVector(7.0, 8.0, 9.0)
        @test v.pose_v === SVector(0.5, -0.25, 3.0) && v.pose_v2 === -0.25
        @test v.symbol_v2 === v.pose_v2                     # a `Symbol` leaf is its string
        @test v.m12 === 3.0                                # `pose`, then `.m[1,2]`

        # A binding read parses the same way (§11.2).
        bound_sim = Simulation(parsed_model(); h_max = 1//10)
        handle = attach!(bound_sim, Pad("t"), Readout(brake = get_input("", "left_brake"),
                                                      theta = get_output("", "att_theta"),
                                                      pose_v = get_output("", "pose.v")))
        init!(bound_sim, parsed_condition())
        snapshot = latest(bound_sim)
        @test gather(handle, snapshot) === (brake = SVector(1.5, 2.5), theta = 0.5,
                                            pose_v = SVector(0.5, -0.25, 3.0))

        # An unknown face is reported by its head, the candidates the list.
        err = failure(() -> _compile_reads(reads(a = get_input("", "left.brake"),
                                                 b = get_output("", "att"),
                                                 c = get_input("", Symbol("left.brake[2]"))),
                                           sim.model.deployment.build))
        (a, b_, c) = diagnostics(err)
        @test a.reason === :undeclared && a.declares === :input_face && a.field === :left &&
              a.candidates == [:left_brake]
        @test b_.reason === :undeclared && b_.declares === :output_face && b_.field === :att &&
              b_.candidates == [:att_theta, :pose, :v]
        @test c.reason === :undeclared && c.field === :left
        built_sim = Simulation(parsed_model(); h_max = 1//10)
        d = only(diagnostics(failure(() -> attach!(built_sim, Pad("t"), Readout(v = get_output("", "att.th"))))))
        @test d isa ReadResolution && d.reason === :undeclared && d.field === :att &&
              d.candidates == [:att_theta, :pose, :v]
        # A face refuses its steps under its own name, and a head that is no
        # identifier is the address's syntax, as at a primitive.
        d = only(diagnostics(failure(() -> attach!(built_sim, Pad("t"), Readout(v = get_output("", "att_theta.x"))))))
        @test d isa ReadResolution && d.reason === :no_such_field && d.field === :att_theta && d.step == ".x"
        d = only(diagnostics(failure(() -> attach!(built_sim, Pad("t"), Readout(v = get_output("", "1st.x"))))))
        @test d isa ReadResolution && d.reason === :leaf_syntax && d.step == "1st" && d.field === nothing
        # A headless address is parsed first too, so its syntax error is the
        # syntax's at a named contract, never the shape's, and at a bare one it
        # never reads the whole port.
        bare_root = Model(BareScale(); h_max = 1//10)
        for (read_set, model_build) in ((at("c", reads(a = get_output("", ".1"))), sim.model.deployment.build),
                                        (reads(a = get_output("", ".1")), bare_root.deployment.build))
            d = only(diagnostics(failure(() -> _compile_reads(read_set, model_build))))
            @test d isa ReadResolution && d.reason === :leaf_syntax && d.field === nothing
        end
    end

    @testset "every printed leaf name, joined to its head, resolves to that leaf (§14.4, D-510, D-511)" begin
        # With every field the walk opens an identifier, `leaf_names` and the parse
        # meet on every leaf: a port's, a root input's and a store's, read through
        # the selector of each, return the leaf the walk lays out at that place.
        address(head, name) = isempty(name) || startswith(name, "[") ? string(head, name) :
                                                                         string(head, ".", name)
        function check_every_leaf(sim)
            build_ = sim.model.deployment.build
            decls = activation(build_, Float64).decls
            selectors, expected = Pair{Symbol,Any}[], Any[]
            add!(selector, leaf) = (push!(selectors, Symbol(:r, length(selectors) + 1) => selector);
                                    push!(expected, leaf))
            for (ci, entry) in enumerate(build_.structure.components)
                for (port, P) in pairs(decls[ci].outs)
                    value = signal(sim, entry.path, port)
                    for (name, leaf) in zip(leaf_names(P), _leaf_values(value))
                        add!(get_output(entry.path, address(port, name)), leaf)
                    end
                end
                state_value = state(sim, entry.path)
                state_value === nothing && continue
                # A bare store is read headless, its letter supplied (D-438).
                for (field, value) in (state_value isa NamedTuple ? pairs(state_value) : (Symbol("") => state_value,)),
                    (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
                    add!(get_state(entry.path, address(field, name)), leaf)
                end
            end
            for face in build_.structure.root_inputs
                value = signal(sim, "", face)
                for (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
                    add!(get_input("", address(face, name)), leaf)
                end
            end
            got = gather_reads(_compile_reads(reads(; selectors...), build_), sim.model.executor)
            @test collect(values(got)) == expected
            length(expected)
        end
        parsed_sim = Simulation(parsed_model(); h_max = 1//10)
        init!(parsed_sim, parsed_condition())
        readable_sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(readable_sim, readable_condition())
        pose_sim = Simulation(pose_model(); h_max = 1//10)
        init!(pose_sim)
        @test sum(check_every_leaf, (parsed_sim, readable_sim, pose_sim)) > 20
    end

    @testset "a reader and a plan belong to one activation, by dispatch (§9.4, §14.4)" begin
        # The offsets, store types and cell addresses a compiled product bakes are
        # one activation's, so a `Float64` product against a `Dual` executor would
        # read and write another cell's slot in silence. The scalar rides in each
        # product's type, the pairing is dispatch, and the mismatch is refused with
        # both scalars named — before anything is touched. §14.4 makes that pairing
        # an invariant the services uphold, so the refusal is an internal assertion
        # and carries no kind name.
        nominal = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        seeded = Model(readable(), D8; h_max = 1//10, Δt_base = 1//10)
        init!(seeded, readable_condition())
        before = world(seeded)

        err = failure(() -> gather_reads(_compile_reads(readable_reads(), nominal.model.deployment.build), seeded.executor))
        @test err isa InternalInvariant         # not a diagnostic kind, and not a DiagnosticError
        @test occursin("compiled at Float64", err.message) && occursin("Dual{Nothing, Float64, 8}", err.message)
        # `InternalInvariant` carries a message and no payload by design (D-215),
        # so it is matched on text — it is no diagnostic kind.

        authored = readable_condition()
        err = failure(() -> apply!(seeded.executor, resolve_condition(authored, nominal.model.deployment.build)))
        @test err isa InternalInvariant

        @test world(seeded) == before                # every refusal left the executor alone
    end

    @testset "the origin is exact, so a seeded model takes `t0` (§12.6, D-260, D-457)" begin
        # `t₀` is the grid's anchor, held exact on the clock while `t` stays in
        # the model's scalar. A `T`-typed keyword refused `t0 = 0.25` here.
        seeded = Model(readable(), D8; h_max = 1//10, Δt_base = 1//10)
        init!(seeded, readable_condition(); t0 = 0.25)
        @test seeded.executor.clock.t₀ === 1//4
        @test seeded.executor.clock.t isa D8 && ForwardDiff.value(seeded.executor.clock.t) === 0.25
    end
end

function readers_bare_names()
    @testset "a bare state's field is its letter, which a headless address supplies (§14.4, D-276, D-438)" begin
        # The parse: no head where the address leaves the field out, then the steps.
        @test Redstone.parse_leaf("") == (nothing, Redstone.AccessStep[])
        @test Redstone.parse_leaf("[2]") == (nothing, Redstone.AccessStep[(2,)])
        @test Redstone.parse_leaf("q[2]") == (:q, Redstone.AccessStep[(2,)])
        @test get_state("acc") == get_state("acc", "") && get_deriv("acc").leaf == ""

        model = Model(bare_world(); h_max = 1//10, Δt_base = 1//10)
        init!(model, combine(set(u = (u = 0.5, p = 0.0)), at("tick", set(s = 4))))
        evaluate!(model.executor)
        r = _compile_reads(reads(acc = get_state("acc"), acc_x = get_state("acc", "x"),
                                 acc_rate = get_deriv("acc"), rate = get_state("latch", "[2]"),
                                 rate_x = get_state("latch", "x[2]"), latch = get_state("latch"),
                                 tick = get_state("tick"), tick_s = get_state("tick", :s),
                                 q = get_state("plant", :q)),
                           model.deployment.build, Float64)
        v = gather_reads(r, model.executor)
        @test v.acc === 1.0 === v.acc_x && v.acc_rate === -0.5     # `ẋ = u - x` at `x = 1`
        @test v.rate === 1.0 === v.rate_x && v.latch === SVector(0.0, 1.0)
        @test v.tick === 5 === v.tick_s        # a bare discrete store, read whole, past `t₀`'s tick
        @test v.q === SVector(0.0, 0.0)
        # A field step into a bare isbits struct in `s`.
        held = Model(Group((; hold = BarePoseHold()); input_wires = ("pose" => "hold/u",)); h_max = 1//10, Δt_base = 1//10)
        init!(held, set(u = (pose = LeafPose(SVector(0.1, 0.2, 0.3), SMatrix{2,2}(0.0, 0.0, 0.0, 0.0)),)))
        r = _compile_reads(reads(v2 = get_state("hold", ".v[2]"), m = get_state("hold", "s.m[2,1]")),
                           held.deployment.build)
        @test gather_reads(r, held.executor) === (v2 = 2.0, m = 6.0)

        # A headless address against a named state, an empty one, and a
        # one-field named one, whatever its count of names (the shape triggers);
        # a named head against a bare state is the ordinary miss; a step a
        # bare scalar cannot take.
        err = failure(() -> _compile_reads(reads(a = get_state("plant"), b = get_state("acc", :q),
                                                 c = get_deriv("acc", "[2]"),
                                                 d = get_state("neg")),
                                           model.deployment.build))
        (a, b_, c, d) = diagnostics(err)
        @test a.reason === :store_shape && a.field === nothing && a.candidates == [:q]
        @test b_.reason === :undeclared && b_.field === :q && b_.candidates == [:x]
        @test c.reason === :not_indexable && c.step == "[2]" && c.declared === Float64
        @test d.reason === :store_shape && d.field === nothing && isempty(d.candidates)
        @test a.selector == "get_state(\"plant\")"             # spelled as authored
        one_field = Model(single(Sawtooth(1.0)); h_max = 1//10)
        d = only(diagnostics(failure(() -> _compile_reads(reads(a = get_state("c")),
                                                          one_field.deployment.build))))
        @test d.reason === :store_shape && d.candidates == [:q]
        @test _compile_reads(reads(a = get_state("c", :q)), one_field.deployment.build) isa Reader
    end
    @testset "a bare port's face is `u` or `y`, which a headless address supplies (§14.4, §14.9, D-437)" begin
        model = Model(bare_ports_world(); h_max = 1//100, Δt_base = 1//100)
        init!(model, set(u = (u = 0.5,)))
        r = _compile_reads(reads(spin = get_output("plant/spin"), spin_y = get_output("plant/spin", "y"),
                                 y = get_output("plant/spin", "[2]"),
                                 flow = get_output("plant/loop/flow"), total = get_output("", "total"),
                                 ramp = get_output("", "ramp")), model.deployment.build)
        v = gather_reads(r, model.executor)
        @test v.spin == SVector(1.0, 0.0) == v.spin_y && v.y === 0.0 && v.flow === 1.0 && v.ramp === 0.0
        @test v.total === signal(model, "plant/summer") === signal(model, "", :total)
        # `signal`'s name left out is the bare output's `y`, on all three homes.
        @test signal(model, "plant/loop/flow") === 1.0 === signal(model, "plant/loop/flow", :y)
        sim = Simulation(build(bare_ports_world()); h_max = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (u = 0.5,)))
        @test signal(sim, "plant/spin") === signal(sim, "plant/spin", :y) === SVector(1.0, 0.0)
        @test signal(latest(sim), "plant/spin") === signal(latest(sim), "plant/spin", :y)
        d = diagnostic(failure(() -> signal(model, "plant/loop")))
        @test (d.reason, d.declares) == (:port_shape, :assembly_face)
        @test startswith(message(d), "the read is signal(\"plant/loop\"), and the read leaves the name out") &&
              !occursin("address", message(d))
        quiet = Model(Group((; sub = single(Sawtooth(1.0)))); h_max = 1//10)   # exports no output face
        d = diagnostic(failure(() -> signal(quiet, "sub")))
        @test (d.reason, d.declares, d.candidates) == (:port_shape, :assembly_face, Symbol[])
        err = failure(() -> _compile_reads(reads(a = get_output("plant/spin", "q"),
                                                 b = get_output("plant/loop"),
                                                 c = get_output("plant/spin", "[3]")),
                                           model.deployment.build))
        (a, b_, c) = diagnostics(err)
        @test a.reason === :undeclared && a.field === :q && a.candidates == [:y]
        @test b_.reason === :port_shape && b_.declares === :output_face
        @test c.reason === :index_bounds && c.step == "[3]"
        # A headless address against named ports, one port or two: the shape triggers.
        named = Model(bare_world(); h_max = 1//100, Δt_base = 1//100)
        (d, e) = diagnostics(failure(() -> _compile_reads(reads(a = get_output("plant"),
                                                                b = get_output("acc")),
                                                          named.deployment.build)))
        @test d.reason === :port_shape && d.field === nothing && d.candidates == [:y, :power]
        @test e.reason === :port_shape && e.candidates == [:y]
        @test d.selector == "get_output(\"plant\")"
        d = diagnostic(failure(() -> signal(named, "acc")))
        @test (d.reason, d.declares, d.candidates) == (:port_shape, :signal, [:y])
        # A path naming no component is refused as `PathResolution` with the
        # root's children (D-440), and the refusal below names a primitive root
        # as every diagnostic does.
        for read in (() -> signal(named, "zzz"), () -> signal(named, "zzz", :y))
            err = try read(); nothing catch e; e end
            @test err isa DiagnosticError && diagnostic(err) isa PathResolution
            @test diagnostic(err).segment == "zzz" && "plant" in diagnostic(err).candidates
        end
        # The refusal names the read it came from, on every source.
        named_sim = Simulation(bare_world(); h_max = 1//100, Δt_base = 1//100)
        init!(named_sim, set(u = (u = 0.5, p = 0.0)))
        signal_entry = "the read signal(\"zzz\")"
        for (entry, read) in ((signal_entry, () -> signal(named, "zzz")), (signal_entry, () -> signal(named_sim, "zzz")),
                              (signal_entry, () -> signal(latest(named_sim), "zzz")),
                              ("`modes`", () -> modes(named, "zzz")), ("`modes`", () -> modes(named_sim, "zzz")),
                              ("`state`", () -> state(named, "zzz")), ("`state`", () -> state(named_sim, "zzz")))
            @test diagnostic(failure(read)).entry == entry
        end
        acc_root = Model(BareAccumulator(); h_max = 1//10)
        @test diagnostic(failure(() -> signal(acc_root, ""))).reason === :port_shape
        # At a primitive mount and at a primitive root, the bare input and output.
        held = Model(Group((; hold = BarePoseHold()); input_wires = ("pose" => "hold/u",)); h_max = 1//10, Δt_base = 1//10)
        init!(held, set(u = (pose = LeafPose(SVector(0.1, 0.2, 0.3), SMatrix{2,2}(0.0, 0.0, 0.0, 0.0)),)))
        r = _compile_reads(at("hold", reads(u = get_input(""), v1 = get_input("", ".v[1]"), y = get_output(""),
                                            m12 = get_output("", "[1,2]"), m12_y = get_output("", "y[1,2]"))),
                           held.deployment.build)
        v = gather_reads(r, held.executor)
        @test v.u.v === SVector(0.1, 0.2, 0.3) && v.v1 === 0.1
        @test v.y === SMatrix{2,2}(5.0, 6.0, 7.0, 8.0) && v.m12 === 7.0 === v.m12_y
        # By path, at a bare primitive below the root, the same reads (D-517).
        r = _compile_reads(reads(u = get_input("hold"), v1 = get_input("hold", ".v[1]"), y = get_output("hold")),
                           held.deployment.build)
        @test gather_reads(r, held.executor) === (u = v.u, v1 = v.v1, y = v.y)
        root = Model(BareScale(); h_max = 1//10)
        init!(root, set(u = (u = 1.5,)))
        r = _compile_reads(reads(u = get_input(""), y = get_output("")), root.deployment.build)
        @test gather_reads(r, root.executor) === (u = 1.5, y = -3.0)
        @test signal(root, "") === -3.0
        # At an assembly, or at a primitive whose contract on that side is named,
        # the headless address is the shape's, the faces in hand.
        diags = diagnostics(failure(() -> _compile_reads(at("plant", reads(a = get_output(""), b = get_input(""))),
                                                         model.deployment.build)))
        @test [(d.reason, d.declares, d.candidates) for d in diags] ==
              [(:port_shape, :output_face, [:total, :spin]), (:port_shape, :input_face, [:u])]
        d = only(diagnostics(failure(() -> _compile_reads(reads(c = get_input("")), model.deployment.build))))
        @test (d.reason, d.declares, d.candidates) == (:port_shape, :input_face, [:u])
        diags = [only(diagnostics(failure(() -> _compile_reads(at(mount, reads(a = selector)),
                                                               named.deployment.build))))
                 for (mount, selector) in (("neg", get_input("")), ("acc", get_output("")))]
        @test [(d.reason, d.declares, d.candidates) for d in diags] ==
              [(:port_shape, :input_port, [:u]), (:port_shape, :output_port, [:y])]
        # By path, as under a mount: refused at an assembly and at a named contract.
        diags = diagnostics(failure(() -> _compile_reads(reads(a = get_input("plant"), b = get_input("plant/loop")),
                                                         model.deployment.build)))
        @test [(d.reason, d.declares, d.path) for d in diags] ==
              [(:port_shape, :input_face, "plant"), (:port_shape, :input_face, "plant/loop")]
        diags = diagnostics(failure(() -> _compile_reads(reads(a = get_input("neg"), b = get_output("acc")),
                                                         named.deployment.build)))
        @test [(d.reason, d.declares, d.candidates) for d in diags] ==
              [(:port_shape, :input_port, [:u]), (:port_shape, :output_port, [:y])]
        d = only(diagnostics(failure(() -> _compile_reads(reads(a = get_output("")),
                                                          Model(Sawtooth(1.0); h_max = 1//10).deployment.build))))
        @test (d.reason, d.declares, d.candidates) == (:port_shape, :output_port, [:q])
    end
end

function readers_levels()
    @testset "`get_input` and `get_output` read a level's inputs and outputs by path, a primitive's ports and an assembly's faces, at the root and under a mount (§14.4, §14.9, D-517)" begin
        model = Model(wrapped_readable(); h_max = 1//10, Δt_base = 1//10)
        init!(model, at("inner", readable_condition()))
        wrapped_build = model.deployment.build
        read_at(read_set) = gather_reads(_compile_reads(read_set, wrapped_build), model.executor)
        # The cells the reads land on, read at their homes: the plant's port and
        # the root input the chain of `inner/u` lands on.
        y, u = signal(model, "inner/plant", :y), signal(model, "", :drive)
        @test u === 1.5
        # An assembly's faces by its path: the output at its producer's port, the
        # input at the root input its chain lands on.
        @test read_at(reads(y = get_output("inner", :y), u = get_input("inner", :u))) === (y = y, u = u)
        # The root's own faces with the empty path, and a primitive's ports by path.
        @test read_at(reads(y = get_output("", :lift), u = get_input("", :drive))) === (y = y, u = u)
        @test read_at(reads(y = get_output("inner/plant", :y), u = get_input("inner/plant", :u))) === (y = y, u = u)
        # Under a mount, the same reads by the path below it, the empty path naming the mount.
        @test read_at(at("inner", reads(y = get_output("", :y), u = get_input("", :u)))) === (y = y, u = u)
        @test read_at(at("inner", reads(y = get_output("plant", :y), u = get_input("plant", :u)))) === (y = y, u = u)
        # One read set holds an inner assembly's face beside a store read.
        @test read_at(reads(q = get_state("inner/plant", :q), y = get_output("inner", :y))).y === y
        # On a simulation and its snapshot alike, the second input through its own chain.
        sim = Simulation(wrapped_readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, at("inner", readable_condition()))
        for source in (sim, latest(sim))
            @test gather(source, get_output("inner", :y)) === signal(source, "inner", :y)
            @test gather(source, get_input("inner", :e)) === signal(source, "", :gap)
        end
        # A plain miss is `:undeclared` at every level, its family the side by kind
        # of level: a primitive's ports, an assembly's faces.
        diags = diagnostics(failure(() -> _compile_reads(reads(a = get_input("", :nope), b = get_input("inner", :nope),
                                                               c = get_output("inner/plant", :nope),
                                                               d = get_output("inner", :nope)), wrapped_build)))
        @test [(d.reason, d.declares, d.path, d.candidates) for d in diags] ==
              [(:undeclared, :input_face, "", [:drive, :gap]), (:undeclared, :input_face, "inner", [:u, :e]),
               (:undeclared, :output_port, "inner/plant", [:y, :power]),
               (:undeclared, :output_face, "inner", [:y])]
    end

    @testset "a name asked on the wrong side is refused with the other read's address in hand, and a name in both contracts resolves on both sides (§14.4, D-210, D-517)" begin
        # At an assembly root: its input face under `get_output`, its output face
        # under `get_input`, each with no list in hand.
        readable_build = build(readable())
        (a, b_) = diagnostics(failure(() -> _compile_reads(reads(a = get_output("", :u), b = get_input("", :y)),
                                                           readable_build)))
        @test (a.reason, a.path, a.field, a.candidates, a.selector) ==
              (:input_not_output, "", :u, Symbol[], "get_output(\"\", :u)")
        @test (b_.reason, b_.path, b_.field, b_.candidates, b_.selector) ==
              (:output_not_input, "", :y, Symbol[], "get_input(\"\", :y)")
        # At a primitive under a mount, spelled as authored.
        d = only(diagnostics(failure(() -> _compile_reads(at("plant", reads(a = get_input("", "power[1]"))),
                                                          readable_build))))
        @test (d.reason, d.mount, d.path, d.field, d.selector) ==
              (:output_not_input, "plant", "plant", :power, "get_input(\"\", \"power[1]\")")
        # A key both contracts declare is a port under `get_output` and an input
        # under `get_input` (D-210); its other output is on the wrong side for `get_input`.
        model = Model(fed(RootCollision(), "u"); h_max = 1//10)
        init!(model, set(u = (in = 1.5,)))
        @test gather(model, reads(y = get_output("c", :u), u = get_input("c", :u))) === (y = 3.0, u = 1.5)
        d = diagnostic(failure(() -> gather(model, get_input("c", :v))))
        @test (d.reason, d.path, d.field) == (:output_not_input, "c", :v)
    end

    @testset "the store selectors still refuse an assembly, and the retired one-argument spellings fail loudly (§14.4, D-517)" begin
        readable_build = build(readable())
        diags = diagnostics(failure(() -> _compile_reads(reads(a = get_state("", :q), b = get_deriv("", :q),
                                                               c = get_mode("", :phase)), readable_build)))
        @test [(d.reason, d.path) for d in diags] == fill((:assembly_path, ""), 3)
        # The pathless face selectors are gone with their holder types.
        @test !any(name -> isdefined(Redstone, name),
                   (:get_input_face, :get_output_face, :GetInputFace, :GetOutputFace))
        # A `Symbol` alone matches no method, and a string alone is a path naming no component.
        @test_throws MethodError get_input(:u)
        @test_throws MethodError get_output(:y)
        d = only(diagnostics(failure(() -> _compile_reads(reads(a = get_input("u")), readable_build))))
        @test d isa PathResolution && d.reason === :unknown_child && d.segment == "u"
    end
end

function test_readers()
    readers_selectors()
    readers_leaf_addresses()
    readers_resolution()
    readers_mounts()
    readers_sources()
    readers_heads_and_activations()
    readers_bare_names()
    readers_levels()
    test_gather_by_hand()
end

# --- reads evaluated by hand (§14.4, D-488) ------------------------------------

# A plant off its zero state, a discrete store and a mine whose event throws once
# `sig` is set, so `init!` fails inside boundary zero after the plan and the sweep.
status_world() = Group((; plant = Plant(q₀ = SVector(1.0, 2.0)), ctl = DiscreteAccumulator(3.0), mine = Mine());
                       input_wires = ("u" => "plant/u", "e" => "ctl/e", "sig" => "mine/sig"))
status_condition() = combine(at("plant", set(x = (q = SVector(5.0, 6.0),))), set(u = (u = 2.0, e = 0.0, sig = true)))

# Every home `gather` reads at rest, a mount included: the walk as data against
# the compiled reader, so the two paths cannot drift.
hand_reads() = reads(q = get_state("plant", :q), v = get_state("plant", "q[2]"),
                     acc = get_state("ctl", :acc), phase = get_mode("src", :phase),
                     y = get_output("plant", :y), u = get_input("", :u), face = get_output("", :y))

function test_gather_by_hand()
    @testset "`gather` on a source walks what the compiled reader reads, on every source (§14.4, D-488)" begin
        model = Model(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(model, readable_condition())
        @test gather(model, hand_reads()) ==
              gather_reads(_compile_reads(hand_reads(), model.deployment.build), model.executor)
        @test gather(model, hand_reads()) ==
              (q = SVector(0.3, -0.2), v = -0.2, acc = 4.0, phase = RUNNING, y = 0.3, u = 1.5, face = 0.3)
        @test gather(model, get_state("plant", "q[2]")) === -0.2
        wrapped = Model(wrapped_readable(); h_max = 1//10, Δt_base = 1//10)
        init!(wrapped, at("inner", readable_condition()))
        mounted = at("inner", hand_reads())
        @test gather(wrapped, mounted) == gather_reads(_compile_reads(mounted, wrapped.deployment.build), wrapped.executor)
        @test gather(wrapped, mounted) == gather(model, hand_reads())
        pose = Model(pose_model(); h_max = 1//10)
        init!(pose)
        @test gather(pose, pose_reads()) == gather_reads(_compile_reads(pose_reads(), pose.deployment.build), pose.executor)
        # The simulation reads its model's; a snapshot its own table, a store selector refused.
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        table = reads(y = get_output("plant", :y), u = get_input("", :u), face = get_output("", :y))
        @test gather(sim, hand_reads()) == gather(model, hand_reads())
        @test gather(latest(sim), table) == gather(sim, table) == (y = 0.3, u = 1.5, face = 0.3)
        @test gather(latest(sim), get_output("", :y)) === 0.3
        d = diagnostic(failure(() -> gather(latest(sim), get_state("plant", :q))))
        @test d isa ReadResolution && d.reason === :store_selector && d.label === nothing
        err = failure(() -> gather(latest(sim), reads(a = get_state("plant", :q), y = get_output("plant", :y))))
        @test [(d.label, d.reason) for d in diagnostics(err)] == [(:a, :store_selector)]
        # A model at rest holds no derivative; a lone selector throws alone, a set collects.
        err = failure(() -> gather(sim, get_deriv("plant", :q)))
        @test err isa DiagnosticError{ReadResolution} && diagnostic(err).reason === :deriv_at_rest
        err = failure(() -> gather(model, reads(a = get_deriv("plant", :q), b = get_output("plant", :zz))))
        @test [(d.label, d.reason) for d in diagnostics(err)] == [(:a, :deriv_at_rest), (:b, :undeclared)]
        # The derivative is refused only once it resolves, so a wrong one keeps its own reason.
        err = failure(() -> gather(model, reads(c = get_deriv("ctl", :acc), z = get_deriv("plant", :zz))))
        @test [(d.label, d.reason) for d in diagnostics(err)] == [(:c, :discrete_deriv), (:z, :undeclared)]
        @test (last(diagnostics(err)).declares, last(diagnostics(err)).candidates) == (:state_field, [:q])
        @test diagnostic(failure(() -> gather(model, get_state("plantt", :q)))) isa PathResolution
        @test diagnostic(failure(() -> gather(sim, (a = get_output("plant", :y),)))) isa ReadSetMisuse
        @test diagnostic(failure(() -> gather(latest(sim), (a = get_output("plant", :y),)))) isa ReadSetMisuse
    end
    @testset "`signal` takes a leaf address as a selector does, `state` reads the whole state, and each takes any string as a path (§14.4, D-488, D-511)" begin
        sim = Simulation(parsed_model(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, parsed_condition())
        for source in (sim, sim.model, latest(sim))
            @test signal(source, "", :v) === SVector(7.0, 8.0, 9.0)
            @test signal(source, "", :pose).v === SVector(0.5, -0.25, 3.0)
            @test signal(source, "", :att_theta) === 0.5 === signal(source, "c", :θ)
            @test signal(source, "c", :pose).m[1, 2] === 3.0
            @test signal(source, "", :left_brake)[2] === 2.5
            # A leaf step reads what the walked value holds, at an output and at an input.
            @test signal(source, "", "pose.v[2]") === -0.25 === signal(source, "c", "pose.v[2]")
            @test signal(source, "", "left_brake[2]") === 2.5
            @test signal(source, "", "v") === SVector(7.0, 8.0, 9.0)
            # A `SubString` serves as a path and as an address.
            (path, address) = split("c/θ", '/')
            @test signal(source, path, address) === 0.5 === signal(source, path, :θ)
            # A refusal spells the read as given.
            d = diagnostic(failure(() -> signal(source, "", "pose.w[2]")))
            @test d isa ReadResolution && (d.reason, d.step, d.label) == (:no_such_field, ".w", nothing)
            @test d.selector == "signal(\"\", \"pose.w[2]\")"
            d = diagnostic(failure(() -> signal(source, "", :nope)))
            @test (d.reason, d.declares, d.field) == (:undeclared, :signal, :nope)
            @test d.candidates == [:att_theta, :left_brake, :pose, :v]
        end
        component_path = first(split("c/θ", '/'))
        for source in (sim, sim.model)
            @test state(source, component_path) === state(source, "c")
            @test modes(source, component_path) === modes(source, "c") === nothing
        end
        model = Model(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(model, readable_condition())
        @test state(model, "plant") == (q = SVector(0.3, -0.2),) && state(model, "plant").q[2] === -0.2
        @test state(model, "ctl") === (acc = 4.0,)
        @test_throws MethodError state(model, "plant", :q)
        @test_throws MethodError state(sim, "c", "q[2]")
    end

    @testset "`state` reads a continuous component at its layout offset, past a discrete one and another continuous one (§7.1, D-261)" begin
        group = Group((; k = Constant(1.0), kv = Constant(SVector(0.0, 0.0)), d = UnitDelay(0.0),
                         a = Integrator(x0 = 1.5), b = Integrator(x0 = SVector(2.0, 3.0)));
                      local_wires = ("k/y" => "d/u", "k/y" => "a/u", "kv/y" => "b/u"))
        model = Model(group; h_max = 1//10, Δt_base = 1//10)
        init!(model, set())
        @test state(model, "a") === 1.5
        @test state(model, "b") === SVector(2.0, 3.0)
    end
    @testset "a value read and `get_input` take an input's name at the cell that feeds it, and `get_output` refuses it naming `get_input` (§14.4, D-488, D-516, D-517)" begin
        sim = Simulation(sibling_fed(q₀ = SVector(0.4, -0.2)); h_max = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        for source in (sim, sim.model, latest(sim))   # a name given as a string alike
            @test signal(source, "trig", :sig) === 0.4 === signal(source, "trig", "sig")
            @test signal(source, "plant", :u) === 1.0
            # By path, `get_input` reads the feeding port and the root input.
            @test gather(source, get_input("trig", :sig)) === 0.4
            @test gather(source, get_input("plant", :u)) === 1.0
        end
        # An unknown name comes with the path's names, its inputs' included.
        d = diagnostic(failure(() -> signal(sim, "trig", :nope)))
        @test (d.reason, d.candidates) == (:undeclared, [:on, :sig])
        # `get_output` on an input's name is refused with no feeder and no list;
        # the selector as authored is what the message turns into the
        # `get_input` at the same address (D-517).
        d = diagnostic(failure(() -> gather(sim, get_output("trig", :sig))))
        @test (d.reason, d.path, d.field, d.candidates) == (:input_not_output, "trig", :sig, Symbol[])
        @test d.selector == "get_output(\"trig\", :sig)"
        d = diagnostic(failure(() -> gather(sim, get_output("plant", :u))))
        @test (d.reason, d.path, d.field) == (:input_not_output, "plant", :u)
        d = only(diagnostics(failure(() -> _compile_reads(reads(a = get_output("trig", :sig)),
                                                          sim.model.deployment.build))))
        @test (d.label, d.reason) == (:a, :input_not_output)
        # An assembly's input face reads through its chain, and a mounted read names
        # the read as authored under its mount.
        wrapped = Simulation(Group((; w = sibling_fed(q₀ = SVector(0.4, -0.2))); input_wires = ("u" => "w/u",));
                             h_max = 1//10, Δt_base = 1//10)
        init!(wrapped, set(u = (u = 1.0,)))
        @test signal(wrapped, "w", :u) === 1.0 && signal(wrapped, "w/trig", :sig) === 0.4
        @test gather(wrapped, reads(u = get_input("w", :u), sig = get_input("w/trig", :sig))) === (u = 1.0, sig = 0.4)
        @test gather(wrapped, at("w", reads(u = get_input("", :u), sig = get_input("trig", :sig)))) ===
              (u = 1.0, sig = 0.4)
        d = only(diagnostics(failure(() -> gather(wrapped, at("w", reads(a = get_output("trig", :sig)))))))
        @test (d.reason, d.mount, d.path, d.selector) == (:input_not_output, "w", "w/trig", "get_output(\"trig\", :sig)")
    end
    @testset "`gather` keeps a bare store's steps, a lone read's wording and the source rule; a value read takes the bare whole (§14.4, D-437, D-438, D-488)" begin
        held_sim = Simulation(Group((; hold = BarePoseHold()); input_wires = ("pose" => "hold/u",)); h_max = 1//10, Δt_base = 1//10)
        init!(held_sim, set(u = (pose = LeafPose(SVector(0.1, 0.2, 0.3), SMatrix{2,2}(0.0, 0.0, 0.0, 0.0)),)))
        held = held_sim.model
        # A stepped leaf into a bare store reads the component by `gather`; `state` reads it whole.
        @test state(held, "hold") === state(held_sim, "hold") ===
              LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(5.0, 6.0, 7.0, 8.0))
        @test gather(held, get_state("hold", ".v[2]")) === 2.0
        stepped = reads(v2 = get_state("hold", ".v[2]"), m = get_state("hold", ".m[2,1]"))
        @test gather(held, stepped) == gather_reads(_compile_reads(stepped, held.deployment.build), held.executor) ==
              (v2 = 2.0, m = 6.0)
        # `signal` with the name left out reads a bare output whole, on every source.
        for source in (held_sim, held, latest(held_sim))
            @test signal(source, "hold") === signal(source, "hold", :y) === SMatrix{2,2}(5.0, 6.0, 7.0, 8.0)
        end
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        # A lone selector's path refusal does not call it labeled.
        d = diagnostic(failure(() -> gather(sim, get_state("plantt", :q))))
        @test d isa PathResolution && startswith(d.entry, "the read get_state(")
        # A snapshot refuses every store selector, a derivative included.
        d = diagnostic(failure(() -> gather(latest(sim), get_deriv("plant", :q))))
        @test (d.reason, d.declares) == (:store_selector, :state_field) && !occursin("mode", message(d))
    end
    @testset "`gather` evaluates a whole tap set list by list, and `series` refuses one with its lists named (§14.4, §14.10, D-488)" begin
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        tap_set = taps(x = (q1 = get_state("plant", "q[1]"), q2 = get_state("plant", "q[2]")),
                       u = (u = get_input("", :u),), y = (y = get_output("plant", :y), face = get_output("", :y)))
        whole = (x = (q1 = 0.3, q2 = -0.2), u = (u = 1.5,), y = (y = 0.3, face = 0.3))
        @test gather(sim, tap_set) === gather(sim.model, tap_set) === whole
        @test gather(sim, tap_set) === (x = gather(sim, tap_set.x), u = gather(sim, tap_set.u), y = gather(sim, tap_set.y))
        wrapped = Model(wrapped_readable(); h_max = 1//10, Δt_base = 1//10)
        init!(wrapped, at("inner", readable_condition()))
        @test gather(wrapped, at("inner", tap_set)) === whole
        # A snapshot refuses the `x` list's store selectors, collected as that read set's.
        err = failure(() -> gather(latest(sim), tap_set))
        @test [(d.label, d.reason) for d in diagnostics(err)] == [(:q1, :store_selector), (:q2, :store_selector)]
        @test gather(latest(sim), taps(u = (u = get_input("", :u),),
                                       y = (y = get_output("plant", :y), face = get_output("", :y)))) ==
              (x = (;), u = (u = 1.5,), y = (y = 0.3, face = 0.3))
        # The first list with a refusal throws its own.
        err = failure(() -> gather(sim, taps(x = (a = get_state("plant", :zz),), y = (b = get_output("plant", :zz),))))
        @test [(d.label, d.reason) for d in diagnostics(err)] == [(:a, :undeclared)]
        d = diagnostic(failure(() -> series(sim, tap_set)))
        @test d isa ReadSetMisuse && d.reason === :tap_set && d.observed === Taps
    end
    @testset "a read by hand follows the model's consistency and is refused for none (§14.4, §9.3, D-488)" begin
        # Before the first `init!` the stores hold their declared initial values,
        # and the table what the build's probe left: `y_state` at the initial
        # state, and the stage-2 `power` off the root input's probe value, zero.
        fresh = Model(status_world(); h_max = 1//10, Δt_base = 1//10)
        @test !fresh.consistent
        @test state(fresh, "plant") == (q = SVector(1.0, 2.0),) && state(fresh, "ctl") === (acc = 0.0,)
        @test modes(fresh, "mine") === (blown = false,) === gather(fresh, reads(blown = get_mode("mine", :blown)))
        @test signal(fresh, "plant", :y) === 1.0 && signal(fresh, "plant", :power) === 0.0
        @test signal(fresh, "", :u) === 0.0 && gather(fresh, get_input("", :sig)) === false
        # A throw inside `init!` leaves `built`, the state the plan applied and
        # the cells the sweep wrote before it, and every read still serves.
        failed = Simulation(status_world(); h_max = 1//10, Δt_base = 1//10)
        @test failure(() -> init!(failed, status_condition())) isa StepError
        @test !failed.model.consistent && lifecycle(failed) === :built
        @test state(failed, "plant") == (q = SVector(5.0, 6.0),) && modes(failed, "mine") === (blown = false,)
        @test signal(failed, "plant", :y) === 5.0 && signal(failed, "plant", :power) === 12.0
        @test signal(failed, "", :sig) === true && gather(failed, get_state("plant", "q[2]")) === 6.0
    end
    @testset "`get_mode` reads a mode as `get_state` reads a discrete field, on the readers of live stores alone (§14.4, §14.7, §14.10, D-490)" begin
        # The full address on a mode, by hand and compiled alike, at either
        # activation: the `m` store keeps `m_init`'s type under a `Dual` world.
        for T in (Float64, D8)
            model = Model(single(PoseModes()), T; h_max = 1//10)
            init!(model, at("c", set(m = (phase = ON, gains = SVector(4, 5)))))
            compiled = gather_reads(_compile_reads(pose_mode_reads(), model.deployment.build, T), model.executor)
            @test gather(model, pose_mode_reads()) == compiled
            @test compiled.whole === compiled.short === LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(5.0, 6.0, 7.0, 8.0))
            @test (compiled.v2, compiled.m12, compiled.g2, compiled.phase) === (2.0, 7.0, 5, ON)
            @test gather(model, get_mode("c", "pose.m[2,1]")) === 6.0
        end
        # A bare `m` store takes a headless address, its head the letter.
        bare = Model(bare_world(); h_max = 1//10, Δt_base = 1//10)
        init!(bare, combine(set(u = (u = 0.5, p = 0.0)), at("latch", set(m = true))))
        bare_reads = reads(m = get_mode("latch"), m_named = get_mode("latch", :m))
        @test gather(bare, bare_reads) == gather_reads(_compile_reads(bare_reads, bare.deployment.build), bare.executor) ==
              (m = true, m_named = true)
        # The refusals, collected: a headless address against named modes, an
        # unknown mode, a component with no modes and a discrete one, an
        # assembly's path, a step into an enum and a named head on a bare `m`.
        model = Model(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(model, readable_condition())
        err = failure(() -> gather(model, reads(a = get_mode("src"), b = get_mode("src", :phse),
                                                c = get_mode("plant"), d = get_mode("plant", :phase),
                                                e = get_mode("ctl"), f = get_mode("", :phase),
                                                g = get_mode("src", "phase.x"))))
        @test [(d.label, d.reason, d.declares, d.candidates) for d in diagnostics(err)] ==
              [(:a, :store_shape, :mode_field, [:phase]), (:b, :undeclared, :mode_field, [:phase]),
               (:c, :store_shape, :mode_field, Symbol[]), (:d, :undeclared, :mode_field, Symbol[]),
               (:e, :store_shape, :mode_field, Symbol[]), (:f, :assembly_path, nothing, Symbol[]),
               (:g, :no_such_field, nothing, Symbol[])]
        d = diagnostic(failure(() -> gather(bare, get_mode("latch", :phase))))
        @test (d.reason, d.declares, d.candidates, d.label) == (:undeclared, :mode_field, [:m], nothing)
        # A simulation reads its model's; every snapshot-bound reader refuses it by source.
        sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, readable_condition())
        @test gather(sim, get_mode("src", :phase)) === RUNNING === modes(sim, "src").phase
        wrapped = Model(wrapped_readable(); h_max = 1//10, Δt_base = 1//10)
        init!(wrapped, at("inner", readable_condition()))
        @test gather(wrapped, at("inner", reads(p = get_mode("src", :phase)))) === (p = RUNNING,)
        built_sim = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        for refused in (() -> gather(latest(sim), reads(p = get_mode("src", :phase))),
                        () -> series(sim, reads(p = get_mode("src", :phase))),
                        () -> attach!(built_sim, Pad("t"), Readout(p = get_mode("src", :phase))))
            d = only(diagnostics(failure(refused)))
            @test d isa ReadResolution && (d.reason, d.declares, d.field) == (:store_selector, :mode_field, :phase)
        end
        @test isempty(built_sim.data_plane.roster)
        # No tap list takes it, a mode having no derivative.
        err = failure(() -> linearize(sim, taps(x = (a = get_mode("src", :phase),), y = (b = get_mode("src", :phase),))))
        @test [(d.label, d.reason, d.list, d.tap) for d in diagnostics(err)] ==
              [(:a, :tap_kind, :x, nothing), (:b, :tap_kind, :y, nothing)]
        # A trim problem's read set takes it, validated against `m_init`.
        mode_problem(name) = TrimProblem(guess = (;), lower = (;), upper = (;),
                                         condition = d -> readable_condition(),
                                         reads = reads(p = get_mode("src", name), q = get_state("plant", :q)),
                                         residuals = (r, d) -> (z = 0.0 * r.q[1],), tolerances = (z = 1e-9,),
                                         checks = (r, d) -> (running = r.p === RUNNING ? 0.0 : 1.0,),
                                         check_tolerances = (running = 0.5,))
        trimmed = Simulation(readable(); h_max = 1//10, Δt_base = 1//10)
        @test trim!(trimmed, mode_problem(:phase); baseline = readable_condition()).committed_checks === (running = 0.0,)
        d = only(filter(d -> d isa ReadResolution, diagnostics(failure(() -> trim!(trimmed, mode_problem(:phse); baseline = readable_condition())))))
        @test (d.label, d.reason, d.declares, d.candidates) == (:p, :undeclared, :mode_field, [:phase])
    end
end
