# A value whose `show` prints nothing (§13.2).
struct QuietValue end
Base.show(::IO, ::QuietValue) = nothing

# A value whose `string` is itself, no `String`, as a fixed-width string type's (§13.2).
struct SelfSpelled end
Base.string(value::SelfSpelled) = value

# --- the diagnostic channel and the framework status (§11.8; increments 13–14) --
# report! from the author's loop body, the per-writer single-writer cells with
# their ring-plus-counts bound, the fold beside the staging drain at a step's start,
# the published status — delta plus totals, heartbeat and task_state — and the
# run's-end sweep. The devices below live at top level for `code_rules.md`'s
# local-scope reason.

# A datum-stream parser: the §11.6 tolerance idiom verbatim — catch its own
# parser error, stage nothing for that datum, report, continue with the next.
mutable struct Parser <: AbstractDevice
    datums::Vector{Any}
    fired::Bool
end
Parser(datums...) = Parser(collect(Any, datums), false)
function loop(dev::Parser, handle)
    dev.fired && return nothing
    dev.fired = true
    for datum in dev.datums
        try
            datum isa Number || throw(ArgumentError("unparseable: $(repr(datum))"))
            stage!(handle, "a" => datum)
        catch err
            err isa ArgumentError || rethrow()     # a bug → wrapper → DeviceCrash
            report!(handle, MalformedDatum(err))   # garbage → visible, bounded, alive
        end
    end
    stop!(handle)
    nothing
end

# A late reporter: its one report races the run's last step's start, so its
# account may land in the terminal status or in the run's-end sweep.
mutable struct LateReporter <: AbstractDevice
    fired::Bool
end
LateReporter() = LateReporter(false)
function loop(dev::LateReporter, handle)
    dev.fired && return nothing
    dev.fired = true
    report!(handle, MalformedDatum("late"))
    stop!(handle)
    nothing
end

# A flood at the stop: it waits out the run, then reports past the ring's bound.
# The wait returns only once the loop has published its last snapshot, so every
# report lands past the final account, in the run's-end sweep.
struct FloodAtStop <: AbstractDevice end
function loop(::FloodAtStop, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    for k in 1:DIAG_RING+3
        report!(handle, MalformedDatum("late $k"))
    end
    nothing
end

# A snapshot consumer that stays in its loop: the liveness testset's device.
mutable struct Ticker <: AbstractDevice
    n::Int
end
Ticker() = Ticker(0)
function loop(dev::Ticker, handle)
    while running(handle)
        wait_next_snapshot(handle)
        (dev.n += 1) ≥ 3 && return stop!(handle)
    end
    nothing
end

function diagnostics_channel()
    @testset "a bad datum is tolerated: catch, stage nothing, report, continue (§11.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Parser(0.7, "garbage", 0.9)
        handle = attach!(sim, dev, Enumerated("a"))
        # The device task sets the run's length, and a thinned log would drop the
        # one snapshot that carries the delta (§11.8), so the log is unbounded.
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = Inf)
        logs, _ = Test.collect_test_logs() do
            run_to_device_stop!(sim)                         # ends by the device's stop
        end
        msgs = [string(l.message) for l in logs]
        # The link survived its truncated datagram: no crash, and the report is
        # accounted device-attributed exactly once — in the terminal status when a
        # step's start folded it, in the run's-end sweep when none remained (§11.8).
        @test !any(occursin("DeviceCrash", rendered) for rendered in msgs)
        @test accounted(sim, logs, "device 1 (Parser)", :malformed, "MalformedDatum")
        # The author's cause survives wherever the record landed: in some logged
        # status's recent, or in the sweep's presentation.
        survived = any(d isa MalformedDatum && occursin("unparseable", string(d.cause))
                       for status in status_series(sim).status
                       for d in writer_status(status, "device 1 (Parser)").recent)
        @test survived ⊻ any(occursin("unparseable", rendered) for rendered in msgs)
        # The stream's good datums survived — newest wins within the staged batch —
        # applied by a drain the stop did not beat, or still pending in the cell:
        # exactly one of the two, timing's choice.
        p = staged_batch(handle.writer)
        @test (p === nothing ? signal(sim, "", :a) : p.staged[1]) === 0.9
    end

    @testset "the ring's bound is the rate limit: 16 retained, excess to the counts (§11.8)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        for k in 1:20                                # one take's flood, pending in the cell
            report!(handle, MalformedDatum("datum $k"))
        end
        run!(sim; t_end = 0.1)                               # the first step's start folds the cell
        writer = writer_status(latest(sim), "device 1 (Pad)")
        # The earliest since the last take retained: the first occurrences carry the diagnostic
        # content, the excess becomes exactly a per-kind count beside them.
        @test [d.cause for d in writer.recent] == ["datum $k" for k in 1:DIAG_RING]
        @test writer.suppressed.malformed == 4
        # Nothing is lost by not looking: the totals carry the full account.
        @test writer.totals.malformed == 20
    end

    @testset "a quiet publication allocates nothing, its status included (§11.8, D-241, D-540)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_signals = false, log_status = false)
        publish!(sim)                        # warm
        # The status is written into the pooled snapshot's own vector, one
        # record per writer, whatever the roster holds.
        @test allocated_bytes(publish!, sim) == 0
        @test length(latest(sim).status.writers) == 3
    end

    @testset "the status: the delta rides one snapshot, totals ride every one (§11.8, §11.2)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # Boundary zero's status: the writers in the drain's order — devices in
        # attachment order, the harness writer, the loop — every account zero,
        # and no run task to be alive: device tasks are run-scoped observables.
        status = latest(sim).status
        @test [w.who for w in status.writers] == ["device 1 (Pad)", "harness", "loop"]
        @test all(w.totals == NO_COUNTS && isempty(w.recent) for w in status.writers)
        @test writer_status(latest(sim), "device 1 (Pad)").task_state === :none
        # The harness's and the loop's records have no task and no heartbeat to
        # judge: never stale, `nothing` for both fields.
        @test writer_status(latest(sim), "loop").heartbeat === nothing
        @test !stale(writer_status(latest(sim), "harness"))
        report!(handle, MalformedDatum("one"))       # pending before the run: folded at step 1's start
        run!(sim; t_end = 0.5)
        statuses = status_series(sim).status         # boundary zero, then the five steps' ends
        writer(status) = writer_status(status, "device 1 (Pad)")
        # Exactly one snapshot carries the occurrence in `recent` — the first
        # published after the fold — while `totals` is monotone from there on:
        # a 60 Hz reader sees it once, an occasional sampler still reads the
        # complete account, and log decimation loses *which* boundary, never
        # *how many* (§11.8).
        @test [length(writer(status).recent) for status in statuses] ==
              [0, 1, 0, 0, 0, 0]
        @test [writer(status).totals.malformed for status in statuses] ==
              [0, 1, 1, 1, 1, 1]
        @test only(writer(statuses[2]).recent).cause == "one"
    end

    @testset "liveness: heartbeat and task_state ride the device's record (§11.8, §12.2, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Ticker()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        before = time()
        run_to_device_stop!(sim)                             # ends by the device's stop, ≥ 3 boundaries in
        @test dev.n ≥ 3
        writer = writer_status(latest(sim), "device 1 (Ticker)")
        # The device consumed boundaries through the handle primitives, each pass
        # storing the heartbeat: the terminal record carries one stored during
        # this run, with a live (or by now returned) task — never `:none`, never
        # the stale silence of a device that was never there (§12.2: a starved or
        # dead device shows as a stale heartbeat with a name on it). Read against
        # the run's start, not the wall clock now, which the tail and a stall on
        # the machine move on.
        @test writer.heartbeat ≥ before
        @test writer.task_state in (:running, :done)
    end

    @testset "the run's-end sweep: past the last step's start, loud rather than lost (§11.8, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = LateReporter()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run_to_device_stop!(sim)
        end
        # The report races the last step's start: folded into the terminal status, or
        # — no drain remaining — presented by the sweep, the tail's renderer of
        # last resort. Exactly one account either way (§11.8, D-201).
        @test accounted(sim, logs, "device 1 (LateReporter)", :malformed, "MalformedDatum")
        # A fresh trajectory opens a fresh account (§11.8): init! resets the
        # totals, and the two steps — deviceless, the reporter never respawns —
        # publish a zeroed record for it.
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        step!(sim; steps = 2)
        @test writer_status(latest(sim), "device 1 (LateReporter)").totals.malformed == 0
    end

    @testset "totals count since the run began: `run!` after `step!` keeps the account (§11.8)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        report!(handle, MalformedDatum("early"))
        step!(sim; steps = 2)                       # the first step's start folds the cell
        @test writer_status(latest(sim), "device 1 (Pad)").totals.malformed == 1
        run!(sim; t_end = 0.5)                       # the same run goes on
        @test writer_status(latest(sim), "device 1 (Pad)").totals.malformed == 1
        # Monotone across the run's log (§11.8).
        @test issorted([writer_status(status, "device 1 (Pad)").totals.malformed for status in status_series(sim).status])
    end

    @testset "the run's-end sweep presents what the ring refused as a count (§11.8, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, FloodAtStop(), NoClaim())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 0.3)
        end
        writer = "device 1 (FloodAtStop)"
        messages = [string(l.message) for l in logs]
        # The ring keeps the earliest DIAG_RING occurrences, each presented in
        # full, and the three it refused are presented as one count.
        @test count(m -> startswith(m, "MalformedDatum from $writer, past the final"),
                    messages) == DIAG_RING
        @test count(m -> startswith(m, "3 more suppressed occurrence(s) from $writer"),
                    messages) == 1
        # The record holds what the backend presented (D-203).
        residue = only(r for r in termination(sim).residue if r.who == writer)
        @test length(residue.recent) == DIAG_RING
        @test residue.suppressed.malformed == 3 && sum(residue.suppressed) == 3
    end

    @testset "the cell is kind-generic: mixed rings, per-kind suppression (§11.8, §13.2)" begin
        # The closed set rides one union; the counter record is fixed-shape isbits,
        # a type rather than a lookup (§11.8).
        @test isbitstype(KindCounts)
        counts = _bump(_bump(_bump(NO_COUNTS, MalformedDatum), DeviceCrash), MalformedDatum)
        @test counts.malformed == 2 && counts.crash == 1 && sum(counts) == 3
        # each kind bumps the count under its own name, and no other
        @test all(_bump(NO_COUNTS, kind) == merge(NO_COUNTS, NamedTuple{(name,)}((1,)))
                  for (name, kind) in pairs(KINDS))
        crashed(counts) = _bump(counts, DeviceCrash)       # a type as an argument would box
        crashed(counts)
        @test allocated_bytes(crashed, counts) == 0

        # A raw cell takes any kind of the set; the ring preserves arrival order
        # across kinds, the earliest since the last take retained.
        cell = DiagCell(EMPTY_DIAG)
        report_cell!(cell, MalformedDatum("m1"))
        report_cell!(cell, OutOfClaimEntry(:flaps, 1.0, [:a, :b], nothing))
        report_cell!(cell, ClaimedFaceEntry(:a, "device 1 (Pad)", 2.0))
        report_cell!(cell, EntryTypeMismatch(:b, "high", Float64))
        report_cell!(cell, ChatteringBudget("c", :pop, 0.1, 8, 8))
        report_cell!(cell, FiringBudget("e", :up, 0.0, 4, 4))
        report_cell!(cell, DeviceCrash(ErrorException("boom"), false))
        report_cell!(cell, DeviceJoinTimeout("device 9 (Ghost)", 5.0, 1.0, 10))
        batch = _take!(cell)
        @test length(batch.ring) == 8
        @test batch.ring[1] isa MalformedDatum && batch.ring[8] isa DeviceJoinTimeout
        @test batch.suppressed == NO_COUNTS

        # Past the bound, suppression counts by kind: the record answers "how many
        # of what", not one blurred integer.
        for k in 1:DIAG_RING
            report_cell!(cell, MalformedDatum("datum $k"))
        end
        report_cell!(cell, MalformedDatum("late m"))
        report_cell!(cell, DeviceCrash(ErrorException("late c"), true))
        report_cell!(cell, DeviceCrash(ErrorException("later c"), true))
        # A full ring still takes the first of a kind it lacks, and that one alone (D-568).
        report_cell!(cell, OutOfClaimEntry(:flaps, 1.0, [:a, :b], nothing))
        batch = _take!(cell)
        @test length(batch.ring) == DIAG_RING + 2
        @test all(d isa MalformedDatum for d in batch.ring[1:DIAG_RING])
        @test batch.ring[DIAG_RING+1].cause == ErrorException("late c")
        @test batch.ring[DIAG_RING+2] isa OutOfClaimEntry
        @test batch.suppressed.malformed == 1 && batch.suppressed.crash == 1
        @test sum(batch.suppressed) == 2
        # The take re-arms the sentinel: the next report allocates afresh on the
        # writer's side, and the drained batch is frozen.
        @test _take!(cell) === EMPTY_DIAG
    end

    @testset "the heartbeat rides in the cell, stored by the handle primitives (§11.8, §12.2)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"))
        # A never-heartbeated cell reads its initial 0.0 — stale against any wall
        # clock, which is what marks a failed init!'s device with no machinery
        # (§12.4): dead is "no recent timestamp", recorded nowhere else.
        @test _heartbeat(handle.writer.diag) == 0.0
        before = time()
        running(handle)                       # any loop-pass primitive beats —
        heartbeat = _heartbeat(handle.writer.diag)   # (false here: no run has started)
        @test heartbeat ≥ before
        stage!(handle, "a" => 1.0)             # and so does each of the others
        @test _heartbeat(handle.writer.diag) ≥ heartbeat
    end
end

# --- the kind set and its carrier (§13.1, §13.2, Appendix C; increment 22) ------
# One plausible occurrence per kind, so the constructors, `severity`, `path` and
# `message` are exercised for every one of them, and the severity column of
# Appendix C is checked against the listed warning set rather than trusted.

using InteractiveUtils: subtypes    # the coverage check below

# The diagnostics a call throws, under either policy, and the text of the one
# it throws alone.
function refusals(f)
    diags = failure(f).carried
    diags isa Diagnostic ? Diagnostic[diags] : diags
end
refusal(f) = message(only(refusals(f)))

# A simulation of two root inputs `a` and `b`, with a run open.
function opened(; kw...)
    sim = Simulation(two_root_inputs(); h_max = 1//10)
    init!(sim, set(u = (a = 0.0, b = 0.0)); kw...)
    sim
end

# One call per refusal of `ArgumentInvalid`, each at its door.
function argument_refusals()
    root = build(two_root_inputs())
    deployment = Deployment(root; h_max = 1//10)
    initial = set(u = (a = 0.0, b = 0.0))
    sim = opened()
    consistent = Model(deployment)
    init!(consistent, initial)
    recorded = opened()
    run!(recorded; t_end = 0.3)
    fresh() = Simulation(deployment)
    pendulum = Model(fed(Pendulum(), :u); h_max = 1//10)
    dual = Model(fed(Pendulum(), :u), D8; h_max = 1//10)
    none = reads()
    [() -> Simulation(deployment; join_timeout = 0), () -> Simulation(consistent),
     () -> Simulation(sim.model), () -> init!(sim.model, initial), () -> step!(sim.model),
     () -> apply!(sim.model, resolve_condition(initial, root)),
     () -> restore!(sim.model, checkpoint(consistent)),
     () -> Model(deployment, Float32), () -> Model(deployment; chunk_size = 0),
     () -> init!(consistent, initial; t0 = NaN),
     () -> trim!(pendulum, u_problem(); baseline = pend_base(), t0 = NaN),
     () -> init!(fresh(), initial; trace = 1), () -> init!(fresh(), initial; log_signals = 1),
     () -> init!(fresh(), initial; log_status = 1), () -> init!(fresh(), initial; log_every = 0),
     () -> init!(fresh(), initial; log_max = 1.5), () -> init!(fresh(), initial; log_max = 2^54),
     () -> run!(opened(); pace = 0), () -> run!(opened(); margin = -1),
     () -> run!(opened(); lead = -1),
     () -> run!(opened(); t_end = -1.0), () -> run!(opened(); ignore_stop_requests = :foo),
     () -> Absolute(0.02), () -> Absolute(1//50, 0.5), () -> Absolute(big(1)//big(2)^70),
     () -> Relative(big(2)^70), () -> Relative(0.5), () -> BS3(; abstol = Inf), () -> DP5(; abstol = Inf),
     () -> Rodas5P(; abstol = Inf),
     () -> step!(opened(); steps = 1, t_plus = 0.1), () -> step!(opened(); steps = 0),
     () -> step!(opened(); t_plus = -1.0), () -> step!(opened(); t_until = -1.0),
     () -> init!(fresh(), initial; land_at = NaN), () -> init!(fresh(), initial; land_at = "x"),
     () -> restore!(fresh(), checkpoint(opened()); land_at = [0.1, Inf]),
     () -> step!(consistent; land_at = NaN),
     () -> live!(opened()),
     () -> trim!(dual, u_problem()), () -> trim!(pendulum, (guess = (u = 0.0,),)),
     () -> linearize(dual, lin_taps()), () -> linearize(pendulum, (x = (;),)),
     () -> linearize(consistent, lin_taps(); t0 = 1.0),
     () -> trace(opened(; trace = false)), () -> series(opened(; log_signals = false), none),
     () -> status_series(opened(; log_status = false)),
     () -> series(recorded, none)(2.0), () -> series(fresh(), none)(2.0),
     () -> TableBinding(a = 1), () -> TableBinding(a = (; deadzone = 0.1)),
     () -> TableBinding(a = (; face = 1)), () -> TableBinding(a = (face = "a", gain = 1)),
     () -> TableBinding(a = (face = "a", deadzone = 1.5)),
     () -> TableBinding(a = (face = "a", expo = 2.0)),
     () -> stage!(opened(), "flaps" => 1.0), () -> stage!(opened(), "a" => "high")]
end

# A deployment of a continuous model, or of `root`.
deployed(root = two_root_inputs(); h_max = 1//10, kw...) = Deployment(root; h_max, kw...)
# Three siblings, two of them anchored on a grid of two periods and one offset
# that share no factor of 7 (§9.2, D-187).
anchored() = Group((; a = TickCounter(), b = TickCounter(), c = TickCounter());
                   sample_times = (; a = Absolute(1//50), b = Absolute(1//30, 1//700)))

# Two periods of more than half the base ticks that an `Int` counts, the base tick
# the 1 s they admit, so a run has no room for its first span (§10.5).
half_int() = Group((; a = TickCounter(), b = TickCounter());
                   sample_times = (; a = Absolute(2^62 + 1), b = Absolute(2^62 + 2)))

# One call per refusal of `DeploymentInvalid`.
deployment_refusals() =
    [() -> deployed(; firing_budget = 0), () -> deployed(; attempt_budget = 0),
     () -> deployed(; localization_reltol = 0), () -> deployed(; localization_abstol = 0),
     () -> deployed(; localization_reltol = 1e-6, localization_abstol = 1e-6),
     () -> deployed(; localization_budget = 0),
     () -> deployed(; algorithm = Int), () -> deployed(; h_max = 0.01),
     () -> deployed(; Δt_base = "x"), () -> Deployment(two_root_inputs()),
     () -> deployed(; h_max = -1//100), () -> deployed(; Δt_base = 0), () -> deployed(; h_min = 0),
     () -> deployed(; h_min = 1//10),
     () -> deployed(; h_max_start = 1), () -> deployed(; h_min = 1//1000, h_max_start = 1//2000),
     () -> deployed(TickCounter(); Δt_base = 4, h_max = 1//2^62),
     () -> deployed(half_int(); Δt_base = 1), () -> deployed(half_int()),
     () -> deployed(anchored()), () -> deployed(anchored(); Δt_base = 1//100)]

# A handle whose device left the roster.
function detached()
    sim, dev = opened(), Pad("p")
    stop!(sim); step!(sim)
    handle = attach!(sim, dev, Enumerated("a"))
    detach!(sim, dev)
    handle
end

# One call per refusal of a binding's and of a device's contract.
rostered(b, dev = Pad("p")) = attach!(Simulation(two_root_inputs(); h_max = 1//10), dev, b)
contract_refusals() =
    [[() -> rostered(b) for b in (NoSides(), NoEnum(), GreedyPlus(), Sourceless(), Drifted(),
                                  Unwritten(), ReadsUndeclared(), BadReadsShape(), BadReadsEntry())];
     () -> rostered(Enumerated(), Loopless());
     () -> gather(rostered(Enumerated("a")), latest(opened()));
     () -> stage!(detached(), "a" => 1.0)]

# One call per refusal of a value that is no condition node or no read set.
misuse_refusals() =
    [() -> combine(set(), (q = 1.0,)), () -> combine((q = 1.0,), 2), () -> set(u = nothing),
     () -> set(m = nothing), () -> at("", set()), () -> at("", reads()),
     () -> reads(q = 2.0), () -> reads(q = 2.0, r = get_output("", :a)),
     () -> series(opened(), (q = 1.0,)), () -> series(opened(), lin_taps()),
     () -> taps(x = 2.0), () -> series(opened(), reads(t = get_input("", :a)))]

function diagnostics_kind_set()
    @testset "diagnostic kinds (§13.2, Appendix C, D-214, D-215)" begin
        occurrences = Diagnostic[
            # the structure step
            UnknownPort(entry = "local_wires at `a`, entry `x => y`", endpoint = :destination,
                        path = "a/b", spelling = "b/throtle", port = :throtle,
                        candidates = [:throttle, :mixture]),
            UnknownPort(entry = "input_wires at `a`, entry `:u => ()`", endpoint = :connection,
                        path = "a", port = :u),
            UnconnectedInput(path = "a/b", face = :u, declared = Float64),
            UnconnectedInput(path = "a/b", face = :u, declared = Float64, handed = [("a", :v)]),
            TwoProducers(path = "a/b", port = :u, incumbent = "a sibling wire",
                         entry = "an interface connection",
                         incumbent_producer = "`a/c/y`", producer = "root input `u`"),
            WireTypeMismatch(path = "a/b", face = :u, declared = Float64, producer_path = "a/c",
                             producer_port = :y, observed = Bool),
            WalkingFaceAtFrozenEntry(path = "a/b", face = :u, producer_path = "a/c",
                                     producer_port = :y, leaf = "p[1]", declared = Float64,
                                     observed = Marker),
            AbstractAtRoot(face = :in, paths = ["a"], declared = Any[AbstractComponent]),
            RootInputTypeConflict(face = :in, paths = ["a", "b"], declared = Any[Float64, Bool]),
            PathResolution(path = "a", entry = "`resolve` on `Group`", spelling = "a/b/c",
                           reason = :not_a_terminal),
            PathResolution(path = "a", entry = "`resolve` on `Group`", spelling = "z/y",
                           reason = :unknown_child, segment = "z", candidates = ["b", "c"]),
            PathResolution(path = "a", entry = "`resolve` on `Group`", spelling = "a/b/c",
                           reason = :reaches_past, level = "a/b", segment = "b", tail = 1),
            PathResolution(path = "a", entry = "`resolve` on `Group`", spelling = "",
                           reason = :empty_path, from_body = true),
            StoreWithoutUpdate(path = "a/b", store = :x_init),
            EventHalfMissing(path = "a/b", event = :snap, reason = :guard, found = "Latch"),
            EventHalfMissing(path = "a/b", event = :snap, reason = :not_an_event, found = "Int64"),
            EventHalfMissing(path = "a/b", reason = :not_a_namedtuple, found = "Nothing"),
            DeclarationShadowed(path = "a/b", parent_module = "Main.MyModel",
                                names = [:x_init, :y_types]),
            ClassUnreadable(path = "a", type = "Inert", found = Symbol[],
                            assembly_family = [:local_wires],
                            leaf_family = [:x_init, :y_types], holds_components = true),
            ClassUnreadable(path = "a", type = "Inert", found = [:sample_times],
                            assembly_family = [:local_wires],
                            leaf_family = [:x_init, :y_types]),
            ClassMixed(path = "a", declarations = [:x_init, :y_types]),
            ContainerMixed(path = "a", field = :kids, keys = Any[1, :b],
                           types = ["Int64", "Float64"]),
            ContainerNested(path = "a", field = :kids, keys = Any[1, :b],
                            types = ["Tuple{Gain, Gain}", "NamedTuple{(:c,), Tuple{Gain}}"]),
            DeclarationOnWrongTier(path = "a/b", declaration = :x_init, reason = :tier_form,
                                   found = :continuous, announced = :discrete),
            DeclarationOnWrongTier(path = "a/b", declaration = :x_projection, reason = :no_manifold),
            DeclarationOnWrongTier(path = "a/b", declaration = :y_types, reason = :pinned_entry,
                                   entry = :a, announced = :discrete),
            IllegalName(path = "a", site = :face, name = "u/v", declaration = :input_wires),
            IllegalName(path = "a", site = :child, name = "a b", declaration = :children),
            IllegalName(path = "a", site = :child, name = "a b", declaration = Symbol("a b")),
            IllegalName(path = "a", site = :contract, name = "", declaration = :u_types),
            IllegalName(path = "a", site = :store, name = "q r", declaration = :s_init),
            IllegalName(path = "a", site = :field, name = "x.y", declaration = :y_types, entry = :p,
                        position = "inner.x.y", declared = Float64),
            IllegalName(path = "", site = :field, name = "x.y", declaration = :root_input, entry = :w,
                        position = "x.y", declared = Float64),
            IllegalName(path = "a", site = :field, name = "x.y", declaration = :s_init, entry = :k,
                        position = "x.y", declared = Float64),
            TransparentContainerUnknown(path = "a", field = :units, component = "Duo",
                                        candidates = Symbol[], reason = :tuple),
            FaceNameCollision(path = "a", faces = ["u"], site = :assembly),
            FaceNameCollision(path = "", faces = ["u"], site = :root),
            IllegalWireEntry(path = "a", declaration = :local_wires, reason = :bare_pair,
                             spelling = repr("b/y" => "c/u")),
            IllegalWireEntry(path = "a", declaration = :input_wires, reason = :not_a_pair,
                             spelling = repr("b/u")),
            IllegalWireEntry(path = "a", declaration = :input_wires, reason = :malformed,
                             spelling = repr("u" => :b)),
            IllegalWireEntry(path = "", declaration = :output_wires, reason = :not_a_collection,
                             spelling = "nothing"),
            FaceDirectionConflict(entry = "local_wires at `a`", path = "a/b",
                                  spelling = "b/u", found = :input, wanted = :producer),
            UnknownFaceSelection(who = "input_passthrough", path = "a/b",
                                 reason = :multiple_selectors, names = ["except", "only"]),
            UnknownFaceSelection(who = "input_passthrough", path = "a/b",
                                 reason = :unknown_names, names = ["q"], candidates = ["u", "v"]),
            EmptyFaceSelection(who = "input_passthrough", path = "a/b", selector = :except,
                               names = ["u", "v"], candidates = ["u", "v"]),
            EmptyFaceSelection(who = "output_passthrough", path = "a/b", selector = :select),
            RatesViolation(path = "a", reason = :declaration_shape),
            RatesViolation(path = "a", reason = :value_vocabulary, key = :b, value = 3),
            RatesViolation(path = "a", reason = :multiplier, key = :b, value = 0),
            RatesViolation(path = "a", reason = :phase, key = :b, value = 5),
            RatesViolation(path = "a", reason = :range, key = :b, value = Relative(2^32 + 1)),
            RatesViolation(path = "a", reason = :range, key = :b, value = Absolute(2^40)),
            RatesViolation(path = "a", reason = :period, key = :b, value = 0//1),
            RatesViolation(path = "a", reason = :offset, key = :b, value = 3//1),
            RatesViolation(path = "a", reason = :unknown_child, key = :z, candidates = ["b"]),
            RatesViolation(path = "a", reason = :continuous_child, key = :b),
            MissingProbeValue(face = :in, declared = @NamedTuple{p::Pair{Float64,Float64}}, reason = :no_method,
                              inner = Pair{Float64,Float64}),
            MissingProbeValue(face = :in, declared = Pair{Float64,Float64}, reason = :no_method,
                              inner = Pair{Float64,Float64}),
            MissingProbeValue(face = :in, declared = Tuple{Float64,Some{Float64}}, reason = :wrong_type,
                              inner = Some{Float64}, observed = Float64),
            MissingProbeValue(face = :in, declared = Rational{Int}, reason = :wrong_type,
                              inner = Rational{Int}, observed = Float64),
            ChildNameCollision(path = "a", name = "b", reason = :sample_times_sugar,
                               declarations = ["container field `kids`, element `b`"], field = :kids),
            ChildNameCollision(path = "a", name = "b", reason = :sibling_field,
                               declarations = ["container field `kids`, element `b`"], field = :kids),
            ChildNameCollision(path = "a", name = "b", reason = :two_children,
                               declarations = ["field `b`", "container field `kids`, element `b`"]),
            TransparentContainerUnknown(path = "a", field = :kids, component = "Group",
                                        candidates = [:units]),
            TransparentContainerUnknown(path = "a", field = :kids, component = "Group",
                                        candidates = Symbol[]),
            TierUnreadable(path = "a/b", type = "Inert", declarations = [:m_init]),
            StatelessWithoutOutputs(path = "a/b", type = "Inert", declarations = [:x_init]),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = Nothing),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = Vector{Float64},
                            reason = :mutable, position = ""),
            IllegalPortType(path = "a/b", site = :port, name = :y,
                            declared = @NamedTuple{p::@NamedTuple{z::Vector{Float64}}},
                            reason = :mutable, position = "p.z"),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = Tuple{Float64,Char},
                            reason = :primitive, position = "[2]"),
            IllegalPortType(path = "a/b", site = :face, name = :f, declared = typeof(sin),
                            reason = :function, position = ""),
            IllegalPortType(path = "a/b", site = :face, name = :f, declared = Function,
                            reason = :function, position = ""),
            IllegalPortType(path = "a/b", site = :face, name = :phase, declared = Symbol,
                            reason = :symbol, position = ""),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = BigFloat,
                            reason = :big_real, position = ""),
            IllegalPortType(path = "a/b", site = :port, name = :y,
                            declared = @NamedTuple{v::Union{Nothing,Float64}},
                            reason = :not_concrete, position = "v"),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = Chain,
                            reason = :recursive, position = "next"),
            IllegalPortType(path = "a/b", site = :face, name = :v, declared = SVector{2,Pinned{Float64}},
                            reason = :nested_marker),
            IllegalPortType(path = "a/b", site = :port, name = :status,
                            declared = @NamedTuple{flag::StopFlag, x::Float64}, reason = :stop_flag_nested),
            IllegalPortType(path = "", site = :root_input, name = :stop, declared = StopFlag,
                            reason = :stop_flag_at_root),
            IllegalPortType(path = "a/b", site = :port, name = :y, declared = (Float64, Int),
                            reason = :not_a_type),
            IllegalPortType(path = "a/b", site = :face, name = :q, declared = Diagonal{Float64,Vector{Float64}},
                            reason = :scalar_bound),
            EmptyStore(path = "a/b", store = :x_init),
            EmptyStore(path = "a/b", store = :m_init),
            IllegalStoreField(path = "a/b", store = :s_init, name = :label, declared = String,
                              reason = :mutable, position = ""),
            IllegalStoreField(path = "a/b", store = :m_init, name = :m, declared = Char,
                              reason = :primitive, position = ""),
            IllegalStoreField(path = "a/b", store = :m_init, name = :tag,
                              declared = @NamedTuple{c::Char}, reason = :primitive, position = "c"),
            IllegalStateLeaf(path = "a/b", name = :x, declared = Int, reason = :mode_value),
            IllegalStateLeaf(path = "a/b", name = :gear_count, declared = Int, reason = :mode_value),
            IllegalStateLeaf(path = "a/b", name = :q, declared = Float32, reason = :eltype),
            IllegalStateLeaf(path = "a/b", name = :pose, declared = NamedTuple, reason = :nested),
            IllegalStateLeaf(path = "a/b", name = :q, declared = Symbol, reason = :wrapper),
            # the nominal evaluation and activation
            AlgebraicCycle(members = ["a/b", "a/c"],
                           wires = [("a/b", :y) => ("a/c", :u), ("a/c", :y) => ("a/b", :u)]),
            ProducedByTwoStages(path = "a/b", ports = [:y, :z]),
            DeclaredNotProduced(path = "a/b", ports = [:y], products = [:z],
                                state_fields = [:q]),
            UndeclaredReturnField(path = "a/b", stage = "y_state", name = :q, candidates = [:y]),
            DeadStage(path = "a/b", stage = "y_state"),
            ConformanceFailure(path = "a/b", what = "y_state", reason = :return_type, shape = :ports,
                               observed = Int),
            ConformanceFailure(path = "a/b", what = "x_projection", reason = :field_set, shape = :state,
                               observed_fields = [:p], declared_fields = [:q]),
            ConformanceFailure(path = "a/b", what = "x_deriv", reason = :field_type, shape = :x_init,
                               field = :q, observed = Float64, declared = Bool),
            ConformanceFailure(path = "a/b", what = "y_state", reason = :field_type, shape = :ports,
                               field = :y, observed = Int, declared = Float64,
                               activation = Float64),
            ConformanceFailure(path = "a/b", what = "y_state", reason = :field_type,
                               shape = :ports, field = :q, observed = D8,
                               declared = Float64, activation = D8),
            ConformanceFailure(path = "a/b", what = "s_update", reason = :field_set, shape = :s_init,
                               observed_fields = [:p], declared_fields = [:q]),
            ConformanceFailure(path = "a/b", what = "handler", event = :e, reason = :field_set,
                               shape = :mode, field = :k, declared_fields = [:m]),
            ConformanceFailure(path = "a/b", what = "handler `x`", event = :e,
                               reason = :field_set, shape = :state,
                               observed_fields = [:p], declared_fields = [:q]),
            ConformanceFailure(path = "a/b", what = "x_deriv", reason = :field_type, shape = :x_init,
                               field = :x, observed = Int, declared = Float64,
                               activation = Float64),
            ConformanceFailure(path = "a/b", what = "s_update", reason = :field_type, shape = :s_init,
                               field = :s, observed = Float64, declared = Int),
            ConformanceFailure(path = "a/b", what = "handler", event = :e, reason = :field_type,
                               shape = :mode, field = :m, observed = Int, declared = Bool),
            GuardForm(path = "a/b", event = :snap, localized = true, observed = Int),
            GuardForm(path = "a/b", event = :snap, localized = false, observed = Float64),
            BundleFieldError(path = "a/b", family = "y_state", tier = :continuous,
                             field = :m, legal = [:x, :t], reason = :undeclared),
            HandlerReturnKey(path = "a/b", event = :snap, key = :s, stores = [:x, :m]),
            UserCodeFraming(path = "a/b", fn = "y_state", bundle = [:x, :t],
                            inputs = "", cause = ErrorException("boom")),
            UserCodeFraming(fn = "probe_value", face = :in, inner = Some{Float64},
                            cause = ErrorException("boom")),
            UserCodeFraming(fn = "zero", face = :in, inner = Rational{Int},
                            cause = ErrorException("boom")),
            UserCodeFraming(path = "a/b", fn = "Some", inner = Some{Float64},
                            cause = ErrorException("boom")),
            UserCodeFraming(path = "a/b", fn = "convert", store = :x, field = :p,
                            inner = Rational{Int}, cause = ErrorException("boom")),
            # Deployment, periphery and services
            ServiceLifecycle(op = :run!, status = :built, legal = [:initialized]),
            ServiceLifecycle(op = :attach!, status = :running, legal = [:built, :stopped]),
            ServiceLifecycle(op = :attach!, status = :initialized, legal = [:built, :stopped]),
            ServiceLifecycle(op = :checkpoint, status = :errored, legal = [:initialized, :stopped]),
            ServiceLifecycle(op = :run!, status = :stopped, legal = [:initialized]),
            ServiceLifecycle(op = :checkpoint, status = :built, legal = [:initialized, :stopped]),
            ServiceLifecycle(op = :checkpoint, status = :inconsistent, legal = [:consistent]),
            ServiceLifecycle(op = :step!, status = :inconsistent, legal = [:consistent]),
            StopRequestInvalid(path = "a", site = :step!, candidates = ["a/stop", "b"]),
            AttachUnknownFace(device = "Pad", binding = "Enumerated", face = :q,
                              candidates = [:a, :b]),
            AlreadyAttached(device = "Pad", incumbent = "device 1 (Pad)", binding = "Enumerated"),
            ClaimConflict(face = :a, device = "Pad", incumbent = "device 1 (Pad)"),
            EmptyGreedyClaim(device = "device 2 (Pad)", binding = "GreedyPlus"),
            FrozenOutput(path = "a/b", port = :y, stage = :y_feedthrough, method = :Rodas5P),
            ConditionResolution(path = "a", field = :u, reason = :assembly_path, origin = "set"),
            ConditionResolution(field = :q, reason = :unexported_face, candidates = [:a],
                                origin = "set"),
            ConditionResolution(path = "a", field = :q, reason = :no_input_face,
                                candidates = [:u], origin = "set"),
            ConditionResolution(path = "a", field = :u, reason = :internally_wired,
                                producer = ("a/b", :y), origin = "set"),
            ConditionResolution(path = "a/b", store = :x, field = :q, reason = :no_store,
                                tier = :discrete, origin = "set"),
            ConditionResolution(path = "a/b", store = :x, field = :q, reason = :undeclared_field,
                                candidates = [:p], role = :output_port, origin = "set"),
            ConditionResolution(path = "a/b", store = :x, field = :p, reason = :unconvertible,
                                declared = Float64, observed = String, value = "x", origin = "set"),
            ConditionResolution(path = "a/b", store = :x, field = nothing, reason = :store_shape,
                                candidates = [:q], origin = "set(x)"),
            ConditionResolution(path = "a/b", store = :m, field = :fired, reason = :undeclared_field,
                                candidates = [:m], origin = "set(m).fired"),
            ConditionResolution(path = "a/b", field = nothing, reason = :port_shape,
                                candidates = [:a, :b], origin = "set(u)"),
            ConditionResolution(field = :p, face = :p, reason = :unconvertible, declared = Float64,
                                observed = String, value = "x", origin = "set(u).p"),
            DuplicateConditionLeaf(path = "a/b", store = :x, field = :p,
                                   origins = ["set", "at(\"a\") → set"]),
            UninitializedInputs(op = :init!, faces = [:a, :b]),
            ReadResolution(label = :r, selector = "get_state(\"a\", :x)", reason = :assembly_path,
                           path = "a"),
            ReadResolution(label = :r, selector = "get_state(\"a/b\", :q)",
                           reason = :store_selector, path = "a/b", field = :q),
            ReadResolution(label = :r, selector = "get_state(\"a/b\", :q)", reason = :undeclared,
                           path = "a/b", field = :q, declares = :state_field, candidates = [:p]),
            ReadResolution(label = :r, selector = "get_state(\"a/b\")", reason = :store_shape,
                           path = "a/b", declares = :state_field, candidates = [:p]),
            ReadResolution(label = :r, selector = "get_mode(\"a/b\", :p)", reason = :store_selector,
                           path = "a/b", field = :p, declares = :mode_field),
            ReadResolution(label = :r, selector = "get_mode(\"a/b\", :q)", reason = :undeclared,
                           path = "a/b", field = :q, declares = :mode_field, candidates = [:p]),
            ReadResolution(label = :r, selector = "get_mode(\"a/b\")", reason = :store_shape,
                           path = "a/b", declares = :mode_field, candidates = [:p]),
            ReadResolution(label = :r, selector = "get_mode(\"a/b\")", reason = :store_shape,
                           path = "a/b", declares = :mode_field),
            ReadResolution(label = :r, selector = "get_state(\"a/b\", :q)", reason = :undeclared,
                           path = "a/b", field = :q, declares = :state_field, candidates = [:x]),
            ReadResolution(label = :r, selector = "get_output(\"a/b\")", reason = :port_shape,
                           path = "a/b", declares = :output_port, candidates = [:y, :power]),
            ReadResolution(label = :r, selector = "get_input(\"\")", mount = "a", reason = :port_shape,
                           path = "a", declares = :input_port, candidates = [:p, :q]),
            ReadResolution(label = :r, selector = "get_output(\"\")", mount = "a", reason = :port_shape,
                           path = "a", declares = :output_face, candidates = [:out]),
            ReadResolution(label = :r, selector = "get_deriv(\"a/b\", :q)",
                           reason = :discrete_deriv, path = "a/b", field = :q),
            ReadResolution(label = :r, selector = "get_input(\"\", :q)", reason = :undeclared,
                           field = :q, declares = :input_face, candidates = [:a]),
            ReadResolution(label = :r, selector = "get_output(\"\", :a)", reason = :input_not_output,
                           field = :a),
            ReadResolution(label = :r, selector = "get_input(\"a/b\", :y)", reason = :output_not_input,
                           path = "a/b", field = :y),
            ReadResolution(label = :r, selector = "get_output(\"\", :q)", reason = :undeclared,
                           field = :q, declares = :output_face, candidates = [:done]),
            # a mounted read's own (§14.9, D-277)
            ReadResolution(label = :r, selector = "get_input(\"\", :q)", mount = "a", reason = :undeclared,
                           path = "a", field = :q, declares = :input_port, candidates = [:u]),
            ReadResolution(label = :r, selector = "get_output(\"\", :q)", mount = "a", reason = :undeclared,
                           path = "a", field = :q, declares = :output_face, candidates = [:y]),
            ReadResolution(label = :r, selector = "get_state(\"b\", :q)", mount = "a", reason = :undeclared,
                           path = "a/b", field = :q, declares = :state_field, candidates = [:p]),
            # the leaf address's six (§14.4, D-276), each branch of its clause once
            ReadResolution(label = :r, selector = "get_output(\"a/b\", \"pose.q[\")",
                           reason = :leaf_syntax, path = "a/b", leaf = "pose.q[",
                           step = "["),
            ReadResolution(label = :r, selector = "get_input(\"\", \"\")", reason = :leaf_syntax),
            ReadResolution(label = :r, selector = "get_output(\"a/b\", \"gs.q\")",
                           reason = :no_such_field, path = "a/b", field = :gs,
                           leaf = "gs.q", step = ".q", declared = GearState{Float64},
                           candidates = [:h, :gear]),
            ReadResolution(label = :r, selector = "get_state(\"a/b\", \"q.x\")",
                           reason = :no_such_field, path = "a/b", field = :q,
                           leaf = "q.x", step = ".x", declared = SVector{2,Float64}),
            ReadResolution(label = :r, selector = "get_input(\"\", \"q[1]\")", reason = :not_indexable,
                           field = :q, leaf = "q[1]", step = "[1]", declared = Float64),
            ReadResolution(label = :r, selector = "get_output(\"\", \"q[2,3]\")", reason = :index_arity,
                           field = :q, leaf = "q[2,3]", step = "[2,3]",
                           declared = SVector{3,Float64}),
            ReadResolution(label = :r, selector = "get_output(\"\", \"m[1,2,1]\")", reason = :index_arity,
                           field = :m, leaf = "m[1,2,1]", step = "[1,2,1]",
                           declared = SMatrix{2,2,Float64,4}),
            ReadResolution(label = :r, selector = "get_output(\"\", \"q[4]\")", reason = :index_bounds,
                           field = :q, leaf = "q[4]", step = "[4]",
                           declared = SVector{3,Float64}),
            TapResolution(label = :r, selector = "get_deriv(\"a/b\", :q)", reason = :tap_kind,
                          tap = :x, path = "a/b", list = :x),
            TapResolution(label = :r, selector = "get_state(\"a/b\", :acc)",
                          reason = :discrete_state, tap = :x, path = "a/b", field = :acc),
            TapResolution(label = :r, selector = "get_state(\"a/b\", :q)", reason = :vector_tap,
                          tap = :x, path = "a/b", field = :q, declared = SVector{2,Float64}),
            TapResolution(label = :r, selector = "get_output(\"a/b\", :gs)", reason = :vector_tap,
                          tap = :y, path = "a/b", field = :gs, declared = GearState{Float64}),
            TapResolution(label = :r, selector = "get_input(\"\", :gs)", reason = :vector_tap,
                          tap = :u, field = :gs, declared = GearState{Float64}),
            TapResolution(label = :r, selector = "get_input(\"\", :q)", reason = :unseedable, tap = :u,
                          field = :q, declared = Float64,
                          pinning = [("a/b", :continuous, Pinned{Float64})]),
            TapResolution(label = :r, selector = "get_input(\"\", :q)", reason = :unseedable, tap = :u,
                          field = :q, declared = Float64,
                          pinning = [("a/b", :discrete, Float64)]),
            TapResolution(label = :r2, selector = "get_state(\"a/b\", :q)", reason = :duplicate_site,
                          tap = :x, path = "a/b", duplicate_of = :r),
            TapResolution(label = :r, selector = "get_input(\"\", :u)", mount = "a", reason = :internally_wired,
                          tap = :u, path = "a", field = :u, producer = ("a/b", :y)),
            TapResolution(label = :r, selector = "get_input(\"\", :q)", reason = :unseedable, tap = :u,
                          field = :q, declared = Int),
            TapResolution(label = :r, selector = "get_input(\"\", \"gs.h\")", reason = :unseedable,
                          tap = :u, field = :gs, leaf = "gs.h", step = ".h",
                          declared = GearState{Float64}),
            TrimProblemInvalid(field = :guess, reason = :not_a_namedtuple, observed = Int),
            TrimProblemInvalid(field = :lower, reason = :key_set, names = [:a],
                               expected = [:a, :b]),
            TrimProblemInvalid(field = :residuals, reason = :key_set, names = [:r],
                               expected = [:s]),
            TrimProblemInvalid(field = :guess, reason = :field_types,
                               bad = Pair{Symbol,Any}[:a => Int]),
            TrimProblemInvalid(field = :residuals, reason = :field_types,
                               bad = Pair{Symbol,Any}[:r => String]),
            TrimProblemInvalid(field = :lower, reason = :inverted_box, key = :a, value = 2.0,
                               bound = 1.0),
            TrimProblemInvalid(field = :tolerances, reason = :nonpositive_tolerance, key = :r,
                               value = 0.0),
            TrimProblemInvalid(field = :reads, reason = :not_a_read_set, observed = NamedTuple),
            TrimCommitEvents(events = [("a/b", :snap)]),
            TrimCommitResiduals(residuals = [(:r, 1.0, 0.5)]),
            TrimCommitChecks(checks = [(:EAS, 0.3, 0.1)]),
            NotAttached(device = "Pad", roster = ["device 1 (Pad)"]),
            CheckpointMismatch(what = :scalar, expected = Float64, found = D8),
            CheckpointMismatch(what = :layout, name = :paths, expected = ["a"],
                               found = ["a", "b"]),
            CheckpointMismatch(what = :layout, path = "a", name = :s, expected = NamedTuple,
                               found = nothing),
            CheckpointMismatch(what = :layout, path = "a", name = :x,
                               expected = @NamedTuple{θ::Float64, ω::Float64},
                               found = @NamedTuple{ω::Float64, θ::Float64}),
            CheckpointMismatch(what = :layout, name = :events, expected = [("a", :low)],
                               found = [("a", :low), ("a", :high)]),
            CheckpointMismatch(what = :port, path = "a", name = :q,
                               expected = (Float64, (0,)), found = nothing),
            CheckpointMismatch(what = :root_input, expected = [:a], found = [:a, :b]),
            CheckpointMismatch(what = :root_input, name = :a, expected = Float64, found = "x"),
            CheckpointMismatch(what = :deployment, name = :h_max, expected = 0.1, found = 0.05),
            CheckpointMismatch(what = :schedule, path = "m/fcs", name = :D,
                               expected = 5, found = 10),
            CheckpointMismatch(what = :scope, path = "m/fcs", name = :anchor,
                               expected = 0, found = 1),
            CheckpointMismatch(what = :schedule,
                               expected = ["m/fcs"], found = ["m/fcs", "m/act"]),
            CheckpointMismatch(what = :scope,
                               expected = ["m/fcs:fast"], found = ["m/fcs:slow"]),
            CheckpointMismatch(what = :record, name = :harness, expected = (0.0, 0.7), found = 9.9),
            CheckpointMismatch(what = :record, name = :harness, expected = (0.0, nothing),
                               found = 0.1),
            CheckpointMismatch(what = :clock, name = :t₀, expected = 0.0, found = 0.05),
            CheckpointMismatch(what = :clock, name = :t, expected = (0.0, 0.7), found = 0.8),
            ReplaySchemaMismatch(writer = "harness", schema = [:a, :z], unknown = [:z],
                                 faces = [:a, :b]),
            ReplayUnknownFace(position = 7, t = 0.1, writer = "harness"),
            # §13.4's runtime species, the kinds a `StepError` carries as its cause
            NonfiniteState(path = "a/b", leaf = "v[2]", value = NaN, t = 0.14),
            NonfiniteState(path = "a/b", leaf = "x", value = NaN, t = 0.14),
            ClockLimit(reason = :resolution, t = 1e15, instant = 10^15 + 1//20),
            ClockLimit(reason = :range, t = 0.0, instant = big(2)^63),
            # the runtime stream's own, re-parented (§11.8)
            MalformedDatum(ArgumentError("bad")),
            OutOfClaimEntry(:a, 1.0, [:b], "device 1 (Pad)"),
            ClaimedFaceEntry(:a, "device 1 (Pad)", 1.0),
            EntryTypeMismatch(:a, "x", Float64),
            ChatteringBudget("a/b", :snap, 1.0, 8, 9),
            FiringBudget("a/b", :snap, 1.0, 4, 5),
            StepFloor(0.0, 0.01, 0.01, 2, :budget),
            StepFloor(0.1, 0.01, 0.01, 1, :rejected),
            NonfinitePartial("a/b", "v[2]", NaN, 0.14),
            DebtReanchor(0.05, 1.0, 12345.0),
            UnboundedRun(Inf, String[]),
            UnboundedRun(Inf, ["a/stop", "b"]),
            ThreadBudget(1, 2),
            LogMemory(9 * 2^30, 16 * 2^30),
            DeviceCrash(ArgumentError("bad"), false),
            DeviceHookFailure(:shutdown!, ArgumentError("bad")),
            DeviceHookFailure(:unblock!, ArgumentError("bad")),
            DeviceUnavailable(false),
            DeviceJoinTimeout("device 1 (Pad)", 5.0, 1.0, 10),
            ReplayDiscardedStaging([:a, :b], 0.3),
        ]
        # The kinds whose text is written at the check are refused there.
        for refused in [argument_refusals(); deployment_refusals(); contract_refusals();
                        misuse_refusals()]
            append!(occurrences, refusals(refused))
        end

        # Appendix C's severity column, as the list it is: every other kind is an
        # error, so a kind added on the wrong side of the line fails here.
        warning_kinds = Set{DataType}([EmptyFaceSelection, EmptyGreedyClaim, FrozenOutput,
                                      TrimCommitEvents, TrimCommitResiduals, TrimCommitChecks,
                                      MalformedDatum, OutOfClaimEntry, ClaimedFaceEntry,
                                      EntryTypeMismatch, ChatteringBudget, FiringBudget, StepFloor,
                                      NonfinitePartial, DebtReanchor, UnboundedRun, ThreadBudget, DeviceCrash,
                                      DeviceHookFailure, DeviceUnavailable, DeviceJoinTimeout,
                                      ReplayDiscardedStaging, LogMemory])
        for d in occurrences
            @test severity(d) === (typeof(d) in warning_kinds ? :warning : :error)
            @test path(d) isa String
            rendered = message(d)
            @test rendered isa String && !isempty(rendered)
        end
        # A `Union`-typed holding has no name to take: it renders from its members,
        # in the order Julia itself keeps them.
        @test _typename(Union{Plant, Gain}) == "Union{Gain, Plant}"
        # The grid block (§9.2, D-187) on a refusal arm: the first line is the arm's
        # own, then the pool table with the driving offset's repair on its row's
        # tail, then the prime attribution with each supplier labelled by the
        # anchor's key and the entry's kind.
        rendered = message(only(d for d in refusals(() -> deployed(anchored(); Δt_base = 1//100))
                                if d.reason === :anchor_offset))
        @test startswith(rendered, "`sample_times` at the root component, key `b`: offset 1//700 does " *
                                   "not land on the base grid at Δt_base = 1//100 (§9.1)\n")
        @test occursin("\n  admissible: gcd(pool)/Q, coarsest 1//2100\n  pool:\n", rendered)
        @test occursin("offset 1//700  ×14  declaring 0//1 or 1//150 keeps 1//150\n", rendered)
        @test occursin("\n  primes: 2100 = 2²·3·5²·7\n", rendered)
        @test occursin("\n    2²  b offset\n    3   b period\n    5²  a period, b offset", rendered)
        # The required base tick keeps its first line and appends the same block.
        rendered = refusal(() -> deployed(anchored()))
        @test endswith(first(split(rendered, '\n')), "with `Absolute` (§9.2)")
        @test occursin("\n    5²  a period, b offset", rendered)
        # A partial that is not finite names what can cause it, then its cures (§10.2, D-605).
        rendered = message(NonfinitePartial("a/b", "v[2]", NaN, 0.14))
        @test occursin("of the state, of an input or of the clock", rendered)
        @test occursin(_partial_cures(ForwardDiff.NANSAFE_MODE_ENABLED), rendered)
        @test occursin(r"`nansafe_mode`, in a project that names ForwardDiff, .* or else write .*`sqrt\(v⋅v \+ ε²\)`",
                       _partial_cures(false))
        # Where the preference is on, only the function is left to change.
        @test startswith(_partial_cures(true), "write the function") && !occursin("nansafe", _partial_cures(true))
        # A label `series` reserves names itself and the three fields (D-474).
        rendered = refusal(() -> series(opened(), reads(t = get_input("", :a))))
        @test startswith(rendered, "the read labeled `t` takes the name of a `Series` field")
        @test occursin("`t`, `boundary` and `columns`", rendered)

        # Every kind of the closed set has an occurrence above: the coverage
        # check is over the concrete subtypes of `Diagnostic`, so adding a kind without an
        # occurrence fails here rather than going unrendered. The set is the
        # framework's own — a test-local kind, such as `test_build.jl`'s
        # `SyntheticWarning`, is a fixture and answers to no roster here.
        @test Set(typeof.(occurrences)) ==
              Set(T for T in [subtypes(Diagnostic); subtypes(Warning)]
                  if isconcretetype(T) && parentmodule(T) === parentmodule(Diagnostic))

    end

    # --- rendering: the suite's one deliberate exception -----------------------------
    # Everywhere else a test matches a diagnostic's *kind and payload*, never its
    # text (§13.2). Here, and only here, the rendered string is the claim: the
    # carrier's compiler-style layout, and the didactic style `message` is for —
    # state the fix, show the list in hand. Nothing outside this testset may
    # `occursin` on a rendered diagnostic; a wording change is free everywhere else
    # and lands here.
    @testset "a refusal shows a value whose `string` returns no `String` (§13.2)" begin
        for (refused_call, parameter) in ((() -> deployed(; firing_budget = SelfSpelled()), :firing_budget),
                                          (() -> step!(opened(); steps = SelfSpelled()), :steps))
            d = only(refusals(refused_call))
            @test d.reason === :range && d.value === SelfSpelled()
            @test (d isa DeploymentInvalid ? d.parameter : d.argument) === parameter
            @test occursin("got ", message(d)) && occursin("SelfSpelled()", message(d))
        end
    end

    @testset "rendering: the carrier compiler-style, the didactic style (§13.1, §13.2)" begin
        # Two kinds × two paths: groups in first-appearance order, paths sorted
        # within a group, the kind name leading each line, the count line above.
        carrier = DiagnosticError(Diagnostic[UnconnectedInput(path = "b", face = :u, declared = Float64),
                                        IllegalName(path = "b", site = :face, name = "p/q",
                                                    declaration = :input_wires),
                                        UnconnectedInput(path = "a", face = :v, declared = Float64),
                                        IllegalName(path = "a", site = :face, name = "r/s",
                                                    declaration = :input_wires)])
        @test kinds(carrier) == [UnconnectedInput, IllegalName]
        lines = split(sprint(showerror, carrier), '\n')
        @test lines[1] == "DiagnosticError: 4 diagnostics"
        @test startswith(lines[2], "  UnconnectedInput: `a/v`")
        @test startswith(lines[3], "  UnconnectedInput: `b/u`")
        @test startswith(lines[4], "  IllegalName: ") && occursin("`r/s`", lines[4])
        @test startswith(lines[5], "  IllegalName: ") && occursin("`p/q`", lines[5])

        single = DiagnosticError(Diagnostic[UnconnectedInput(path = "a", face = :v, declared = Float64)])
        @test first(split(sprint(showerror, single), '\n')) == "DiagnosticError: 1 diagnostic"

        # The build's warnings so far ride the throw (§9.1, D-250): the count line
        # names them beside the diagnostics, singular at one, and each renders as
        # its own line after the collection. They join no collection, so `kinds`
        # and `diagnostics` read exactly what they read without them.
        warning = TrimCommitResiduals(residuals = [(:a, 1.0, 0.1)])
        with_warning = DiagnosticError(diagnostics(carrier), Diagnostic[warning])
        warning_lines = split(sprint(showerror, with_warning), '\n')
        @test warning_lines[1] == "DiagnosticError: 4 diagnostics, 1 warning"
        @test warning_lines[2:5] == lines[2:5]
        @test startswith(warning_lines[end], "  TrimCommitResiduals: ")
        @test kinds(with_warning) == kinds(carrier) &&
              diagnostics(with_warning) == diagnostics(carrier)

        # `Δt_base` and the bound each have a range of their own, and the bound's
        # exactness is its step count's (§9.2, §10.5, D-445, D-449).
        @test refusal(() -> deployed(; Δt_base = 0)) ==
              "`Δt_base` must be positive and finite in `Rational{Int}`, got 0//1 (§9.2)"
        @test refusal(() -> deployed(; h_max = 0)) ==
              "`h_max` must be positive and finite in `Rational{Int}`, got 0//1 (§10.5)"
        @test refusal(() -> deployed(; h_max = 0.001)) ==
              "`h_max` must be exact — an integer or a Rational (`h_max = 1//100`): " *
              "a span's step count is exact arithmetic, ill-defined over floats " *
              "(§9.2, §10.5)"
        # A base tick on which the schedule cannot be counted names itself (§10.5, D-445, D-459).
        @test refusal(() -> deployed(half_int(); Δt_base = 1)) ==
              "the clock's integers cannot count the schedule on the base tick Δt_base = 1//1 — " *
              "coarsen `Δt_base` or shorten the longest period (§9.2, §10.5)"
        # Under a derived base tick the same refusal says so, and the repair is the
        # anchors' (§9.2, D-578).
        @test refusal(() -> deployed(half_int())) ==
              "the clock's integers cannot count the schedule on the base tick Δt_base = 1//1, " *
              "which the anchors derive — coarsen the anchors' common divisor or shorten the " *
              "longest period (§9.2, §10.5)"
        # An unanchored component's period is a multiple of the base tick, so the
        # deployment states it, or the author anchors the scope (§9.2, D-478, D-484).
        unanchored = Group((; a = Group((; b = TickCounter())), c = TickCounter()))
        @test refusal(() -> deployed(unanchored)) ==
              "deployment needs the base tick: `a/b`, `c` is/are unanchored, with period " *
              "`Dₐ·Δt_base`, and a domain rate is not a framework default. Pass it, " *
              "`Simulation(…; Δt_base = …)`, or anchor the scope that holds them with " *
              "`Absolute` (§9.2)"
        # A bound whose steps between two due instants cannot be counted names itself
        # and the base tick (§10.5, D-449).
        @test refusal(() -> deployed(TickCounter(); Δt_base = 4, h_max = 1//2^62)) ==
              "the clock's integers cannot count the steps of the bound h_max = " *
              "1//4611686018427387904 between two due instants on the base tick Δt_base = 4//1 — " *
              "coarsen `h_max` (§9.2, §10.5)"
        # The clock's limit names the clock, then how far the boundary lies and what
        # the clock resolves there, or the instant it cannot count (§10.5).
        @test startswith(message(ClockLimit(reason = :resolution, t = 1e15,
                                            instant = 10^15 + 1//20)),
                         "the clock stands at t = 1.0e15, and the next boundary, 0.05 s from it, " *
                         "would take the same clock, since a `Float64` there moves in steps of " *
                         "0.125 s")
        # The distance has no sign, since a clock can round above the next instant.
        @test startswith(message(ClockLimit(reason = :resolution, t = 1e15 + 0.25,
                                            instant = 10^15 + 1//5)),
                         "the clock stands at t = 1.0000000000000002e15, and the next boundary, " *
                         "0.05 s from it,")
        @test startswith(message(ClockLimit(reason = :range, t = 1000.0, instant = 1002)),
                         "the clock stands at t = 1000.0, and the next instant it must count, " *
                         "t = 1002.0, passes the last one that its exact integers can count from " *
                         "the origin")
        standalone = Model(two_root_inputs(); h_max = 1//10)
        init!(standalone, set(u = (a = 0.0, b = 0.0)))
        # A value a time door cannot hold names the door and the value (§8.7).
        @test refusal(() -> Absolute(50.0)) ==
              "a period is an exact Rational in seconds — write `Absolute(1//50)` for 50 Hz, " *
              "not 50.0: grid derivation is GCD arithmetic (§8.7)"
        @test refusal(() -> Absolute(1//50, 0.001)) ==
              "an offset is an exact Rational in seconds — write `Absolute(1//50, 1//500)`, " *
              "not 0.001: grid derivation is GCD arithmetic (§8.7)"
        @test refusal(() -> Absolute(1//0)) ==
              "`Absolute` holds an exact `Rational{Int}`, and 1//0 is past `Int` or not finite (§8.7)"
        @test refusal(() -> Relative(big(2)^70)) ==
              "`Relative` holds its counts in `Int`, and 1180591620717411303424 is past it (§8.7)"
        @test refusal(() -> Relative(1//2)) ==
              "`Relative` counts ticks of the enclosing scope, so `Dₛ` and `Φₛ` are integers — " *
              "got 1//2. A child that ticks faster than its scope, or at a period in seconds, " *
              "takes `Absolute`, as in `Absolute(1//100)` (§8.7)"
        # The harness writer's two refusals name the face, then the root's inputs or
        # the type and the value, and say that the call staged nothing (§11.4).
        @test refusal(() -> stage!(opened(), "flaps" => 1.0)) ==
              "`stage!` writes root inputs, and `flaps` is no root input face — the root's " *
              "inputs are `a`, `b`; nothing of the call is staged (§11.4)"
        # A staging mismatch names the cast to write where it cannot throw, or says
        # that the pair hides a value of the declared type, on both kinds alike.
        function mismatch(value, declared, write = "in" => value)
            sim = Simulation(fed(Probed{declared}(), "q"); h_max = 1//10)
            init!(sim, set(u = (in = zero(declared),)))
            refusal(() -> stage!(sim, write))
        end
        @test mismatch(4, Float64) ==
              "`stage!` writes root input `in`, declared Float64, and the value is 4::Int64 — an " *
              "integer where a real is declared, and `stage!` never converts: write the cast, " *
              "`Float64(4)`; nothing of the call is staged (§11.4)"
        @test occursin("1.5f0::Float32 — `stage!` never converts: write the cast, `Float64(1.5f0)`; ",
                       mismatch(1.5f0, Float64))
        @test endswith(mismatch(1.5, Int),
                       "1.5::Float64 — `stage!` never converts: write a value of the declared " *
                       "type; nothing of the call is staged (§11.4)")
        @test endswith(mismatch(ForwardDiff.Dual(1.0, 1.0), Float64),
                       " — `stage!` never converts: write a value of the declared type; nothing " *
                       "of the call is staged (§11.4)")
        @test endswith(mismatch(SVector(1.0f0, 2.0f0), SVector{2,Float64}),
                       " — `stage!` never converts: write a value of the declared type; nothing " *
                       "of the call is staged (§11.4)")
        @test endswith(mismatch("high", Float64),
                       "\"high\"::String — `stage!` never converts: write a value of the declared " *
                       "type; nothing of the call is staged (§11.4)")
        @test mismatch(4.0, Float64, Pair{String,Any}("in", 4.0)) ==
              "`stage!` writes root input `in`, declared Float64, and the value is 4.0::Float64 in a " *
              "pair whose own type hides the value's, as a `Pair{String,Any}` does — build the " *
              "pair from the value itself, `face => value`; nothing of the call is staged (§11.4)"
        @test endswith(message(EntryTypeMismatch(:a, 4.0, Float64)),
                       "build the pair from the value itself, `face => value`; the entry is discarded (§11.4)")
        @test message(EntryTypeMismatch(:a, 4, Float64)) ==
              "`a` is declared Float64, and the value is 4::Int64 — an integer where a real is " *
              "declared, and `stage!` never converts: write the cast, `Float64(4)`; the entry is " *
              "discarded (§11.4)"
        # A crash's cause reads as `showerror` prints it, never as its constructor call.
        @test message(DeviceCrash(ErrorException("lost link"), false)) ==
              "the device task failed, and the simulation continues without it (§12.4)\n  cause: lost link"
        @test message(DeviceCrash(ErrorException("lost link"), true)) ==
              "the device task failed, and the run requires the device (§12.4)\n  cause: lost link"
        # A failed hook says which one, and whether it threw or was cut.
        @test message(DeviceHookFailure(:shutdown!, ErrorException("bus error"))) ==
              "`shutdown!` threw, so the device's resources may leak and its hardware may be out " *
              "of its safe state (§11.6, §12.4)\n  cause: bus error"
        @test startswith(message(DeviceHookFailure(:shutdown!, InterruptException())),
                         "`shutdown!` was interrupted, so the device's resources may leak")
        @test message(DeviceHookFailure(:unblock!, ErrorException("bus error"))) ==
              "`unblock!` threw, so a loop still blocked can end only through the join timeout " *
              "(§12.4)\n  cause: bus error"
        # A device left out says whether the run goes on.
        @test endswith(message(DeviceUnavailable(true)), "and the run requires the device (§11.6, §12.4)")
        @test endswith(message(DeviceUnavailable(false)),
                       "the root inputs it claims keep the values the run started with (§11.6, §12.4)")
        @test refusal(() -> deployed(; h_max = big(2)^70)) ==
              "`h_max` must be positive and finite in `Rational{Int}`, got " *
              "1180591620717411303424 (§10.5)"
        # A composed divisor past `Int` names the entry that composed it (§9.1).
        @test message(RatesViolation(path = "g", reason = :range, key = :a,
                                     value = Relative(2^32 + 1))) ==
              "`sample_times` at `g`, key `a`: Relative(4294967297, 0) composes a divisor " *
              "past `Int` (§9.1)"
        # A `Relative` entry's constraints read in scope ticks, its child's `Dₛ`
        # and `Φₛ` (§6.3, D-478).
        @test message(RatesViolation(path = "g", reason = :multiplier, key = :a, value = 0)) ==
              "`sample_times` at `g`, key `a`: Dₛ = 0, and Dₛ ≥ 1 (§6.3)"
        @test message(RatesViolation(path = "g", reason = :phase, key = :a, value = 5)) ==
              "`sample_times` at `g`, key `a`: Φₛ = 5, and 0 ≤ Φₛ < Dₛ (§6.3)"
        # A guard's refusal names the declared policy beside the return (§9.5).
        @test message(GuardForm(path = "a", event = :e, localized = false, observed = Float64)) ==
              "`a`: event `e` is declared `localized = false`, and its guard returns Float64 — " *
              "a non-localized event's guard returns a `Bool` in every branch (§9.5, §10.4)"
        @test message(GuardForm(path = "a", event = :e, localized = true, observed = Int)) ==
              "`a`: event `e` is declared `localized = true`, and its guard returns Int64 — " *
              "a localized event's guard returns the continuous sign value, a `Float64` in every " *
              "branch, `-1.0` and not `-1` (§9.5, §10.4)"
        # An `Absolute` entry's constraints read in its own letters (§6.3, D-478).
        @test message(RatesViolation(path = "g", reason = :period, key = :a, value = 0//1)) ==
              "`sample_times` at `g`, key `a`: period 0//1, and Δt > 0 (§6.3)"
        @test message(RatesViolation(path = "g", reason = :offset, key = :a, value = 3//1)) ==
              "`sample_times` at `g`, key `a`: offset 3//1, and 0 ≤ τ < Δt (§6.3)"
        # An anchor no base tick counts in an `Int` names its entry by its fields
        # (§9.2, D-465).
        @test message(RatesViolation(path = "g", reason = :range, key = :a,
                                     value = Absolute(2^40, 1//(2^23 + 1)))) ==
              "`sample_times` at `g`, key `a`: no base tick the model's anchors admit counts " *
              "Absolute(1099511627776//1, 1//8388609) in an `Int` (§9.2)"
        # A cofactor the trial division left at or above its cap's square may be
        # composite, and prints as unfactored, never as a prime (§9.2, D-187).
        unfactored = Group((; a = TickCounter()); sample_times = (; a = Absolute(1//(3 * (2^61 - 1)))))
        rendered = refusal(() -> deployed(unfactored; Δt_base = 1))
        @test occursin("\n  primes: 6917529027641081853 = 3·2305843009213693951 unfactored\n", rendered)
        @test occursin("\n    2305843009213693951 unfactored  a period", rendered)
        # A driving offset whose neighbours `Rational{Int}` cannot hold keeps its
        # row and its factor, with no repair to declare (§9.2, D-459).
        neighbourless = Group((; a = TickCounter(), c = TickCounter());
                              sample_times = (; a = Absolute(2^20, 2^21 // 3),
                                              c = Absolute(2^20 // (2^45 + 3))))
        rendered = message(only(d for d in refusals(() -> deployed(neighbourless; Δt_base = 1))
                                if d.reason === :anchor_offset))
        @test occursin(r"offset 2097152//3 +×3\n", rendered) && !occursin("declaring", rendered)
        # A header mismatch counts the parameters the walk names (§12.7).
        @test occursin("the ten trajectory-determining deployment parameters",
                       message(CheckpointMismatch(what = :deployment, name = :algorithm,
                                                  expected = RK4(), found = Heun())))
        # A token's field is named by its dotted path (D-462).
        @test occursin("taken at `algorithm.reltol` = 1.0e-6 and this simulation is bound at 1.0e-5",
                       message(CheckpointMismatch(what = :deployment, name = Symbol("algorithm.reltol"),
                                                  expected = 1e-6, found = 1e-5)))
        # The floor's two reasons (§10.2, D-460).
        @test startswith(message(StepFloor(0.0, 0.01, 0.01, 2, :budget)),
                         "the substep from t = 0.0 spent its attempt budget of 2, and its next attempt " *
                         "is at the floor, 0.01 s against h_min = 0.01 s")
        @test startswith(message(StepFloor(0.1, 0.01, 0.01, 1, :rejected)),
                         "the substep from t = 0.1 was accepted at the floor, 0.01 s against " *
                         "h_min = 0.01 s, though its error test failed in attempt 1")
        # The floor's refusal at the deployment (D-463).
        @test startswith(refusal(() -> deployed(; h_max = 1//400, h_min = 1//200)),
                         "the step floor h_min = 1//200 is above half the step bound " *
                         "h_max = 1//400 — a step at the floor can be up to just under " *
                         "2·h_min long")
        # A float for a bound on a step, whose reason is not a grid's (§10.5).
        @test startswith(refusal(() -> deployed(; h_max_start = 1e-3)),
                         "`h_max_start` must be exact — an integer or a Rational (`h_max_start = 1//100`): " *
                         "a span's step count is exact arithmetic, ill-defined over floats")
        # The first step's bound outside its range (D-590). A default floor is
        # what a short one meets, so that message points to it.
        @test startswith(refusal(() -> deployed(; h_max = 1//400, h_max_start = 1//200)),
                         "the first step's bound h_max_start = 1//200 is above the step bound " *
                         "h_max = 1//400, which holds for every step")
        @test startswith(refusal(() -> deployed(; h_max = 10^5, h_max_start = 1//100, algorithm = BS3())),
                         "the first step's bound h_max_start = 1//100 is below twice the step floor " *
                         "h_min = 1//10 — a step at the floor can be up to just under 2·h_min long, " *
                         "past the bound, so lower `h_min`, which is a millionth of `h_max` where " *
                         "it is not given")

        # The obligation chain renders innermost first, the last face being the one
        # nobody wired.
        @test startswith(message(UnconnectedInput(path = "i/j/a", face = :e, declared = Float64,
                                                  handed = [("i/j", :f), ("i", :g)])),
                         "`i/j/a/e` declared Float64 is fed by nothing, handed up through " *
                         "`i/j/f`, `i/g` and fed by nothing there — ")

        # A bare port renders by its default face as any port, in slash form, and
        # each shape refusal states its remedy (D-437, D-438).
        wire = "local_wires at the root component, entry `\"p\" => \"s\"`"
        @test message(UnknownPort(entry = wire, endpoint = :source, path = "p", spelling = "p",
                                  port = nothing, candidates = [:y, :power])) ==
              "$wire: `p` names a child and no port — an endpoint is `path/face`, and its " *
              "output faces are y, power (§6.1, §8.6)"
        @test message(UnknownPort(entry = wire, endpoint = :destination, path = "s", spelling = "s",
                                  port = nothing, candidates = [:u])) ==
              "$wire: `s` names a child and no port — an endpoint is `path/face`, and its " *
              "input faces are u, as in `s/u` (§6.1, §8.6)"
        @test message(UnknownPort(entry = wire, endpoint = :destination, path = "l", spelling = "l",
                                  port = nothing)) ==
              "$wire: `l` names a child and no port — an endpoint is `path/face`, and it has no " *
              "input face (§6.1, §8.6)"
        @test occursin("`l` names `a/l` and no port",
                       message(UnknownPort(entry = wire, endpoint = :destination, path = "a/l",
                                           spelling = "l", port = nothing)))
        @test startswith(message(UnconnectedInput(path = "plant/integrator", face = :u,
                                                  declared = Float64)),
                         "`plant/integrator/u` declared Float64 is fed by nothing — ")
        @test message(WireTypeMismatch(path = "a/s", face = :u, declared = Float64,
                                       producer_path = "a/r", producer_port = :y, observed = Bool)) ==
              "`a/s/u` declared Float64, fed from `a/r/y`::Bool — wire it to an output whose type " *
              "fits the declaration, or declare the input to take this one"
        @test message(WireTypeMismatch(path = "a/s", face = :u, declared = AbstractVector{Float64},
                                       producer_path = "", producer_port = :cmd, observed = Float64)) ==
              "`a/s/u` declared AbstractVector{Float64}, fed from root input `cmd`::Float64 — a root " *
              "input takes its type from the inputs it feeds that declare a concrete one, so " *
              "declare this input to take that type, or feed it from another root input"
        @test message(TapResolution(label = :r, selector = "get_input(\"\")", mount = "p/f", tap = :u,
                                    reason = :internally_wired, field = :u, producer = ("p/g", :y))) ==
              "the read labeled `r` is get_input(\"\"), mounted at `p/f` (tap `u`), and `u` is fed " *
              "by `p/g/y`, so no root input holds it — a seed goes into a root input, the one cell " *
              "nothing computes, and a face the world computes is not free (§14.10, D-516)"
        @test startswith(message(ConditionResolution(path = "p/f", field = :u, reason = :internally_wired,
                                                     producer = ("p/g", :y), origin = "set(u)")),
                         "`p/f`'s input face `u` reaches no root input — it is wired internally, to `p/g/y`, and ")
        @test message(IllegalPortType(path = "a", site = :port, name = :y, declared = Vector{Float64},
                                      reason = :mutable, position = "")) ==
              "`a`: port `y` declares Vector{Float64}, which is a mutable type, and a port " *
              "value is isbits — use a static array, or one of fixed capacity beside a count, " *
              "and hold bulk data on the instance of each component that queries it (§4.3, §4.4)"
        @test startswith(message(TransparentContainerUnknown(path = "a", field = :kids, component = "Duo",
                                                             candidates = [:units])),
                         "`a`: `transparent_container` returns `:kids`, which names no container field of `Duo`")
        @test startswith(message(TransparentContainerUnknown(path = "a", field = (:b, :c), component = "Duo",
                                                             candidates = [:b, :c])),
                         "`a`: `transparent_container` returns `(:b, :c)`, which names no container field of `Duo`")
        @test startswith(message(TransparentContainerUnknown(path = "a", field = :units, component = "Duo",
                                                             candidates = Symbol[], reason = :tuple)),
                         "`a`: `transparent_container` returns `:units`, which names a `Tuple` container " *
                         "of `Duo` — an index is no name, so a tuple's elements keep their field segment, " *
                         "`units/1`")
        # One kind for every name, its message naming the site; the empty name
        # keeps the bare-port hint (§8.6, D-437).
        @test message(IllegalName(path = "e", site = :contract, name = "", declaration = :u_types)) ==
              "`e`: `u_types` declares an empty name — a name is never empty, and a bare port is " *
              "spelled by omitting the name, one type as the whole `u_types` or `y_types`, its face " *
              "then `u` or `y` (§8.6, D-437)"
        no_identifier = " is no Julia identifier, and every name a path or a leaf address can mention is one"
        # A `Group` key goes unqualified, and a keyed container's key names its field.
        @test message(IllegalName(path = "", site = :child, name = "a b", declaration = :children)) ==
              "the root component: the key `a b` names a child, a path segment, " *
              "and `a b`$no_identifier — rename the key (§8.5)"
        @test message(IllegalName(path = "a", site = :child, name = "a.b", declaration = :units)) ==
              "`a`: the key `a.b` of container field `units` names a child, a path segment, " *
              "and `a.b`$no_identifier — rename the key (§8.5)"
        @test message(IllegalName(path = "a", site = :child, name = "my gain",
                                  declaration = Symbol("my gain"))) ==
              "`a`: the field `my gain` holds a child or a container of children, and " *
              "`my gain`$no_identifier — rename the field (§8.5)"
        @test message(IllegalName(path = "a", site = :face, name = "l.b", declaration = :input_wires)) ==
              "`a`: `input_wires` declares the face `l.b`, which$no_identifier — join words with " *
              "`_`, as the passthrough helpers' default separator does (§8.6, §8.8)"
        @test message(IllegalName(path = "c", site = :contract, name = "true", declaration = :y_types)) ==
              "`c`: `y_types` declares the port `true`, which$no_identifier (§8.2, §8.6, §14.4)"
        @test message(IllegalName(path = "c", site = :store, name = "q r", declaration = :s_init)) ==
              "`c`: `s_init` declares the store field `q r`, which$no_identifier (§8.2, §8.6, §14.4)"
        for (declaration, entry, holder) in ((:y_types, :p, "port `p`"), (:root_input, :w, "root input `w`"),
                                              (:m_init, :m, "`m_init` field `m`"))
            @test message(IllegalName(path = "c", site = :field, name = "x.y", declaration = declaration,
                                      entry = entry, position = "inner.x.y", declared = Float64)) ==
                  "`c`: $holder holds Float64, whose field `x.y` at `inner.x.y`$no_identifier — " *
                  "rename the field (§8.2, §14.4)"
        end
        # A field at the top of its entry's value is not given its position twice.
        @test message(IllegalName(path = "c", site = :field, name = "x.y", declaration = :y_types,
                                  entry = :p, position = "x.y", declared = Float64)) ==
              "`c`: port `p` holds Float64, whose field `x.y`$no_identifier — rename the field (§8.2, §14.4)"
        @test startswith(message(FaceNameCollision(path = "", faces = ["u"], site = :root)),
                         "the root component: face name(s) u appear twice — ")
        # A bare `Pair` is written back as the one-entry tuple, and every other
        # reason spells the declaration's entry shape (D-477).
        @test message(IllegalWireEntry(path = "a", declaration = :local_wires, reason = :bare_pair,
                                       spelling = repr("b/y" => "c/u"))) ==
              "`local_wires` of `a` returns the bare `Pair` `\"b/y\" => \"c/u\"` — a wire " *
              "declaration returns a collection of pairs, so write the one-entry tuple " *
              "`(\"b/y\" => \"c/u\",)` (§8.6)"
        @test message(IllegalWireEntry(path = "a", declaration = :input_wires, reason = :not_a_pair,
                                       spelling = repr("b/u"))) ==
              "`input_wires` of `a` holds the entry `\"b/u\"`, which is not a `Pair` — every " *
              "entry is written `face => \"child/face\"` (§8.6)"
        @test message(IllegalWireEntry(path = "a", declaration = :local_wires, reason = :malformed,
                                       spelling = repr("b/y" => ("c/u",)))) ==
              "`local_wires` of `a` holds the malformed entry `\"b/y\" => (\"c/u\",)` — every " *
              "entry is written `\"child/face\" => \"child/face\"` (§8.6)"
        @test message(IllegalWireEntry(path = "a", declaration = :input_wires, reason = :malformed,
                                       spelling = repr("u" => :b))) ==
              "`input_wires` of `a` holds the malformed entry `\"u\" => :b` — every entry is " *
              "written `face => \"child/face\"`, with a tuple of paths to feed several (§8.6)"
        @test message(IllegalWireEntry(path = "", declaration = :output_wires,
                                       reason = :not_a_collection, spelling = "nothing")) ==
              "`output_wires` of the root component returns `nothing`, which is no collection " *
              "of pairs — it returns a tuple of entries written `\"child/face\" => face`, and " *
              "`()` for none (§8.6)"
        @test startswith(message(ProducedByTwoStages(path = "c", ports = [:y])),
                         "`c`: `y` by `y_state` and by `y_feedthrough` — ")
        @test startswith(message(DeclaredNotProduced(path = "", ports = [:y])),
                         "the root component: declared port(s) y produced by no stage — ")
        @test message(ConformanceFailure(path = "g", what = "y_state", reason = :field_type,
                                         shape = :ports, field = :y, observed = Int,
                                         declared = Float64)) ==
              "`g`: y_state returns `y`::Int64, declared Float64 — an integer " *
              "literal where a real was declared: return `zero(…)` of a value at the activation, not `0`"
        @test message(ConformanceFailure(path = "c", what = "stop_reason", reason = :return_type,
                                         shape = :string, observed = Symbol)) ==
              "`c`: stop_reason must return a `String`, got Symbol (§8.2)"
        @test message(ConformanceFailure(path = "c", what = "handler", reason = :return_type,
                                         shape = :mode, observed = Int, event = :fire)) ==
              "`c`: event `fire`'s handler must return `m` as a NamedTuple, got Int64 (§5.2)"
        # A bare mode store's one field is its letter, named once.
        @test message(ConformanceFailure(path = "c", what = "handler", reason = :field_type,
                                         shape = :mode, field = :m, observed = Float64,
                                         declared = Int, event = :fire)) ==
              "`c`: event `fire`'s handler mode `m` is Float64, declared Int64 (§5.2)"
        @test startswith(refusal(() -> stage!(detached(), "a" => 1.0)),
                         "device 1 (Pad) was detached — ")
        @test refusal(() -> rostered(Enumerated(), Loopless())) ==
              "Loopless defines no `loop` method for its handle — the task body is the " *
              "authoring contract's one mandatory function, and a `loop` may narrow its " *
              "handle on the binding's type alone (§11.6, D-538)"
        @test startswith(message(DeclarationOnWrongTier(path = "d", declaration = :u_types,
                                                        reason = :pinned_entry, entry = :u)),
                         "`d`: entry `u` is declared `Pinned` in `u_types`, ")
        @test occursin("cell of `p`'s port `y`", message(CheckpointMismatch(what = :port, path = "p", name = :y)))
        # A headless address against a declaration that is not bare: the store's
        # fields, a named contract's faces, an assembly's faces (D-437, D-438).
        @test message(ReadResolution(label = :a, selector = "get_state(\"p\")", reason = :store_shape,
                                     path = "p", declares = :state_field, candidates = [:q, :v])) ==
              "the read labeled `a` is get_state(\"p\"), and the address names no field, which only " *
              "a bare store leaves out, and `p`'s state is not bare — its state field names are " *
              "`q`, `v`; name the field at the head of the address (§14.4, D-438)"
        # The same against modes, named or absent, and a mode's unknown name (D-490).
        @test message(ReadResolution(label = :a, selector = "get_mode(\"p\")", reason = :store_shape,
                                     path = "p", declares = :mode_field, candidates = [:phase])) ==
              "the read labeled `a` is get_mode(\"p\"), and the address names no mode, which only " *
              "a bare `m` store leaves out, and `p`'s modes are named — they are `phase`; name the " *
              "mode at the head of the address (§14.4, D-438, D-490)"
        @test message(ReadResolution(selector = "get_mode(\"p\")", reason = :store_shape, path = "p",
                                     declares = :mode_field)) ==
              "the read is get_mode(\"p\"), and the address names no mode, and `p` declares no " *
              "modes (§14.4, D-438, D-490)"
        @test message(ReadResolution(selector = "get_mode(\"p\", :z)", reason = :undeclared, path = "p",
                                     field = :z, declares = :mode_field, candidates = [:phase])) ==
              "the read is get_mode(\"p\", :z), and `p` declares no mode `z` — its mode names are " *
              "`phase` (§14.4)"
        # A lone read carries no label (D-488), and the three reasons it brings.
        @test message(ReadResolution(selector = "signal(\"p\", :z)", reason = :undeclared, path = "p",
                                     field = :z, declares = :signal, candidates = [:y])) ==
              "the read is signal(\"p\", :z), and the signal table holds no signal `z` at `p` — " *
              "the signals there are `y` (§14.4, D-488)"
        # A name asked on the wrong side names the other selector at the address
        # as authored, its leaf and its mount kept (D-517).
        @test message(ReadResolution(selector = "get_output(\"c\", :u)", reason = :input_not_output,
                                     path = "c", field = :u)) ==
              "the read is get_output(\"c\", :u), and `u` is an *input* of `c`, which `get_output` " *
              "does not read — read it with `get_input(\"c\", :u)` (§14.4, D-517)"
        @test message(ReadResolution(label = :a, selector = "get_input(\"t\", \"on[1]\")", mount = "w",
                                     reason = :output_not_input, path = "w/t", field = :on)) ==
              "the read labeled `a` is get_input(\"t\", \"on[1]\"), mounted at `w`, and `on` is an " *
              "*output* of `w/t`, which `get_input` does not read — read it with " *
              "`get_output(\"t\", \"on[1]\")` (§14.4, D-517)"
        # A headless `signal`: the table's names at a primitive, or none declared.
        @test message(ReadResolution(selector = "signal(\"\")", reason = :port_shape, path = "",
                                     declares = :signal, candidates = [:power, :u, :y])) ==
              "the read is signal(\"\"), and the read leaves the name out, which only a bare output " *
              "admits, and the signals the table holds at the root component are `power`, `u`, " *
              "`y`; name one of them (§14.4, D-437, D-488)"
        # At an assembly the name left out speaks of a name too, the faces in hand,
        # or that it exports none.
        @test message(ReadResolution(selector = "signal(\"plant/loop\")", reason = :port_shape,
                                     path = "plant/loop", declares = :assembly_face, candidates = [:flow])) ==
              "the read is signal(\"plant/loop\"), and the read leaves the name out, which only a " *
              "primitive's bare output admits, and `plant/loop` is an assembly — the signals the " *
              "table holds there are `flow`; name one of them (§14.4, D-437, D-488)"
        @test message(ReadResolution(selector = "signal(\"plant/loop\")", reason = :port_shape,
                                     path = "plant/loop", declares = :assembly_face)) ==
              "the read is signal(\"plant/loop\"), and the read leaves the name out, and `plant/loop` " *
              "is an assembly that exports no output face (§14.4, D-437, D-488)"
        @test message(ReadResolution(selector = "signal(\"sink\")", reason = :port_shape, path = "sink",
                                     declares = :signal)) ==
              "the read is signal(\"sink\"), and the read leaves the name out, and `sink` declares no " *
              "output port (§14.4, D-437, D-488)"
        @test message(ReadResolution(selector = "get_output(\"sink\")", reason = :port_shape, path = "sink",
                                     declares = :output_port)) ==
              "the read is get_output(\"sink\"), and the address names no output port, and `sink` " *
              "declares no output port (§14.4, D-437)"
        @test refusal(() -> series(opened(), lin_taps())) ==
              "a tap set is three read sets, not one — `series` takes its `u` or `y` list, as in " *
              "series(sim, tap_set.y), and the log keeps no state for its `x` list (§11.2, §14.10)"
        # At a primitive root the input is a root input, read with the empty path.
        @test message(ReadResolution(selector = "get_output(\"\", :δe)", reason = :input_not_output,
                                     path = "", field = :δe)) ==
              "the read is get_output(\"\", :δe), and `δe` is an *input* of the root component, " *
              "which `get_output` does not read — read it with `get_input(\"\", :δe)` (§14.4, D-517)"
        # A store selector at an assembly names the table selectors (D-517).
        @test message(ReadResolution(selector = "get_state(\"a\", :x)", reason = :assembly_path, path = "a")) ==
              "the read is get_state(\"a\", :x), and `a` is an assembly, which holds no store — a " *
              "store selector reads what a primitive keeps to itself, and a level's inputs and " *
              "outputs are read with `get_input` and `get_output` (§14.4, D-517)"
        # A missed name is undeclared in the family of its side and kind of level.
        @test message(ReadResolution(selector = "get_input(\"a\", :q)", reason = :undeclared,
                                     path = "a", field = :q, declares = :input_port, candidates = [:u])) ==
              "the read is get_input(\"a\", :q), and `a` declares no input port `q` — its input port " *
              "names are `u` (§14.4)"
        @test message(ReadResolution(selector = "get_output(\"\", :q)", mount = "m", reason = :undeclared,
                                     path = "m", field = :q, declares = :output_face, candidates = [:y])) ==
              "the read is get_output(\"\", :q), mounted at `m`, and `m` declares no output face `q` — its " *
              "output face names are `y` (§14.4)"
        @test occursin("the root component declares no input face `q`",
                       message(ReadResolution(selector = "get_input(\"\", :q)", reason = :undeclared,
                                              field = :q, declares = :input_face, candidates = [:u])))
        @test occursin("the address names no input port, which only a bare contract leaves out",
                       message(ReadResolution(selector = "get_input(\"p\")", reason = :port_shape,
                                              path = "p", declares = :input_port, candidates = [:a, :b])))
        @test startswith(message(ReadResolution(selector = "get_deriv(\"p\", :q)", reason = :deriv_at_rest)),
                         "the read is get_deriv(\"p\", :q), and it is `get_deriv` on a model or a simulation at rest")
        @test occursin("only a `TrimProblem`'s `reads` resolves one",
                       message(ReadResolution(selector = "get_deriv(\"p\", :q)", reason = :deriv_at_rest)))
        @test message(ReadResolution(label = :a, selector = "get_output(\"p\")", reason = :port_shape,
                                     path = "p", declares = :output_port, candidates = [:y, :power])) ==
              "the read labeled `a` is get_output(\"p\"), and the address names no output port, " *
              "which only a bare contract leaves out, and `p`'s are named, `y`, `power`; name the " *
              "port at the head of the address (§14.4, D-437)"
        @test message(ReadResolution(label = :a, selector = "get_output(\"\")", mount = "p",
                                     reason = :port_shape, path = "p", declares = :output_face,
                                     candidates = [:out])) ==
              "the read labeled `a` is get_output(\"\"), mounted at `p`, and the address names no output face, " *
              "which only a primitive's bare contract leaves out, and `p` is an assembly, whose " *
              "faces are named — they are `out`; name the face at the head of the address (§14.9, D-437)"
        @test message(ReadResolution(selector = "get_input(\"bp\")", reason = :port_shape, path = "bp",
                                     declares = :input_face, candidates = [:a])) ==
              "the read is get_input(\"bp\"), and the address names no input face, which only a " *
              "primitive's bare contract leaves out, and `bp` is an assembly, whose faces are named " *
              "— they are `a`; name the face at the head of the address (§14.9, D-437)"
        @test message(ConditionResolution(path = "a/b", store = :x, field = nothing,
                                          reason = :store_shape, candidates = [:q],
                                          origin = "set(x)")) ==
              "the bare `x` payload at `a/b` names a bare store's field `x`, but `x_init` there " *
              "is named, declaring `q` — name the fields it sets, `set(x = (q = …,))` " *
              "(§14.3, D-438) [set(x)]"
        @test message(ConditionResolution(path = "a/b", field = nothing, reason = :port_shape,
                                          candidates = [:a, :b], origin = "set(u)")) ==
              "the bare `u` payload at `a/b` names the face `u` of a primitive's bare `u_types`, " *
              "and the input faces there are `a`, `b` — name the faces it sets, " *
              "`set(; u = (face = …,))` (§14.2, D-437) [set(u)]"
        @test message(ConditionResolution(path = "bp", field = nothing, reason = :port_shape,
                                          candidates = [:a], role = :assembly_face,
                                          origin = "at(\"bp\") → set(u)")) ==
              "the bare `u` payload at `bp` names the face `u` of a primitive's bare `u_types`, " *
              "and `bp` is an assembly, whose input faces are named — they are `a`; name the " *
              "faces it sets, `set(; u = (face = …,))` (§14.2, D-437) [at(\"bp\") → set(u)]"
        @test occursin("`u` is an input port",
                       message(ConditionResolution(path = "a/b", store = :x, field = :u, reason = :undeclared_field,
                                                   candidates = [:q], role = :input_port, origin = "set")))
        # A face name renders in backticks as spelled, never shell-quoted.
        @test occursin("declares no input face `thr[2]`",
                       message(ReadResolution(label = :a, selector = "get_input(\"\", \"thr[2]\")",
                                              reason = :undeclared, declares = :input_face,
                                              field = Symbol("thr[2]"), candidates = [:thr])))
        @test refusal(() -> set(u = nothing)) ==
              "`set`'s `u` payload is `nothing`, which sets nothing — omit the keyword, or give " *
              "the value it sets (§14.2)"

        # An unconvertible value names its author, the condition tree.
        unconvertible(origin) = message(ConditionResolution(
            field = :p, face = :p, reason = :unconvertible, declared = Float64,
            observed = String, value = "x", origin = origin))
        @test occursin("the authored value is \"x\"::String", unconvertible("set(u).p"))
        @test endswith(unconvertible("set(u).p"), "(§14.3) [set(u).p]")

        # A primitive at the root is named as any other kind names it, never by
        # its empty path.
        failed(; kw...) = ConformanceFailure(; path = "", what = "x_deriv", kw...)
        for d in (StoreWithoutUpdate(path = "", store = :x_init),
                  EventHalfMissing(path = "", event = :snap, reason = :guard, found = "Latch"),
                  EventHalfMissing(path = "", event = :snap, reason = :not_an_event, found = "Int64"),
                  EventHalfMissing(path = "", reason = :not_a_namedtuple, found = "Nothing"),
                  UndeclaredReturnField(path = "", stage = "y_state", name = :q),
                  failed(reason = :return_type, shape = :x_init, observed = Int),
                  failed(reason = :field_set, shape = :mode, field = :k),
                  failed(reason = :field_set, shape = :x_init), failed(reason = :field_set, shape = :s_init),
                  failed(reason = :field_type, shape = :ports, field = :y, observed = Int, declared = Bool),
                  failed(reason = :field_type, shape = :mode, field = :m, observed = Int, declared = Bool),
                  failed(reason = :field_type, shape = :x_init, field = :q, observed = Int, declared = Bool),
                  failed(reason = :field_type, shape = :s_init, field = :q, observed = Int, declared = Bool),
                  GuardForm(path = "", event = :snap, localized = true, observed = Int),
                  HandlerReturnKey(path = "", event = :snap, key = :s),
                  ChatteringBudget("", :snap, 1.0, 8, 9), FiringBudget("", :snap, 1.0, 4, 5))
            @test startswith(message(d), "the root component")
        end
        @test startswith(refusal(() -> deployed(TickCounter())),
                         "deployment needs the base tick: the root component is/are unanchored")
        @test startswith(message(TrimCommitEvents(events = [("", :snap)])),
                         "boundary zero fired the root component's `snap` at the commit")
        @test startswith(message(StopRequestInvalid(path = "", site = :run!, candidates = ["a"])),
                         "`run!`'s `ignore_stop_requests` names the root component, which publishes no stop request")
        @test occursin("and this model's are the root component (§13.5)",
                       message(StopRequestInvalid(path = "a", site = :run!, candidates = [""])))

        # An unknown child is of the level searched, or of the component a
        # declaration body holds.
        unknown_child(; kw...) = message(PathResolution(; path = "a", entry = "`resolve` on `Group`",
                                                        spelling = "z", reason = :unknown_child,
                                                        segment = "z", kw...))
        @test unknown_child() == "`resolve` on `Group`: `z` names no child `z` of `a` — it has no children"
        @test unknown_child(from_body = true, candidates = ["b"]) ==
              "`resolve` on `Group`: `z` names no child `z` of the component in hand — its children are b"

        # A fail-fast site's single diagnostic renders on one line, no count.
        d = UnconnectedInput(path = "a", face = :v, declared = Float64)
        @test sprint(showerror, DiagnosticError(d)) ==
              "DiagnosticError: UnconnectedInput: " * message(d)

        # The fail-fast carrier renders its one line and then the warning's.
        fail_fast_lines =
            split(sprint(showerror, DiagnosticError(d, Diagnostic[warning])), '\n')
        @test fail_fast_lines[1] == "DiagnosticError: UnconnectedInput: " * message(d)
        @test only(fail_fast_lines[2:end]) == "  TrimCommitResiduals: " * message(warning)

        # The parameter is the policy, and the outer constructors choose it (D-222).
        @test DiagnosticError(d) isa DiagnosticError{typeof(d)}
        @test DiagnosticError([d]) isa DiagnosticError{Vector{Diagnostic}}
        @test diagnostic(DiagnosticError(d)) === d
        @test diagnostics(DiagnosticError([d])) == [d]
        # Each accessor is defined on one policy: the other is a MethodError, which
        # is how a test states which policy a throw has.
        @test_throws MethodError diagnostics(DiagnosticError(d))
        @test_throws MethodError diagnostic(DiagnosticError([d]))
        # The parameter bound is closed; Julia refuses the substitution itself.
        @test_throws TypeError DiagnosticError{Int}(1)

        # The did-you-mean list is carried, not ranked (§13.2): the
        # candidates the site had in hand are printed, and no edit distance orders
        # them.
        rendered = message(UnknownPort(entry = "wires", endpoint = :destination,
                                       path = "a/b", spelling = "a/b", port = :throtle,
                                       candidates = [:throttle, :brake]))
        @test occursin("names no `throtle`", rendered) &&
              occursin("throttle, brake", rendered)

        # The synthesis chain's miss names the face, its declared type, the
        # struct it failed on with its parameters, and both remedies: the method
        # for a type the reader owns, a wrapper for one they do not (§9.3, D-507).
        rendered = message(MissingProbeValue(face = :pilot, declared = Pair{Float64,Float64},
                                             reason = :no_method, inner = Pair{Float64,Float64}))
        @test rendered == "root input `pilot` declares `Pair{Float64, Float64}`, and the build " *
                          "synthesizes no probe value for it: a struct's probe value is its owner's " *
                          "to state — define `probe_value(::Type{Pair{Float64, Float64}})` if the " *
                          "type is yours, or wrap it in a struct of your own and define the method " *
                          "on that (§9.3)"
        # Nested, it names the struct the declared type holds.
        rendered = message(MissingProbeValue(face = :pilot, declared = @NamedTuple{p::Pair{Float64,Float64}},
                                             reason = :no_method, inner = Pair{Float64,Float64}))
        @test occursin("for it: it holds the struct `Pair{Float64, Float64}`, and a struct's probe " *
                       "value is its owner's to state — define `probe_value(::Type{Pair{Float64, " *
                       "Float64}})`", rendered)
        # A value of another type names both types and what the inner type's arm
        # called.
        rendered = message(MissingProbeValue(face = :pilot, declared = Tuple{Float64,Some{Float64}},
                                             reason = :wrong_type, inner = Some{Float64}, observed = Float64))
        @test endswith(rendered, "the value synthesized for `Some{Float64}` is a `Float64` — a " *
                                 "`probe_value` method returned it, and such a method returns a " *
                                 "value of the type it is called at (§9.3)")
        rendered = message(MissingProbeValue(face = :pilot, declared = Rational{Int},
                                             reason = :wrong_type, inner = Rational{Int}, observed = Float64))
        @test endswith(rendered, "is a `Float64` — a `probe_value` method or `zero` returned it, " *
                                 "and each returns a value of the type it is called at (§9.3)")
        # A number that is no real takes `zero` too, so the source names it.
        rendered = message(MissingProbeValue(face = :pilot, declared = ComplexF64,
                                             reason = :wrong_type, inner = ComplexF64, observed = Float64))
        @test endswith(rendered, "is a `Float64` — a `probe_value` method or `zero` returned it, " *
                                 "and each returns a value of the type it is called at (§9.3)")

        # The empty selection states the fix with the list in hand: the selector
        # named, and the faces it kept nothing of (§8.8, D-251).
        rendered = message(EmptyFaceSelection(who = "input_passthrough", path = "a/b",
                                              selector = :except, names = ["u", "v"],
                                              candidates = ["u", "v"]))
        @test startswith(rendered,
                         "`input_passthrough` at `a/b`: `except` names `u`, `v`") &&
              occursin("nothing passes through", rendered)

        # A port type is §13.2's one payload exception: the abstract entry is
        # spelled whole, parameters and all, where `_typename` would print
        # `AbstractVector{Float64}` as `AbstractArray` (§8.2).
        rendered = message(AbstractAtRoot(face = :e, paths = ["a/b"],
                                          declared = Any[AbstractVector{Float64}]))
        @test occursin("AbstractVector{Float64}", rendered) && occursin("`a/b`", rendered)

        # The port classification's two refusals, in D-252's words: the kind's own
        # two stage names, and the remedy that names `y_state`.
        rendered = message(ProducedByTwoStages(path = "a/b", ports = [:y]))
        @test occursin("`y` by `y_state` and by `y_feedthrough`", rendered)
        rendered = message(DeclaredNotProduced(path = "a/b", ports = [:y], products = [:z],
                                               state_fields = [:q]))
        @test occursin("`y_state` returns them", rendered) &&
              occursin("the stages return `z`", rendered)

        # The thread budget names the remedy: the roster plus the loop's own task
        # (§12.2).
        rendered = message(ThreadBudget(1, 2))
        @test occursin("`julia -t 3`", rendered) && occursin("(§12.2)", rendered)

        # The large log names its figure and the ways out, either part off among them (§11.2).
        rendered = message(LogMemory(9 * 2^30, 16 * 2^30))
        @test occursin("9.000 GiB", rendered) && occursin("16.000 GiB", rendered) &&
              occursin("`log_max`", rendered) && occursin("`log_signals = false`", rendered) &&
              occursin("`log_status = false`", rendered)
        unopened = Simulation(two_root_inputs(); h_max = 1//10)
        rendered = refusal(() -> init!(unopened, set(u = (a = 0.0, b = 0.0)); log_max = 2^54))
        @test occursin("`log_max`", rendered) && occursin("`log_signals = false`", rendered) &&
              occursin("`log_status = false`", rendered)
        # The trace's first page is refused by its own name. No test makes the system
        # refuse a page that small, so this one calls the refusal.
        rendered = refusal(() -> Redstone._refuse_trace(:init!))
        @test occursin("`init!` could not reserve its trace's first page", rendered) &&
              occursin("`trace = false`", rendered) && !occursin("log's storage", rendered)

        # The dead stage names the return it got and the stage it got it from.
        rendered = message(DeadStage(path = "a/b", stage = "y_state"))
        @test occursin("`(;)`", rendered) && occursin("y_state", rendered)

        # The bundle law's three classes (§5.2, §13.2): each names what would have
        # put the field in the bundle, and all three print the list in hand.
        bundle_field_message(field, reason; family = "y_state", tier = :continuous) =
            message(BundleFieldError(path = "a/b", family = family, tier = tier,
                                     field = field, legal = [:x, :t], reason = reason))
        rendered = bundle_field_message(:m, :undeclared)
        @test occursin("m_init", rendered) && occursin("{x, t}", rendered)
        rendered = bundle_field_message(:s, :wrong_tier)
        @test occursin("discrete-tier fact", rendered) && occursin("{x, t}", rendered)
        rendered = bundle_field_message(:u, :illegal_for_family)
        @test occursin("no `y_state` bundle carries", rendered) &&
              occursin("{x, t}", rendered)
        # A stage-1 port names no declaration at all, so that arm says so.
        @test occursin("produces no stage-1 port",
                       bundle_field_message(:y_x, :undeclared, family = "y_feedthrough"))

        # The frame first, the raw throw second (§13.2, D-248).
        rendered = message(UserCodeFraming(path = "a/b", fn = "y_state",
                                           bundle = [:x, :t],
                                           cause = ErrorException("boom")))
        @test occursin("y_state", rendered) && occursin("{x, t}", rendered)
        @test occursin("boom", split(rendered, "cause:")[2])
        @test occursin("read its declarations",
                       message(UserCodeFraming(path = "a/b", fn = "x_init",
                                               cause = ErrorException("boom"))))
        # A probe value's method is named as called, at its root input (§9.3).
        rendered = message(UserCodeFraming(fn = "probe_value", face = :pilot, inner = Some{Float64},
                                           cause = ErrorException("boom")))
        @test startswith(rendered, "root input `pilot`: `probe_value(::Type{Some{Float64}})` threw " *
                                   "while the build synthesized a probe value (§9.3, §13.2)")
        @test occursin("boom", split(rendered, "cause:")[2])
        # A number's `zero`, which the framework's own method calls, is named
        # as called, with the method that can replace it.
        @test message(UserCodeFraming(fn = "zero", face = :pilot, inner = Rational{Int},
                                      cause = ErrorException("boom"))) ==
              "root input `pilot`: `zero(Rational{Int64})` threw while the build synthesized a " *
              "probe value; a method `probe_value(::Type{Rational{Int64}})` can state its probe " *
              "value instead (§9.3, §13.2)\n  cause: boom"
        # A condition's conversion names the leaf it entered and the type, a
        # root input by its face and a store's field at its path (§14.3).
        @test message(UserCodeFraming(path = "", fn = "convert", store = :input, field = :in,
                                      face = :in, inner = Rational{Int},
                                      cause = ErrorException("boom"))) ==
              "root input `in`: `convert` to `Rational{Int64}` threw on the value a condition " *
              "entered (§14.3, §13.2)\n  cause: boom"
        @test startswith(message(UserCodeFraming(path = "a/b", fn = "convert", store = :s, field = :p,
                                                 inner = Rational{Int}, cause = ErrorException("boom"))),
                         "`s.p` at `a/b`: `convert` to `Rational{Int64}` threw")
        # A missing method met on a `Dual` the type does not hold: the clause says
        # what that establishes, and nothing more (§14.3).
        conversion_head(inner, culprit) =
            first(split(message(UserCodeFraming(path = "a/b", fn = "convert", store = :x, field = :p,
                                                inner = inner, cause = MethodError(Float64, (culprit,)))),
                        "\n  cause:"))
        frame = "`x.p` at `a/b`: `convert` to "
        # Where the type holds a `Dual`, the value's is of another tag or width.
        foreign = ForwardDiff.Dual{ForeignTag}(1.0, 1.0)
        @test conversion_head(D8, foreign) ==
              frame * "`$D8` threw on the value a condition entered (§14.3, §13.2); the value " *
              "carries a `Dual` of another tag or width than this type holds"
        # Where it holds none, the value's `Dual` has no place in it: a foreign
        # one at a `Float64` leaf, or the activation's own hidden by a
        # `Vector{Any}` and converted as a constant at the declared type.
        no_place = "; the value carries a `Dual`, and this type holds none. A value whose type " *
                   "does not declare its `Dual`s, such as a `Vector{Any}`, converts as a constant, " *
                   "at the declared type"
        @test conversion_head(Float64, foreign) ==
              frame * "`Float64` threw on the value a condition entered (§14.3, §13.2)" * no_place
        @test conversion_head(SVector{2,Float64}, D8(0.5)) ==
              frame * "`$(SVector{2,Float64})` threw on the value a condition entered (§14.3, §13.2)" *
              no_place
        # No clause where the culprit is no `Dual`, or a `Dual` the type holds.
        @test conversion_head(Float64, :a) == frame * "`Float64` threw on the value a condition " *
                                                    "entered (§14.3, §13.2)"
        @test conversion_head(D8, D8(0.5)) == frame * "`$D8` threw on the value a condition " *
                                                    "entered (§14.3, §13.2)"
        # A value whose `show` prints nothing spells as a placeholder.
        @test _value_spelling(QuietValue()) == "<shows nothing>"
        # Under a component, its code called the chain, at its path.
        @test startswith(message(UserCodeFraming(path = "a/b", fn = "zero", inner = Rational{Int},
                                                 cause = ErrorException("boom"))),
                         "`a/b`: `zero(Rational{Int64})` threw while the component's code called " *
                         "the probe-value chain; a method `probe_value(::Type{Rational{Int64}})` " *
                         "can state its probe value instead (§9.3, §13.2)")
        # Each cause of a port type that is not isbits names the type at fault,
        # its position below the top of the entry, and the remedy (§4.3, D-507,
        # D-518). At the top of the entry the type is named once.
        @test message(IllegalPortType(path = "a/b", site = :port, name = :y,
                                      declared = Tuple{Float64,Char}, reason = :primitive,
                                      position = "[2]")) ==
              "`a/b`: port `y` declares Tuple{Float64, Char}, which holds `Char` at `[2]`, a " *
              "primitive type that is neither a real nor an enum, and a port value is isbits — " *
              "carry the value as a real or an enum, a character as its code point `UInt32(c)` (§4.3)"
        @test message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = Char,
                                      reason = :primitive, position = "")) ==
              "`a/b`: port `y` declares Char, which is a primitive type that is neither a real " *
              "nor an enum, and a port value is isbits — carry the value as a real or an enum, a " *
              "character as its code point `UInt32(c)` (§4.3)"
        @test message(IllegalPortType(path = "", site = :root_input, name = :in,
                                      declared = Tuple{Float64,typeof(sin)},
                                      reason = :function, position = "[2]")) ==
              "the root component: root input `in` declares Tuple{Float64, typeof(sin)}, which " *
              "holds `typeof(sin)` at `[2]`, a function type, and a port value is isbits — pass a " *
              "callable struct that does not subtype `Function`, or hold the function on the " *
              "component instance (§4.3)"
        @test message(IllegalPortType(path = "", site = :root_input, name = :in, declared = Symbol,
                                      reason = :symbol, position = "")) ==
              "the root component: root input `in` declares Symbol, which is a `Symbol`, and a " *
              "port value is isbits — an enum is the label that replaces it (§4.3)"
        @test message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = BigFloat,
                                      reason = :big_real, position = "")) ==
              "`a/b`: port `y` declares BigFloat, which is a `Real` that is not isbits, and a port " *
              "value is isbits — use an isbits number type (§4.3)"
        @test message(IllegalPortType(path = "a/b", site = :face, name = :q,
                                      declared = @NamedTuple{v::Union{Nothing,Float64}},
                                      reason = :not_concrete, position = "v")) ==
              "`a/b`: input face `q` declares @NamedTuple{v::Union{Nothing, Float64}}, which holds " *
              "`Union{Nothing, Float64}` at `v`, a type that is not concrete, and a port value is " *
              "isbits — declare a concrete type, and carry an optional value as a flag beside it " *
              "or a `NaN` (§4.3)"
        @test message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = Looped,
                                      reason = :recursive, position = "w.inner")) ==
              "`a/b`: port `y` declares $(Looped), which holds `$(Looped)` at `w.inner`, a type that " *
              "holds a field of its own type, or nests its own name more than 32 deep, and a port " *
              "value is isbits — use a static array of " *
              "fixed capacity and a count, or an index in place of the nested value (§4.3)"
        # An abstract input entry is refused as a function type alone, named once.
        @test message(IllegalPortType(path = "a/b", site = :face, name = :f, declared = Function,
                                      reason = :function, position = "")) ==
              "`a/b`: input face `f` declares Function, which is a function type, and a port " *
              "value is isbits — pass a callable struct that does not subtype `Function`, or " *
              "hold the function on the component instance (§4.3)"
        # A `Dual` at a pinned leaf has one honest cause (§8.2, D-263).
        @test endswith(message(ConformanceFailure(path = "a/b", what = "y_state", reason = :field_type,
                                                  shape = :ports, field = :q, observed = D8,
                                                  declared = Float64, activation = D8)),
                       "declared Float64 — if this leaf participates in differentiation, remove " *
                       "its `Pinned`")
        # A whole static array that is no `SArray` is a struct to the tap, read
        # down to a scalar field, never split by index steps (§14.10, D-507).
        rendered = message(TapResolution(label = :r, selector = "get_output(\"a/b\", :pose)",
                                         reason = :vector_tap, tap = :y, path = "a/b",
                                         field = :pose, declared = Pose3))
        @test endswith(rendered, "— a tap is one scalar, so step to a scalar field with `.name` " *
                                 "and index steps, one tap per scalar (§14.10, D-276)")
        # A leaf that holds no `Real` a step reaches has no tap: an enum, and an
        # `SArray` or a struct of enums. An `SArray` of structs is read down to a
        # field, not split by index alone.
        no_tap = "— a tap is one scalar, and no step reaches a `Real` inside it, so it has " *
                 "no tap (§14.10, D-276)"
        for (tap, declared) in ((:y, SVector{2,Gear}), (:u, SVector{2,Gear}),
                                (:y, @NamedTuple{g::Gear, s::StopFlag}), (:y, Gear))
            @test endswith(message(TapResolution(label = :r, selector = "get_output(\"a/b\", :h)",
                                                 reason = :vector_tap, tap = tap, path = "a/b",
                                                 field = :h, declared = declared)), no_tap)
        end
        rendered = message(TapResolution(label = :r, selector = "get_output(\"a/b\", :ps)",
                                         reason = :vector_tap, tap = :y, path = "a/b",
                                         field = :ps, declared = SVector{2,GearState{Float64}}))
        @test endswith(rendered, "— a tap is one scalar, so step to a scalar field with `.name` " *
                                 "and index steps, one tap per scalar (§14.10, D-276)")
        # A seeded tap steps into a struct as a `y` tap does, so its remedy is
        # the same (§14.10).
        rendered = message(TapResolution(label = :r, selector = "get_input(\"\", :pose)",
                                         reason = :vector_tap, tap = :u, field = :pose, declared = Pose3))
        @test endswith(rendered, "— a tap is one scalar, so step to a scalar field with `.name` " *
                                 "and index steps, one tap per scalar (§14.10, D-276)")
        # A leaf that does not follow the scalar names the part that keeps its
        # type, or the root input's whole type, and a real of another type its own.
        rendered = message(TapResolution(label = :r, selector = "get_input(\"\", \"in.c\")",
                                         reason = :unseedable, tap = :u, field = :in, leaf = "in.c",
                                         step = ".c", declared = FixedField{Float64}))
        @test occursin("FixedField{Float64}` fixes the type of `.c`, which stays as declared at the " *
                       "seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type " *
                       "parameter carries to the scalar (§14.10)", rendered)
        # A slot fixed inside a tuple names the struct that holds the tuple and
        # every step from it.
        rendered = message(TapResolution(label = :r, selector = "get_input(\"\", \"in.t[2]\")",
                                         reason = :unseedable, tap = :u, field = :in, leaf = "in.t[2]",
                                         step = ".t[2]", declared = FixedInside{Float64}))
        @test occursin("FixedInside{Float64}` fixes the type of `.t[2]`, which stays as declared at the " *
                       "seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type " *
                       "parameter carries to the scalar (§14.10)", rendered)
        rendered = message(TapResolution(label = :r, selector = "get_input(\"\", \"in.x\")",
                                         reason = :unseedable, tap = :u, field = :in, leaf = "in.x",
                                         declared = UnitFV))
        @test occursin("UnitFV` fixes the type of root input `in`, which stays as declared at the " *
                       "seeded scalar, so no leaf of it takes a seed — a seed enters a `Float64` leaf " *
                       "a type parameter carries to the scalar (§14.10)", rendered)
        rendered = message(TapResolution(label = :r, selector = "get_input(\"\", \"in.s\")",
                                         reason = :unseedable, tap = :u, field = :in, leaf = "in.s",
                                         declared = Float32))
        @test endswith(rendered, "the leaf it names is declared Float32, which no seed enters — a seed " *
                                 "is a `Float64` direction written into one slot, and only a `Float64` " *
                                 "leaf that follows the scalar takes one (§14.10)")
        # A tuple takes an index step, one index (§14.4).
        rendered = message(ReadResolution(label = :r, selector = "get_output(\"\", \"t[1,1]\")",
                                          reason = :index_arity, field = :t, leaf = "t[1,1]",
                                          step = "[1,1]", declared = Tuple{Float64,Float64}))
        @test endswith(rendered, "`[1,1]` gives two indices to `Tuple{Float64, Float64}`, which takes one (§14.4, D-276)")
        # A non-empty `u` prints the synthesized inputs beside the bundle.
        @test occursin("inputs (in = 0.0,)",
                       message(UserCodeFraming(path = "a/b", fn = "y_feedthrough",
                                               bundle = [:u, :t], inputs = "(in = 0.0,)",
                                               cause = ErrorException("boom"))))

        # A read miss that is name-shaped prints the list the site had in hand.
        rendered = message(ReadResolution(label = :alt, selector = "get_output(\"p\", :nope)",
                                          reason = :undeclared, path = "p", field = :nope,
                                          declares = :output_port, candidates = [:power, :y]))
        @test occursin("its output port names are `power`, `y`", rendered)
        # A store selector under a table source names the remedy (§14.4).
        rendered = message(ReadResolution(label = :q, selector = "get_state(\"p\", :q)",
                                          reason = :store_selector, path = "p", field = :q))
        @test startswith(rendered, "the read labeled `q` is get_state(\"p\", :q), and it is a " *
                                   "*store* selector") &&
              occursin("the remedy is to declare the field public", rendered)
        # A value that is no read set is shown a read `gather` takes on every source.
        @test endswith(refusal(() -> series(opened(), (q = 1.0,))),
                       "wrap the labeled selectors in `reads(…)`: reads(name = get_output(\"path\", :port), …) " *
                       "(§14.4, §14.7)")
        # A read set's misuse lists the five selectors (§14.4, D-490).
        @test endswith(refusal(() -> reads(r = 1)),
                       "get_state / get_deriv / get_mode / get_input / get_output (§14.4)")
        # A mode's refusal names the output port as its one way into the log (D-490).
        @test message(ReadResolution(label = :p, selector = "get_mode(\"p\", :phase)",
                                     reason = :store_selector, path = "p", field = :phase,
                                     declares = :mode_field)) ==
              "the read labeled `p` is get_mode(\"p\", :phase), and it is a *store* selector — the " *
              "store selectors resolve only against live stores, and this reader reads a published " *
              "snapshot, which deliberately carries none; a mode reaches the log only through an " *
              "output port, so the remedy is to declare one that returns the mode and read it " *
              "(§14.4, §11.2, D-490)"
        # A tap-set refusal names the tap the read sits in (§14.10).
        rendered = message(TapResolution(label = :r, selector = "get_deriv(\"a/b\", :q)",
                                         reason = :tap_kind, tap = :x, path = "a/b", list = :x))
        @test occursin(" (tap `x`)", rendered)
        # Each list names what it takes, and a binding's reads what they may hold,
        # in the family's own names (D-517).
        @test endswith(message(TapResolution(label = :r, selector = "get_output(\"\", :y)", reason = :tap_kind,
                                             tap = :y, path = "", list = :u)),
                       "sits in the tap list `u`, which takes `get_input` alone — membership is closed " *
                       "per list (§14.10, D-272)")
        @test occursin("which takes `get_output` alone",
                       message(TapResolution(label = :r, selector = "get_input(\"\", :u)", reason = :tap_kind,
                                             tap = :u, path = "", list = :y)))
        @test endswith(refusal(() -> rostered(BadReadsEntry())),
                       "must be read selectors — get_input or get_output (§14.4) — got Float64")

        # The forgotten import (§8.1, D-246) states its fix as the line to paste,
        # spelled for exactly the names the module shadowed.
        rendered = message(DeclarationShadowed(path = "a/b", parent_module = "Main.MyModel",
                                               names = [:x_init, :y_types]))
        @test occursin("import Redstone: x_init, y_types", rendered)

        # `(;)` as a store (§8.2) names the new spelling for the store at fault.
        rendered = message(EmptyStore(path = "a/b", store = :x_init))
        @test occursin("`x_init` returns `(;)`, a retired spelling", rendered)
        @test occursin("x_init(::C) = nothing", rendered)
        @test occursin("s_init(::C) = nothing", message(EmptyStore(path = "a/b", store = :s_init)))
        @test occursin("defines no `m_init`, or returns `nothing`",
                       message(EmptyStore(path = "a/b", store = :m_init)))

        # A bare store's field is its letter, rendered as any field (§8.2, D-438).
        bare_renderings = [
            message(IllegalStateLeaf(path = "a/b", name = :x, declared = Int,
                                     reason = :mode_value)),
            message(IllegalStoreField(path = "a/b", store = :s_init, name = :s,
                                      declared = String, reason = :mutable, position = "")),
            message(ConformanceFailure(path = "a/b", what = "x_deriv", reason = :field_type,
                                       shape = :x_init, field = :x, observed = Int,
                                       declared = Float64, activation = Float64)),
            message(ConformanceFailure(path = "a/b", what = "s_update", reason = :field_type,
                                       shape = :s_init, field = :s, observed = Float64,
                                       declared = Int)),
            message(ConditionResolution(path = "a/b", store = :x, field = :x,
                                        reason = :unconvertible, declared = Float64,
                                        observed = String, value = "x", origin = "set(x)")),
            message(NonfiniteState(path = "a/b", leaf = "x", value = NaN, t = 0.1)),
            message(TapResolution(label = :r, selector = "get_state(\"a/b\")",
                                  reason = :discrete_state, tap = :x, path = "a/b", field = :s)),
        ]
        @test !any(r -> occursin("``", r) || occursin("x.`", r) || occursin("b/`", r),
                   bare_renderings)
        @test startswith(bare_renderings[1], "`a/b`: `x_init` field `x::Int64` is not a " *
                                             "continuous state")
        # A store field answers to the causes of a port type, and its message
        # gives the cause's remedy (§7.3, D-519).
        @test bare_renderings[2] ==
              "`a/b`: `s_init` field `s::String` is a mutable type, which a store refuses as a " *
              "port does (§7.3) — use a static array, or one of fixed capacity beside a count, " *
              "and hold bulk data on the instance of each component that queries it (§4.3, §4.4)"
        @test message(IllegalStoreField(path = "a/b", store = :m_init, name = :tag,
                                        declared = @NamedTuple{c::Char}, reason = :primitive,
                                        position = "c")) ==
              "`a/b`: `m_init` field `tag::@NamedTuple{c::Char}` holds `Char` at `c`, a primitive " *
              "type that is neither a real nor an enum, which a store refuses as a port does " *
              "(§7.3) — carry the value as a real or an enum, a character as its code point " *
              "`UInt32(c)` (§4.3)"
        @test occursin("derivative field `x` is Int64, state field is Float64 — an integer literal",
                       bare_renderings[3])
        @test occursin("s_update field `s` is Float64, state field is Int64", bare_renderings[4])
        @test startswith(bare_renderings[5], "`x.x` at `a/b` takes Float64")
        @test startswith(bare_renderings[6], "`a/b`: state leaf `x` is NaN")
        @test occursin("at t = 0.1, the end of a substep —", bare_renderings[6])
        @test occursin("a tap on its store `s.s` could only", bare_renderings[7])

        # A named payload against a bare store is the ordinary undeclared field,
        # its candidate the letter (§14.3, D-438).
        rendered = message(ConditionResolution(path = "a/b", store = :m, field = :fired,
                                               reason = :undeclared_field, candidates = [:m],
                                               origin = "set(m).fired"))
        @test occursin("`m.fired` at `a/b` is not declared — `m_init` at `a/b` declares `m`", rendered)

        # A named head against a bare state is the ordinary miss, its candidate
        # the letter (§14.4, D-438).
        rendered = message(ReadResolution(label = :q, selector = "get_state(\"p\", :q)",
                                          reason = :undeclared, path = "p", field = :q,
                                          declares = :state_field, candidates = [:x]))
        @test occursin("`p` declares no state field `q` — its state field names are `x`", rendered)

        # The walk clause's hint on the input side (§8.2, §14.10, D-236, D-263,
        # D-266) states both fixes by name.
        rendered = message(WalkingFaceAtFrozenEntry(path = "c", face = :u,
                                                     producer_path = "src",
                                                     producer_port = :val, leaf = "",
                                                     declared = Float64, observed = Marker))
        @test occursin("remove the entry's `Pinned` if the consumer promotes or can supply its " *
                       "own derivative by a local rule", rendered) &&
              occursin("feed it from a non-walking source, such as `Freeze`, if the freeze is " *
                       "genuine (§6.1, §8.2, §14.10)", rendered)

        # A walked entry whose parameters cannot follow the scalar names
        # `Pinned` as the cure (§8.2).
        rendered = message(IllegalPortType(path = "a/b", site = :face, name = :q,
                                           declared = Diagonal{Float64,Vector{Float64}},
                                           reason = :scalar_bound))
        @test startswith(rendered, "`a/b`: input face `q` declares") &&
              occursin("cannot retype: a bound among its type parameters refuses the scalar", rendered) &&
              occursin("widen it to admit any `Real` and the entry walks", rendered) &&
              occursin("otherwise mark the entry `Pinned`", rendered)
        # A producer that does not follow the scalar, at an abstract entry that
        # walks, is the walk clause's other direction, chosen by the entry: a
        # pinned type that cannot follow it, or one with no scalar parameter, on
        # a wire as at a root input (§6.1, D-236, D-506).
        for observed in (Diagonal{Float64,Vector{Float64}}, Pose3)
            rendered = message(WalkingFaceAtFrozenEntry(path = "b", face = :q, producer_path = "a",
                                                         producer_port = :o, leaf = nothing,
                                                         declared = AbstractMatrix{Marker},
                                                         observed = observed))
            @test occursin("which walks with the activation, but `a/o` declares ", rendered) &&
                  occursin(" there, a type that does not follow the scalar — mark the entry " *
                           "`Pinned`, or declare it so that this type satisfies it at every " *
                           "activation (§6.1, §8.2, D-506)", rendered)
            # At a root input the type comes from its concrete consumers.
            rendered = message(WalkingFaceAtFrozenEntry(path = "d", face = :q, producer_path = "",
                                                         producer_port = :in, leaf = nothing,
                                                         declared = AbstractMatrix{Marker},
                                                         observed = observed))
            @test startswith(rendered, "`d/q` is declared") &&
                  occursin("which walks with the activation, but root input `in` takes ", rendered) &&
                  occursin(" from its concrete consumers, a type that does not follow the scalar — " *
                           "mark the entry `Pinned`, or declare it", rendered)
        end
        # The entry walks where the marker sits among its parameters, at any
        # depth and in a variadic tail; `retype` enters no `Union`, `UnionAll`
        # or bare `Vararg`.
        @test _entry_walks(Tuple{Vararg{Marker}}) && _entry_walks(Tuple{Vararg{Marker,2}}) &&
              _entry_walks(AbstractVector{SVector{2,Marker}})
        @test !_entry_walks(Tuple{Vararg}) && !_entry_walks(Union{Marker,Nothing}) &&
              !_entry_walks(AbstractVector{<:Real})
        # The abstract arm's walking producer keeps the frozen entry's text.
        @test occursin("frozen, but", message(WalkingFaceAtFrozenEntry(
            path = "b", face = :q, producer_path = "a", producer_port = :o, leaf = nothing,
            declared = AbstractVector{Float64}, observed = SVector{3,Marker})))

        # A stop request out of place (§13.5, D-316) says what a request is and
        # where it belongs: a port of its own, and the control plane for an
        # operator's stop.
        rendered = message(IllegalPortType(path = "a/b", site = :port, name = :status,
                                           declared = @NamedTuple{flag::StopFlag, x::Float64},
                                           reason = :stop_flag_nested))
        @test startswith(rendered, "`a/b`: port `status` declares") &&
              occursin("nests a `StopFlag`", rendered) &&
              occursin("a port of its own", rendered)
        rendered = message(IllegalPortType(path = "", site = :root_input, name = :stop,
                                           declared = StopFlag, reason = :stop_flag_at_root))
        @test startswith(rendered, "the root component: root input `stop` carries a `StopFlag`") &&
              occursin("never an operator's", rendered) && occursin("`stop!`", rendered)

        # A value where a type goes (§8.2) is shown as written, and the remedy
        # names the three shapes it was mistaken for.
        rendered = message(IllegalPortType(path = "a/b", site = :face, name = :v,
                                           declared = (Float64, Bool), reason = :not_a_type))
        @test startswith(rendered, "`a/b`: input face `v` declares (Float64, Bool), which is no type")
        @test occursin("one named entry per port", rendered) && occursin("written as its type", rendered)
        @test occursin("`(;)` or left undeclared", rendered)
        @test startswith(message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = nothing,
                                                 reason = :not_a_type)),
                         "`a/b`: port `y` declares nothing, which is no type")

        # The cycle's one form (§5.5, §13.8, D-493), over a constructed value: the
        # cluster's wires read as one loop, then every exit, the delay with its
        # tier caveat and the ladder's two remedies, and no verdict.
        @test message(AlgebraicCycle(members = ["plant", "sum", "ctl"],
                                     wires = [("plant", :power) => ("sum", :b),
                                              ("sum", :e) => ("ctl", :e),
                                              ("ctl", :out) => ("plant", :u)])) ==
              "algebraic loop among `plant`, `sum`, `ctl`: " *
              "plant/power → sum/b, sum/e → ctl/e, ctl/out → plant/u. " *
              "Break it with a state, a `y_state` port, or a `UnitDelay`, which makes the " *
              "signal discrete, sampled every base tick and held in between (§5.5). If a " *
              "member's `y_feedthrough` does not read its input on the loop, mark that " *
              "input `NoFeedthrough` in `u_types`. If it reads that input only for an " *
              "output off the loop, split or refactor that member (§5.4, §8.2)"
        # A read of a face the mark withholds names the mark and what the stage receives.
        @test message(BundleFieldError(path = "a/b", family = "y_feedthrough", tier = :discrete, field = :v,
                                       legal = [:r, :y], reason = :no_feedthrough)) ==
              "`a/b`: `y_feedthrough` reads `v`, which a `NoFeedthrough` mark in `u_types` withholds " *
              "from every output stage — it receives {r, y}. Drop the mark if an output needs the " *
              "input (§5.2, §8.2)"
        @test occursin("belongs on a `u_types` entry",
                       message(IllegalPortType(path = "a", site = :port, name = :y,
                                               declared = NoFeedthrough{Float64}, reason = :mark_on_port)))
        @test endswith(message(IllegalPortType(path = "a", site = :face, name = :v,
                                               declared = Pinned, reason = :marker_without_type)),
                       "a marker with no one type under it — a marker wraps the entry's type, " *
                       "as in `NoFeedthrough{Float64}` (§8.2)")

        # The checkpoint's kinds read for both doors, `restore!` and replay's entry
        # pass, since the kind carries no operation (D-274): the checkpoint, never
        # the replay, is the subject of every arm both doors raise.
        rendered = message(CheckpointMismatch(what = :scalar, expected = Float64, found = D8))
        @test startswith(rendered, "the checkpoint was taken on a `Model{Float64}`")
        @test occursin("the target is a `Model{", rendered) && !occursin("replay:", rendered)
        rendered = message(CheckpointMismatch(what = :deployment, name = :h_max, expected = 0.1,
                                              found = 0.05))
        @test startswith(rendered, "the checkpoint was taken at `h_max` = 0.1 and this " *
                                   "simulation is bound at 0.05")
        rendered = message(CheckpointMismatch(what = :root_input, expected = [:a],
                                              found = [:a, :b]))
        @test occursin("the checkpoint's table holds a cell per face", rendered)
        @test !occursin("boundary zero", rendered)
        rendered = message(CheckpointMismatch(what = :layout, name = :paths, expected = ["a"],
                                              found = ["a", "b"]))
        @test occursin("when the checkpoint was taken", rendered)
        @test !occursin("boundary zero", rendered)
        # A row or a scope of the root itself is named as one, not as a parameter.
        for (what, named) in ((:schedule, "the schedule row for"), (:scope, "the rate scope at"))
            @test startswith(message(CheckpointMismatch(what = what, name = :D, expected = 1, found = 2)),
                             "$named the root component was taken with `D` = 1 and this deployment binds 2")
        end
        # The positional copy's three facts: a component's `x` type, a port's
        # cell, its type and offsets or its absence, and the events in the
        # priors' order.
        rendered = message(CheckpointMismatch(what = :layout, path = "a", name = :x,
                                              expected = @NamedTuple{θ::Float64, ω::Float64},
                                              found = @NamedTuple{ω::Float64, θ::Float64}))
        @test startswith(rendered, "the `a`'s `x` type was " *
                                   "@NamedTuple{θ::Float64, ω::Float64} when the checkpoint " *
                                   "was taken and is @NamedTuple{ω::Float64, θ::Float64} here")
        rendered = message(CheckpointMismatch(what = :port, path = "a", name = :q,
                                              expected = (Float64, (0,)), found = nothing))
        @test startswith(rendered, "the cell of `a`'s port `q` was a Float64 cell at offsets " *
                                   "(0,) when the checkpoint was taken and is absent here")
        rendered = message(CheckpointMismatch(what = :layout, name = :events,
                                              expected = [("a", :low)],
                                              found = [("a", :high), ("a", :low)]))
        @test startswith(rendered, "the event list, `(path, name)` in the priors' order, was " *
                                   "[(\"a\", :low)] when the checkpoint was taken and is " *
                                   "[(\"a\", :high), (\"a\", :low)] here")
        # A replay's `from` stands on the recording's clock, its origin and its span,
        # and a record at one of the recording's drains.
        rendered = message(CheckpointMismatch(what = :clock, name = :t₀, expected = 0.0,
                                              found = 0.05))
        @test startswith(rendered, "replay: the recording's origin is t₀ = 0.0 and that of the " *
                                   "checkpoint given as `from` is 0.05")
        @test occursin("the one clock both share", rendered)
        rendered = message(CheckpointMismatch(what = :clock, name = :t, expected = (0.0, 0.8),
                                              found = 0.9))
        @test startswith(rendered, "replay: the checkpoint given as `from` stands at t = 0.9, " *
                                   "outside the recording, which runs from t = 0.0 to 0.8")
        rendered = message(CheckpointMismatch(what = :record, name = :harness,
                                              expected = (0.0, 0.7), found = 9.9))
        @test startswith(rendered, "replay: harness's record is stamped t = 9.9, which is outside " *
                                   "the recording's drains, from t = 0.0 to 0.7 — ")
        rendered = message(CheckpointMismatch(what = :record, name = :harness,
                                              expected = (0.0, nothing), found = 0.1))
        @test startswith(rendered, "replay: harness's record is stamped t = 0.1, which is outside " *
                                   "the recording's drains, of which it has none — ")
        # A refused scalar is named, then the two the door admits.
        rendered = refusal(() -> Model(standalone.deployment, Float32))
        @test startswith(rendered, "`Model` at scalar `Float32` — a model admits `Float64`")
        rendered = refusal(() -> Model(standalone.deployment; chunk_size = -1))
        @test startswith(rendered, "`chunk_size` must be an integer ≥ 1")
        @test occursin("got -1", rendered)
        rendered = refusal(() -> init!(standalone, set(u = (a = 0.0, b = 0.0)); t0 = NaN))
        @test startswith(rendered, "`t0` must be an exact time")
        @test occursin("got NaN", rendered)
        rendered = refusal(() -> run!(opened(); ignore_stop_requests = "nope"))
        @test startswith(rendered, "`ignore_stop_requests` must be `:all` or an iterable")
        @test occursin("got \"nope\"", rendered)
        for (method, name) in ((BS3, "BS3"), (DP5, "DP5"), (Rodas5P, "Rodas5P"))
            rendered = refusal(() -> method(; reltol = -1.0))
            @test startswith(rendered, "`reltol` must be a positive finite real, a tolerance of `$name`")
            @test occursin("got -1.0", rendered)
        end
        # An instant no step crosses is a finite real, alone or in an iterable (§12.6).
        for (land_at, shown) in ((NaN, "NaN"), ("x", "\"x\""), ([0.1, Inf], "[0.1, Inf]"))
            rendered = refusal(() -> init!(opened(), set(u = (a = 0.0, b = 0.0)); land_at))
            @test startswith(rendered, "`land_at` must be a finite real or an iterable of them")
            @test occursin("got $shown", rendered)
        end
        rendered = refusal(() -> step!(standalone; land_at = NaN))
        @test startswith(rendered, "`land_at` must be a real other than NaN")
        @test occursin("got NaN", rendered)
        # A model is read and stepped while consistent alone, and the refusal names
        # the two calls that establish it.
        for op in (:checkpoint, :step!)
            rendered = message(ServiceLifecycle(op = op, status = :inconsistent, legal = [:consistent]))
            @test startswith(rendered, "`$op` on a model that is not consistent — it takes a model " *
                                       "whose stores hold a settled boundary, which `init!` or " *
                                       "`restore!` establishes")
        end
        rendered = refusal(() -> Simulation(standalone))
        @test startswith(rendered, "`Simulation` was given a consistent model, whose settled " *
                                   "state the first door would overwrite unseen")
        # A read through a running simulation points to the snapshot where one serves it.
        mid_run(op) = message(ServiceLifecycle(op = op, status = :running,
                                               legal = [:built, :initialized, :stopped, :errored]))
        @test mid_run(:signal) ==
              "`signal` is a stopped-sim operation and the simulation is running — the loop owns " *
              "the stores between drains; read the published snapshot instead, " *
              "`signal(latest(sim), …)` (§11.3, §12.5, §12.6)"
        # The four reads freeze no roster, and the other operations keep its reason.
        @test !any(op -> occursin("roster", mid_run(op)), (:signal, :state, :gather, :modes))
        @test occursin("the roster is frozen per run", mid_run(:series)) &&
              occursin("the roster is frozen per run",
                       message(ServiceLifecycle(op = :attach!, status = :running, legal = [:built])))
        @test endswith(mid_run(:gather), "; read the published snapshot instead, `gather(latest(sim), …)` " *
                                         "(§11.3, §12.5, §12.6)")
        @test !occursin("latest", mid_run(:state)) && !occursin("latest", mid_run(:modes)) &&
              !occursin("latest", mid_run(:series))

        # On a built simulation every refusal names the calls that open a run (§12.6).
        for (op, legal) in ((:run!, [:initialized]), (:checkpoint, [:initialized, :stopped]),
                            (:trace, [:initialized, :stopped, :errored]))
            rendered = message(ServiceLifecycle(op = op, status = :built, legal = legal))
            @test startswith(rendered, "`$op` before `init!`") && occursin("`restore!`", rendered)
        end

        # A roster change in an open run names the pair that closes it (§11.3, D-522).
        rendered = message(ServiceLifecycle(op = :detach!, status = :initialized, legal = [:built, :stopped]))
        @test startswith(rendered, "`detach!` while the simulation is `initialized`") &&
              occursin("`stop!(sim)` then `step!(sim)`", rendered) &&
              occursin("`init!`", rendered) && occursin("`restore!`", rendered)

        # Every report names the trait at fault (§11.6).
        for (b, traits) in ((NoEnum(), ("is_input",)), (Unwritten(), ("is_output",)),
                            (NoSides(), ("is_input", "is_output")),
                            (Sourceless(), ("is_greedy", "is_input")),
                            (GreedyPlus(), ("is_greedy",)), (Drifted(), ("is_input",)),
                            (ReadsUndeclared(), ("is_output",)))
            rendered = refusal(() -> rostered(b))
            @test all(trait -> occursin("`$trait`", rendered), traits)
        end

        # The shortfall with the list in hand, and that nothing was written.
        rendered = message(UninitializedInputs(op = :init!, faces = [:u, :e]))
        @test occursin("`init!`", rendered) && occursin("`u`, `e`", rendered)
        @test occursin("nothing was written", rendered)

        # A `logged`-policy warning renders like a carrier line — the kind name, then
        # the message — because it never gets a `showerror` to lead it (D-214). The
        # rendering is `logline`; `logged` is the snapshot accessor (§11.4).
        d = TrimCommitResiduals(residuals = [(:torque, 1.0, 0.5)])
        @test logline(d) == "TrimCommitResiduals: " * message(d)
        @test startswith(logline(d), "TrimCommitResiduals: ") && severity(d) === :warning
        @test all(occursin(message(d)), ("`x_projection`", "a commit-fired handler", "a discrete output"))
        d = TrimCommitChecks(checks = [(:EAS, 0.3, 0.1)])
        @test logline(d) == "TrimCommitChecks: " * message(d)
        @test startswith(logline(d), "TrimCommitChecks: ") && severity(d) === :warning
    end
end

function test_diagnostics()
    diagnostics_channel()
    diagnostics_kind_set()
end
