# --- the roster and claims (§11.3, §11.4, §11.6's attach-point slice) -----------
# Increment 10: attach/detach admission, both claim sources, per-device staging
# cells, and the harness writer as the derived remainder.
#
# The malformed bindings live at top level for `code_rules.md`'s local-scope
# reason: a trait method defined inside a @testset binds a new local function,
# and the conformance check would see a binding declaring nothing at all.

struct NoSides <: AbstractBinding end                # neither side declared

struct NoEnum <: AbstractBinding end                 # input declared, enumeration missing
is_input(::NoEnum) = true

struct GreedyPlus <: AbstractBinding end             # both claim sources at once
is_input(::GreedyPlus) = true
is_greedy(::GreedyPlus) = true
claims(::GreedyPlus) = ("a",)

struct Sourceless <: AbstractBinding end             # a source without its side
is_greedy(::Sourceless) = true

struct Drifted <: AbstractBinding end                # `claims` under a false `is_input`
is_output(::Drifted) = true
claims(::Drifted) = ("a",)

struct Unwritten <: AbstractBinding end              # output side only: absent here
is_output(::Unwritten) = true

# Its `claims` says that it runs, and waits to be released.
struct GatedClaims <: AbstractBinding
    entered::Channel{Nothing}
    release::Channel{Nothing}
end
is_input(::GatedClaims) = true
claims(b::GatedClaims) = (put!(b.entered, nothing); take!(b.release); ("u",))

# Empties the roster from its loop body and reports one datum, then stops the
# run once a frame top has drained the report. The write reaches past §11.3's
# gate, which refuses `detach!` while running; `shutdown!` is logged.
mutable struct RosterEmptier <: AbstractDevice
    sim::Simulation
    log::Vector{Symbol}
end
RosterEmptier(sim) = RosterEmptier(sim, Symbol[])
shutdown!(dev::RosterEmptier) = (push!(dev.log, :shutdown); nothing)
function loop(dev::RosterEmptier, handle)
    empty!(dev.sim.data_plane.roster)
    report!(handle, MalformedDatum("past the gate"))
    # the third publication from here is past a frame top that followed the report
    for _ in 1:3
        wait_next_snapshot(handle)
    end
    stop!(handle)
    nothing
end

function test_roster()
    @testset "the binding conformance check names every drift at the attach point (§11.6)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev = Pad("d")
        for (b, reason) in ((NoSides(), :neither_side),
                            (NoEnum(), :claims_missing),
                            (GreedyPlus(), :greedy_with_claims),
                            (Sourceless(), :greedy_without_input),
                            (Drifted(), :claims_without_input))
            d = carried(@test_throws DiagnosticError{BindingContractMismatch} attach!(sim, dev, b))
            @test d.reason === reason
        end
        # The output side is an absence, not a conformance drift, and it is named
        # *after* the conformance clauses — which is why Drifted above reported its
        # drift rather than falling through to this.
        d = carried(@test_throws DiagnosticError{BindingContractMismatch} attach!(sim, dev, Unwritten()))
        @test d.reason === :reads_missing
        @test isempty(sim.data_plane.roster)                  # none of the six was rostered
    end

    @testset "admission is three checks in spec order (§11.3)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev = Pad("d1")
        attach!(sim, dev, Enumerated("a"))
        @test sim.data_plane.roster[end].id == 1
        # Identity before claims: the same instance re-attached — even under an
        # overlapping claim — is AlreadyAttached, never a self-ClaimConflict.
        @test_throws DiagnosticError{AlreadyAttached} attach!(sim, dev, Enumerated("a"))
        # Claims: face exclusivity, always two *distinct* devices named.
        err = failure(() -> attach!(sim, Pad("d2"), Enumerated("b", "a")))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ClaimConflict
        @test occursin("device 1", d.incumbent)
        # Ids are assigned at admission, monotonic per simulation.
        attach!(sim, Pad("p1"), Enumerated("b"))
        @test sim.data_plane.roster[end].id == 2
        # An enumeration drifted onto a nonexistent face is a diagnosable anomaly.
        d = carried(@test_throws DiagnosticError{AttachUnknownFace} attach!(sim, Pad("d3"), Enumerated("flaps")))
        @test d.device == "Pad" && d.binding == "Enumerated" && d.face === :flaps
        # Detaching what was never rostered is an error, not a silent no-op.
        @test_throws DiagnosticError{NotAttached} detach!(sim, Pad("ghost"))
    end

    @testset "a device writes inside its claim, every check at its own staging (§11.3, §11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev_a, dev_b = Pad("da"), Pad("db")
        handle_a = attach!(sim, dev_a, Enumerated("a"))           # the handle is the write capability (§11.6)
        handle_b = attach!(sim, dev_b, Enumerated("b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle_a, "a" => 1.0)
        stage!(handle_b, "b" => 2.0)
        @test signal(sim, "", :a) === 0.0                  # staged is pending, never applied (§11.1)
        step!(sim; frames = 1)
        @test signal(sim, "", :a) === 1.0
        @test signal(sim, "", :b) === 2.0
        # Out-of-claim is always OutOfClaimEntry for a device — naming the incumbent
        # when the face is claimed elsewhere — and the rest of the batch stands.
        # The rejection lands in the *staging* device's own cell (§11.8), folded
        # into its record at the next frame top.
        stage!(handle_a, "b" => 9.0, "a" => 3.0)
        stage!(handle_a, "flaps" => 1.0)
        # A device has no caller to refuse, so its value of another type is
        # recorded the same way, as `EntryTypeMismatch` (§11.4).
        stage!(handle_a, "a" => "high")
        step!(sim; frames = 1)
        @test signal(sim, "", :a) === 3.0
        @test signal(sim, "", :b) === 2.0
        status = writer_status(latest(sim), "device 1 (Pad)")
        @test status.totals.out_of_claim == 2 && status.totals.type_mismatch == 1
        mismatch = only(d for d in status.recent if d isa EntryTypeMismatch)
        @test mismatch.face === :a && mismatch.value == "high" && mismatch.declared === Float64
        out_of_claim = only(d for d in status.recent if d.face === :b)
        @test out_of_claim.incumbent == "device 2 (Pad)" && out_of_claim.value == 9.0 &&
              out_of_claim.surface == [:a]
        @test only(d for d in status.recent if d.face === :flaps).incumbent === nothing
        # The empty enumeration: an honest may-write-nothing degenerate (§11.6).
        stop!(sim); step!(sim)                                      # closes the run (§12.1)
        handle_c = attach!(sim, Pad("dc"), Enumerated())
        stage!(handle_c, "a" => 9.0)
        entry = only((@atomic handle_c.writer.diag.batch).ring)       # pending in the cell until the next drain
        @test entry isa OutOfClaimEntry
        @test entry.surface == Symbol[] && entry.incumbent == "device 1 (Pad)"
    end

    @testset "the computed claim is the complement at the attach instant (§11.3, §11.6)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev, greedy = Pad("d1"), Pad("gui")
        attach!(sim, dev, Enumerated("a"); required = false)
        # greedy last: exactly what is left
        greedy_handle = attach!(sim, greedy, Greedy(); required = false)
        @test sim.data_plane.roster[2].handle.writer.faces == [:b]
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(greedy_handle, "b" => 5.0)
        run!(sim; t_end = 0.1)
        @test signal(sim, "", :b) === 5.0
        # Past the attach point nothing downstream tells the sources apart.
        stage!(greedy_handle, "a" => 9.0)
        @test only((@atomic greedy_handle.writer.diag.batch).ring) isa OutOfClaimEntry

        # A rostered greedy claimant empties the harness surface: every harness
        # stage! in such a session is rejected by name into the harness writer's
        # own cell (D-192, §11.8).
        @test isempty(harness(sim).faces)
        stage!(sim, "b" => 9.0)
        stage!(sim, "a" => 9.0)
        ring = (@atomic harness(sim).diag.batch).ring
        @test [d.face for d in ring] == [:b, :a]
        @test all(d isa ClaimedFaceEntry for d in ring)
        @test ring[1].incumbent == "device 2 (Pad)" && ring[2].incumbent == "device 1 (Pad)"

        # A second greedy stakes the empty remainder: legal, useless, said out loud.
        greedy2 = Pad("gui2")
        @test_logs (:warn, r"^EmptyGreedyClaim: ") attach!(sim, greedy2, Greedy())   # `logged`, kind first
        @test isempty(sim.data_plane.roster[3].handle.writer.faces)
        # The line is presentation; the warning's home is the new entry's own
        # cell (§11.8, D-250), so the next run's status carries it.
        @test only((@atomic sim.data_plane.roster[3].handle.writer.diag.batch).ring) isa EmptyGreedyClaim
        init!(sim, set(u = (a = 0.0, b = 0.0)))   # cells survive a fresh trajectory
        step!(sim; frames = 1)
        @test writer_status(latest(sim), "device 3 (Pad)").totals.empty_greedy == 1
    end

    @testset "the harness surface is the unclaimed complement, recomputed at roster changes (§11.3)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        @test harness(sim).faces == [:a, :b]        # the empty roster's complement
        dev = Pad("d")
        attach!(sim, dev, Enumerated("a"))
        @test harness(sim).faces == [:b]
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # The claimed face is rejected into the harness cell, and the rest of
        # its call stands.
        stage!(sim, "a" => 1.0, "b" => 2.0)
        step!(sim; frames = 1)
        @test signal(sim, "", :a) === 0.0
        @test signal(sim, "", :b) === 2.0
        entry = only(writer_status(latest(sim), "harness").recent)
        @test entry isa ClaimedFaceEntry && entry.face === :a
        @test entry.incumbent == "device 1 (Pad)"
        # Detach releases the claims: the surface regains the face for the next run.
        stop!(sim); step!(sim)
        detach!(sim, dev)
        @test harness(sim).faces == [:a, :b]
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(sim, "a" => 3.0)
        step!(sim; frames = 1)
        @test signal(sim, "", :a) === 3.0
    end

    @testset "a claimed face beside a refused one is neither staged nor recorded (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        attach!(sim, Pad("d"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # A claimed face is a fact of the roster and a face no root input names a
        # fact of the build. Beside a refused entry the call stages and records
        # nothing, and the refusal lists every root input, the claimed ones too.
        refusal = @test_throws DiagnosticError{Vector{Diagnostic}} stage!(sim, "a" => 5.0, "bb" => 5.0,
                                                                          "b" => 5.0)
        refused = only(diagnostics(refusal.value))
        @test refused.reason === :unknown_root_input && refused.argument === :bb &&
              refused.related == [:a, :b]
        @test isempty((@atomic harness(sim).diag.batch).ring)
        @test staged_batch(harness(sim)) === nothing
    end

    @testset "the harness writer checks a value against its root input's type before the roster (§11.4, D-494)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        attach!(sim, Pad("d"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # A value of the wrong type is a fact of the build under any roster, so
        # a claimed face's is refused as a headless one is.
        refusal = @test_throws DiagnosticError{Vector{Diagnostic}} stage!(sim, "a" => 1)
        refused = only(diagnostics(refusal.value))
        @test (refused.call, refused.reason, refused.argument) == (:stage!, :type_mismatch, :a)
        @test refused.value === 1 && refused.related === Float64
        @test isempty((@atomic harness(sim).diag.batch).ring)
        @test staged_batch(harness(sim)) === nothing
        # Beside an entry that would stand, the refusal is collected with the
        # call's others, and the call stages and records nothing.
        refusal = @test_throws DiagnosticError stage!(sim, "b" => 2.0, "a" => "high", "bb" => 1.0)
        @test [(d.reason, d.argument) for d in diagnostics(refusal.value)] ==
              [(:type_mismatch, :a), (:unknown_root_input, :bb)]
        @test isempty((@atomic harness(sim).diag.batch).ring)
        @test staged_batch(harness(sim)) === nothing
        # A value of the declared type leaves the claim to decide: recorded, the
        # rest of the call standing.
        stage!(sim, "a" => 1.0, "b" => 2.0)
        entry = only((@atomic harness(sim).diag.batch).ring)
        @test entry isa ClaimedFaceEntry && entry.face === :a && entry.value === 1.0 &&
              entry.incumbent == "device 1 (Pad)"
        step!(sim; frames = 1)
        @test signal(sim, "", :a) === 0.0 && signal(sim, "", :b) === 2.0
    end

    @testset "the harness writer stages under the roster's lock, which a roster change waits for (§11.3, D-498)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev = Pad("d")
        attach!(sim, dev, Enumerated("a"))
        roster_lock = sim.data_plane.claimedby.lock
        parks(task) = timedwait(() -> istaskdone(task) || parked_in(task, roster_lock.cond_wait), 60.0) === :ok &&
                      !istaskdone(task)
        # The lock is held as far as the merge. The stager runs on this thread and
        # is queued ahead of this task, so it waits on the busy word, inside its
        # call, once the yield returns.
        hold_word!(harness(sim))
        stager = @async stage!(sim, "b" => 1.0)
        yield()
        @test islocked(roster_lock) && !istaskdone(stager)
        leave_word!(harness(sim), Redstone.CELL_EMPTY)
        wait(stager)
        @test !islocked(roster_lock) && staged_batch(harness(sim)).staged == (1.0,)
        @test_throws DiagnosticError stage!(sim, "b" => "high")   # a refused call releases it too
        @test !islocked(roster_lock)
        # A roster change on another task parks on the lock: while this task holds
        # it, the roster, the harness writer and the index stand.
        old_harness = harness(sim)
        lock(roster_lock)
        change = Threads.@spawn detach!(sim, dev)
        try
            @test parks(change)
            @test length(sim.data_plane.roster) == 1
            @test harness(sim) === old_harness
            @test sim.data_plane.claimedby.incumbents == Dict(:a => "device 1 (Pad)")
            stage!(sim, "b" => 3.0)     # this task's own call passes, into the cell the change will replace
        finally
            unlock(roster_lock)
        end
        wait(change)
        @test harness(sim) !== old_harness && isempty(sim.data_plane.claimedby.incumbents)
        # The write staged ahead of the change landed whole, in the old writer's cell.
        @test staged_batch(old_harness).staged == (3.0,)
        # A stage parks on the lock likewise, and reads the writer only once it
        # holds it, so a change made meanwhile is the one it stages under.
        lock(roster_lock)
        stager = Threads.@spawn stage!(sim, "b" => 4.0)
        try
            @test parks(stager)
            attach!(sim, dev, Enumerated("a"))
        finally
            unlock(roster_lock)
        end
        wait(stager)
        @test staged_batch(harness(sim)).staged == (4.0,)
    end

    @testset "a roster change drops a pending harness batch (§11.4, D-525)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        pending_batch() = staged_batch(harness(sim))
        dev = Pad("d")
        # The whole batch goes, the write to the face still unclaimed too, and
        # nothing is recorded, as at a door (§12.6).
        stage!(sim, "a" => 1.0, "b" => 2.0)
        @test pending_batch() !== nothing
        attach!(sim, dev, Enumerated("a"))
        @test harness(sim).faces == [:b] && pending_batch() === nothing
        stage!(sim, "b" => 4.0)
        detach!(sim, dev)
        @test harness(sim).faces == [:a, :b] && pending_batch() === nothing
        @test isempty((@atomic harness(sim).diag.batch).ring)
    end

    @testset "device ids are monotonic per Simulation and never reused (§11.3)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev = Pad("d1")
        attach!(sim, dev, Enumerated("a"))
        @test sim.data_plane.roster[end].id == 1
        attach!(sim, Pad("d2"), Enumerated("b"))
        @test sim.data_plane.roster[end].id == 2
        detach!(sim, dev)
        err = failure(() -> attach!(sim, Pad("dx"), Enumerated("b")))     # rejected: ClaimConflict
        @test err isa DiagnosticError
        attach!(sim, Pad("d3"), Enumerated("a"))
        @test sim.data_plane.roster[end].id == 3                                # not 1, and no id burned
    end

    @testset "the roster is fixed from a run's door to its end: attach and detach are refused while it is open (§11.3, D-522)" begin
        sim = Simulation(chain3(); Δt_frame = 1//100000)
        dev = Pad("d")
        attach!(sim, dev, Enumerated("u"))
        @test sim.data_plane.roster[end].id == 1
        detach!(sim, dev)
        probe = TailProbe()
        attach!(sim, probe, NoClaim())         # a rostered device makes the loop yield every
                                               # frame (§12.2), so the spin gets its turn on one thread
        init!(sim, set(u = (u = 0.0,)))
        refusals() = (failure(() -> attach!(sim, dev, Enumerated("u"))), failure(() -> detach!(sim, probe)))
        opened = refusals()
        step!(sim)
        stepped = refusals()
        # A `t_end` no run reaches: the test's own stop ends the run, after the checks.
        task = Threads.@spawn run!(sim; t_end = 1.0e6)
        while lifecycle(sim) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        running = refusals()
        stop!(sim)
        wait(task)
        for (pair, status) in ((opened, :initialized), (stepped, :initialized), (running, :running))
            @test all(err -> err isa DiagnosticError{ServiceLifecycle}, pair)
            @test [(diagnostic(err).op, diagnostic(err).status) for err in pair] ==
                  [(:attach!, status), (:detach!, status)]
            @test all(err -> diagnostic(err).legal == [:built, :stopped], pair)
        end
        @test only(sim.data_plane.roster).dev === probe       # every refusal left it as it was
        # The freeze lifts with the run: the same operations are legal again.
        attach!(sim, dev, Enumerated("u"))
        @test sim.data_plane.roster[end].id == 3              # the probe took 2: ids are never reused
        detach!(sim, dev)
    end

    @testset "a run that opens while `claims` waits refuses the attachment and keeps its writers (§11.3, D-522)" begin
        binding = GatedClaims(Channel{Nothing}(1), Channel{Nothing}(1))
        sim = Simulation(chain3(); Δt_frame = 1//100)
        attached = Threads.@spawn failure(() -> attach!(sim, Pad("d"), binding))
        take!(binding.entered)                 # past the first gate, at `built`
        init!(sim, set(u = (u = 0.0,)))
        put!(binding.release, nothing)
        err = fetch(attached)
        @test err isa DiagnosticError{ServiceLifecycle} && diagnostic(err).op === :attach! &&
              diagnostic(err).status === :initialized
        @test isempty(sim.data_plane.roster) && sim.data_plane.next_id == 1
        run!(sim; t_end = 0.05)
        @test lifecycle(sim) === :stopped
        # The binding's channel holds a release already, and the roster is open again.
        put!(binding.release, nothing)
        attach!(sim, Pad("d"), binding)
        @test only(sim.data_plane.roster).id == 1
    end

    @testset "stop! then step! closes an open run, and restore! carries the session over a roster change (§11.3, §12.1, D-522)" begin
        start!(sim) = (init!(sim, set(u = (ref = 1.0, rate = 0.5))); sim)
        whole = start!(Simulation(replay_model(); Δt_frame = 1//10, Δt_base = 1//10))
        step!(whole; frames = 9)
        sim = start!(Simulation(replay_model(); Δt_frame = 1//10, Δt_base = 1//10))
        step!(sim; frames = 4)
        cp = checkpoint(sim)
        boundary = latest(sim).boundary
        stop!(sim)
        @test step!(sim) == 0 && lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:code)
        @test sim.run.frame == 4 && latest(sim).boundary == boundary   # no frame, no publication
        attach!(sim, Pad("d"), Enumerated("rate"))
        restore!(sim, cp)
        step!(sim; frames = 5)
        @test latest(sim).frame == 9 && snap_cells(latest(sim)) == snap_cells(latest(whole))
    end

    @testset "the run drains and reports the roster it read at run!, not the plane's (§11.3)" begin
        sim = Simulation(chain3(); Δt_frame = 1//100)
        emptier = RosterEmptier(sim)
        rostered = [attach!(sim, emptier, NoClaim()).writer.who, attach!(sim, TailProbe(), NoClaim()).writer.who]
        init!(sim, set(u = (u = 0.0,)))
        # The gate refuses a mid-run `detach!`, so the copy is invisible through
        # the API; the emptier writes the plane's roster directly instead.
        run_to_device_stop!(sim)                         # the emptier's stop ends it
        @test isempty(sim.data_plane.roster)                  # the write landed mid-run
        @test lifecycle(sim) === :stopped
        @test termination(sim).source isa ControlRequestedStop
        @test :shutdown in emptier.log
        @test length(series(sim, reads()).t) > 1
        @test all([w.who for w in status.writers] == [rostered; "harness"; "loop"]
                  for status in status_series(sim).status)
        @test writer_status(latest(sim), rostered[1]).totals.malformed == 1   # drained
    end

    @testset "the frame's outcome is a pure function of the drained batches, whoever staged them (§11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        dev_a, dev_b = Pad("da"), Pad("db")
        handle_a = attach!(sim, dev_a, Enumerated("a"))
        handle_b = attach!(sim, dev_b, Enumerated("b"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        step!(sim; t_plus = 0.3)
        stage!(handle_a, "a" => 0.7)
        stage!(handle_b, "b" => -1.3)
        step!(sim; t_plus = 0.5)
        reference = Simulation(two_root_inputs(); Δt_frame = 1//10)
        init!(reference, set(u = (a = 0.0, b = 0.0)))
        step!(reference; t_plus = 0.3)
        # the counterfactual, under the data plane
        poke!(reference, "a", 0.7)
        poke!(reference, "b", -1.3)
        step!(reference; t_plus = 0.5)
        @test signal(sim, "s", :e) === signal(reference, "s", :e)
    end

    @testset "an empty drain stays free with a populated roster (§11.1, §11.4)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        attach!(sim, Pad("da"), Enumerated("a"))
        attach!(sim, Pad("gui"), Greedy())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test allocated_bytes(drain!, sim) == 0
    end

    @testset "a populated device drain is as free as an empty one (§11.4, D-558)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        handle_a = attach!(sim, Pad("da"), Enumerated("a"))
        greedy_handle = attach!(sim, Pad("gui"), Greedy())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # warm both writes
        stage!(handle_a, "a" => 1.0); stage!(greedy_handle, "b" => 1.0); drain!(sim)
        stage!(handle_a, "a" => 2.0)
        @test allocated_bytes(drain!, sim) == 0
        stage!(greedy_handle, "b" => 2.0)
        @test allocated_bytes(drain!, sim) == 0
    end

    @testset "a writer compiles each port type's write as it is built, once for every model, and the run's frames compile none (§11.4, D-558)" begin
        # Two port types no other test feeds, each to a writer of its own.
        model(; extra...) = Group((; s = SumJunction{SVector{7,Float64},2}(),
                                   t = SumJunction{SVector{9,Float64},2}(), extra...);
                                  input_wires = ("a" => "s/in1", "b" => "s/in2",
                                                 "c" => "t/in1", "d" => "t/in2"))
        zeros7, zeros9 = zero(SVector{7,Float64}), zero(SVector{9,Float64})
        point = set(u = (a = zeros7, b = zeros7, c = zeros9, d = zeros9))
        compiled() = last.(specialization_counts((Redstone._write_input!,)))
        counts = compiled()
        sim = Simulation(model(); Δt_frame = 1//10)
        @test compiled() == counts .+ 2
        counts = compiled()
        handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
        for trace in (true, false)
            init!(sim, point; trace)
            stage!(handle, "b" => zeros7 .+ 1.0); stage!(sim, "c" => zeros9 .+ 2.0)
            step!(sim; frames = 2)
            @test signal(sim, "", :b) === zeros7 .+ 1.0 && signal(sim, "", :c) === zeros9 .+ 2.0
        end
        # a table with a block of a leaf type no other holds leaves the write's type as it was
        other = Simulation(model(m = Constant(Int16(1))); Δt_frame = 1//10)
        @test typeof(other.model.exec.table) !== typeof(sim.model.exec.table) && compiled() == counts
    end
end
