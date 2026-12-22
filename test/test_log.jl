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

# §11.2's mechanism sketch on ordinals alone, the oracle of the log's thinning:
# a middle of retained ordinals with released entries marked, a cursor over the
# odd indices, and a compaction once per generation.
mutable struct SketchLog
    log_max::Int
    stride::Int
    middle::Vector{Union{Nothing,Int}}
    live::Int
    cursor::Int
    last::Int
end
SketchLog(log_every, log_max) = SketchLog(log_max, log_every, Union{Nothing,Int}[], 0, 0, 0)

function sketch!(sketch::SketchLog, ordinal::Int)
    sketch.last = ordinal
    ordinal == 0 || ordinal % sketch.stride != 0 && return
    ordinal == 0 && return
    if sketch.cursor == 0 && sketch.live == sketch.log_max
        sketch.stride *= 2
        sketch.cursor = 1
        ordinal % sketch.stride == 0 || return
    end
    if sketch.cursor > 0
        sketch.middle[sketch.cursor] = nothing
        sketch.live -= 1
        sketch.cursor += 2
        sketch.cursor > sketch.log_max && (filter!(!isnothing, sketch.middle); sketch.cursor = 0)
    end
    push!(sketch.middle, ordinal)
    sketch.live += 1
end

retained(sketch::SketchLog) =
    unique!([0; Int[m for m in sketch.middle if m !== nothing]; sketch.last])

# The framework status of boundary `b`, each field a function of it: noisy
# every third boundary, a heartbeat on the even ones, the task states in turn.
function status_at(b::Int, writers::Vector{String})
    counted(n) = KindCounts(n, ntuple(_ -> 0, fieldcount(KindCounts) - 1)...)
    record(i, who) = WriterStatus(who, b % 3 == 0 ? Redstone.DiagValue[ThreadBudget(b, i)] : Redstone.DiagValue[],
                                  b % 3 == 0 ? counted(b + i) : KindCounts(), counted(b),
                                  isodd(b) ? nothing : Float64(b),
                                  (nothing, :none, :running, :done)[mod(b + i, 4) + 1])
    FrameworkStatus([record(i, who) for (i, who) in enumerate(writers)],
                    PacerStatus(1.0, 0.0, 0.0, b, 0, 0.0, b, 0.0))
end

same_status(a::FrameworkStatus, b::FrameworkStatus) =
    a.pacer == b.pacer && length(a.writers) == length(b.writers) &&
    all(zip(a.writers, b.writers)) do (x, y)
        x.who == y.who && x.recent == y.recent && x.suppressed === y.suppressed &&
            x.totals === y.totals && x.heartbeat === y.heartbeat && x.task_state === y.task_state
    end

# The rise in the process's mapped bytes across `f()`. The count is read with
# the collector held, so no collection unmaps another simulation's pages.
function mapped_rise(f)
    GC.enable(false)
    try
        before = Redstone.LOG_MAPPED[]
        f()
        Redstone.LOG_MAPPED[] - before
    finally
        GC.enable(true)
    end
end

# The bytes the run's trace holds mapped, which count with the log's (§9.8).
trace_bytes(sim) =
    sim.run.trace === nothing ? 0 : length(sim.run.trace.pages) * sim.run.trace.page_bytes

# Opens `door` on `sim` with the replaced log held in `DROPPED`, as a reader on
# another task would hold it, and checks it maps and reads as it was through a
# collection. Its own frame, so no root of the caller's keeps the log.
@noinline function held_through_door(sim, door)
    DROPPED[] = sim.run.log
    before = status_series(sim).boundary
    opened = mapped_rise(door) ==
             Redstone._reservation_bytes(sim.run.log) + trace_bytes(sim)
    GC.gc()
    reads = [Redstone._stamp_at(DROPPED[], slot).boundary
             for slot in Redstone._retained_slots(DROPPED[])] == before
    opened && reads && sim.run.log !== DROPPED[], Redstone._reservation_bytes(DROPPED[])
end

# A simulation's log, left to the collector in the old generation, where no
# young collection frees it. Returns its mapped bytes. A global holds the
# simulation through the collections, since the compiler elides a local `Ref`.
const DROPPED = Ref{Any}(nothing)
function dropped_log()
    DROPPED[] = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
    init!(DROPPED[], set(u = (in = 1.0,)))
    step!(DROPPED[]; frames = 2)
    bytes = Redstone._reservation_bytes(DROPPED[].run.log)
    GC.gc(); GC.gc()
    DROPPED[] = nothing
    bytes
end

# Whether `condition` comes to hold. Another thread that releases a lock can take
# a collection's finalizers, so `GC.gc()` may return before the last has run.
settles(condition) = timedwait(condition, 10.0; pollint = 0.001) === :ok

# Opens `door` on `sim` with the mark a sixteenth of memory below the count, and
# checks that the door freed the log it replaced and a dropped simulation's. Its
# own frame, so no root of the caller's keeps the replaced log.
@noinline function collected_at_door(sim, door)
    dropped = dropped_log()
    Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
    mapped, old_bytes = Redstone.LOG_MAPPED[], Redstone._reservation_bytes(sim.run.log)
    door()
    bound = mapped - dropped - old_bytes + Redstone._reservation_bytes(sim.run.log)
    settles(() -> Redstone.LOG_MAPPED[] ≤ bound)
end

# Whether the system maps every page of the `bytes` at `address`, asked through
# `msync`, which fails on a range with any page unmapped. POSIX, so not Windows.
maps_whole(address, bytes) =
    ccall(:msync, Cint, (Ptr{Cvoid}, Csize_t, Cint), address, bytes, 1) == 0   # MS_ASYNC

# Leaves in `DROPPED` a simulation whose log reserves about a gigabyte, and returns
# the address and length of each array the log mapped. Its own frame, so no root
# of the caller's keeps the log.
@noinline function mapped_ranges()
    DROPPED[] = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
    init!(DROPPED[], set(u = (in = 1.0,)); log_max = 2^22)
    step!(DROPPED[]; frames = 2)
    run_log = DROPPED[].run.log
    arrays = Any[run_log.order, run_log.next]
    for page in run_log.pages
        append!(arrays, (page.stamps, values(page.cells)..., page.pacer, page.writers))
    end
    [(pointer(array), sizeof(array)) for array in arrays if !isempty(array)]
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
        for logged_switch in (true, false)                   # compilation out of the number
            init!(sim, authored; log_signals = logged_switch, log_status = logged_switch)
            run!(sim; t_end = 10.0)
        end
        init!(sim, authored)
        logged_bytes = allocated_bytes(run!, sim; t_end = 10.0)
        init!(sim, authored; log_signals = false, log_status = false)
        unlogged_bytes = allocated_bytes(run!, sim; t_end = 10.0)
        @test logged_bytes == unlogged_bytes
        init!(sim, authored; log_max = Inf)                  # within its first page
        @test allocated_bytes(run!, sim; t_end = 10.0) == unlogged_bytes
        @test length(sim.run.log.pages) == 1
    end

    @testset "an unbounded log keeps every boundary on the stride, with its status, in order, across pages and past a restore (§11.2, §11.8)" begin
        # Pages of three slots, so a run crosses many. The oracle is
        # `retained`'s, whose bound is never met.
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        base, table = latest(sim), sim.model.exec.table
        writers = ["harness", "loop"]
        ok = true
        for log_every in (1, 2, 3, 7), first_boundary in (0, 5)
            whole = Redstone.RunLog(true, true, Redstone._whole_ranges(table.blocks), Symbol[],
                                    writers, log_every, typemax(Int), table)
            run_log = typeof(whole)((name === :per_page ? 3 : getfield(whole, name)
                                     for name in fieldnames(typeof(whole)))...)
            Redstone._reserve!(run_log, table)
            sketch = SketchLog(log_every, typemax(Int))
            for k in 0:40
                b = first_boundary + k
                Redstone.log!(run_log, Snapshot(Float64(b), b, b, b, base.table, base.build,
                                                status_at(b, writers)))
                sketch!(sketch, k)
                boundaries = first_boundary .+ retained(sketch)
                slots = Redstone._retained_slots(run_log)
                ok &= [Redstone._stamp_at(run_log, slot).boundary for slot in slots] == boundaries &&
                      all(same_status(Redstone._status_at(run_log, slot), status_at(boundary, writers))
                          for (slot, boundary) in zip(slots, boundaries))
            end
            ok &= length(run_log.pages) == cld(run_log.n_slots, 3) > 2
        end
        @test ok
        # Through the doors: a restored run counts its stride from its own first boundary.
        init!(sim, set(u = (in = 0.0,)); log_every = 3, log_max = Inf)
        step!(sim; frames = 4)
        @test series(sim, reads()).frame == [0, 3, 4]
        cp = checkpoint(sim)
        restore!(sim, cp; log_every = 3, log_max = Inf)
        step!(sim; frames = 7)
        @test series(sim, reads()).frame == [4, 7, 10, 11]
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
        @test [Redstone._stamp_at(sim.run.log, slot).frame for slot in sim.run.log.order] ==
              collect(16:16:128)
        @test length(series(sim, reads()).t) == 9

        # The effective stride composes with the authored one: log_every · 2^k.
        sim2 = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim2, set(u = (in = 0.0,)); log_every = 2, log_max = 4)
        run!(sim2; t_end = 4.0)
        @test series(sim2, reads()).frame == [0, 8, 16, 24, 32, 40]
        @test sim2.run.log.stride == 16                          # 2 · 2³
    end

    @testset "both parts off retain nothing, and their readers refuse; publication is upstream of the switches (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_signals = false, log_status = false)
        run!(sim; t_end = 0.5)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} series(sim, reads()))
        @test d.call === :series && d.reason === :disabled
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} status_series(sim))
        @test d.call === :status_series && d.reason === :disabled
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
            session(), session(log_signals = false, log_status = false), session(log_every = 7, log_max = 3)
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
        # A t* boundary shares its frame's index, so the ordinals tell the two apart.
        stamped = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                                   local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
        init!(stamped)
        run!(stamped; t_end = 0.5)
        @test status_series(stamped).boundary == series(stamped, reads()).boundary == 0:6
    end

    @testset "the retention keywords are validated with their siblings (§11.2)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        authored = set(u = (in = 0.0,))
        # View policies are the door's keywords, so they are `ArgumentInvalid`s
        # at `call = :init!` (D-261), refused before any write.
        diags = diagnostics(failure(() -> init!(sim, authored; log_signals = 1, log_status = 1)))
        @test [d.argument for d in diags] == [:log_signals, :log_status]
        @test all(d -> d isa ArgumentInvalid && d.call === :init! && d.reason === :range, diags)
        d = only(diagnostics(failure(() -> init!(sim, authored; log_every = 0))))
        @test d isa ArgumentInvalid && d.argument === :log_every && d.reason === :range
        d = only(diagnostics(failure(() -> init!(sim, authored; log_max = 0))))
        @test d isa ArgumentInvalid && d.argument === :log_max
        d = only(diagnostics(failure(() -> init!(sim, authored; log_max = 1.5))))
        @test d isa ArgumentInvalid && d.argument === :log_max
        @test lifecycle(sim) === :built
        init!(sim, authored; log_max = Inf)                         # the explicit opt-out
        @test length(sim.run.log.pages) == 1                        # boundary zero's page alone
        run!(sim; t_end = 1.0)
        @test length(series(sim, reads()).t) == 11
        # A finite bound reserves its every slot at `init!`, in one page (§9.8, §11.2).
        init!(sim, authored; log_max = 4096)
        @test length(sim.run.log.pages) == 1 && sim.run.log.per_page == 4096 + 2
        @test Redstone._reservation_bytes(sim.run.log) ==
              4098 * sim.run.log.slot_bytes + 2 * sizeof(Int) * 4096       # the two index lists
    end

    # --- the log's own storage (§11.2, §9.8) ----------------------------------------

    @testset "the thinning keeps what §11.2's sketch keeps, at every boundary (§11.2, D-137)" begin
        ok_sketch = ok_bound = ok_slots = true
        for log_every in (1, 3), log_max in (1, 2, 3, 5, 7, 8)
            sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
            init!(sim, set(u = (in = 0.0,)); log_every, log_max)
            sketch = SketchLog(log_every, log_max)
            for k in 1:100
                step!(sim; frames = 1)
                sketch!(sketch, k)
                ok_sketch &= series(sim, reads()).boundary == retained(sketch)
                ok_bound &= sim.run.log.live ≤ log_max
                ok_slots &= sim.run.log.n_slots ≤ log_max + 2
            end
        end
        @test ok_sketch && ok_bound && ok_slots
    end

    @testset "the log's count of retained boundaries, read off its counters, is its retained slots' at every boundary (§11.2, §12.6)" begin
        count_agrees(run_log) = Redstone._retained_count(run_log) == length(Redstone._retained_slots(run_log))
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        ok = count_agrees(sim.run.log)                                # before any publication
        init!(sim, set(u = (in = 0.0,)); log_signals = false, log_status = false)
        ok &= count_agrees(sim.run.log)
        for log_every in (1, 3), log_max in (1, 2, 3, 5, 8, Inf)
            init!(sim, set(u = (in = 0.0,)); log_every, log_max)
            ok &= count_agrees(sim.run.log)
            for _ in 1:100
                step!(sim; frames = 1)
                n = Redstone._retained_count(sim.run.log)
                ok &= count_agrees(sim.run.log) &&
                      startswith(Redstone._log_line(sim), "log: $n boundar")
            end
        end
        @test ok
    end

    @testset "the status log gives back each retained boundary's status under thinning, quiet or noisy, every field (§11.2, §11.8)" begin
        # A slot that thinning frees, or that the newest boundary held alone, is
        # written again with another boundary's status, noisy over quiet and back.
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        base, table = latest(sim), sim.model.exec.table
        writers = ["device 1 (Pad)", "harness", "loop"]
        ok = true
        for log_every in (1, 2), log_max in (1, 2, 3, 5, 8)
            run_log = Redstone.RunLog(false, true, Redstone._whole_ranges(table.blocks), Symbol[],
                                      writers, log_every, log_max, table)
            Redstone._reserve!(run_log, table)
            for b in 0:40
                Redstone.log!(run_log, Snapshot(Float64(b), b, b, b, base.table, base.build, status_at(b, writers)))
                for slot in Redstone._retained_slots(run_log)
                    boundary = Redstone._stamp_at(run_log, slot).boundary
                    ok &= same_status(Redstone._status_at(run_log, slot), status_at(boundary, writers))
                end
            end
        end
        @test ok
    end

    @testset "a selection logs its entries' whole cells, read as the whole log reads them (§11.2)" begin
        function posed_run(; kw...)
            sim = Simulation(Group((; c = PoseSource(), src = Sawtooth(1.0))); Δt_frame = 1//10)
            init!(sim; log_max = 5, kw...)
            run!(sim; t_end = 3.0)
            sim
        end
        whole = posed_run()
        selected = posed_run(log_signals = reads(m12 = get_output("c", "pose.m[1,2]")))
        asked = reads(pose = get_output("c", :pose), v = get_output("c", "pose.v"),
                      m = get_output("c", "pose.m"))
        a, b = series(whole, asked), series(selected, asked)
        @test (a.t, a.frame, a.boundary) == (b.t, b.frame, b.boundary)
        @test a.columns == b.columns && length(a.t) > 6          # thinned, and every leaf derives
        # the pose cell's seven leaves, and nothing of `src`
        kept(sim) = sum(r -> sum(length, r; init = 0), values(sim.run.log.ranges))
        @test kept(selected) == 7 < kept(whole)
        d = only(diagnostics(failure(() -> series(selected, reads(q = get_output("src", :q))))))
        @test d isa ReadResolution && d.reason === :not_logged && d.candidates == [:m12]
    end

    @testset "a read the log does not keep is refused, every miss collected; a part off refuses its reader (§11.2)" begin
        sim = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                               local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
        init!(sim; log_signals = reads(armed = get_output("s", :armed)), log_status = false)
        run!(sim; t_end = 0.5)
        @test series(sim, reads(a = get_output("s", :armed))).a ==
              [true, true, true, true, false, false, false]
        diags = diagnostics(failure(() -> series(sim, reads(q = get_output("src", :q),
                                                            a = get_output("s", :armed),
                                                            sig = get_input("s", :sig)))))
        @test [d.label for d in diags] == [:q, :sig]
        @test all(d -> d isa ReadResolution && d.reason === :not_logged && d.candidates == [:armed], diags)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} status_series(sim))
        @test d.call === :status_series && d.reason === :disabled
        # a store selector is refused at the door, beside a bad sibling keyword
        diags = diagnostics(failure(() -> init!(sim; log_signals = reads(x = get_state("src", :q)),
                                                log_every = 0)))
        @test [typeof(d) for d in diags] == [ReadResolution, ArgumentInvalid]
        @test diags[1].reason === :store_selector
        @test lifecycle(sim) === :stopped
    end

    @testset "a refused reservation leaves the old run, its log readable (§11.2, §9.8)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        old_run, before = sim.run, logged_cells(sim)
        # an overflow of the size, a size no address space holds, and index lists
        # that may map ahead of a page that cannot, which the door then frees
        for log_max in (typemax(Int) - 1, 2^54, 2^40)
            GC.gc()
            mapped = Redstone.LOG_MAPPED[]
            d = diagnostic(failure(() -> init!(sim, set(u = (in = 0.0,)); log_max)))
            @test d isa ArgumentInvalid && d.call === :init! && d.reason === :reservation &&
                  d.argument === :log_max && d.value == log_max
            @test settles(() -> Redstone.LOG_MAPPED[] ≤ mapped)
        end
        @test sim.run === old_run && lifecycle(sim) === :stopped
        @test same_snapshots(logged_cells(sim), before)
        @test status_series(sim).boundary == before.boundary
    end

    @testset "each door leaves the last run's log mapped while held, and the collector unmaps it once dropped (§11.2, §12.6)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        step!(sim; frames = 3)
        cp = checkpoint(sim)
        doors = (() -> init!(sim, set(u = (in = 1.0,))), () -> overlay!(sim),
                 () -> restore!(sim, cp), () -> restore!(sim, cp.state),
                 () -> replay!(sim, trace(sim)),
                 () -> init!(sim, set(u = (in = 1.0,)); log_signals = false, log_status = false,
                             trace = false))
        for door in doors
            step!(sim; frames = 2)
            held, old_bytes = held_through_door(sim, door)
            @test held
            mapped = Redstone.LOG_MAPPED[]
            DROPPED[] = nothing
            GC.gc()
            @test settles(() -> Redstone.LOG_MAPPED[] ≤ mapped - old_bytes)
        end
        @test isempty(sim.run.log.pages) && sim.run.trace === nothing   # all off reserve nothing
        # an unbounded log maps its first page at boundary zero's write, as the
        # loop maps the next, and counts it
        @test mapped_rise(() -> init!(sim, set(u = (in = 1.0,)); log_max = Inf)) ==
              Redstone._reservation_bytes(sim.run.log) + trace_bytes(sim)
        @test length(sim.run.log.pages) == 1 && Redstone._reservation_bytes(sim.run.log) > 0
    end

    # The system may give a freed range to another mapping, which would then read
    # as mapped. The ranges are large and asked as soon as they are freed, so
    # none is given away whole by then.
    Sys.iswindows() || @testset "a collected log's storage is unmapped, as the system reports it (§9.8, §11.2)" begin
        ranges = mapped_ranges()
        @test length(ranges) == 6 && all(range -> maps_whole(range...), ranges)
        DROPPED[] = nothing
        GC.gc()
        @test settles(() -> !any(range -> maps_whole(range...), ranges))
    end

    @testset "a door collects after its install once the logs map a sixteenth of memory past the mark (§11.2, §9.8)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        step!(sim; frames = 2)
        # at the limit and below it, measured from the mark; with no collection run
        GC.enable(false)
        local below, at, mark
        try
            grown = Redstone.LOG_MAPPED[] - Redstone.LOG_KEPT[]
            below = Redstone._collect_dropped_logs(16(grown + 1))
            at = Redstone._collect_dropped_logs(16grown)
            mark = Redstone.LOG_KEPT[]
        finally
            GC.enable(true)
        end
        @test !below && at && mark == Redstone.LOG_MAPPED[]       # nothing freed: the mark is the count
        # the collection unmaps a dropped simulation's log
        dropped = dropped_log()
        mapped = Redstone.LOG_MAPPED[]
        @test Redstone._collect_dropped_logs(0)
        @test settles(() -> Redstone.LOG_MAPPED[] ≤ mapped - dropped)
        # a log freed outside a door lowers a mark above the count to it, and never
        # raises one below: `sim`'s own log keeps the count above zero
        for (mark, lowered) in ((2^40, () -> Redstone.LOG_KEPT[] == Redstone.LOG_MAPPED[]),
                                (0, () -> Redstone.LOG_KEPT[] == 0))
            freed = dropped_log()
            before = Redstone.LOG_MAPPED[]
            Redstone.LOG_KEPT[] = mark
            GC.gc()
            @test settles(() -> Redstone.LOG_MAPPED[] ≤ before - freed) && settles(lowered)
        end
        # each door collects past the limit, the log it replaced and a dropped one
        cp = checkpoint(sim)
        doors = (() -> init!(sim, set(u = (in = 1.0,))), () -> overlay!(sim),
                 () -> restore!(sim, cp), () -> restore!(sim, cp.state),
                 () -> replay!(sim, trace(sim)))
        for door in doors
            step!(sim; frames = 2)
            @test collected_at_door(sim, door)
            @test settles(() -> Redstone.LOG_KEPT[] == Redstone.LOG_MAPPED[])
        end
    end

    # At exit Julia runs every finalizer while the loop still writes. `Mmap`'s
    # own finalizer, which Windows keeps, would unmap the page under it.
    Sys.iswindows() || @testset "a process exits clean with a run on another thread, its log left mapped (§11.2)" begin
        script = """
            using Redstone
            import Redstone: Simulation, init!, set, run!, lifecycle, latest
            sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
            init!(sim, set(u = (disturbance = 0.0,)))
            Threads.@spawn run!(sim; t_end = Inf)
            while lifecycle(sim) !== :running || latest(sim).boundary < 10_000
                sleep(0.001)
            end
            exit(0)
            """
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        child = run(ignorestatus(`$julia --threads=2,1 --project=$(Base.active_project()) -e $script`))
        @test success(child)
    end

    @testset "a door that throws after its install leaves the reads on its unopened run's log, the old log replaced (§11.2, §12.6, D-527)" begin
        # Thrown in boundary zero, before its publication: both reads are empty.
        sim = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        init!(sim, set(u = (in = false,)))
        step!(sim; frames = 2)
        old_log = sim.run.log
        @test failure(() -> init!(sim, set(u = (in = true,)))) isa StepError
        @test lifecycle(sim) === :built && !isempty(old_log.pages) && sim.run.log !== old_log
        @test isempty(series(sim, reads(sig = get_input("", :in))).t) && isempty(status_series(sim).t)
        # Thrown after the model's door, before the trace header: boundary zero is read.
        rig = Rigged()
        point = set(u = (ref = 0.0,))
        sim = Simulation(Deployment(build(feedback_model()); Δt_frame = 1//50, algorithm = rig))
        init!(sim, point)
        step!(sim; frames = 2)
        old_log = sim.run.log
        rig.at_checkpoint[] = () -> error("cut before the header")
        failure(() -> init!(sim, point))
        rig.at_checkpoint[] = Returns(nothing)
        @test lifecycle(sim) === :built && sim.run.log !== old_log
        @test series(sim, reads(e = get_output("sum", :e))).boundary == [0] == status_series(sim).boundary
    end

    @testset "a door's recording checks compile once, whatever read set it logs (§11.2, D-407)" begin
        # The doors' keyword bodies are out of `specialization_counts`' reach; the
        # positional helpers they hand the read set to are pinned.
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        authored = set(u = (ref = 0.0,))
        init!(sim, authored; log_signals = reads(a = get_output("sum", :e)))
        helpers = (Redstone._check_recording, Redstone._reserve_log)
        counts = specialization_counts(helpers)
        init!(sim, authored; log_signals = reads(b = get_output("sum", :e)))      # a new label
        init!(sim, authored; log_signals = reads(c = get_output("plant", :y)))    # another cell
        @test specialization_counts(helpers) == counts
    end

    @testset "a log past half of memory is reported once into the loop's cell, under a finite bound alone (§11.2, §9.8)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); log_max = 4)
        reserved = Redstone._reservation_bytes(sim.run.log)
        Redstone._report_log_memory!(sim.data_plane, sim.run.log, 2reserved)          # at half: silent
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 0
        Redstone._report_log_memory!(sim.data_plane, sim.run.log, 2reserved - 1)      # past half
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 1
        d = only(d for d in writer_status(latest(sim), "loop").recent if d isa LogMemory)
        @test d.reserved == 6 * sim.run.log.slot_bytes + 2 * sizeof(Int) * 4 && d.total == 2reserved - 1
        init!(sim, set(u = (in = 0.0,)); log_max = Inf)
        Redstone._report_log_memory!(sim.data_plane, sim.run.log, 2)                  # no ceiling
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 0
    end

    @testset "a door drops the advisory of the log it replaces, and a report made while stopped still arrives (§11.2, §11.8)" begin
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        attach!(sim, Pad("d"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # the first door's advisory, as past half of a small machine
        Redstone._report_log_memory!(sim.data_plane, sim.run.log, 2)
        stage!(sim, "a" => 1.0)                    # the harness reports the claimed face
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = 4)
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 0
        @test only(writer_status(latest(sim), "harness").recent) isa ClaimedFaceEntry
    end

    # A Windows mapping commits its whole size at once, here half of memory.
    Sys.iswindows() || @testset "a door warns of a log past half the machine's memory, once, into the loop's cell (§11.2, §9.8)" begin
        sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 0     # the default, far below
        slot_bytes, total = sim.run.log.slot_bytes, Sys.total_memory()
        log_max = cld(total ÷ 2, slot_bytes)        # `log_max + 2` boundaries pass half
        init!(sim, set(u = (in = 0.0,)); log_max)
        step!(sim; frames = 2)
        @test writer_status(latest(sim), "loop").totals.log_memory == 1
        d = only(d for status in status_series(sim).status
                   for d in writer_status(status, "loop").recent if d isa LogMemory)
        @test d.reserved == (log_max + 2) * slot_bytes + 2 * sizeof(Int) * log_max && d.total == total
        init!(sim, set(u = (in = 0.0,)); log_max = Inf)          # no ceiling, no advisory
        step!(sim)
        @test writer_status(latest(sim), "loop").totals.log_memory == 0
    end

    @testset "a selection and the whole log allocate nothing in the loop under a finite bound (§9.8, §11.2)" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        authored = set(u = (ref = 0.0,))
        configs = ((;), (log_signals = reads(e = get_output("sum", :e)),),
                   (log_signals = false, log_status = false))
        for config in configs                                # compilation out of the number
            init!(sim, authored; log_max = 64, config...)
            run!(sim; t_end = 10.0)
        end
        bytes = map(configs) do config
            init!(sim, authored; log_max = 64, config...)
            allocated_bytes(run!, sim; t_end = 10.0)
        end
        @test bytes[1] == bytes[2] == bytes[3]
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
            @test d.reason === :reserved_label && d.label === label && d.observed === ReadSelector
        end
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} series(sim, at("c", reads(frame = get_output("", :q)))))
        @test d.reason === :reserved_label && d.label === :frame
    end

    @testset "a series called at a time returns the row that held then, past an event at a doubled instant (§11.2)" begin
        held = Series([0.0, 0.1, 0.25, 0.25, 0.3], [0, 1, 2, 2, 3], collect(0:4),
                      (h = [1.0, 2.0, 3.0, 4.0, 5.0], armed = [false, false, false, true, true]))
        @test held(0.0) === (h = 1.0, armed = false) && held(0.3) === (h = 5.0, armed = true)
        @test held(0.2) === (h = 2.0, armed = false)          # between two boundaries, the earlier one's
        @test held(0.25) === (h = 4.0, armed = true)          # the later of the two
        @test held(1//10) === (h = 2.0, armed = false)        # `Float64(0.1)` lies above `1//10`
        for t in (-0.1, 0.31, Inf, NaN)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} held(t))
            @test (d.call, d.reason, d.argument, d.related) === (:Series, :range, :t, (0.0, 0.3))
        end
        sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
        read_set = reads(power = get_output("c", :power))
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} series(sim, read_set)(0.0))
        @test d.related === nothing
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        @test series(sim, read_set)(3//10) === (power = series(sim, read_set).power[4],)
    end

    @testset "two series are equal where their stamps and columns are, and hash alike (§11.2)" begin
        flown(input) = (sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10);
                        init!(sim, set(u = (in = input,))); run!(sim; t_end = 0.5);
                        series(sim, reads(power = get_output("c", :power))))
        a, b = flown(1.0), flown(1.0)
        @test a == b && isequal(a, b) && hash(a) == hash(b) && a !== b
        @test a != flown(2.0)
        @test a != Series(a.t, a.frame, a.boundary, (other = a.power,))
        @test a != Series(a.t .+ 1, a.frame, a.boundary, a.columns)
        @test Set([a, b]) == Set([a])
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
