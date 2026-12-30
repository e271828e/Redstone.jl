# --- the compiled executor (§9.7) ---------------------------------------------
# The four phase bodies are the loop's whole surface onto compiled code: a fixed
# roster, total in both arities, and allocation-free however wide the chunked
# walk gets. The tier gating over those same entries is asserted where the rates
# are (`test_multirate.jl`).

const BLOCKS = (:sweep_1, :sweep_2, :rhs, :ticks)   # the four blocks, both arities

# Samples the process's compile time at every derivative, into `COMPILE_NS`.
const COMPILE_NS = UInt64[]
struct CompileSampler <: AbstractComponent end
x_init(::CompileSampler) = (q = 0.0,)
y_types(::CompileSampler) = (q = Float64,)
y_state(::CompileSampler, (; x)) = (q = x.q,)
x_deriv(::CompileSampler, _) = (push!(COMPILE_NS, Base.cumulative_compile_time_ns()[1]); (q = 1.0,))

# Its one event fires at t = 0.35, plain for `Bool` and localized for `Float64`.
struct LateTrip{G} <: AbstractComponent end
x_init(::LateTrip) = (q = -0.35,)
m_init(::LateTrip) = (n = 0,)
y_types(::LateTrip) = (n = Int,)
y_state(::LateTrip, (; m)) = (n = m.n,)
x_deriv(::LateTrip, _) = (q = 1.0,)
late_trip(_, (; x, m)) = (x = (q = x.q - 10.0,), m = (n = m.n + 1,))
state_events(::LateTrip{Bool}) = (trip = StateEvent((_, (; x)) -> x.q >= 0.0, late_trip; localized = false),)
state_events(::LateTrip{Float64}) = (trip = StateEvent((_, (; x)) -> x.q, late_trip; localized = true),)

function test_executor()
    @testset "the allocation read keeps the call's result (§9.8)" begin
        cell(x) = Ref(x)                                # allocates its result and nothing else
        cell(1.0)
        @test allocated_bytes(cell, 1.0) == 16
        scaled_cell(x; scale = 1.0) = Ref(scale * x)    # the same behind a keyword
        scaled_cell(1.0; scale = 2.0)
        @test allocated_bytes(scaled_cell, 1.0; scale = 2.0) == 16
        @test allocated_bytes(+, 1.0, 2.0) == 0         # a clean call that returns a value
    end

    @testset "a call passes the executor as one reference, never its fields (§9.7)" begin
        @test !Base.allocatedinline(typeof(Model(feedback_model(); h_max = 1//100).executor))
    end

    @testset "the phase-body roster is fixed and total (§9.7)" begin
        sim = Simulation(feedback_model(); h_max = 1//100)
        bodies = phase_bodies(sim)
        @test keys(bodies) === (:sweep_1, :sweep_2, :rhs, :ticks, :events, :projections)
        @test bodies.ticks() === nothing            # empty body: legal, a no-op
        @test bodies.ticks(3) === nothing           # and total in both arities
        @test isempty(bodies.events) && isempty(bodies.projections)
        bodies_allocate_nothing(sim)

        # One stage-1 return over both homes (§5.3): `Motor` returns `ω` from
        # `x` and `running` from `m` in a single `y_state`, so its stage-1
        # block is one entry and the canary holds over it.
        motor_sim = Simulation(fed(Motor(1.0), "M_load"); h_max = 1//100)
        bodies = phase_bodies(motor_sim)
        walk = walked(bodies.sweep_1, :interior)
        @test length(walk) == count(e -> e isa Entry{FN_Y_STATE}, walk) == 1
        bodies_allocate_nothing(motor_sim)
    end

    @testset "the chunk walk is allocation-free at any width (§9.7)" begin
        # Six independent loops at chunk_size = 1: sweep_2 walks 18 one-entry
        # chunks — a chunk count no other fixture approaches — so the §9.8 canary
        # covers the outer walk over the chunks itself, not just the entry
        # walks within one chunk.
        six = Group(NamedTuple{ntuple(i -> Symbol(:m, i), 6)}(ntuple(_ -> feedback_model(), 6));
                    input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 6),))
        sim = Simulation(six; h_max = 1//100, chunk_size = 1)
        @test length(sim.model.executor.bodies.sweep_2.interior) > 16
        # `Model`'s build form forwards `chunk_size` as `Simulation`'s does (§9.2).
        @test length(Model(six; h_max = 1//100, chunk_size = 1).executor.bodies.sweep_2.interior) ==
              length(sim.model.executor.bodies.sweep_2.interior)
        bodies_allocate_nothing(sim)

        # Past 32 elements, where a `Base.tail` recursion stops inferring and
        # allocates at every call. Forty loops at chunk_size = 1 give sweep_2
        # 120 chunks; at chunk_size = 40 one chunk holds 40 entries.
        forty = Group(NamedTuple{ntuple(i -> Symbol(:m, i), 40)}(ntuple(_ -> feedback_model(), 40));
                      input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 40),))
        for chunk_size in (1, 40)
            sim = Simulation(forty; h_max = 1//100, chunk_size)
            sweep_2 = sim.model.executor.bodies.sweep_2
            @test length(sweep_2.interior) == 120 ÷ chunk_size
            @test length(first(sweep_2.interior).entries) == chunk_size
            bodies_allocate_nothing(sim)
        end

        # The event set's walks, at 40 projections and 40 events: forty
        # one-entry chunks at chunk_size = 1, one chunk of forty at 40.
        rotors = Group(NamedTuple{ntuple(i -> Symbol(:p, i), 40)}(
            ntuple(_ -> Group((; rot = Rotor(), saw = Sawtooth(1.0))), 40)))
        for chunk_size in (1, 40)
            sim = Simulation(rotors; h_max = 1//100, chunk_size)
            init!(sim)
            @test length(phase_bodies(sim).projections) == 40
            @test length(phase_bodies(sim).events) == 40
            events = sim.model.executor.events
            for chunks in (events.projections, events.guards, events.handlers)
                @test length(chunks) == 40 ÷ chunk_size
                _walk(chunks)
                @test allocated_bytes(_walk, chunks) == 0
            end
            fill!(events.fire, true)                # …and with every handler run
            _walk(events.handlers)
            @test allocated_bytes(_walk, events.handlers) == 0
        end
    end

    @testset "no type above a chunk names the model's entries, so the loop compiles once for models of one table type (§9.7)" begin
        loops(n) = Group(NamedTuple{ntuple(i -> Symbol(:m, i), n)}(ntuple(_ -> feedback_model(), n));
                         input_wires = ("ref" => ntuple(i -> "m$(i)/ref", n),))
        # Each loop runs at its own rate, so a walk that reorders or drops an
        # entry changes the state below.
        rotor_saws(n) = Group(NamedTuple{ntuple(i -> Symbol(:p, i), n)}(
            ntuple(i -> Group((; rot = Rotor(; ω = 1.0 + i / 100),
                                 saw = Sawtooth(1.0 + i / 100))), n)))
        @test typeof(Simulation(loops(6); h_max = 1//100)) ===
              typeof(Simulation(loops(40); h_max = 1//100)) ===
              typeof(Simulation(rotor_saws(40); h_max = 1//100))

        # The event-set walks cross chunk borders: forty events and forty
        # projections at chunk size 4 sit in ten chunks each, and the run past
        # three wraps is the run at 16 and at 64.
        rotors = rotor_saws(40)
        runs = map((4, 16, 64)) do chunk_size
            sim = Simulation(rotors; h_max = 1//100, chunk_size)
            init!(sim)
            run!(sim; t_end = 3.5)
            sim
        end
        events = runs[1].model.executor.events
        @test length(events.guards) == length(events.handlers) == length(events.projections) == 10
        @test all(state(runs[1], "p$(i)/saw").q < 1 for i in 1:40)   # every saw wrapped
        @test runs[1].model.executor.xbuf == runs[2].model.executor.xbuf == runs[3].model.executor.xbuf

        # A body with no gated entry walks its interior at a boundary, its chunks
        # held once, and the boundary call writes what the interior does.
        sim = Simulation(feedback_model(); h_max = 1//100)
        init!(sim, set(u = (ref = 0.5,)))
        run!(sim; t_end = 0.1)
        rhs = phase_bodies(sim).rhs
        @test rhs.interior === rhs.boundary
        rhs(); ẋ_interior = copy(sim.model.executor.ẋbuf)
        fill!(sim.model.executor.ẋbuf, NaN); rhs(3)
        @test sim.model.executor.ẋbuf == ẋ_interior
    end

    @testset "the event and projection callables ride with the four blocks (§9.7)" begin
        sim = Simulation(Group((; rot = Rotor(), saw = Sawtooth(1.0))); h_max = 1//100)
        init!(sim)
        bodies = phase_bodies(sim)
        @test collect(keys(bodies.events)) == [("saw", :wrap)]
        @test collect(keys(bodies.projections)) == ["rot"]
        event = bodies.events[("saw", :wrap)]
        @test event.guard() isa Float64        # the sign-form guard over the live bundle
        event.handler(); bodies.projections["rot"]()
        for f in (event.guard, event.handler, bodies.projections["rot"])
            @test allocated_bytes(f) == 0
        end
    end

    @testset "each kind of dispatch leaves the cursor naming no component (§13.4, D-502)" begin
        # One body per kind of dispatch, run alone from a cursor that names a
        # component no model has: a kind that did not clear as it returned would
        # leave its own component there, and a body that ran nothing leaves -1.
        sim = Simulation(Group((; rot = Rotor(), saw = Sawtooth(1.0), k = Constant(1.0),
                                  d = UnitDelay(0.0), g = Gain(2.0));
                               local_wires = ("k/y" => "d/u", "d/y" => "g/e"));
                         h_max = 1//100, Δt_base = 1//100)
        init!(sim)
        bodies, cursor = phase_bodies(sim), sim.model.executor.cursor
        cleared(f) = (cursor.comp = -1; f(); cursor.comp == 0)
        for name in BLOCKS
            @test cleared(() -> bodies[name](0))    # index 0 admits every gated entry
        end
        @test cleared(bodies.sweep_1) && cleared(bodies.sweep_2) && cleared(bodies.rhs)
        event = bodies.events[("saw", :wrap)]
        @test cleared(event.guard) && cleared(event.handler)
        @test cleared(bodies.projections["rot"])
        events = sim.model.executor.events
        fill!(events.fire, true)
        for chunks in (events.projections, events.guards, events.handlers)
            @test cleared(() -> _walk(chunks))
        end
    end

    @testset "the update and handler bundles gather behind a barrier (§9.7)" begin
        # The compiler's escape analysis runs on a body whose only writes are
        # field stores, and costs about the cube of a value's leaf count when
        # the body builds the value from as many buffer loads. The update entry
        # and the handler write a store by field store, so their bundles gather
        # through `gather_input_barrier`: the compiled walk invokes it, and the
        # call keeps the walk allocation-free. A 100-wide `UnitDelay` compiled
        # in 7 s inline and in 0.4 s behind the barrier.
        invokes_barrier(f, types) =
            any(first(only(Base.code_typed(f, types))).code) do stmt
                stmt isa Expr && stmt.head === :invoke || return false
                callee = stmt.args[1]
                callee isa Core.CodeInstance && (callee = callee.def)
                callee.def.name === :gather_input_barrier
            end
        wide = zero(SVector{100, Float64})
        sim = Simulation(Group((; k = Constant(wide), d = UnitDelay(wide));
                               local_wires = ("k/y" => "d/u",)); h_max = 1//100, Δt_base = 1//100)
        init!(sim)
        ticks = phase_bodies(sim).ticks
        chunk_type(body) = (typeof(only(body.boundary)),)
        @test invokes_barrier(Redstone._run_chunk, chunk_type(ticks))
        @test !invokes_barrier(Redstone._run_chunk, chunk_type(phase_bodies(sim).sweep_1))
        ticks(1)
        @test allocated_bytes(ticks, 1) == 0

        sim = Simulation(Group((; k = Constant(wide), r = Constant(false),
                                  d = Integrator(x0 = wide, reset = true));
                               local_wires = ("k/y" => "d/u", "r/y" => "d/reset")); h_max = 1//100)
        init!(sim)
        event = phase_bodies(sim).events[("d", :reset)]
        @test invokes_barrier(event.handler, ())
        @test !invokes_barrier(event.guard, ())
        event.handler()
        @test allocated_bytes(event.handler) == 0
    end

    @testset "a bare store's write replaces it whole, its law the declared shape's (§9.5, §9.8, D-235)" begin
        mode_store = Ref(false)
        Redstone._merge_modes!(mode_store, true, "p", :handler, :e)
        @test mode_store[] === true
        d = diagnostic(failure(() -> Redstone._merge_modes!(mode_store, 1, "p", :handler, :e)))
        @test d isa ConformanceFailure && d.reason === :field_type && d.shape === :mode &&
              d.field === :m && d.observed === Int && d.declared === Bool
        d = diagnostic(failure(() -> Redstone._merge_modes!(mode_store, (fired = true,), "p",
                                                            :handler, :e)))
        @test d.field === :m && d.observed === @NamedTuple{fired::Bool}
        d = diagnostic(failure(() -> Redstone._store_successor!(Ref(0), 0.5, "p", :s_update)))
        @test d.reason === :field_type && d.shape === :s_init && d.field === :s &&
              d.observed === Float64 && d.declared === Int
        # A named store's write, at run time as at the build (D-151).
        named_store = Ref((a = 0.0, b = 0))
        Redstone._store_successor!(named_store, (b = 2, a = 1.0), "p", :s_update)
        @test named_store[] === (a = 1.0, b = 2)
        d = diagnostic(failure(() -> Redstone._store_successor!(named_store, (b = 2, a = 1), "p",
                                                                :s_update)))
        @test d.reason === :field_type && d.shape === :s_init && d.field === :a &&
              d.observed === Int && d.declared === Float64
        d = diagnostic(failure(() -> Redstone._store_successor!(named_store, (a = 1.0,), "p",
                                                                :s_update)))
        @test d.reason === :field_set && d.observed_fields == [:a] && d.declared_fields == [:a, :b]
        d = diagnostic(failure(() -> Redstone._store_successor!(named_store, 1.0, "p", :s_update)))
        @test d.reason === :return_type && d.observed === Float64
        # Over bare stores, and a stateless leaf marked `nothing`, the phase
        # bodies allocate nothing, the always-on check folded away.
        sim = Simulation(bare_world(); h_max = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (u = 0.5, p = 0.0)))
        step!(sim)
        bodies = phase_bodies(sim)
        for name in BLOCKS
            body = bodies[name]
            body(); body(0)
            @test allocated_bytes(body) == 0
            @test allocated_bytes(body, 0) == 0
        end
    end

    @testset "a bare side is one cell, gathered and written as its value (§5.2, §9.5, §9.8, D-437)" begin
        table = SignalTable(NamedTuple{(_cell_key(Float64),)}((zeros(2),)))
        addr = Redstone.CellAddr{Float64,1}((1,))
        Redstone.scatter_group!(table, addr, 2.5, Float64, "p", :y_state)
        @test Redstone.gather_input(addr, table) === 2.5
        @test Redstone.gather_input((; a = addr), table) === (a = 2.5,)
        d = diagnostic(failure(() -> Redstone.scatter_group!(table, addr, 1, Float64, "p", :y_state)))
        @test d isa ConformanceFailure && d.reason === :field_type && d.shape === :ports &&
              d.field === :y && d.observed === Int && d.declared === Float64
        # Over bare contracts at depth, under a `Dual` activation too, the phase
        # bodies allocate nothing, the check folded away.
        for T in (Float64, ServiceDual)
            model = Model(bare_ports_world(), T; h_max = 1//100, Δt_base = 1//100)
            init!(model, set(u = (u = 0.5,)))
            bodies = phase_bodies(model)
            for name in BLOCKS
                body = bodies[name]
                body(); body(0)
                @test allocated_bytes(body) == 0
                @test allocated_bytes(body, 0) == 0
            end
        end
    end

    @testset "a door compiles every chunk the loop calls, so no step of the first run compiles, a first event's included (§9.7, D-556)" begin
        # `Rodas5P` walks chunks of its own, at `ServiceDual`, the second sweep's for `feed` alone.
        for G in (Bool, Float64), algorithm in (RK4(), Rodas5P())
            sim = Simulation(Group((; late = LateTrip{G}(), sampler = CompileSampler(), feed = Fn{Float64}(v -> 3v - 1));
                                   local_wires = ("sampler/q" => "feed/u",)); h_max = 1//10, algorithm)
            Base.cumulative_compile_timing(true)
            init!(sim)
            counts = specialization_counts((_run_chunk,))
            empty!(COMPILE_NS)
            run!(sim; t_end = 1.0)
            Base.cumulative_compile_timing(false)
            @test modes(sim, "late").n == 1
            @test specialization_counts((_run_chunk,)) == counts      # the first step's derivatives
            @test first(COMPILE_NS) == last(COMPILE_NS)               # every step after it
        end
    end
end
