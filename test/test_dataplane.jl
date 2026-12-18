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
        @test (@atomic sim.data_plane.harness.cell.pending) === nothing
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
        # A face that names no root input and a value that does not convert are
        # facts of the build, the two a condition's `u` entry is refused for
        # (§14.3). The call throws them collected, and stages and records nothing,
        # the entry that would have stood included.
        refusal = @test_throws DiagnosticError stage!(sim, "b" => 4.0, "flaps" => 1.0, "a" => "high")
        refused = diagnostics(refusal.value)
        @test [(d.call, d.reason, d.argument) for d in refused] ==
              [(:stage!, :unknown_root_input, :flaps), (:stage!, :unconvertible, :a)]
        @test refused[1].value == 1.0 && refused[1].vocabulary == [:a, :b]
        @test refused[2].value == "high" && refused[2].related === Float64
        @test (@atomic sim.data_plane.harness.cell.pending) === nothing
        @test isempty((@atomic sim.data_plane.harness_diag.batch).ring)
        # What converts is staged converted, as before.
        stage!(sim, "b" => 4)
        run!(sim; t_end = 0.1)
        @test signal(sim, "", :a) === 0.0 && signal(sim, "", :b) === 4.0
        @test _total(writer_status(latest(sim), "harness").totals) == 0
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
        @test d.reason === :unconvertible && d.argument === :in && d.related === Knob
    end

    # No shim test at a `Dual` root input: the plane writes only a `Float64` model (D-317).

    @testset "publication: one immutable value per frame-top boundary (§11.2)" begin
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

    @testset "staging from another task: the CAS merge loses nothing it shouldn't (§11.4)" begin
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
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
    end

    @testset "a populated drain is as free as an empty one, whatever the batch touches (§11.4, D-202)" begin
        # `trace = false`: what this measures is the *scatter's* cost, and §11.5's
        # sparse record is the drain's one admitted allocation (D-176, pinned in
        # test_trace.jl) — it would otherwise stand between the measurement and
        # D-202's claim.
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)); trace = false)
        stage!(sim, "a" => 1.0); drain!(sim, sim.data_plane.roster)  # warm the writer's one scatter
        stage!(sim, "a" => 1.0)
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
        # A never-drained sparsity pattern costs the same nothing: the scatter is
        # one specialization per writer, never one per touched-face combination.
        stage!(sim, "b" => 1.0)
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
        stage!(sim, "a" => 1.0, "b" => 2.0)
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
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

function dataplane_wide_surface()
    @testset "a wide surface stages, merges and drains like a narrow one (§11.4, D-202)" begin
        # `trace = false` for the two allocation assertions below, as above
        sim = Simulation(wide_root_inputs(17); Δt_frame = 1//10)   # 34 root faces
        init!(sim, wide_zero(17); trace = false)
        stage!(sim, "a3" => 1.5)
        stage!(sim, "b9" => -2.0, "a3" => 2.5)           # merge: newest wins, untouched survive
        drain!(sim, sim.data_plane.roster)
        @test signal(sim, "", :a3) === 2.5
        @test signal(sim, "", :b9) === -2.0
        @test signal(sim, "", :a1) === 0.0                 # never staged, never touched
        dense = () -> stage!(sim, ("a$i" => Float64(i) for i in 1:17)...,
                                  ("b$i" => -Float64(i) for i in 1:17)...)
        dense(); drain!(sim, sim.data_plane.roster)            # warm the wide scatter
        @test signal(sim, "", :b17) === -17.0
        stage!(sim, "a7" => 1.0)
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
        dense()
        @test allocated_bytes(drain!, sim, sim.data_plane.roster) == 0
    end
end

function test_dataplane()
    dataplane_exchange()
    dataplane_wide_surface()
end
