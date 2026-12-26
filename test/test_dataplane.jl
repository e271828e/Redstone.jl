# --- the data plane's core exchange (§11, increment 9) ---------------------------
# Staging → drain inbound, snapshot publication outbound: §11.1's planes 1–3 with
# the roster empty, so the harness writer's derived surface is every root face.

# Two root inputs feeding one summing junction: the sparse-batch hazard's shape.
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0));
                    input_wires = ("a" => "s/a", "b" => "s/b"))

# A chain whose published ports are in lockstep at every boundary — g2 computes
# 2·g1 in the same sweep, so any snapshot mixing two boundaries breaks it.
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e",
                          "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))

function dataplane_exchange()
    @testset "a staged batch lands at its frame top, and nowhere earlier (§11.1, §11.4)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        step!(sim; t_plus = 0.3)
        stage!(sim, "in" => 1.0)
        @test signal(sim, "", :in) === 0.0    # staging never touches a live root input (§11.1)
        step!(sim; t_plus = 0.5)
        @test signal(sim, "", :in) === 1.0         # the next frame's drain applied it

        # The frame's outcome is a pure function of the drained batch: the same
        # write applied directly at the same stopped point is the same trajectory,
        # bitwise.
        reference = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(reference, set(u = (in = 0.0,)))
        step!(reference; t_plus = 0.3)
        # the counterfactual, under the data plane
        poke!(reference, "in", 1.0)
        step!(reference; t_plus = 0.5)
        @test signal(sim, "c", :y) === signal(reference, "c", :y)
        @test signal(sim, "c", :power) === signal(reference, "c", :power)
    end

    @testset "a staged batch waits for the first frame top; one predating init! clears with it (§11.3, §12.6)" begin
        # The contrast with the authored condition: a root-input value carried into
        # `init!` makes the predicate hold in the authored state and fire at t₀
        # (test_events). A batch staged *before* init! predates the boundary zero
        # it would clobber, so init! clears it (§12.6); staged *after* init! — the
        # pre-run sequence — it is pending, not applied, and the edge arrives with
        # frame 1's drain, never at boundary zero.
        sim = Simulation(fed(Trigger(0.5), "sig"); Δt_frame = 1//10)
        stage!(sim, "in" => 1.0)                 # predates boundary zero: cleared by init!
        init!(sim, set(u = (in = 0.0,)))
        @test staged_batch(harness(sim)) === nothing
        @test modes(sim, "c").count == 0
        stage!(sim, "in" => 1.0)                 # the pre-run sequence: init! → stage! → run!
        @test modes(sim, "c").count == 0
        run!(sim; t_end = 0.1)
        @test modes(sim, "c").count == 1
    end

    @testset "coalescing: merge only — newest wins per face, untouched faces survive (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(sim, "a" => 1.0)
        stage!(sim, "b" => 2.0)                  # sparse: must not clobber the pending `a`
        stage!(sim, "a" => 3.0)                  # re-staged: the newest level, the per-face ZOH
        run!(sim; t_end = 0.1)
        @test signal(sim, "", :a) === 3.0
        @test signal(sim, "", :b) === 2.0
        @test signal(sim, "s", :e) === 5.0
    end

    @testset "the harness writer refuses at its caller a write no run of the build could apply (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # A face that names no root input and a value of another type than its
        # root input's are facts of the build. The call throws them collected, and
        # stages and records nothing, the entry that would have stood included.
        refusal = @test_throws DiagnosticError stage!(sim, "b" => 4.0, "flaps" => 1.0, "a" => "high")
        refused = diagnostics(refusal.value)
        @test [(d.call, d.reason, d.argument) for d in refused] ==
              [(:stage!, :unknown_root_input, :flaps), (:stage!, :type_mismatch, :a)]
        @test refused[1].value == 1.0 && refused[1].related == [:a, :b]
        @test refused[2].value == "high" && refused[2].related === Float64
        @test staged_batch(harness(sim)) === nothing
        @test isempty((@atomic harness(sim).diag.batch).ring)
        stage!(sim, "b" => 4.0)
        run!(sim; t_end = 0.1)
        @test signal(sim, "", :a) === 0.0 && signal(sim, "", :b) === 4.0
        @test sum(writer_status(latest(sim), "harness").totals) == 0
    end

    @testset "a container root input stages whole and reads back by face and by leaf (§9.3, §11.4)" begin
        sim = Simulation(knob_lag(); Δt_frame = 1//10)
        init!(sim, set(u = (in = (z = 1.0 + 2.0im, gear = up),)))
        stage!(sim, "in" => (z = 3.0 + 0.0im, gear = down))
        @test read_knob(sim.model) === (knob = (z = 1.0 + 2.0im, gear = up), re = 1.0)
        step!(sim; t_plus = 0.1)
        @test read_knob(sim.model) === (knob = (z = 3.0 + 0.0im, gear = down), re = 3.0)
        # A value of another shape is refused at the caller, naming the declared type.
        d = only(diagnostics(failure(() -> stage!(sim, "in" => 2.0 + 0.0im))))
        @test d.reason === :type_mismatch && d.argument === :in && d.related === Knob
    end

    @testset "an enum root input, alone and inside a struct, stages, publishes, logs, records, replays and restores as itself (§9.7, §11.2, §11.5, §12.7)" begin
        geared() = Simulation(Group((; rd = GearReader(), lag = KnobLag());
                                           input_wires = ("gear" => "rd/gear", "x" => "rd/x",
                                                          "knob" => "lag/knob")); Δt_frame = 1//10)
        inputs = reads(gear = get_input("", :gear), inner = get_input("", "knob.gear"),
                       knob = get_input("", :knob))
        sim = geared()
        init!(sim, set(u = (gear = up, x = 1.0, knob = (z = 1.0 + 2.0im, gear = up))))
        stage!(sim, "gear" => down)
        step!(sim; t_plus = 0.1)
        stage!(sim, "gear" => up, "knob" => (z = 3.0 + 0.0im, gear = down))
        step!(sim; t_plus = 0.1)
        last_read = (gear = up, inner = down, knob = (z = 3.0 + 0.0im, gear = down))
        # The live table, a snapshot and a device's typed reader.
        @test gather(sim, inputs) === gather(latest(sim), inputs) === last_read
        reader = Redstone.BindingReader(_compile_reads(inputs, sim.model.deployment.build, Float64; source = :table))
        @test gather_reads(reader, latest(sim)) === last_read
        # The log of the whole table.
        logged = series(sim, inputs)
        @test logged.gear == [up, down, up] && logged.inner == [up, up, down]
        @test eltype(logged.gear) === Gear
        # The trace holds the values as staged, and their replay logs one enum's cell
        # and not its neighbour's.
        trc = trace(sim)
        @test [record.entries for record in trc.batches] ==
              [[1 => down], [1 => up, 3 => (z = 3.0 + 0.0im, gear = down)]]
        twin = geared()
        replay!(twin, trc; log_signals = reads(gear = get_input("", :gear)))
        run!(twin)
        @test series(twin, reads(gear = get_input("", :gear))).gear == logged.gear
        d = only(diagnostics(failure(() -> series(twin, reads(inner = get_input("", "knob.gear"))))))
        @test d isa ReadResolution && d.reason === :not_logged
        @test gather(twin, inputs) === last_read && signal(twin, "rd", :code) == 1
        restored = geared()
        restore!(restored, checkpoint(sim))
        @test gather(restored, inputs) === last_read
    end

    # No shim test at a `Dual` root input: the plane writes only a `Float64` model (D-317).

    @testset "publication: one value per frame-top boundary (§11.2)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        @test latest(sim) === nothing            # nothing is published before init!
        init!(sim, set(u = (u = 1.0,)))
        snap0 = latest(sim)
        @test snap0.t == 0.0 && snap0.frame == 0 # the boundary-zero snapshot (§14.5)

        step!(sim; t_plus = 0.5)
        snapshot = latest(sim)
        @test snapshot.frame == 5 && snapshot.t == sim.model.exec.clock.t
        # Boundary-consistent and whole-table: every port bitwise the live table's,
        # the root inputs riding along as the source cells they are (§11.2).
        for (path, name) in (("p", :y), ("p", :power),
                             ("g1", :out), ("g2", :out), ("", :u))
            @test signal(snapshot, path, name) === signal(sim, path, name)
        end

        # The binding rule: the run moves on, the published snapshot holds.
        y5 = signal(snapshot, "p", :y)
        step!(sim; t_plus = 0.5)
        @test signal(snapshot, "p", :y) === y5
        @test latest(sim).frame == 10

        # Every frame top publishes, the off-tick boundary included.
        offtick_sim = Simulation(chain3(); Δt_frame = 1//20, Δt_base = 1//10)
        init!(offtick_sim, set(u = (u = 0.0,)))
        run!(offtick_sim; t_end = 0.05)                         # one frame, not a base tick
        @test latest(offtick_sim).frame == 1
    end

    @testset "the simulation, its plane and its handles carry the model's table type, so every snapshot read infers (§11.2, §12.6, D-537)" begin
        model = Model(chain3(); Δt_frame = 1//10)
        table_type = typeof(model.exec.table)
        sim = Simulation(model)
        @test sim isa Simulation{typeof(model),table_type}
        # No method builds one from its fields or from a parameter list, so no
        # simulation pairs its model with another table's type or skips the claim.
        @test all(m -> m.nargs == 2, methods(Simulation))
        @test isempty(methods(Simulation{typeof(model),table_type}))
        handle = attach!(sim, Pad("p"), Readout(y = get_output("p", :y)))
        typed = Union{Nothing,Snapshot{table_type}}
        @test only(Base.return_types(latest, (typeof(sim),))) === typed
        @test only(Base.return_types(latest, (typeof(handle),))) === typed
        @test only(Base.return_types(wait_next_snapshot, (typeof(handle),))) === typed
    end

    @testset "every snapshot's status carries the pacer's record, Inf and zeros where no pacer runs (§10.7, §11.8)" begin
        idle = PacerStatus(Inf, 0.0, 0.0, 0, 0, 0.0, 0, 0.0)
        sim = Simulation(chain3(); Δt_frame = 1//100)
        init!(sim, set(u = (u = 1.0,)))
        @test latest(sim).status.pacer === idle          # boundary zero runs no pacer
        step!(sim; frames = 3)                            # nor does step! (D-269)
        @test all(status.pacer === idle for status in status_series(sim).status)
        run!(sim; t_end = 0.06, pace = 100)               # three more frames, paced
        paced = status_series(sim).status[end-2:end]
        @test all(status.pacer.pace == 100 for status in paced)
        @test isbitstype(PacerStatus)                     # the copy is the read
    end

    @testset "the exchange is wait-free and coherent: no reader ever sees a torn world (§11.2)" begin
        sim = Simulation(chain3(); Δt_frame = 1//1000)
        init!(sim, set(u = (u = 1.0,)))
        stop = Threads.Atomic{Bool}(false)
        reader = Threads.@spawn begin
            seen, bad, tprev, mono = 0, 0, -1.0, true
            while true
                snapshot = latest(sim)
                if snapshot !== nothing
                    seen += 1
                    # In-lockstep within one snapshot: g2 was computed as 2·g1 in
                    # the same sweep, so any mix of two boundaries breaks it.
                    signal(snapshot, "g2", :out) === 2.0 * signal(snapshot, "g1", :out) ||
                        (bad += 1)
                    snapshot.t ≥ tprev || (mono = false)
                    tprev = snapshot.t
                end
                stop[] && break                  # one final sample past the stop, so seen ≥ 1
                yield()
            end
            (seen, bad, mono)
        end
        run!(sim; t_end = 2.0)
        stop[] = true
        (seen, bad, mono) = fetch(reader)
        @test seen > 0 && bad == 0 && mono
        @test latest(sim).t == sim.model.exec.clock.t
    end

    @testset "staging from another task: the merge under the cell's word loses nothing it shouldn't (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        writer = Threads.@spawn for i in 1:1000
            stage!(sim, "a" => Float64(i))
            yield()
        end
        while !istaskdone(writer)                # drains race the stager, mid-session
            step!(sim; frames = 1)
            yield()
        end
        wait(writer)
        step!(sim; frames = 1)                   # one more frame drains whatever still pends
        @test signal(sim, "", :a) === 1000.0       # the last staged level is what stands
        @test signal(sim, "", :b) === 0.0          # never staged, never touched
    end

    @testset "an empty drain is free: the frame top adds no work to a quiet loop (§11.1)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        init!(sim, set(u = (u = 0.0,)))
        @test allocated_bytes(drain!, sim) == 0
    end

    @testset "a populated drain is as free as an empty one, whatever the batch touches (§11.4, D-558)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(sim, "a" => 1.0); drain!(sim)  # warm the port type's one write
        stage!(sim, "a" => 1.0)
        @test allocated_bytes(drain!, sim) == 0
        # A never-drained sparsity pattern costs the same nothing: the write is one
        # specialization per port type, never one per touched-face combination.
        stage!(sim, "b" => 1.0)
        @test allocated_bytes(drain!, sim) == 0
        stage!(sim, "a" => 1.0, "b" => 2.0)
        @test allocated_bytes(drain!, sim) == 0
    end
end

# A surface past the 32-wide threshold where Base's tuple `map` leaves its
# inlined small-tuple path: the merge and the scatter must lean on neither.
wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))

# Its baseline (§14.6): a generated fixture's full-coverage condition, generated
# beside it. Totality is a precondition of `init!`, and 34 hand-written root-input
# values is exactly the case baselines exist for.
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0
                                 for p in ("a", "b") for i in 1:n))

# A real of three bytes, which an array strides by four.
primitive type Int24 <: Signed 24 end
Int24(x::Int) = Core.Intrinsics.trunc_int(Int24, x)
Base.Int(x::Int24) = Core.Intrinsics.sext_int(Int, x)
Base.convert(::Type{Int24}, x::Int) = Int24(x)
struct OddLeaves <: AbstractComponent end
x_init(::OddLeaves) = nothing
u_types(::OddLeaves) = (q = Int24, w = SVector{4,Int24})
y_types(::OddLeaves) = Int
y_feedthrough(::OddLeaves, (; u)) = Int(u.q)

function dataplane_odd_leaves()
    @testset "a log maps what its arrays span, where a leaf's size is not its stride (§9.8, §11.2)" begin
        sim = Simulation(OddLeaves(); Δt_frame = 1//10)
        point = set(u = (q = Int24(1), w = SVector{4,Int24}(1, 2, 3, 4)))
        rise = mapped_rise(() -> init!(sim, point; trace = false, log_max = 64))
        page = only(sim.run.log.pages)
        spanned = sizeof(page.stamps) + sum(sizeof, page.cells) + sizeof(page.pacer) + sizeof(page.writers)
        @test rise == spanned == Redstone._reservation_bytes(sim.run.log)
        step!(sim)
        @test signal(sim, "", :w) === SVector{4,Int24}(1, 2, 3, 4)
    end
end

function dataplane_wide_surface()
    @testset "a wide surface stages, merges and drains like a narrow one (§11.4, D-558)" begin
        sim = Simulation(wide_root_inputs(17); Δt_frame = 1//10)   # 34 root faces
        init!(sim, wide_zero(17))
        stage!(sim, "a3" => 1.5)
        stage!(sim, "b9" => -2.0, "a3" => 2.5)           # merge: newest wins, untouched survive
        drain!(sim)
        @test signal(sim, "", :a3) === 2.5
        @test signal(sim, "", :b9) === -2.0
        @test signal(sim, "", :a1) === 0.0                 # never staged, never touched
        dense = () -> stage!(sim, ("a$i" => Float64(i) for i in 1:17)...,
                                  ("b$i" => -Float64(i) for i in 1:17)...)
        dense(); drain!(sim)            # warm it
        @test signal(sim, "", :b17) === -17.0
        stage!(sim, "a7" => 1.0)
        @test allocated_bytes(drain!, sim) == 0
        dense()
        @test allocated_bytes(drain!, sim) == 0
    end
end

# --- publication into pooled snapshots (§11.2, D-540) ----------------------------

# A pooled snapshot's publication, to compare across later publications.
held_state(snapshot) = (snapshot.t, snapshot.boundary, snapshot.counter, capture_table(snapshot.table))
unchanged(snapshot, recorded) =
    (snapshot.t, snapshot.boundary, snapshot.counter) == recorded[1:3] && same_table(snapshot.table, recorded[4])

# Two takes that break the protocol, built from the test's side, so the race
# test shows its schedule catches each. The first names nothing; the second
# names a stale value without loading `latest` again.
unnamed_hold(hazard, published) = @atomic published.latest
unchecked_hold(hazard, published, snapshot) = (@atomic hazard.held = snapshot; snapshot)

function dataplane_pool()
    @testset "a quiet publication allocates nothing with devices attached (§9.8, §11.2, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        handles = [attach!(sim, Pad("p$i"), Readout(y = get_output("p", :y))) for i in 1:3]
        init!(sim, set(u = (u = 1.0,)))
        foreach(latest, handles)                             # every slot used once
        publish!(sim)                                        # warm
        @test allocated_bytes(publish!, sim) == 0
        @test allocated_bytes(publish!, sim) == 0
    end

    @testset "the loop never writes a snapshot that `latest` or a hazard slot names, and a take missing either step is caught (§11.2, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//100)
        dev = Pad("d")
        handles = [attach!(sim, dev, NoClaim()), attach!(sim, Pad("e"), NoClaim())]
        init!(sim, set(u = (u = 1.0,)))
        plane = sim.data_plane
        rounds = 2 * length(plane.pool)                      # every free snapshot rewritten
        # The schedule is forced on one task: a take names its snapshot, the loop
        # publishes past it, then the take would copy (D-540).
        function survives(hold, hazard)
            pooled = hold()
            recorded = held_state(pooled)
            step!(sim; frames = rounds)
            @atomic hazard.held = nothing
            unchanged(pooled, recorded)
        end
        # Two quiet frames first put `latest` among the two lowest free
        # snapshots, so the loop writes it next unless a slot names it.
        for hazard in [plane.sim_hazard; [handle.hazard for handle in handles]]   # each reader's own slot
            step!(sim; frames = 2)
            @test survives(() -> Redstone._hold!(hazard, plane.published), hazard)
        end
        hazard = handles[1].hazard
        step!(sim; frames = 2)
        @test !survives(() -> unnamed_hold(hazard, plane.published), hazard)
        # A value loaded before a publication, the one the loop writes next:
        # the take loads `latest` again and holds the newer one.
        step!(sim; frames = 2)
        superseded = @atomic plane.published.latest
        step!(sim; frames = 1)
        @test plane.pool[plane.next_pooled] === superseded
        held = Redstone._hold!(hazard, plane.published, superseded)
        @test held !== superseded && held === (@atomic plane.published.latest)
        @test survives(() -> held, hazard)
        step!(sim; frames = 2)
        superseded = @atomic plane.published.latest
        step!(sim; frames = 1)
        @test plane.pool[plane.next_pooled] === superseded
        @test !survives(() -> unchecked_hold(hazard, plane.published, superseded), hazard)
        # A detached handle's slot stays in the scan, beside a later run.
        stop!(sim); step!(sim)
        detach!(sim, dev)
        init!(sim, set(u = (u = 1.0,)))
        step!(sim; frames = 2)
        @test survives(() -> Redstone._hold!(hazard, plane.published), hazard)
    end

    @testset "a device's snapshot is one object across takes, whole at each (§11.2, §11.6, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("p"), Readout(y = get_output("p", :y)); required = false)
        @test latest(handle) === nothing                     # nothing published yet
        init!(sim, set(u = (u = 1.0,)))
        first_take = latest(handle)
        @test first_take.boundary == 0
        step!(sim; frames = 3)
        second_take = latest(handle)
        @test second_take === first_take                     # the handle's own, rewritten
        @test second_take.boundary == 3 && second_take.counter == latest(sim).counter
        @test second_take.frame == latest(sim).frame == 3
        @test same_table(second_take.table, latest(sim).table)
        @test gather(handle, second_take).y === signal(sim, "p", :y)
        step!(sim; frames = 1)
        @test wait_next_snapshot(handle) === first_take && first_take.boundary == 4
        @test same_table(first_take.table, sim.model.exec.table)
        run!(sim; t_end = 0.6, pace = 100)                   # a paced run's pacer record
        @test latest(handle).status.pacer == latest(sim).status.pacer
        @test first_take.status.pacer.pace == 100
    end

    @testset "a snapshot from latest(sim) or copy never changes, across a publication, a door and a restore (§11.2, §12.6, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("p"), Readout(y = get_output("p", :y)))
        init!(sim, set(u = (u = 1.0,)))
        step!(sim; frames = 2)
        cp = checkpoint(sim)
        kept, copied = latest(sim), copy(latest(handle))
        @test copied !== latest(handle) && copied.counter == kept.counter
        @test copied.status.writers !== latest(handle).status.writers
        states = (held_state(kept), held_state(copied))
        step!(sim; frames = 2)
        latest(handle)
        init!(sim, set(u = (u = 2.0,)))
        latest(handle)
        restore!(sim, cp)
        step!(sim; frames = 1)
        latest(handle)
        @test unchanged(kept, states[1]) && unchanged(copied, states[2])
        @test kept.boundary == 2 && latest(sim).boundary == 3
    end

    @testset "latest(sim) returns the same copy until a new boundary is published (§11.2, §12.6, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        @test latest(sim) === nothing
        init!(sim, set(u = (u = 1.0,)))
        kept = latest(sim)
        @test latest(sim) === kept && allocated_bytes(latest, sim) == 0
        @test kept !== (@atomic sim.data_plane.published.latest)   # a copy, never the pooled one
        step!(sim; frames = 1)
        @test latest(sim) !== kept && latest(sim).boundary == 1
        # Each door publishes boundary 0 again, a new publication each time.
        init!(sim, set(u = (u = 1.0,)))
        at_first_door = latest(sim)
        init!(sim, set(u = (u = 2.0,)))
        @test latest(sim) !== at_first_door && signal(latest(sim), "", :u) == 2.0
    end

    @testset "the pool holds a snapshot per rostered device and three more, and a second door adds none (§11.2, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        @test isempty(sim.data_plane.pool)                   # filled at the first door
        devices = [Pad("p$i") for i in 1:4]
        foreach(dev -> attach!(sim, dev, NoClaim()), devices[1:2])
        init!(sim, set(u = (u = 1.0,)))
        pool = sim.data_plane.pool
        @test length(pool) == 5
        before = copy(pool)
        step!(sim; frames = 3)
        init!(sim, set(u = (u = 1.0,)))
        @test pool == before                                 # the same objects, none added
        stop!(sim); step!(sim)
        foreach(dev -> attach!(sim, dev, NoClaim()), devices[3:4])
        init!(sim, set(u = (u = 1.0,)))
        @test length(pool) == 7
        @test all(length(s.status.writers) == 6 for s in pool)
        stop!(sim); step!(sim)
        detach!(sim, devices[4])
        init!(sim, set(u = (u = 1.0,)))
        @test length(pool) == 7                              # never shrinks
        @test all(length(s.status.writers) == 5 for s in pool)
    end

    @testset "with every pooled snapshot named, the loop adds one and writes no named one (§11.2, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//100)
        dev = Pad("d")
        handle = attach!(sim, dev, NoClaim())
        detach!(sim, dev)                                    # a slot, and no pooled snapshot for it
        init!(sim, set(u = (u = 1.0,)))
        plane = sim.data_plane
        @test length(plane.pool) == 3
        step!(sim; frames = 2)
        older = Redstone._hold!(plane.sim_hazard, plane.published)
        recorded_older = held_state(older)
        step!(sim; frames = 1)
        newer = Redstone._hold!(handle.hazard, plane.published)
        recorded_newer = held_state(newer)
        step!(sim; frames = 3)                               # `latest` names the third, so the loop adds a fourth
        @test length(plane.pool) == 4
        @test unchanged(older, recorded_older) && unchanged(newer, recorded_newer)
        @atomic plane.sim_hazard.held = nothing
        @atomic handle.hazard.held = nothing
    end

    @testset "a detached handle's take stays legal and pins nothing (§11.2, D-244, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        dev = Pad("p")
        handle = attach!(sim, dev, Readout(y = get_output("p", :y)))
        init!(sim, set(u = (u = 1.0,)))
        stop!(sim); step!(sim)
        detach!(sim, dev)
        init!(sim, set(u = (u = 1.0,)))
        pool = copy(sim.data_plane.pool)
        step!(sim; frames = 2)
        taken = latest(handle)
        @test taken.boundary == 2 && taken.counter == latest(sim).counter
        @test (@atomic handle.hazard.held) === nothing        # named only while it copies
        step!(sim; frames = 3)
        @test sim.data_plane.pool == pool                    # the loop added none
        @test wait_next_snapshot(handle) === taken && taken.boundary == 5
    end

    @testset "the status of a reader's snapshot never changes under it, a noisy boundary included (§11.2, §11.8, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("p"), NoClaim())
        init!(sim, set(u = (u = 1.0,)))
        report!(handle, MalformedDatum("one"))
        step!(sim; frames = 1)                               # the noisy boundary
        noisy = latest(sim)
        copied = copy(latest(handle))
        record = writer_status(noisy, "device 1 (Pad)")
        @test length(record.recent) == 1
        @test writer_status(copied, "device 1 (Pad)").recent === record.recent   # shared, never written
        report!(handle, MalformedDatum("two"))
        step!(sim; frames = 3)
        latest(handle)
        for snapshot in (noisy, copied)
            again = writer_status(snapshot, "device 1 (Pad)")
            @test again.recent === record.recent && [d.cause for d in again.recent] == ["one"]
            @test again.totals.malformed == 1
        end
        @test writer_status(latest(sim), "device 1 (Pad)").totals.malformed == 2
    end

    @testset "two tasks in latest(sim) take one at a time (§11.2, §12.6, D-532, D-540)" begin
        sim = Simulation(chain3(); Δt_frame = 1//10)
        init!(sim, set(u = (u = 1.0,)))
        inspection = sim.data_plane.inspection
        lock(inspection)                                     # a first take in progress
        local second
        try
            second = Threads.@spawn latest(sim)
            # The second take parks on the lock while the first holds it. `cond_wait`
            # is `ReentrantLock`'s internal field, so a Julia release that moves it
            # breaks the test with an error.
            settled = timedwait(() -> istaskdone(second) || parked_in(second, inspection.cond_wait), 10.0) === :ok
            @test settled && !istaskdone(second)
            step!(sim; frames = 1)
        finally
            unlock(inspection)
        end
        @test fetch(second).boundary == 1                    # it took after the first ended
    end
end

# --- the staging cell: the budget, the word and its takers (§9.8, §11.4) --------

# Four root inputs of four types.
struct MixedSink <: AbstractComponent end
x_init(::MixedSink) = nothing
u_types(::MixedSink) = (a = Float64, c = SVector{3,Float64}, k = Int, on = Bool)
y_types(::MixedSink) = (y = Float64,)
y_feedthrough(::MixedSink, (; u)) = (y = u.a + u.c[1] + u.k * u.on,)
mixed_root() = Group((; m = MixedSink());
                     input_wires = ("a" => "m/a", "c" => "m/c", "k" => "m/k", "on" => "m/on"))
mixed_zero() = set(u = (a = 0.0, c = SVector(0.0, 0.0, 0.0), k = 0, on = false))

# The device loop's idiom, as one call to measure.
stage_datum(handle, datum) = stage!(handle, map_input(datum, binding(handle))...)

# The same splat of a tuple in hand, onto either writer.
stage_all(target, writes) = stage!(target, writes...)

# Stager `i`'s sixteen faces, and its levels 1, 2, … until `stop`, each written
# to all of them in one call; the last level lands in `last_levels[i]`. It yields
# now and then, so a run on one thread interleaves.
stager_faces(i) = [Symbol(p, j) for p in ("a", "b") for j in (8i - 7):8i]
function stage_levels!(handle, i, stop, last_levels)
    faces = Tuple(String.(stager_faces(i)))
    k = 0
    while !stop[]
        k += 1
        stage!(handle, ntuple(j -> faces[j] => Float64(k), Val(16))...)
        k % 64 == 0 && yield()
    end
    last_levels[i] = k
end

function dataplane_cell()
    @testset "a clean `stage!` through a handle allocates nothing: mixed types, a merge, a wide writer and `map_input` (§9.8, §11.4)" begin
        sim = Simulation(mixed_root(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("m"), Enumerated("a", "c", "k", "on"))
        init!(sim, mixed_zero())
        four = ("a" => 0.5, "c" => SVector(1.0, 2.0, 3.0), "k" => 7, "on" => true)
        stage!(handle, four...); step!(sim)                   # warm the shim and the drain
        @test allocated_bytes(stage!, handle, four...) == 0   # into the empty cell
        stage!(handle, :k => 8)
        @test allocated_bytes(stage!, handle, :k => 9) == 0   # merged into the pending batch
        step!(sim)
        @test signal(sim, "", :k) === 9 && signal(sim, "", :a) === 0.5 && signal(sim, "", :on)

        wide = Simulation(wide_root_inputs(150); Δt_frame = 1//10)   # 300 root faces
        gui = attach!(wide, Pad("gui"), Greedy())
        init!(wide, wide_zero(150))
        stage!(gui, "b150" => 1.0); step!(wide)
        @test allocated_bytes(stage!, gui, "b150" => 2.0) == 0
        step!(wide)
        @test signal(wide, "", :b150) === 2.0 && signal(wide, "", :a1) === 0.0

        tabled = Simulation(mixed_root(); Δt_frame = 1//10)
        stick = attach!(tabled, Pad("stick"),
                        TableBinding(x = (face = "a", deadzone = 0.5), trim = (face = "k",),
                                     gear = (face = "on",)))
        init!(tabled, mixed_zero())
        datum = (x = 0.75, trim = 3, gear = true)
        stage_datum(stick, datum); step!(tabled)
        @test allocated_bytes(stage_datum, stick, datum) == 0
        step!(tabled)
        @test signal(tabled, "", :a) === 0.5 && signal(tabled, "", :k) === 3
    end

    @testset "a clean `stage!` through the harness writer allocates nothing: mixed types, a merge and a wide writer (§9.8, §11.4)" begin
        sim = Simulation(mixed_root(); Δt_frame = 1//10)
        init!(sim, mixed_zero())
        four = ("a" => 0.5, "c" => SVector(1.0, 2.0, 3.0), "k" => 7, "on" => true)
        stage!(sim, four...); step!(sim)                      # warm the shim and the drain
        @test allocated_bytes(stage!, sim, four...) == 0      # into the empty cell
        stage!(sim, :k => 8)
        @test allocated_bytes(stage!, sim, :k => 9) == 0      # merged into the pending batch
        step!(sim)
        @test signal(sim, "", :k) === 9 && signal(sim, "", :a) === 0.5 && signal(sim, "", :on)

        wide = Simulation(wide_root_inputs(150); Δt_frame = 1//10)   # 300 root faces
        init!(wide, wide_zero(150))
        stage!(wide, "b150" => 1.0); step!(wide)
        @test allocated_bytes(stage!, wide, "b150" => 2.0) == 0
        step!(wide)
        @test signal(wide, "", :b150) === 2.0
    end

    @testset "a splatted call of 32 pairs, the budget's bound, allocates nothing on either writer (§9.8)" begin
        writes = ntuple(i -> (isodd(i) ? "a" : "b") * string((i + 1) ÷ 2) => Float64(i), Val(32))
        for rostered in (false, true)
            sim = Simulation(wide_root_inputs(16); Δt_frame = 1//10)
            target = rostered ? attach!(sim, Pad("d"), Greedy()) : sim
            init!(sim, wide_zero(16))
            stage_all(target, writes); step!(sim)             # warm the shim and the drain
            @test allocated_bytes(stage_all, target, writes) == 0
            step!(sim)
            @test signal(sim, "", :a1) === 1.0 && signal(sim, "", :b16) === 32.0
        end
    end

    @testset "tasks staging through one handle while the loop drains lose no write, tear no batch and keep the newest (§11.4)" begin
        # Each stager writes its sixteen faces together, so drained faces that
        # disagree are a torn batch and a level below the last drained one is a
        # lost newer write.
        sim = Simulation(wide_root_inputs(32); Δt_frame = 1//10)
        handle = attach!(sim, Pad("many"), Greedy())
        init!(sim, wide_zero(32))
        stop, last_levels = Threads.Atomic{Bool}(false), zeros(Int, 4)
        stagers = [Threads.@spawn(stage_levels!(handle, i, stop, last_levels)) for i in 1:4]
        drained, torn, regressed = zeros(4), 0, 0
        for frame in 1:2001
            frame == 2001 && (stop[] = true; foreach(wait, stagers))   # the last frame drains the rest
            step!(sim)
            for i in 1:4
                levels = [signal(sim, "", face) for face in stager_faces(i)]
                torn += !allequal(levels)
                regressed += levels[1] < drained[i]
                drained[i] = levels[1]
            end
            yield()
        end
        @test torn == 0 && regressed == 0
        @test drained == Float64.(last_levels) && all(>(0), last_levels)
    end

    @testset "a stage into a drained cell starts a fresh batch, with no face of the drained one (§11.4, D-558)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, "a" => 1.0)
        step!(sim)
        stage!(handle, "b" => 2.0)
        fresh = staged_batch(handle.writer)
        @test fresh.mask == (false, true) && fresh.staged[2] === 2.0
        step!(sim)
        @test trace(sim).batches == [TraceBatch(1, 1, Pair{Int,Any}[1 => 1.0]),
                                     TraceBatch(2, 1, Pair{Int,Any}[2 => 2.0])]
    end

    @testset "a stage of no pairs leaves the cell as it was, and the frame top records no batch (§11.4, §11.5)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle)
        @test staged_batch(handle.writer) === nothing
        step!(sim)
        @test isempty(trace(sim).batches)
    end

    @testset "a value converts on neither writer: a device's entry is discarded, the harness writer's call refused (§11.4, D-492)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, "a" => 1, "b" => 7.0)
        stage!(handle, "a" => 1.0f0)
        ring = (@atomic handle.writer.diag.batch).ring
        @test all(d -> d isa EntryTypeMismatch && d.face === :a && d.declared === Float64, ring)
        @test [d.value for d in ring] == [1, 1.0f0] && typeof.([d.value for d in ring]) == [Int, Float32]
        batch = staged_batch(handle.writer)
        @test batch.mask == (false, true) && batch.staged[2] === 7.0

        harnessed = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(harnessed, set(u = (a = 0, b = 0.0)))             # a condition's entry converts (§14.3)
        for value in (1, 1.0f0)
            refused = only(diagnostics(failure(() -> stage!(harnessed, "b" => 7.0, "a" => value))))
            @test (refused.call, refused.reason, refused.argument) == (:stage!, :type_mismatch, :a)
            @test refused.value === value && refused.related === Float64
            @test staged_batch(harness(harnessed)) === nothing
        end
    end

    @testset "a pair whose type hides its value's type is refused, though the value is of the declared type (§11.4, D-492)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, Pair{String,Any}("a", 1.0), "b" => 7.0)
        mismatch = only((@atomic handle.writer.diag.batch).ring)
        @test mismatch isa EntryTypeMismatch &&
              (mismatch.face, mismatch.value, mismatch.declared) === (:a, 1.0, Float64)
        batch = staged_batch(handle.writer)
        @test batch.mask == (false, true) && batch.staged[2] === 7.0

        harnessed = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(harnessed, set(u = (a = 0.0, b = 0.0)))
        hidden = Dict{String,Any}("a" => 1.0, "b" => 2.0)
        refused = diagnostics(failure(() -> stage!(harnessed, hidden...)))
        @test Set((d.reason, d.argument, d.value, d.related) for d in refused) ==
              Set([(:type_mismatch, :a, 1.0, Float64), (:type_mismatch, :b, 2.0, Float64)])
        @test staged_batch(harness(harnessed)) === nothing
        stage!(harnessed, (face => value for (face, value) in hidden)...)     # each pair rebuilt
        @test staged_batch(harness(harnessed)).staged === (1.0, 2.0)
    end

    @testset "a frame top that meets a stage in flight leaves the writer's whole pending set to the next top (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, "a" => 1.0)
        stage!(handle, "b" => 2.0)
        hold_word!(handle.writer)                   # a stage in flight, as another task holds it
        step!(sim)
        @test signal(sim, "", :a) === 0.0 && signal(sim, "", :b) === 0.0
        @test isempty(trace(sim).batches)
        leave_word!(handle.writer)
        step!(sim)
        @test signal(sim, "", :a) === 1.0 && signal(sim, "", :b) === 2.0
        @test trace(sim).batches == [TraceBatch(2, 1, Pair{Int,Any}[1 => 1.0, 2 => 2.0])]
    end

    @testset "a stager waits out a stage in flight, yielding, and merges once the word is left (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, "a" => 1.0)
        hold_word!(handle.writer)                   # a stage in flight, as another task holds it
        # Sticky to this thread and queued ahead of this task, so the stager has
        # met the busy word once the yield returns, and has yielded back.
        stager = @async stage!(handle, "b" => 2.0)
        yield()
        @test !istaskdone(stager)
        leave_word!(handle.writer)
        @test timedwait(() -> istaskdone(stager), 60.0; pollint = 0.01) === :ok
        wait(stager)
        merged = staged_batch(handle.writer)
        @test merged.mask == (true, true) && merged.staged === (1.0, 2.0)
    end

    @testset "a door waits out a stage in flight and leaves every cell empty (§11.4, §12.6)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle = attach!(sim, Pad("d"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(sim, "b" => 2.0)
        hold_word!(handle.writer)                   # a stage in flight into the empty device cell
        door = @async init!(sim, set(u = (a = 0.0, b = 0.0)))
        yield()                                 # parks the door as it parks the stager above
        @test !istaskdone(door)
        leave_word!(handle.writer)   # the stage lands
        @test timedwait(() -> istaskdone(door), 60.0; pollint = 0.01) === :ok
        wait(door)
        @test staged_batch(handle.writer) === nothing && staged_batch(harness(sim)) === nothing
    end
end

function test_dataplane()
    dataplane_exchange()
    dataplane_wide_surface()
    dataplane_odd_leaves()
    dataplane_pool()
    dataplane_cell()
end
