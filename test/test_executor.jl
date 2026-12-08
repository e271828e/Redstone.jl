# --- the compiled executor (§9.7) ---------------------------------------------
# The four phase bodies are the loop's whole surface onto compiled code: a fixed
# roster, total in both arities, and allocation-free however wide the chunked
# walk gets. The tier gating over those same entries is asserted where the rates
# are (`test_multirate.jl`).

const BLOCKS = (:sweep_1, :sweep_2, :rhs, :ticks)   # the four blocks, both arities

function test_executor()
    @testset "the allocation read keeps the call's result (§9.8)" begin
        cell(x) = Ref(x)                                # allocates its result and nothing else
        cell(1.0)
        @test allocated_bytes(cell, 1.0) == 16
        @test allocated_bytes(+, 1.0, 2.0) == 0         # a clean call that returns a value
    end

    @testset "the phase-body roster is fixed and total (§9.7)" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        bodies = phase_bodies(sim)
        @test keys(bodies) === (:sweep_1, :sweep_2, :rhs, :ticks, :events, :projections)
        @test bodies.ticks() === nothing            # empty body: legal, a no-op
        @test bodies.ticks(3) === nothing           # and total in both arities
        @test isempty(bodies.events) && isempty(bodies.projections)
        for name in BLOCKS
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end

        # One stage-1 return over both homes (§5.3): `Motor` returns `ω` from
        # `x` and `running` from `m` in a single `y_state`, so its stage-1
        # block is one `StageEntry` and the canary holds over it.
        motor_sim = Simulation(fed(Motor(1.0), "M_load"); Δt_frame = 1//100)
        bodies = phase_bodies(motor_sim)
        walk = walked(bodies.sweep_1, :interior)
        @test count(e -> e isa StageEntry, walk) == 1
        for name in BLOCKS
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end
    end

    @testset "the chunk walk is allocation-free at any width (§9.7)" begin
        # Six independent loops at chunk_size = 1: sweep_2 walks 18 one-entry
        # chunks — a chunk count no other fixture approaches — so the §9.8 canary
        # covers the outer walk over the chunk tuple itself, not just the entry
        # walks within one chunk.
        six = Group(NamedTuple{ntuple(i -> Symbol(:m, i), 6)}(ntuple(_ -> feedback_model(), 6));
                    input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 6),))
        sim = Simulation(six; Δt_frame = 1//100, chunk_size = 1)
        @test length(sim.model.exec.bodies.sweep_2.interior) > 16
        # `Model`'s build form forwards `chunk_size` as `Simulation`'s does (§9.2).
        @test length(Model(six; Δt_frame = 1//100, chunk_size = 1).exec.bodies.sweep_2.interior) ==
              length(sim.model.exec.bodies.sweep_2.interior)
        for name in BLOCKS
            body = phase_bodies(sim)[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end

        # Past 32 elements, where a `Base.tail` recursion stops inferring and
        # allocates at every call. Forty loops at chunk_size = 1 give sweep_2 a
        # tuple of 120 chunks; at chunk_size = 40 one chunk holds 40 entries.
        forty = Group(NamedTuple{ntuple(i -> Symbol(:m, i), 40)}(ntuple(_ -> feedback_model(), 40));
                      input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 40),))
        for chunk_size in (1, 40)
            sim = Simulation(forty; Δt_frame = 1//100, chunk_size)
            sweep_2 = sim.model.exec.bodies.sweep_2
            @test length(sweep_2.interior) == 120 ÷ chunk_size
            @test length(first(sweep_2.interior).entries) == chunk_size
            for name in BLOCKS
                body = phase_bodies(sim)[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
        end

        # The event set's three walks, at 40 projections and 40 events: forty
        # one-entry chunks at chunk_size = 1, one chunk of forty at 40.
        rotors = Group(NamedTuple{ntuple(i -> Symbol(:p, i), 40)}(
            ntuple(_ -> Group((; rot = Rotor(), saw = Sawtooth(1.0))), 40)))
        for chunk_size in (1, 40)
            sim = Simulation(rotors; Δt_frame = 1//100, chunk_size)
            init!(sim)
            @test length(phase_bodies(sim).projections) == 40
            @test length(phase_bodies(sim).events) == 40
            events, store, xbuf = sim.model.exec.events, sim.model.exec.store, sim.model.exec.xbuf
            @test length(events.entries) == length(events.projects) == 40 ÷ chunk_size
            cursor = sim.model.exec.cursor
            _projects!(events, xbuf, cursor); _guards!(events, store, xbuf, cursor)
            _fire!(events, store, xbuf, cursor)
            @test @ballocated(_projects!($events, $xbuf, $cursor)) == 0
            @test @ballocated(_guards!($events, $store, $xbuf, $cursor)) == 0
            @test @ballocated(_fire!($events, $store, $xbuf, $cursor)) == 0
        end
    end

    @testset "chunks and the event set are held by reference (§9.7)" begin
        # The executor holds one pointer per chunk, so its inline size grows by
        # one word per phase-body chunk whatever the chunk holds. It holds the
        # event set by one pointer too, and the event set holds one pointer per
        # event chunk.
        count_chunks(sim) =
            sum(length(getfield(sim.model.exec.bodies[name], variant))
                for name in BLOCKS for variant in (:interior, :boundary))
        loops(n) = Group(NamedTuple{ntuple(i -> Symbol(:m, i), n)}(ntuple(_ -> feedback_model(), n));
                         input_wires = ("ref" => ntuple(i -> "m$(i)/ref", n),))
        # Each loop runs at its own rate, so a walk that reorders or drops an
        # entry changes the state below.
        rotor_saws(n) = Group(NamedTuple{ntuple(i -> Symbol(:p, i), n)}(
            ntuple(i -> Group((; rot = Rotor(; ω = 1.0 + i / 100),
                                 saw = Sawtooth(1.0 + i / 100))), n)))
        for model in (loops, rotor_saws)
            small, big = Simulation(model(6); Δt_frame = 1//100), Simulation(model(40); Δt_frame = 1//100)
            @test sizeof(big.model.exec) - sizeof(small.model.exec) ==
                  sizeof(Int) * (count_chunks(big) - count_chunks(small))
        end
        events = Simulation(rotor_saws(40); Δt_frame = 1//100).model.exec.events
        @test ismutable(events)
        @test sizeof(events.entries) == sizeof(Int) * length(events.entries)
        @test sizeof(events.projects) == sizeof(Int) * length(events.projects)

        # The event-set walks cross chunk borders: forty events and forty
        # projections at chunk size 4 sit in ten chunks each, and the run past
        # three wraps is the run at 16 and at 64.
        rotors = rotor_saws(40)
        runs = map((4, 16, 64)) do chunk_size
            sim = Simulation(rotors; Δt_frame = 1//100, chunk_size)
            init!(sim)
            run!(sim; t_end = 3.5)
            sim
        end
        @test length(runs[1].model.exec.events.entries) == 10
        @test length(runs[1].model.exec.events.projects) == 10
        @test all(state(runs[1], "p$(i)/saw").q < 1 for i in 1:40)   # every saw wrapped
        @test runs[1].model.exec.xbuf == runs[2].model.exec.xbuf == runs[3].model.exec.xbuf

        # A body with no gated entry walks its interior at a boundary: its two
        # tuples have one type, and the boundary call writes what the interior does.
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        init!(sim, set(u = (ref = 0.5,)))
        run!(sim; t_end = 0.1)
        rhs = phase_bodies(sim).rhs
        @test fieldtype(typeof(rhs), :interior) === fieldtype(typeof(rhs), :boundary)
        rhs(); ẋ_interior = copy(sim.model.exec.ẋbuf)
        fill!(sim.model.exec.ẋbuf, NaN); rhs(3)
        @test sim.model.exec.ẋbuf == ẋ_interior
        # It reuses the interior's compiled walk: no boundary walk exists for
        # this body's entries.
        entries_types = [typeof(chunk.entries) for chunk in rhs.interior]
        @test !any(Base.specializations(only(methods(_walk_at)))) do method_instance
            Base.unwrap_unionall(method_instance.specTypes).parameters[2] in entries_types
        end
    end

    @testset "the event and projection callables ride with the four blocks (§9.7)" begin
        sim = Simulation(Group((; rot = Rotor(), saw = Sawtooth(1.0))); Δt_frame = 1//100)
        init!(sim)
        bodies = phase_bodies(sim)
        @test collect(keys(bodies.events)) == [("saw", :wrap)]
        @test collect(keys(bodies.projections)) == ["rot"]
        event = bodies.events[("saw", :wrap)]
        @test event.guard() isa Float64        # the sign-form guard over the live bundle
        event.handler(); bodies.projections["rot"]()
        for f in (event.guard, event.handler, bodies.projections["rot"])
            @test @ballocated($f()) == 0
        end
    end

    @testset "each kind of dispatch leaves the cursor naming no component (§13.4, D-502)" begin
        # One body per kind of dispatch, run alone from a cursor that names a
        # component no model has: a kind that did not clear as it returned would
        # leave its own component there, and a body that ran nothing leaves -1.
        sim = Simulation(Group((; rot = Rotor(), saw = Sawtooth(1.0), k = Constant(1.0),
                                  d = UnitDelay(0.0), g = Gain(2.0));
                               local_wires = ("k/y" => "d/u", "d/y" => "g/e"));
                         Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim)
        bodies, cursor = phase_bodies(sim), sim.model.exec.cursor
        cleared(f) = (cursor.comp = -1; f(); cursor.comp == 0)
        for name in BLOCKS
            @test cleared(() -> bodies[name](0))    # index 0 admits every gated entry
        end
        @test cleared(bodies.sweep_1) && cleared(bodies.sweep_2) && cleared(bodies.rhs)
        event = bodies.events[("saw", :wrap)]
        @test cleared(event.guard) && cleared(event.handler)
        @test cleared(bodies.projections["rot"])
        events, store, xbuf = sim.model.exec.events, sim.model.exec.store, sim.model.exec.xbuf
        fill!(events.fire, true)
        @test cleared(() -> _projects!(events, xbuf, cursor))
        @test cleared(() -> _guards!(events, store, xbuf, cursor))
        @test cleared(() -> _fire!(events, store, xbuf, cursor))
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
                               local_wires = ("k/y" => "d/u",)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim)
        ticks = phase_bodies(sim).ticks
        @test invokes_barrier(only(ticks.boundary), (Int,))
        @test !invokes_barrier(only(phase_bodies(sim).sweep_1.boundary), (Int,))
        @test @ballocated($ticks(1)) == 0

        sim = Simulation(Group((; k = Constant(wide), r = Constant(false),
                                  d = Integrator(x0 = wide, reset = true));
                               local_wires = ("k/y" => "d/u", "r/y" => "d/reset")); Δt_frame = 1//100)
        init!(sim)
        event = phase_bodies(sim).events[("d", :reset)]
        @test invokes_barrier(event.handler, ())
        @test !invokes_barrier(event.guard, ())
        event.handler()
        @test @ballocated($(event.handler)()) == 0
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
        sim = Simulation(bare_world(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set(u = (u = 0.5, p = 0.0)))
        step!(sim)
        bodies = phase_bodies(sim)
        for name in BLOCKS
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(0)) == 0
        end
    end

    @testset "a bare side is one cell, gathered and written as its value (§5.2, §9.5, §9.8, D-437)" begin
        store = StoreBundle(NamedTuple{(_cell_key(Float64),)}((Redstone.CellStore(zeros(2)),)))
        addr = Redstone.CellAddr{Float64,1}((1,))
        Redstone.scatter_group!(store, addr, 2.5, Float64, "p", :y_state)
        @test Redstone.gather_input(addr, store) === 2.5
        @test Redstone.gather_input((; a = addr), store) === (a = 2.5,)
        d = diagnostic(failure(() -> Redstone.scatter_group!(store, addr, 1, Float64, "p", :y_state)))
        @test d isa ConformanceFailure && d.reason === :field_type && d.shape === :ports &&
              d.field === :y && d.observed === Int && d.declared === Float64
        # Over bare contracts at depth, under a `Dual` activation too, the phase
        # bodies allocate nothing, the check folded away.
        for T in (Float64, LinearizeDual)
            model = Model(bare_ports_world(), T; Δt_frame = 1//100, Δt_base = 1//100)
            init!(model, set(u = (u = 0.5,)))
            bodies = phase_bodies(model)
            for name in BLOCKS
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(0)) == 0
            end
        end
    end
end
