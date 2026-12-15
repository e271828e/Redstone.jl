# --- the log (§11.2, increment 11) ----------------------------------------------
# Publication now follows *every* boundary — t* boundaries included, retiring
# the increment-9 stand-in — and the log is retention policy over exactly those
# publications: the switch, the stride, the bound with its progressive
# re-decimation, and the two unconditional endpoints outside it.

# The snapshots a run publishes from its boundary zero over `frames` frames,
# taken off `latest` one step at a time: the oracle the log's columns are
# checked against, for a run with no boundary inside a frame.
function published!(sim, frames)
    snapshots = [latest(sim)]
    for _ in 1:frames
        step!(sim; frames = 1)
        push!(snapshots, latest(sim))
    end
    snapshots
end

function test_log()
    @testset "every boundary publishes: t* included, boundary-consistent (§11.2, §10.6)" begin
        model = Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                      local_wires = ("src/q" => "s/sig",))
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        run!(sim; t_end = 0.5)
        history = series(sim, reads(armed = get_output("s", :armed)))
        t★ = modes(sim, "s").t_fired
        i = findfirst(==(t★), history.t)   # bitwise: a boundary published at t* itself
        @test i !== nothing
        @test length(history.t) == 7               # boundary zero + 5 frame tops + one t*
        @test history.frame == [0, 1, 2, 3, 4, 4, 5]   # t* shares its frame's ordinal
        # The t* boundary is the settled one: the re-sweep after the firing
        # is what it captures, so `armed` has already dropped — while the boundary
        # before it still shows the armed value. Boundary-consistency at t*.
        @test history.armed[i] === false
        @test history.armed[i-1] === true
        @test issorted(history.t) && allunique(history.t)    # t never decreases, t* strictly inside
    end

    @testset "the log holds every boundary at full density, the latest last (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        step!(sim; t_plus = 1.0)
        cells = logged_cells(sim)
        @test cells.frame == collect(0:10)                   # boundary zero + every frame top
        # the terminal endpoint is the latest publication, stamps and every cell
        @test (cells.t[end], cells.frame[end], cells.boundary[end]) ===
              (latest(sim).t, latest(sim).frame, latest(sim).boundary)
        @test cells_at(cells, length(cells.t)) == gather(latest(sim), every_cell(sim))
        ys = series(sim, reads(y = get_output("c", :y))).y
        @test issorted(ys) && allunique(ys)                  # the step response, one value per boundary
        @test ys[end] === signal(sim, "c", :y)        # the terminal endpoint is the live boundary
        step!(sim; t_plus = 1.0)
        @test length(series(sim, reads()).t) == 21           # the session accumulates: one trajectory, one log
    end

    @testset "the log allocates nothing beyond publication (§9.8, §11.2)" begin
        # Equal, not zero: §11.2 builds a snapshot and a table copy per frame
        # by design, log or no log. The log stores the box publication made.
        # 1000 frames carry the ordinal past 511, where a dynamic `Int` read boxes.
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        authored = set(u = (ref = 0.0,))
        for log in (true, false)                             # compilation out of the number
            init!(sim, authored; log)
            run!(sim; t_end = 10.0)
        end
        init!(sim, authored; log = true)
        logged_bytes = allocated_bytes(run!, sim; t_end = 10.0)
        init!(sim, authored; log = false)
        unlogged_bytes = allocated_bytes(run!, sim; t_end = 10.0)
        @test logged_bytes == unlogged_bytes
    end

    @testset "log_every thins retention, never publication (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_every = 3)
        step!(sim; frames = 1)
        @test latest(sim).frame == 1                         # published to live readers…
        @test series(sim, reads()).frame == [0, 1]           # …not retained: `last` alone holds it
        step!(sim; t_plus = 0.9)
        @test series(sim, reads()).frame == [0, 3, 6, 9, 10]
    end

    @testset "the endpoints are unconditional and outside the bound (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_every = 4, log_max = 2)
        run!(sim; t_end = 4.0)
        @test series(sim, reads()).frame ==
              [0, 16, 32, 40]    # two generations in
        @test sim.run.log.live == 2                              # the bound counts the middle alone
    end

    @testset "re-decimation: stride doubles, coverage stays global, the bound holds continuously (§11.2, D-137)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_max = 8)
        ok_bound = ok_ends = ok_sorted = true
        for k in 1:128                                       # one frame at a time: every
            step!(sim; frames = 1)                           # intermediate state is checked
            ok_bound &= sim.run.log.live ≤ 8
            stamps = series(sim, reads())
            ok_ends &= stamps.frame[1] == 0 && stamps.frame[end] == k
            ok_sorted &= issorted(stamps.t) && allunique(stamps.t)
        end
        @test ok_bound && ok_ends && ok_sorted
        # 128 = 16·8 boundaries, four generations in: the middle sits at exactly
        # stride·(1..log_max) — coverage global at the effective stride, gap-free —
        # and the retained final boundary dedups against the terminal endpoint.
        @test sim.run.log.stride == 16
        @test [snapshot.frame for snapshot in sim.run.log.snaps] == collect(16:16:128)
        @test length(series(sim, reads()).t) == 9

        # The effective stride composes with the authored one: log_every · 2^k.
        sim2 = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim2, set(u = (in = 0.0,)); log_every = 2, log_max = 4)
        run!(sim2; t_end = 4.0)
        @test series(sim2, reads()).frame == [0, 8, 16, 24, 32, 40]
        @test sim2.run.log.stride == 16                          # 2 · 2³
    end

    @testset "log = false retains nothing; publication is upstream of the switch (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log = false)
        run!(sim; t_end = 0.5)
        @test isempty(series(sim, reads()).t) && isempty(status_series(sim).t)
        @test latest(sim).frame == 5
    end

    @testset "view policies, never trajectory-determining (§11.2)" begin
        # A localized-event trajectory, so the t* machinery is in the loop too:
        # retention differing in every keyword, the trajectory bitwise the same.
        function session(; kw...)
            sim = Simulation(single(Bouncer(1.0, 0.315)); Δt_frame = 1//10)
            init!(sim; kw...)
            sim
        end
        full, unlogged, thinned =
            session(), session(log = false), session(log_every = 7, log_max = 3)
        foreach(sim -> run!(sim; t_end = 2.0), (full, unlogged, thinned))
        q_reference = state(full, "c").q
        @test q_reference === state(unlogged, "c").q
        @test q_reference === state(thinned, "c").q
        count_reference = modes(full, "c").count
        @test count_reference === modes(unlogged, "c").count
        @test count_reference === modes(thinned, "c").count
    end

    @testset "a warm restart is a new trajectory: the log starts over (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        run!(sim; t_end = 1.0)
        @test length(series(sim, reads()).t) == 11
        init!(sim, set(u = (in = 0.0,)))
        @test series(sim, reads()).frame ==
              [0]          # the new boundary zero, alone
    end

    @testset "a restored run counts its stride from its first endpoint (§11.2, D-274)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        step!(sim; frames = 4)
        restored = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        restore!(restored, checkpoint(sim); log_every = 3)
        step!(restored; frames = 9)
        # the first endpoint re-publishes boundary 4, and every third past it is kept
        @test series(restored, reads()).boundary == [4, 7, 10, 13]
    end

    @testset "status_series is a stopped-sim read behind the §11.3 gate" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//100000)
        attach!(sim, TailProbe(), NoClaim())   # a rostered device makes the loop yield every
                                               # frame (§12.2), so the spin gets its turn on one thread
        init!(sim, set(u = (in = 0.0,)); log_max = 16)
        # A `t_end` no run reaches: the test's own stop ends the run, after a
        # frame published and the check.
        task = Threads.@spawn run!(sim; t_end = 1.0e6)
        while latest(sim).frame == 0 && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        err = try status_series(sim) catch err; err end
        stop!(sim)
        wait(task)
        @test err isa DiagnosticError && diagnostic(err) isa ServiceLifecycle
        # the readers' gate refuses `:running` alone, post-mortem reads included (§13.6)
        @test diagnostic(err).op === :status_series
        @test diagnostic(err).legal == [:built, :initialized, :stopped, :errored]
        @test length(status_series(sim).t) ≥ 2               # the gate lifts with the run
    end

    @testset "status_series stamps the boundaries series stamps, the latest status last (§11.2, §11.8)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_every = 3, log_max = 2)
        run!(sim; t_end = 2.0)
        stamps, statuses = series(sim, reads(y = get_output("c", :y))), status_series(sim)
        @test statuses.t == stamps.t && statuses.frame == stamps.frame
        @test statuses.boundary == stamps.boundary
        @test length(statuses.status) == length(stamps.t) && stamps.frame[[1, end]] == [0, 20]
        # The terminal status carries the run's final counters, field by field.
        fields(status) = ([(w.who, w.recent, w.suppressed, w.totals, w.heartbeat, w.task_state)
                           for w in status.writers], status.pacer)
        @test fields(statuses.status[end]) == fields(latest(sim).status)
    end

    @testset "the retention keywords are validated with their siblings (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        authored = set(u = (in = 0.0,))
        # View policies are the door's keywords, so they are `ArgumentInvalid`s
        # at `call = :init!` (D-261), refused before any write.
        d = only(diagnostics(failure(() -> init!(sim, authored; log = 1))))
        @test d isa ArgumentInvalid && d.call === :init! && d.argument === :log
        d = only(diagnostics(failure(() -> init!(sim, authored; log_every = 0))))
        @test d isa ArgumentInvalid && d.argument === :log_every && d.reason === :range
        d = only(diagnostics(failure(() -> init!(sim, authored; log_max = 0))))
        @test d isa ArgumentInvalid && d.argument === :log_max
        d = only(diagnostics(failure(() -> init!(sim, authored; log_max = 1.5))))
        @test d isa ArgumentInvalid && d.argument === :log_max
        @test lifecycle(sim) === :built
        init!(sim, authored; log_max = Inf)                         # the explicit opt-out
        @test length(sim.run.log.snaps.ref.mem) < 1024              # no bound, no hint
        run!(sim; t_end = 1.0)
        @test length(series(sim, reads()).t) == 11
        # A finite bound hints the middle's capacity at `init!` (§9.8, §11.2).
        init!(sim, authored; log_max = 4096)
        @test isempty(sim.run.log.snaps)
        @test length(sim.run.log.snaps.ref.mem) ≥ 4096
    end

    # --- the series over the log (§11.2, D-407) --------------------------------------

    @testset "columns are the comprehension's values, typed by the leaf (§11.2, D-407)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        snapshots = published!(sim, 10)
        columns = series(sim, reads(q = get_output("c", :q), power = get_output("c", :power))).columns
        @test columns.q == [signal(snapshot, "c", :q) for snapshot in snapshots]
        @test columns.power == [signal(snapshot, "c", :power) for snapshot in snapshots]
        @test allunique(columns.power)                       # the stage-2 port moves with the state
        @test typeof(columns.q) === Vector{SVector{2,Float64}}
        @test typeof(columns.power) === Vector{Float64}
        @test series(sim, reads()).t == [snapshot.t for snapshot in snapshots]
        @test series(sim, reads()).boundary == [snapshot.boundary for snapshot in snapshots]
        # The stamps are the boundaries' own, read on a run whose t* boundary
        # shares its frame's ordinal, so the frame and boundary columns differ.
        stamped = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                                   local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
        init!(stamped)
        run!(stamped; t_end = 0.5)
        t★ = modes(stamped, "s").t_fired
        stamped_series = series(stamped, reads(armed = get_output("s", :armed)))
        @test stamped_series.t == [0.0, 0.1, 0.2, 0.3, t★, 0.4, 0.5]
        @test stamped_series.frame == [0, 1, 2, 3, 4, 4, 5]
        @test stamped_series.boundary == 0:6
        @test stamped_series.columns.armed == [true, true, true, true, false, false, false]
        @test typeof(stamped_series.columns.armed) === Vector{Bool}
    end

    @testset "a leaf step reads one component (§14.4, D-276, D-407)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        qs = [signal(snapshot, "c", :q) for snapshot in published!(sim, 10)]
        columns = series(sim, reads(q2 = get_output("c", "q[2]"))).columns
        @test columns.q2 == getindex.(qs, 2)
        @test typeof(columns.q2) === Vector{Float64}
        # A `.name` step and a two-index step on a struct port.
        posed = Simulation(pose_model(); Δt_frame = 1//10)
        init!(posed)
        poses = [signal(snapshot, "c", :pose) for snapshot in published!(posed, 5)]
        columns = series(posed, reads(v = get_output("c", "pose.v"), m12 = get_output("c", "pose.m[1,2]"))).columns
        @test columns.v == getfield.(poses, :v)
        @test typeof(columns.v) === Vector{SVector{3,Float64}}
        @test columns.m12 == [pose.m[1, 2] for pose in poses]
        @test allunique(columns.m12)                         # the entry the state drives
    end

    @testset "labels and order are the set's (D-407)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        columns = series(sim, reads(power = get_output("c", :power), q = get_output("c", :q),
                                    input = get_input("", :in))).columns
        @test keys(columns) === (:power, :q, :input)
        @test columns.input == fill(1.0, 6)
    end

    @testset "a column reads as a property, after the four fields (§11.2, D-474)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        flight = series(sim, reads(power = get_output("c", :power), q = get_output("c", :q)))
        @test flight.power === getfield(flight, :columns).power
        @test flight.q === getfield(flight, :columns).q
        @test flight.t === getfield(flight, :t) && flight.frame === getfield(flight, :frame)
        @test flight.boundary === getfield(flight, :boundary)
        @test flight.columns === getfield(flight, :columns)
        @test propertynames(flight) === (:t, :frame, :boundary, :columns, :power, :q)
        @test @inferred((x -> x.power)(flight)) isa Vector{Float64}
        @test @inferred((x -> x.t)(flight)) isa Vector{Float64}
        # The four field names are refused as labels by `series`, a mounted set's
        # too, and never by `reads`, since trim's read set may label a read `t`.
        for label in (:t, :frame, :boundary, :columns)
            read_set = reads(; NamedTuple{(:q, label)}((get_output("c", :q), get_output("c", :power)))...)
            d = carried(@test_throws DiagnosticError{ReadSetMisuse} series(sim, read_set))
            @test d.reason === :reserved_label && d.label === label && d.observed === GetOutput
        end
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} series(sim, at("c", reads(frame = get_output("", :q)))))
        @test d.reason === :reserved_label && d.label === :frame
    end

    @testset "empty before the first init!, typed all the same (§11.2, D-407)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        empty_series = series(sim, reads(q = get_output("c", :q), q2 = get_output("c", "q[2]")))
        @test length(empty_series.t) == length(empty_series.frame) == length(empty_series.boundary) == 0
        @test typeof(empty_series.columns) ===
              @NamedTuple{q::Vector{SVector{2,Float64}}, q2::Vector{Float64}}
        @test isempty(empty_series.columns.q) && isempty(empty_series.columns.q2)
    end

    @testset "a mount reads what its root-authored twin reads (§14.9, D-277)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        ys = [signal(snapshot, "c", :y) for snapshot in published!(sim, 10)]
        mounted = series(sim, at("c", reads(h = get_output("", :y), p = get_output("", :power)))).columns
        rooted = series(sim, reads(h = get_output("c", :y), p = get_output("c", :power))).columns
        @test mounted == rooted
        @test mounted.h == ys
    end

    @testset "refusals are the resolver's, collected (§14.4, §13.1, D-406, D-407)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        d = only(diagnostics(failure(() -> series(sim, reads(x = get_state("c", :q))))))
        @test d isa ReadResolution && d.reason === :store_selector && d.label === :x
        d = only(diagnostics(failure(() -> series(sim, reads(h = get_output("c", :nope))))))
        @test d isa ReadResolution && d.reason === :undeclared && d.declares === :output_port
        @test d.candidates == [:q, :power]                   # declaration order
        d = only(diagnostics(failure(() -> series(sim, reads(h = get_output("nope", :q))))))
        @test d isa PathResolution && d.reason === :unknown_child && d.segment == "nope"
        diags = diagnostics(failure(() -> series(sim, reads(a = get_output("c", :nope),
                                                            b = get_state("c", :q),
                                                            c = get_output("", :nope)))))
        @test all(d -> d isa ReadResolution, diags)
        @test [d.label for d in diags] == [:a, :b, :c]
        @test [d.reason for d in diags] == [:undeclared, :store_selector, :undeclared]
        # A bare NamedTuple of selectors is the §14.2 misuse, not a MethodError.
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} series(sim, (; h = get_output("c", :q))))
        @test d.reason === :not_a_read_set && d.observed <: NamedTuple
    end

    @testset "the stride thins the columns with the log (§11.2)" begin
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)); log_every = 3)
        run!(sim; t_end = 1.0)
        thinned = series(sim, reads(q = get_output("c", :q)))
        @test length(thinned.t) == length(thinned.columns.q) == length(status_series(sim).t)
        @test thinned.frame == [0, 3, 6, 9, 10]
    end

    @testset "series is a stopped-sim read behind the §11.3 gate" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//100000)
        attach!(sim, TailProbe(), NoClaim())   # a rostered device makes the loop yield every
                                               # frame (§12.2), so the spin gets its turn on one thread
        init!(sim, set(u = (in = 0.0,)); log_max = 16)
        read_set = reads(y = get_output("c", :y))
        reserved = reads(t = get_output("c", :y))
        # A `t_end` no run reaches: the test's own stop ends the run, after a
        # frame published and the checks.
        task = Threads.@spawn run!(sim; t_end = 1.0e6)
        while latest(sim).frame == 0 && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        # A reserved label is refused before the lifecycle; the refusal below
        # shows the loop was still running.
        reserved_err = try series(sim, reserved) catch err; err end
        err = try series(sim, read_set) catch err; err end
        stop!(sim)
        wait(task)
        @test reserved_err isa DiagnosticError && diagnostic(reserved_err) isa ReadSetMisuse
        @test err isa DiagnosticError && diagnostic(err) isa ServiceLifecycle
        @test diagnostic(err).op === :series
        @test diagnostic(err).legal == [:built, :initialized, :stopped, :errored]
        @test length(series(sim, read_set).t) ≥ 2           # the gate lifts with the run
    end

    @testset "labels and chains reach no compiled body (D-407, §14.4)" begin
        # `series` compiles once per simulation type, whatever its read set, and
        # `_column` once per entry type, the type of the location an address
        # resolves to. The counts are read around calls on one simulation, so
        # the snapshot type is fixed.
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        series(sim, reads(q = get_output("c", :q), power = get_output("c", :power)))
        counts = specialization_counts((series, Redstone._column))
        series(sim, reads(b = get_output("c", :power), a = get_output("c", :q)))   # new labels, new order
        series(sim, reads(input = get_input("", :in)))           # a new entry of a seen type
        series(sim, reads(q1 = get_output("c", "q[1]")))          # a new chain to a leaf of a seen type
        @test specialization_counts((series, Redstone._column)) == counts
    end
end
