# Shared fixture: the replay-loop and discarded-staging sections both attach a
# `Nudge`.

# A device that stages once from its own task and departs (§12.4(6)'s voluntary
# exit): deterministic in *what* it stages — which is what a replay test can
# assert — never in when, the step a wall-clock task reaches being exactly the
# scheduler-determined timing §11.1 indicts.
mutable struct Nudge <: AbstractDevice
    face::String
    v::Float64
end
loop(dev::Nudge, handle) = (stage!(handle, dev.face => dev.v); nothing)


# --- the input trace (§11.5, increment 23) --------------------------------------
# The header, the checkpoint `init!` takes at the end of boundary zero, and one
# sparse record per drained batch behind it: what replay (§12.7) consumes, and
# the primary record the log is derived from (D-038). The fixtures live at top
# level for `code_rules.md`'s local-scope reason.

# Three root inputs, so a record's *position* against the writer's schema is a
# fact worth asserting rather than a coincidence at width one.
three_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0), g = Gain(2.0));
                            input_wires = ("a" => "s/a", "b" => "s/b", "c" => "g/e"))

# A model whose boundary-zero sequence moves both discrete state homes (§14.5):
# the trigger's guard holds in the authored state and fires at `t₀`, and the
# integrator's due `s_update` runs there too. What the header must hold is what
# both left behind (D-274).
boundary_movers() = Group((; t = Trigger(0.5), d = DiscreteAccumulator(1.0));
                          input_wires = ("sig" => "t/sig", "e" => "d/e"))

# One record's face, resolved the way a consumer resolves it: through the
# writer's schema in the header (§11.5).
recorded_faces(trc, batch::TraceBatch) =
    Symbol[last(trc.schemas[batch.writer])[i] for (i, _) in batch.entries]

# The root-input cells a checkpoint's table holds, face by face, read through the
# layout's addresses: the values the header records (§11.5, D-038).
table_inputs(sim, cp::Checkpoint) =
    Pair{Symbol,Any}[f => gather_cell(cp.state.table, sim.model.executor.act.layout.addr[("", f)])
                     for (f, _) in sim.model.executor.act.layout.root_inputs]

function trace_recording()
    @testset "one sparse record per drained batch, against the writer's schema (§11.5, D-176)" begin
        sim = Simulation(three_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        trc = trace(sim)
        @test isempty(trc.batches) && trc.last_drain === nothing && trc.last_boundary === 0.0

        stage!(sim, "b" => 1.0)
        step!(sim)
        trc = trace(sim)
        batch = only(trc.batches)
        @test batch.t === 0.0                      # the drain's clock, the start of the step
        @test batch.writer == 1                    # the harness writer, sole writer here
        @test first(trc.schemas[batch.writer]) == "harness"
        (position, v) = only(batch.entries)        # sparse: the touched position alone
        @test position == 2 && v === 1.0       # `b` is position 2 of {a, b, c}
        @test recorded_faces(trc, batch) == [:b]
        @test trc.last_drain === 0.0 && trc.last_boundary === 0.1

        # A step nobody staged into records nothing and still moves both times,
        # which say how far the recording ran.
        step!(sim)
        trc = trace(sim)
        @test length(trc.batches) == 1 && trc.last_drain === 0.1 && trc.last_boundary === 0.2

        # A merged batch is recorded once, coalesced (§11.4): the drain is where the
        # conversion happens because the drained tuple is the coalesced truth.
        stage!(sim, "a" => 1.0)
        stage!(sim, "c" => 2.0, "a" => 3.0)
        step!(sim)
        batch = last(trace(sim).batches)
        @test batch.t === 0.2 && recorded_faces(trace(sim), batch) == [:a, :c]
        @test [v for (_, v) in batch.entries] == [3.0, 2.0]

        # The quiet step stays free: the trace's last drain is one field write,
        # and nothing is recorded where nothing was drained (§11.1, D-260).
        drain!(sim)
        @test allocated_bytes(drain!, sim) == 0
    end

    @testset "the header is the post-sequence checkpoint (§11.5, §12.6, D-274)" begin
        sim = Simulation(boundary_movers(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (sig = 1.0, e = 2.0)))
        header = trace(sim).header
        @test header isa Checkpoint
        # `flat.paths` is ["t", "d"]: boundary zero has fired the trigger's guard
        # and run the integrator's due `s_update`, and the header holds both.
        @test header.state.m == Any[(state = FIRED, count = 1), nothing]
        @test header.state.s == Any[nothing, (acc = 0.2,)]
        @test header.state.m[1] == modes(sim, "t") && header.state.s[2] == state(sim, "d")
        # the table is the published one, every cell, and the prior the guard's
        # boundary-zero sample
        @test same_table(header.state.table, latest(sim).table)
        # an empty block may be shared, since nothing writes it
        @test all(x !== y || isempty(x)
                  for (x, y) in zip(values(header.state.table.blocks), values(latest(sim).table.blocks)))
        @test header.state.prior == [true]
        # the clock in full, one publication behind it
        @test header.state.t === 0.0 && header.state.t₀ === 0//1
        @test header.boundary == 1 == sim.run.boundary

        # The root inputs ride in the table as resolved values (§11.5): neither
        # face is ever staged, so no batch would carry them and replay would have
        # nothing.
        @test table_inputs(sim, header) == Pair{Symbol,Any}[:sig => 1.0, :e => 2.0]

        # The `Deployment` itself, and through it the build (§11.5, D-255): a
        # restore compares both, and restores the clock.
        @test header.state.deployment === sim.model.deployment

        # `trace(sim)` hands the header out detached: a write to the copy never
        # reaches the run's own.
        @test header !== sim.run.trace.header
        header.state.s[2] = (acc = 9.0,)
        header.state.prior[1] = false
        @test trace(sim).header.state.s[2] == (acc = 0.2,) && trace(sim).header.state.prior == [true]
    end

    @testset "the kill switch, and the clearing at `init!` (§11.5, D-029)" begin
        off = Simulation(three_root_inputs(); h_max = 1//10)
        init!(off, set(u = (a = 0.0, b = 0.0, c = 0.0)); trace = false)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trace(off))
        @test d.call === :trace && d.reason === :disabled
        stage!(off, "a" => 1.0)
        step!(off)
        @test off.run.trace === nothing        # the switch rides on the run (D-260)

        # Before the first `init!` there is no header, so there is no recording, and
        # the refusal is the one an advance entry gives (§12.6).
        sim = Simulation(three_root_inputs(); h_max = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
        @test d.op === :trace && d.status === :built

        init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        stage!(sim, "a" => 1.0)
        step!(sim)
        @test length(trace(sim).batches) == 1 && trace(sim).last_drain === 0.0
        # A re-run is a new trajectory: the trace is cleared and its header retaken.
        init!(sim, set(u = (a = 5.0, b = 0.0, c = 0.0)))
        trc = trace(sim)
        @test isempty(trc.batches) && trc.last_drain === nothing
        @test table_inputs(sim, trc.header) == Pair{Symbol,Any}[:a => 5.0, :b => 0.0, :c => 0.0]
    end

    @testset "`trace` is refused while the simulation runs, and legal once the run returns (§11.5, §12.6, D-543)" begin
        sim = Simulation(armed(); h_max = 1//100)
        attach!(sim, TailProbe(), NoClaim())   # the loop yields every 1 ms (§12.2)
        init!(sim, set(u = (in = 0.0,)))
        task = Threads.@spawn run!(sim; t_end = 3.0e5)
        while lifecycle(sim) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        err = try trace(sim) catch err; err end
        stage!(sim, "in" => 1.0)                 # the trigger's stop ends the run
        wait(task)
        @test err isa DiagnosticError{ServiceLifecycle}
        @test diagnostic(err).op === :trace && diagnostic(err).status === :running
        @test diagnostic(err).legal == [:initialized, :stopped, :errored]     # a built one has no trace
        @test lifecycle(sim) === :stopped
        @test last(trace(sim).batches).entries == Pair{Int,Any}[1 => 1.0]
    end

    @testset "the door fixes the writer set, and a closed run's trace stays as it ended (§11.5, D-524)" begin
        sim = Simulation(three_root_inputs(); h_max = 1//10)
        dev = Pad("d")
        handle = attach!(sim, dev, Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        stage!(sim, "b" => 1.0)
        step!(sim)
        stage!(sim, "b" => 2.0)
        stage!(handle, "a" => 5.0)
        step!(sim)                                   # the second, in the drain's own order
        trc = trace(sim)
        @test trc.schemas == ["device 1 (Pad)" => [:a], "harness" => [:b, :c]]
        # A position counts from the writer's own schema: 1 is `a` and then `b`.
        @test trc.batches == [TraceBatch(0.0, 2, Pair{Int,Any}[1 => 1.0]),
                              TraceBatch(0.1, 1, Pair{Int,Any}[1 => 5.0]),
                              TraceBatch(0.1, 2, Pair{Int,Any}[1 => 2.0])]
        @test [recorded_faces(trc, batch) for batch in trc.batches] == [[:b], [:a], [:b]]
        # The time a record carries is the trace's own last drain (D-260), written
        # ahead of the drain's records.
        @test trc.last_drain === 0.1 === last(trc.batches).t

        # A device that stays rostered records into the next run's trace.
        init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        stage!(handle, "a" => 6.0)
        step!(sim)
        @test trace(sim).batches == [TraceBatch(0.0, 1, Pair{Int,Any}[1 => 6.0])]
        trc = trace(sim)

        # A roster change after the run leaves its trace alone, and the next
        # door builds a list of its own.
        stop!(sim); step!(sim)
        detach!(sim, dev)
        @test trace(sim).schemas == trc.schemas && trace(sim).batches == trc.batches
        init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        stage!(sim, "a" => 7.0)
        step!(sim)
        @test trace(sim).schemas == ["harness" => [:a, :b, :c]]
        @test only(trace(sim).batches) == TraceBatch(0.0, 1, Pair{Int,Any}[1 => 7.0])
    end
end

# --- the run's storage (§9.8, §11.5, D-543) ------------------------------------
# The run keeps its records as bytes in mapped pages, and `trace(sim)` decodes
# them. The tests read the records through `trace(sim)` alone, and a page's
# fill through the run's page list.

# A `Bool` then a `Float64`, with seven bytes of padding between.
struct PaddedLevel
    on::Bool
    level::Float64
end
probe_value(::Type{PaddedLevel}) = PaddedLevel(false, 0.0)

# One root input of each kind a record's bytes must carry whole: a padded
# struct, an enum, a `Bool` and an `SVector`.
struct RecordedKinds <: AbstractComponent end
x_init(::RecordedKinds) = nothing
u_types(::RecordedKinds) = (p = PaddedLevel, e = ModePhase, b = Bool, v = SVector{3,Float64})
y_types(::RecordedKinds) = (s = Float64,)
y_feedthrough(::RecordedKinds, _) = (s = 1.0,)

recorded_kinds() = Group((; k = RecordedKinds());
                         input_wires = ("p" => "k/p", "e" => "k/e", "b" => "k/b", "v" => "k/v"))
kinds_zero() = set(u = (p = PaddedLevel(false, 0.0), e = IDLE, b = false, v = SVector(0.0, 0.0, 0.0)))

# The value step `k` stages on each face, distinct from step to step.
kind_value(face, k) = face === :p ? PaddedLevel(isodd(k), k / 7) :
                      face === :e ? ModePhase(k % 3) :
                      face === :b ? iseven(k) : SVector(Float64(k), -k / 3, k / 9)

# Stages each step's faces from the harness and takes it, and returns the
# records the trace must then hold: one per step, positions in schema order.
function record_kinds!(sim, step_faces)
    schema = [:p, :e, :b, :v]
    expected = TraceBatch[]
    for faces in step_faces
        k, t = sim.model.steps + 1, latest(sim).t
        stage!(sim, (String(face) => kind_value(face, k) for face in faces)...)
        step!(sim)
        positions = sort!([findfirst(==(face), schema) for face in faces])
        push!(expected, TraceBatch(t, 1, Pair{Int,Any}[i => kind_value(schema[i], k) for i in positions]))
    end
    expected
end

# Four `Float64` root inputs, the dense writer's case.
four_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
                           input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
four_zero() = set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))
stage_four!(sim, k) = stage!(sim, "a" => k + 0.5, "b" => -Float64(k), "c" => k / 3, "d" => 2.0^-k)

function trace_storage()
    @testset "each value decodes in its declared type, across a page a record fills exactly or misses by a byte (§11.5, D-543)" begin
        sim = Simulation(recorded_kinds(); h_max = 1//10)
        all_faces, pev = [:p, :e, :b, :v], [:p, :e, :v]
        # A record of every face is 16 + 20 + 8 + 5 + 28 = 77 bytes, and one of
        # `p`, `e` and `v` 72: 13 616 of the first and two of the second fill a
        # page of 2^20 bytes exactly.
        init!(sim, kinds_zero())
        @test only(trace(sim).schemas) == ("harness" => [:p, :e, :b, :v])
        @test length(sim.run.trace.pages) == 1          # mapped by the door
        expected = record_kinds!(sim, [fill(all_faces, 13_616); [pev, pev]])
        @test length(sim.run.trace.pages) == 1 &&
              sim.run.trace.used == sim.run.trace.page_bytes == 13_616 * 77 + 2 * 72
        # the page's floor sizes a record as the write does
        @test Redstone._largest_record(Redstone._face_types(sim.model.executor.act.layout, all_faces)) == 77
        # the later page is mapped too, and counted with the log's bytes
        @test mapped_rise(() -> append!(expected, record_kinds!(sim, [[:b]]))) ==
              sim.run.trace.page_bytes
        @test length(sim.run.trace.pages) == 2
        trc = trace(sim)
        @test trc.batches == expected && trc.last_boundary === 1361.9
        @test [typeof(v) for (_, v) in trc.batches[1].entries] ==
              [PaddedLevel, ModePhase, Bool, SVector{3,Float64}]

        # `e` alone is 24 bytes and `v` alone 44, which leave a record of every
        # face one byte past the page's end.
        init!(sim, kinds_zero())
        expected = record_kinds!(sim, [fill(all_faces, 13_616); [[:e], [:v]]])
        @test length(sim.run.trace.pages) == 1
        append!(expected, record_kinds!(sim, [all_faces, [:b]]))
        @test length(sim.run.trace.pages) == 2
        @test trace(sim).batches == expected
    end

    @testset "a drain that records allocates nothing: a dense writer, one face of 300, and a replayed record (§9.8, §11.5, D-543)" begin
        sim = Simulation(four_root_inputs(); h_max = 1//10)
        init!(sim, four_zero())
        stage_four!(sim, 1); drain!(sim)    # warm the writer's write
        stage_four!(sim, 2)
        @test allocated_bytes(drain!, sim) == 0
        @test last(trace(sim).batches) == TraceBatch(0.0, 1, Pair{Int,Any}[1 => 2.5, 2 => -2.0,
                                                                           3 => 2 / 3, 4 => 0.25])

        # 300 root faces, of `test_dataplane.jl`'s wide surface
        wide = Simulation(wide_root_inputs(150); h_max = 1//10)
        init!(wide, wide_zero(150))
        stage!(wide, "a7" => 1.0); drain!(wide)
        stage!(wide, "b120" => -2.0)
        @test allocated_bytes(drain!, wide) == 0
        faces = last(only(trace(wide).schemas))
        @test last(trace(wide).batches) ==
              TraceBatch(0.0, 1, Pair{Int,Any}[findfirst(==(:b120), faces) => -2.0])

        # A replay halted at 0.2 s re-records the batch it stands at, and the next
        # one once the clock is there.
        source = Simulation(four_root_inputs(); h_max = 1//10)
        init!(source, four_zero())
        for k in 1:6
            stage_four!(source, k)
            step!(source)
        end
        recording = trace(source)
        target = Simulation(four_root_inputs(); h_max = 1//10)
        init!(target, four_zero())
        replay!(target, recording)
        step!(target; steps = 2)
        hooks = LoopHooks(target, nothing, String[])
        step_start!(hooks)
        target.model.executor.clock.t = 0.3
        @test allocated_bytes(step_start!, hooks) == 0
        @test trace(target).batches == recording.batches[1:4]
    end

    @testset "a replayed step past 511 allocates nothing, nor does a call that takes one, a device rostered (§9.8, §12.7)" begin
        # A count of steps past 511 would be boxed by a call dispatched at run time.
        # The recording holds steps and no batch.
        source = Simulation(four_root_inputs(); h_max = 1//10)
        init!(source, four_zero())
        step!(source; steps = 1200)
        recording = trace(source)
        target = Simulation(four_root_inputs(); h_max = 1//10)
        attach!(target, Pad("a"), Enumerated("a"))
        init!(target, four_zero())
        replay!(target, recording)
        step!(target; steps = 1100)
        hooks = LoopHooks(target, nothing, String[])
        step_start!(hooks)
        @test allocated_bytes(step_start!, hooks) == 0
        replay!(target, recording)
        step!(target; steps = 1100)
        step!(target)
        @test allocated_bytes(step!, target) == 0          # its late discard too
        @test mode(target) === :replay && latest(target).t === 110.2
    end
end

# --- replay's entry pass (§12.7, increment 23 stage 2) ---------------------------
# Validation and normalization, tested through `_compile_feed` alone: `replay!`
# and its loop are stage 3, and the pass is what a trace has to survive before a
# single write happens.

# The same three root inputs under one extra component: same faces, a different
# `Build` — §12.7's structural line, on the error side of it.
extra_component() = Group((; s = Sum(sa = 1.0, sb = 1.0), g = Gain(2.0), k = TickCounter());
                          input_wires = ("a" => "s/a", "b" => "s/b", "c" => "g/e"))

# One structure, one grid, one `sample_times` difference: `SampledLoop` exposes
# its controller's multiplier, so the pair differs in a schedule *row* and in
# nothing else §12.7 compares.
sampled_root(k) = Group((; l = SampledLoop(; ctl_rate = Relative(k)));
                        input_wires = ("ref" => "l/ref"))

sampled_session(k) = begin
    sim = Simulation(sampled_root(k); h_max = 1//10, Δt_base = 1//10)
    init!(sim, set(u = (ref = 0.0,)))
    stage!(sim, "ref" => 1.0)
    step!(sim; steps = 2)
    sim
end

# A short recorded session over `three_root_inputs()`: two steps, one batch each.
function recorded_session()
    sim = Simulation(three_root_inputs(); h_max = 1//10)
    init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
    stage!(sim, "b" => 1.0)
    step!(sim)
    stage!(sim, "a" => 2.0, "c" => 3.0)
    step!(sim)
    trace(sim)
end

# A recording's header and schemas behind a hand-built record list: the entry
# pass is what the assertions are about, so only the batches vary, and the schemas.
rebatch(trc, batches, schemas = copy(trc.schemas)) =
    Trace(trc.header, schemas, batches, trc.end_times, trc.last_drain, trc.last_boundary)

# A fresh, initialized target of the recording's own build.
function replay_target()
    sim = Simulation(three_root_inputs(); h_max = 1//10)
    init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
    sim
end

function trace_entry_pass()
    @testset "the scalar is a type, not a comparison (§12.7, D-317)" begin
        trc = recorded_session()
        # A `Trace` holds a `Checkpoint`, nominal by type, so `_compile_feed` has
        # no scalar to mismatch, and its refusal arm retired with its fallback.
        @test _compile_feed(replay_target(), trc) isa ReplayFeed
    end

    @testset "the header is compared against the build and the deployment binding (§12.7)" begin
        trc = recorded_session()

        # An extra component moves the path list and the cell-size list, and
        # both are `:layout`.
        err = failure(() -> _compile_feed(Simulation(extra_component(); h_max = 1//10, Δt_base = 1//10), trc))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        d = only(d for d in diagnostics(err) if d.name === :paths)
        @test d.what === :layout && d.expected == ["s", "g"] && d.found == ["s", "g", "k"]
        d = only(d for d in diagnostics(err) if d.name === :sizes)
        @test d.what === :layout && all(size -> last(size) > 0, [d.expected; d.found])

        # The trajectory-determining parameters, one assertion each. The model is
        # continuous, so no run binds a base tick and none differs (D-484).
        err = failure(() -> _compile_feed(Simulation(three_root_inputs(); h_max = 1//20), trc))
        d = only(diagnostics(err))
        @test d.what === :deployment && d.name === :h_max && d.expected === 1//10 &&
              d.found === 1//20
        # The algorithm alone: the same bound under another method, compared as
        # one value (D-442).
        err = failure(() -> _compile_feed(
            Simulation(three_root_inputs(); h_max = 1//10, algorithm = Heun()), trc))
        d = only(diagnostics(err))
        @test d.what === :deployment && d.name === :algorithm && d.expected == RK4() &&
              d.found == Heun()

        err = failure(() -> _compile_feed(
            Simulation(three_root_inputs(); h_max = 1//10, localization_budget = 4), trc))
        d = only(diagnostics(err))
        @test d.what === :deployment && d.name === :localization_budget
        @test d.expected == 8 && d.found == 4

        err = failure(() -> _compile_feed(
            Simulation(three_root_inputs(); h_max = 1//10, firing_budget = 2), trc))
        d = only(diagnostics(err))
        @test d.what === :deployment && d.name === :firing_budget
        @test d.expected == 4 && d.found == 2

        for (name, width) in ((:localization_reltol, 1e-4), (:localization_abstol, 1e-7))
            err = failure(() -> _compile_feed(
                Simulation(three_root_inputs(); h_max = 1//10, NamedTuple{(name,)}((width,))...), trc))
            d = only(d for d in diagnostics(err) if d.name === name)
            @test d.what === :deployment && d.found === width
        end

        # The clock is restored rather than compared (§12.7).
        @test _compile_feed(Simulation(three_root_inputs(); h_max = 1//10), trc) isa ReplayFeed
    end

    @testset "a time quantity compares by its exact value: two that round to one Float64 are two deployments, and replay! refuses one's recording in the other (§9.2, §12.7, D-454)" begin
        # Each quantity beside a spelling of its own nearest `Float64`: the two
        # convert to one float, and they compare and hash apart.
        feedback_build = build(feedback_model())
        for (name, exact) in ((:Δt_base, 1//10), (:h_max, 1//30))
            spelled = Rational(Float64(exact))
            deployed(value) = Deployment(feedback_build;
                                         merge((; h_max = 1//30), NamedTuple{(name,)}((value,)))...)
            (a, b) = (deployed(exact), deployed(spelled))
            @test getfield(a, name) === exact && getfield(b, name) === spelled &&
                  Float64(getfield(a, name)) === Float64(getfield(b, name))
            @test a != b && hash(a) != hash(b)
        end
        # Between ticks 1 s apart, a third takes three steps and its binary
        # fraction, just below a third, takes four: two trajectories.
        ticked() = Group((; loop = feedback_model(), tick = TickCounter());
                         input_wires = ("ref" => "loop/ref",))
        runs = map((1//3, Rational(1/3))) do h_max
            sim = Simulation(ticked(); Δt_base = 1, h_max)
            init!(sim, set(u = (ref = 0.7,)))
            run!(sim; t_end = 5.0)
            sim
        end
        @test (latest(runs[1]).t, latest(runs[2]).t) === (5.0, 5.0)
        @test runs[2].run.boundary - runs[1].run.boundary == 5   # one more step a tick
        @test maximum(abs.(state(runs[1], "loop/plant").q .- state(runs[2], "loop/plant").q)) > 0.01
        # The recording of one is refused in the other, by the bound's exact values.
        twin = Simulation(ticked(); Δt_base = 1, h_max = Rational(1/3))
        d = only(diagnostics(failure(() -> replay!(twin, trace(runs[1])))))
        @test d isa CheckpointMismatch && d.what === :deployment && d.name === :h_max &&
              d.expected === 1//3 && d.found === Rational(1/3)
        @test lifecycle(twin) === :built
    end

    @testset "a schedule row whose column differs is refused by path and column (§12.7)" begin
        # §12.7's value covers the schedule with every column, so a component
        # re-declared at half the rate is a different deployment — and the refusal
        # names the row's path and the column rather than a bare parameter.
        trc = trace(sampled_session(1))
        err = failure(() -> _compile_feed(sampled_session(2), trc))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        d = only(x for x in diagnostics(err) if x.name === :D)
        @test d.what === :schedule && d.path == "l/ctl"
        @test d.expected == 1 && d.found == 2
        # the other columns the one re-declaration moves ride beside it, each named
        @test any(x -> x.path == "l/ctl" && x.name === :Δt, diagnostics(err))
        @test any(x -> x.path == "l/ctl" && x.name === :rates, diagnostics(err))
        # …and the same deployment against itself is no refusal at all
        @test _compile_feed(sampled_session(1), trc) isa ReplayFeed
    end

    @testset "a recorded schema is validated against the target's own faces (§11.5, §12.7)" begin
        trc = recorded_session()
        # The header rebuilt with one foreign name in the harness schema: the
        # positional records are meaningless without the schema, so the schema is
        # what has to agree with this model.
        bent = rebatch(trc, copy(trc.batches), ["harness" => [:a, :zzz, :c]])
        err = failure(() -> _compile_feed(replay_target(), bent))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ReplaySchemaMismatch
        @test d.writer == "harness" && d.unknown == [:zzz]
        @test d.schema == [:a, :zzz, :c] && d.faces == [:a, :b, :c]

        # The header's own disagreements come first and alone: a trace that is both
        # schema-bent and entry-bent reports the schema, because a record resolved
        # through a contradicted schema would report noise (§12.7's two stages).
        bad = rebatch(bent, [TraceBatch(0.0, 1, Pair{Int,Any}[9 => 1.0])])
        @test kinds(failure(() -> _compile_feed(replay_target(), bad))) == [ReplaySchemaMismatch]
    end

    @testset "every position resolves through its schema, and the misses collect (§12.7)" begin
        trc = recorded_session()
        # Three bad records in one trace: a position past the schema's end, a
        # position below its start, and a batch naming a writer the schema list does
        # not have — which is the same failure with the tag spelled positionally.
        bad = rebatch(trc, [TraceBatch(0.0, 1, Pair{Int,Any}[7 => 1.0]),
                            TraceBatch(0.1, 1, Pair{Int,Any}[0 => 1.0, 2 => 5.0]),
                            TraceBatch(0.1, 9, Pair{Int,Any}[1 => 1.0])])
        err = failure(() -> _compile_feed(replay_target(), bad))
        @test err isa DiagnosticError && all(d isa ReplayUnknownFace for d in diagnostics(err))
        @test [(d.position, d.t, d.writer) for d in diagnostics(err)] ==
              [(7, 0.0, "harness"), (0, 0.1, "harness"), (1, 0.1, "writer #9")]

        # An unconvertible recorded value is not a face problem: the face is known
        # and the *value* is what the target's compiled scatter cannot take.
        err = failure(() -> _compile_feed(
            replay_target(), rebatch(trc, [TraceBatch(0.0, 1, Pair{Int,Any}[1 => "x"])])))
        d = only(diagnostics(err))
        @test d isa CheckpointMismatch && d.what === :root_input
        @test d.name === :a && d.expected === Float64 && d.found == "x"
    end

    @testset "a record timed outside the recording's drains is refused (§12.7, D-584)" begin
        trc = recorded_session()                    # drains at 0 and 0.1 s, its end at 0.2 s
        # A record applies at the first step's start that reaches its time, so one
        # timed past the last drain would never apply, though the recording ran on
        # to 0.2 s, and one timed before the header would apply at none of the
        # recording's drains. Both misses collect, named by the writer whose schema
        # the record was written under.
        bad = rebatch(trc, [TraceBatch(-0.1, 1, Pair{Int,Any}[1 => 9.0]),
                            TraceBatch(0.2, 1, Pair{Int,Any}[1 => 9.0])])
        err = failure(() -> _compile_feed(replay_target(), bad))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        @test all(d -> d.what === :record && d.name === :harness && d.expected === (0.0, 0.1),
                  diagnostics(err))
        @test [d.found for d in diagnostics(err)] == [-0.1, 0.2]

        # With no schema to name the writer either, the tag is spelled positionally —
        # and the time is the one fault reported, the record being unreachable.
        d = only(diagnostics(failure(() -> _compile_feed(replay_target(),
                    rebatch(trc, [TraceBatch(-0.1, 9, Pair{Int,Any}[1 => 9.0])])))))
        @test d isa CheckpointMismatch && d.what === :record && d.name === Symbol("writer #9")

        # A trace a restore opened starts at the checkpoint's time: a record
        # timed before it is behind the feed and never comes round either.
        replayed = replay_target()
        replay!(replayed, trc)
        run!(replayed)
        opened = Simulation(three_root_inputs(); h_max = 1//10)
        restore!(opened, checkpoint(replayed))
        early = [TraceBatch(t, 1, Pair{Int,Any}[1 => 9.0]) for t in (0.0, 0.1, 0.2)]
        # …and before its first step it covers no drain at all.
        err = failure(() -> _compile_feed(replay_target(), rebatch(trace(opened), early)))
        @test [(d.expected, d.found) for d in diagnostics(err)] ==
              [((0.2, nothing), t) for t in (0.0, 0.1, 0.2)]
        step!(opened)
        late = trace(opened)
        @test late.header.state.t === 0.2 === late.last_drain
        err = failure(() -> _compile_feed(replay_target(), rebatch(late, early)))
        @test err isa DiagnosticError &&
              all(d -> d isa CheckpointMismatch && d.what === :record && d.expected === (0.2, 0.2),
                  diagnostics(err))
        @test [d.found for d in diagnostics(err)] == [0.0, 0.1]
    end

    @testset "a valid trace normalizes to typed records, in drain order (§12.7, D-101)" begin
        trc = recorded_session()
        target = replay_target()
        feed = _compile_feed(target, trc)
        @test [record.t for record in feed.records] == [0.0, 0.1]
        @test feed.next == 1 && length(feed.records) == 2

        # The records *are* the recording, applied to this build's cells: sparse, so
        # an untouched face keeps whatever the target's own `init!` put there. With
        # no trace given, a record applies alone.
        apply_record!(feed, record) = Redstone._apply_record!(feed, record, nothing, record.t)
        cells() = (signal(target, "", :a), signal(target, "", :b), signal(target, "", :c))
        @test cells() == (0.0, 0.0, 0.0)
        apply_record!(feed, feed.records[1])
        @test cells() == (0.0, 1.0, 0.0)
        apply_record!(feed, feed.records[2])
        @test cells() == (2.0, 1.0, 3.0)

        # A continuation's trace holds two schema sets, the recording's and its own
        # run's, and each record resolves through its own (D-524): `b` is position
        # 2 of the first set's harness and position 1 of the second's.
        session = Simulation(three_root_inputs(); h_max = 1//10)
        attach!(session, Pad("d"), Enumerated("a"); required = false)
        replay!(session, trc)
        run!(session)
        stage!(session, "b" => 2.0)
        step!(session)
        continued = trace(session)
        @test continued.schemas == ["harness" => [:a, :b, :c], "device 1 (Pad)" => [:a], "harness" => [:b, :c]]
        feed = _compile_feed(target, continued)
        @test [record.writer for record in feed.records] == [1, 1, 3]
        @test cells() == (2.0, 1.0, 3.0)
        apply_record!(feed, last(feed.records))
        @test cells() == (2.0, 2.0, 3.0)

        # One drain's records apply in writer order, whatever order a hand-built
        # trace lists them in. Writers 1 and 3 share `b`, so the order decides it.
        swapped = rebatch(continued, [TraceBatch(0.0, 3, Pair{Int,Any}[1 => 9.0]),
                                      TraceBatch(0.0, 1, Pair{Int,Any}[2 => 8.0])])
        feed = _compile_feed(target, swapped)
        @test [record.writer for record in feed.records] == [1, 3]
        foreach(record -> apply_record!(feed, record), feed.records)
        @test cells() == (2.0, 9.0, 3.0)

        # A replay from the simulation's own state inherits the recording's schemas
        # too, so the trace it leaves replays under any roster.
        joined = Simulation(three_root_inputs(); h_max = 1//10)
        attach!(joined, Pad("d"), Enumerated("a"); required = false)
        init!(joined, set(u = (a = 0.0, b = 0.0, c = 0.0)))
        replay!(joined, trc; from = checkpoint(joined))
        run!(joined)
        @test trace(joined).schemas == continued.schemas && trace(joined).batches == trc.batches
        twin = replay_target()
        replay!(twin, trace(joined))
        run!(twin)
        @test signal(twin, "", :b) === 1.0 && signal(twin, "", :c) === 3.0
    end
end

# --- replay as the ordinary loop (§12.7, increment 23 stage 3) -------------------
# The restore from the header and the drain reading the trace (D-274), and the
# properties they exist to buy: bit-identity against the identical build, partial
# replay and the reproduction it opens, continuation, the discard of live
# staging, and the what-if replay.

# One model reaching all three state homes with a localized event in the middle:
# the reference-fed plant of `feedback_model` (continuous state, a feedback
# wire), a discrete integrator on a second root input (discrete state), and an
# autonomous bouncer whose reset lands *inside* a step — so a replay has to
# reproduce `t*` boundaries (§10.4) and mode state, not just a grid of steps.
# `k` is the parameter the what-if replay moves.
replay_model(k = 4.0) =
    Group((plant = Plant(; ω = 2.0, ζ = 0.1), ctl = Gain(k), sum = Sum(),
           acc = DiscreteAccumulator(1.0), b = Bouncer(1.0, 0.32));
          local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e", "plant/y" => "sum/b"),
          input_wires = ("ref" => "sum/a", "rate" => "acc/e"),
          output_wires = ("b/q" => "bq", "acc/u" => "u"))

# Every cell of a published table, in a build-independent order: two sessions
# are two `Simulation`s, so their layouts are equal *values* rather than one
# object, and the sorted address list is what makes "the same table" mean the
# same thing on both sides. Bit-identity is asserted with `==` — that is the
# claim (§12.7), D-163's tolerance rule being about numerical agreement.
snap_cells(s::Snapshot) =
    (addr = activation(s.build, Float64).layout.addr;
     Any[gather_cell(s.table, addr[k]) for k in sort!(collect(keys(addr)))])


# A recorded session over `replay_model()`, staged from the harness across
# steps: eight steps to 0.8 s, batches at 0 and 0.3 s, two localized resets inside.
function recorded_run()
    sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
    init!(sim, set(u = (ref = 1.0, rate = 0.0)))
    stage!(sim, "ref" => 2.0)
    step!(sim; steps = 3)
    stage!(sim, "rate" => 1.0)
    step!(sim; steps = 5)
    (sim, trace(sim))
end

# The bare stores of `bare_world()` beside the bare ports of `bare_ports_world()`,
# with the named stores and ports among them (D-437, D-438): a recording over
# fourteen steps, the latch's reset inside, staged at 0 and 0.3 s.
mixed_bare_model() =
    Group((; stores = bare_world(), ports = bare_ports_world());
          input_wires = ("u" => ("stores/u", "ports/u"), "p" => "stores/p"))

function mixed_bare_run(; steps = 11)
    sim = Simulation(mixed_bare_model(); h_max = 1//10, Δt_base = 1//10)
    init!(sim, set(u = (u = 0.5, p = 0.0)))
    stage!(sim, "u" => 1.0)
    step!(sim; steps = 3)
    cp = checkpoint(sim)
    stage!(sim, "p" => 1.0)
    step!(sim; steps)
    (sim, cp)
end

# A fresh target of that build, initialized from a *different* condition — so
# nothing but the header can put it on the recorded trajectory. The keywords
# are `init!`'s recording keywords, for this door alone (D-261).
built_twin(k = 4.0) = Simulation(replay_model(k); h_max = 1//10, Δt_base = 1//10)
function replay_twin(k = 4.0; kw...)
    sim = built_twin(k)
    init!(sim, set(u = (ref = 0.0, rate = 0.0)); kw...)
    sim
end

function trace_replay_opening()
    @testset "a replayed step compiles no write, its writers' port types compiled as the simulation was built (§12.7, D-558)" begin
        # A port type no other test feeds, recorded by a writer the simulation has not.
        sim = Simulation(Group((; s = SumJunction{SVector{11,Float64},2}());
                               input_wires = ("a" => "s/in1", "b" => "s/in2")); h_max = 1//10)
        level = zero(SVector{11,Float64})
        attach!(sim, Pad("d"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = level, b = level)))
        recording = Trace(trace(sim).header, ["other" => [:b, :a]],
                          [TraceBatch(0.0, 1, Pair{Int,Any}[1 => level .+ 1.0]),
                           TraceBatch(0.1, 1, Pair{Int,Any}[2 => level .+ 2.0])],
                          Pair{Float64,Float64}[], 0.1, 0.2)
        counts = specialization_counts((Redstone._write_input!,))
        replay!(sim, recording)
        run!(sim)
        @test signal(sim, "", :b) === level .+ 1.0 && signal(sim, "", :a) === level .+ 2.0
        @test specialization_counts((Redstone._write_input!,)) == counts
    end

    @testset "`replay!` opens the run and advances nothing (§12.6, §12.7, D-218)" begin
        (_, trc) = recorded_run()
        opened = built_twin()
        @test replay!(opened, trc) === nothing
        @test lifecycle(opened) === :initialized && mode(opened) === :replay
        @test opened.model.steps == 0 && latest(opened).t == trc.header.state.t
        @test length(series(opened, reads()).t) == 1 && isempty(trace(opened).batches)

        # A recording of no step is attached all the same, so the run after it
        # halts at once and never goes live unasked.
        empty_recording = trace(replay_twin())
        @test empty_recording.last_drain === nothing
        replay!(opened, empty_recording)
        @test mode(opened) === :replay
        run!(opened)
        @test opened.model.steps == 0 && lifecycle(opened) === :initialized && mode(opened) === :live
    end
end

function trace_replay_fidelity()
    @testset "a replay reproduces the recorded trajectory bitwise (§12.7, D-101)" begin
        (sim, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        run!(sim2)

        # §12.7: the replay ends `initialized`, never `stopped` — boundary-consistent
        # and ready to advance, which is what makes inspect/step/continue real.
        @test lifecycle(sim2) === :initialized && termination(sim2) === nothing
        @test !closed(sim2.run)
        # …and `:live`, the halt having landed at the recording's end: the
        # records are exhausted, so whatever advances next is a live step (D-218).
        @test mode(sim2) === :live && sim2.run.feed === nothing
        @test latest(sim2).t === trc.last_boundary === 0.8
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))
        # …including the localized boundaries the recording never stored: `t*` is
        # derived from state (§10.4), so reproducing the state reproduces the timing.
        @test length(series(sim, reads()).t) == 8 + 3     # boundary zero + two resets
        # the live stores agree too, the snapshots deliberately not carrying them
        @test state(sim2, "plant").q === state(sim, "plant").q
        @test state(sim2, "acc") === state(sim, "acc") && modes(sim2, "b") === modes(sim, "b")
        # and the replay re-records: the header inherited, the batches re-drained
        @test trace(sim2).last_drain === trc.last_drain === 0.7
        @test trace(sim2).batches == trc.batches

        # …as an *equal value*, never the recording's own objects: the two traces are
        # two values, so a continuation's growth cannot reach the `Trace` in hand.
        recording = trace(sim2)
        @test all(recording.batches[i] !== trc.batches[i] for i in eachindex(trc.batches))
        @test recording.header.state.x !== trc.header.state.x && recording.header.state.x == trc.header.state.x
        @test recording.header.state.s !== trc.header.state.s && recording.header.state.m !== trc.header.state.m
        @test recording.header.state.s == trc.header.state.s && recording.header.state.m == trc.header.state.m
        @test recording.header.state.prior !== trc.header.state.prior &&
              recording.header.state.prior == trc.header.state.prior
        @test all(x !== y || isempty(x)
                  for (x, y) in zip(values(recording.header.state.table.blocks),
                                    values(trc.header.state.table.blocks)))
        @test same_table(recording.header.state.table, trc.header.state.table)
        @test table_inputs(sim2, recording.header) == table_inputs(sim, trc.header)
        # …and the replay's snapshots carry the recording's ordinals, the first
        # one re-published under the header's own boundary (D-230, D-274)
        @test series(sim2, reads()).boundary == series(sim, reads()).boundary
        @test recording.schemas !== trc.schemas

        # §12.7's own door — `Simulation(world)` then `replay!`, no `init!` at
        # all: `replay!` *is* a door into `initialized`, so it owes one to nothing.
        raw = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        @test lifecycle(raw) === :built
        replay!(raw, trc)
        run!(raw)
        @test lifecycle(raw) === :initialized
        @test same_trajectory(logged_cells(raw), logged_cells(sim))
    end

    @testset "a replay paces, bit-identical to the unpaced replay (§12.7, §10.7)" begin
        (sim, trc) = recorded_run()
        unpaced = replay_twin()
        replay!(unpaced, trc)
        run!(unpaced)
        paced = replay_twin()
        start = time_ns()
        replay!(paced, trc)
        run!(paced; pace = 10)                 # 10 ms budgets at h = 0.1
        elapsed = (time_ns() - start) / 1.0e9
        @test elapsed ≥ 7 * 0.1 / 10           # eight steps, the first with no wait (D-269)
        @test pace(paced) == 10 && latest(paced).status.pacer.pace == 10
        @test latest(paced).status.pacer.waits > 0
        @test same_trajectory(logged_cells(paced), logged_cells(unpaced))
        @test same_trajectory(logged_cells(paced), logged_cells(sim))
    end

    @testset "a device's recorded batches replay on a deviceless twin (§12.7)" begin
        sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        attach!(sim, Nudge("rate", 3.0), Enumerated("rate"); required = false)
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        stage!(sim, "ref" => 2.0)      # the harness surface is {ref}: the device holds {rate}
        run!(sim; t_end = 2.0)
        trc = trace(sim)
        @test lifecycle(sim) === :stopped

        # "No devices or mappings present" (§12.7): the recorded batches carry the
        # device's writes, and the schemas resolve them against this build's faces.
        sim2 = replay_twin()
        replay!(sim2, trc)
        run!(sim2)
        @test lifecycle(sim2) === :initialized
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))
        @test state(sim2, "acc") === state(sim, "acc")
        @test trace(sim2).batches == trc.batches
    end
end

function trace_partial_replay()
    @testset "partial replay halts at a step's end, and the next step reproduces (§12.7, §13.4, D-580)" begin
        (sim, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        step!(sim2; steps = 5)
        @test lifecycle(sim2) === :initialized      # the replay pointer: ready to advance
        @test latest(sim2).t === 0.5     # the halt is at the fifth end itself (§12.7, §13.4)
        @test trace(sim2).last_drain === 0.4 && trace(sim2).last_boundary === 0.5
        cells = logged_cells(sim)
        @test same_trajectory(logged_cells(sim2), retained_part(cells, cells.t .≤ 0.5))

        # §12.6's register, read beside the lifecycle: the halt is short of the
        # recording's end, so the recording is still attached and still the source
        # of the next step's inputs (D-218).
        @test mode(sim2) === :replay

        # §13.4's workflow minus the error: take the next step under whatever
        # instrumentation is wanted, and it is the recording's sixth bitwise.
        @test step!(sim2) == 1
        @test gather(latest(sim2), every_cell(sim2)) == cells_at(cells, at_time(cells, 0.6))
        @test latest(sim2).t === 0.6
        @test mode(sim2) === :replay                # two steps of the recording left
    end

    @testset "`t_until` addresses the same halt by time (§12.7, D-561, D-580)" begin
        (sim, trc) = recorded_run()
        cells = logged_cells(sim)
        prefix(t) = retained_part(cells, cells.t .≤ t)

        # At a step's end: the time of the fifth halts *there*, never one later.
        on = replay_twin()
        replay!(on, trc)
        @test step!(on; t_until = 0.5) == 5
        @test lifecycle(on) === :initialized && latest(on).t === 0.5
        @test mode(on) === :replay                  # short of the end, so still attached
        @test same_trajectory(logged_cells(on), prefix(0.5))

        # …and an instant that rounding put an ulp past an end names that end:
        # `3 * 0.1` is the float after the clock `0.3`.
        fuzz = replay_twin()
        replay!(fuzz, trc)
        @test step!(fuzz; t_until = 3 * 0.1) == 3
        @test latest(fuzz).t === 0.3 < 3 * 0.1

        # Between two ends the call halts at the first one past the instant, and
        # cuts no step, so the trajectory is still the recording's.
        between = replay_twin()
        replay!(between, trc)
        @test step!(between; t_until = 0.55) == 6
        @test latest(between).t === 0.6
        @test same_trajectory(logged_cells(between), prefix(0.6))

        # `t₀` itself is the empty halt: boundary zero and no step.
        zero = replay_twin()
        replay!(zero, trc)
        @test step!(zero; t_until = trc.header.state.t₀) == 0
        @test latest(zero).t === 0.0 && lifecycle(zero) === :initialized
        @test trace(zero).last_drain === nothing

        # An origin far from zero: the third end from the float below `-0.3` misses
        # zero by more than an ulp of zero, and `t_until = 0.0` names it still, so
        # the slack measures the origin's magnitude, not the time's.
        shifted = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        init!(shifted, set(u = (ref = 1.0, rate = 0.0)); t0 = prevfloat(-0.3))
        step!(shifted; steps = 5)
        near_zero = replay_twin()
        replay!(near_zero, trace(shifted))
        @test step!(near_zero; t_until = 0.0) == 3
        @test -1e-15 < latest(near_zero).t < 0.0

        # From the exact origin `3//10`, boundary zero's clock `0.3` lies an ulp's
        # fraction below the origin and still names boundary zero (D-457).
        exact = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        init!(exact, set(u = (ref = 1.0, rate = 0.0)); t0 = 3//10)
        step!(exact; steps = 3)
        @test first(series(exact, reads()).t) === 0.3 < 3//10
        at_origin = replay_twin()
        replay!(at_origin, trace(exact))
        @test step!(at_origin; t_until = 0.3) == 0
        at_two = replay_twin()
        replay!(at_two, trace(exact))
        @test step!(at_two; t_until = 0.5) == 2

        # A rational origin whose parts pass `2^53`: `Float64` of it divides the
        # two rounded parts and sits an ulp above boundary zero's clock, which
        # still names boundary zero (D-458).
        wide_origin = 1059182088945177950//2973339279761842937
        wide = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        init!(wide, set(u = (ref = 1.0, rate = 0.0)); t0 = wide_origin)
        step!(wide; steps = 3)
        @test first(series(wide, reads()).t) === prevfloat(Float64(wide_origin))
        at_wide_origin = replay_twin()
        replay!(at_wide_origin, trace(wide))
        @test step!(at_wide_origin; t_until = first(series(wide, reads()).t)) == 0
        at_wide_three = replay_twin()
        replay!(at_wide_three, trace(wide))
        @test step!(at_wide_three; t_until = last(series(wide, reads()).t)) == 3
    end

    @testset "a halt out of range is refused, and one past the recording halts at its end (§12.7, D-218, D-561)" begin
        (_, trc) = recorded_run()
        target = replay_twin()
        replay!(target, trc)
        # Before `t₀` and the two non-finites: each names the argument and the
        # value, and the recording stays attached.
        for bad in (-0.1, NaN, Inf)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(target; t_until = bad))
            @test d.call === :step! && d.reason === :range
            @test d.argument === :t_until && d.value === bad
            @test lifecycle(target) === :initialized && target.model.steps == 0 && mode(target) === :replay
        end
        @test step!(target; t_until = 0.9) == 8
        @test lifecycle(target) === :initialized && mode(target) === :live
    end
end

function trace_replay_end()
    @testset "the recording bounds a replaying advance, and the end flips the mode (§12.7, D-218)" begin
        (sim, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        step!(sim2; steps = 5)
        @test mode(sim2) === :replay

        # A `run!` whose `t_end` lies far past the recording does not run past it:
        # the recording's last boundary bounds the advance, the halt lands there
        # `initialized`, and only *then* does the mode go `:live`.
        stage!(sim2, "ref" => 99.0)                 # a live batch met by a replaying step
        run = sim2.run
        run!(sim2; t_end = 5.0)
        @test lifecycle(sim2) === :initialized && termination(sim2) === nothing
        @test !closed(sim2.run)
        @test latest(sim2).t === trc.last_boundary
        @test mode(sim2) === :live && sim2.run.feed === nothing
        # §12.6: the mode is read off the feed, so the flip is a *write* to the
        # run — the same object, with the same log and the same trace (D-260)
        @test sim2.run === run && sim2.run.log === run.log && sim2.run.trace === run.trace
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))    # the recording's own trajectory
        @test signal(sim2, "", :ref) == 2.0                   # never the 99.0 staged into it
        seen = [d for status in status_series(sim2).status for w in status.writers
                  if w.who == "harness" for d in w.recent if d isa ReplayDiscardedStaging]
        @test length(seen) == 1 && only(seen).faces == [:ref] && only(seen).t === 0.5

        # The next call is the live continuation: the same staging surface, applied.
        stage!(sim2, "ref" => 7.0)
        run!(sim2; t_end = 1.0)
        @test lifecycle(sim2) === :stopped && mode(sim2) === :live
        @test signal(sim2, "", :ref) == 7.0
    end

    @testset "a `step!` past the recording's end advances only to it (§12.7, D-218)" begin
        (_, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        step!(sim2; steps = 5)
        # The return value is the truncation, as under a §13.5 stop: three steps of
        # recording left, ten asked for.
        @test step!(sim2; steps = 10) == 3
        @test latest(sim2).t === trc.last_boundary
        @test lifecycle(sim2) === :initialized && mode(sim2) === :live
        @test step!(sim2; steps = 2) == 2           # and the next call is live again
        @test latest(sim2).t === 1.0
    end

    @testset "`init!` after a partial replay returns the mode to `:live` (§12.6, D-218)" begin
        (_, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        step!(sim2; steps = 5)
        @test mode(sim2) === :replay

        # `init!` opens a fresh trajectory, and the mode returns with it: the
        # recording detaches, and the next step's drain is the staging cells'.
        init!(sim2, set(u = (ref = 0.0, rate = 0.0)))
        @test mode(sim2) === :live && sim2.run.feed === nothing
        @test sim2.model.steps == 0 && latest(sim2).t === 0.0
        stage!(sim2, "ref" => 3.0)
        @test step!(sim2) == 1
        @test signal(sim2, "", :ref) == 3.0
    end
end

function trace_continuations()
    @testset "a continuation is a live session from the replayed boundary (§12.7)" begin
        (sim, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        run!(sim2)
        @test mode(sim2) === :live                  # a full replay exhausts the records
        stage!(sim2, "rate" => 4.0)                 # so this batch is applied, not discarded
        run!(sim2; t_end = 1.4)                     # `run!` after `replay!`
        @test mode(sim2) === :live && signal(sim2, "", :rate) == 4.0
        @test lifecycle(sim2) === :stopped && termination(sim2).source === EndTimeReached()
        @test sim2.model.steps == 14 && latest(sim2).t === 1.4   # it proceeded from 0.8 s, not from zero
        # The session leaves behind a complete, valid trace of *itself*, with the
        # recording as a bit-identical prefix and no special stitching (§12.7).
        continuation = trace(sim2)
        @test continuation.last_drain === 1.3 && continuation.last_boundary === 1.4
        @test continuation.batches[1:length(trc.batches)] == trc.batches
        @test same_table(continuation.header.state.table, trc.header.state.table)   # the header inherited
        # the recording's schema entries stand, this run's behind them
        @test continuation.schemas[1:length(trc.schemas)] == trc.schemas
        # the continuation's own drains index this run's set, behind the
        # recording's (D-524)
        @test last(continuation.batches).writer > length(trc.schemas)
    end

    @testset "`live!` takes a replayed halt live, and the session records itself (§12.7, D-561)" begin
        (sim, trc) = recorded_run()
        sim2 = replay_twin()
        replay!(sim2, trc)
        step!(sim2; t_until = 0.5)
        @test mode(sim2) === :replay && latest(sim2).t === 0.5

        # The door moves the mode and nothing else: the trajectory stands at the
        # halt, and so does the run's trace with the header it inherited and the
        # batches it has re-recorded.
        run = sim2.run
        live!(sim2)
        @test mode(sim2) === :live && sim2.run.feed === nothing
        # the flip is a write, not a rebuild: the same run, log and trace (D-260)
        @test sim2.run === run && sim2.run.log === run.log && sim2.run.trace === run.trace
        @test lifecycle(sim2) === :initialized && latest(sim2).t === 0.5
        at_halt = trace(sim2)
        @test at_halt.last_drain === 0.4 && at_halt.batches == trc.batches
        @test same_table(at_halt.header.state.table, trc.header.state.table)

        # The remainder is *dropped*, not consumed: a batch staged now is applied
        # rather than discarded, and the continuation leaves the recording's tail.
        stage!(sim2, "rate" => 9.0)
        run!(sim2; t_end = 0.8)
        @test lifecycle(sim2) === :stopped && mode(sim2) === :live
        @test termination(sim2).source === EndTimeReached()
        @test signal(sim2, "", :rate) == 9.0
        @test latest(sim2).t === trc.last_boundary === 0.8
        cells, cells2 = logged_cells(sim), logged_cells(sim2)
        @test cells_at(cells2, at_time(cells2, 0.8)) != cells_at(cells, at_time(cells, 0.8))
        @test same_trajectory(retained_part(cells2, cells2.t .≤ 0.5),
                              retained_part(cells, cells.t .≤ 0.5))

        # …and the trace left behind is one seamless recording of the session: the
        # replayed prefix bit for bit, then the steps flown live after it.
        continuation = trace(sim2)
        @test continuation.last_drain === 0.7
        @test continuation.batches[1:length(trc.batches)] == trc.batches
        @test length(continuation.batches) == length(trc.batches) + 1
        @test last(continuation.batches).t === 0.5
    end

    @testset "`live!`'s refusals are loud, never a no-op (§12.7, §12.6, D-561)" begin
        (_, trc) = recorded_run()

        # Already `:live`, having never replayed at all…
        fresh = replay_twin()
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} live!(fresh))
        @test d.call === :live! && d.reason === :not_replaying
        @test mode(fresh) === :live && lifecycle(fresh) === :initialized

        # …and already `:live` because the replay ran to the recording's end, where
        # D-218's automatic flip already did the work.
        done = replay_twin()
        replay!(done, trc)
        run!(done)
        @test mode(done) === :live
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} live!(done))
        @test d.call === :live! && d.reason === :not_replaying

        # `live!` is not a door into `initialized`: it moves the mode of a simulation
        # that already has a trajectory, so `built` refuses as an advance entry does.
        raw = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} live!(raw))
        @test d.op === :live! && d.status === :built

        # Both terminal states refuse under the ordinary lifecycle gate.
        stopped = replay_twin()
        run!(stopped; t_end = 0.2)
        @test lifecycle(stopped) === :stopped
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} live!(stopped))
        @test d.op === :live! && d.status === :stopped

        crashed = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(crashed, set(u = (in = 0.0,)))
        stage!(crashed, "in" => true)
        @test_throws StepError run!(crashed; t_end = 5.0)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} live!(crashed))
        @test d.op === :live! && d.status === :errored
        # (`live!` from `:running` is the same gate the two advance entries share,
        # and reaching it needs `test_lifecycle.jl`'s spawned-run idiom; it is
        # asserted there, for those two entries, and not here.)
    end

    @testset "a replaying run checks the thread budget too (§12.2, §11.3)" begin
        # One claimless probe per thread of the default pool, where the spawn puts
        # the loop too, makes the run tight on every layout.
        (_, trc) = recorded_run()
        sim2 = built_twin()
        for _ in 1:Threads.nthreads()
            attach!(sim2, TailProbe(), NoClaim())
        end
        replay!(sim2, trc)
        wait(Threads.@spawn run!(sim2))
        @test lifecycle(sim2) === :initialized
        records = [writer_status(status, "loop") for status in status_series(sim2).status[2:end]]
        @test all(record.totals.thread_budget == 1 for record in records)
        @test [length(record.recent) for record in records] ==
              [1; zeros(Int, length(records) - 1)]
        @test only(records[1].recent) == ThreadBudget(Threads.nthreads(), Threads.nthreads())
    end
end

# Every discard this writer's account carried, rendered: off a published
# status's `recent` where a step's start folded it (§11.8), and off the
# run's-end sweep's warning where the device's stage landed past the last step's
# start (§12.4) — a replay ends `initialized`, so the sweep has no termination
# record to file its residue in and the log is where it surfaces.
discard_reports(sim, logs, who::String) =
    vcat(String[message(d) for status in status_series(sim).status for w in status.writers
                if w.who == who for d in w.recent if d isa ReplayDiscardedStaging],
         String[string(l.message) for l in logs
                if occursin("ReplayDiscardedStaging from $who, past the final",
                            string(l.message))])

function trace_discarded_staging()
    @testset "live staging met by a replay is discarded, and reported (§12.7, §11.8)" begin
        (sim, trc) = recorded_run()
        sim2 = built_twin()
        dev = Nudge("rate", 99.0)                   # a value that would move the trajectory
        attach!(sim2, dev, Enumerated("rate"); required = false)
        logs, _ = Test.collect_test_logs() do
            replay!(sim2, trc)
            run!(sim2)                      # devices are readers: they init and spawn
        end
        @test lifecycle(sim2) === :initialized

        # The property the discard exists to protect: the trajectory is still the
        # recording's, bit for bit, with a live writer staging into the run.
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))
        @test state(sim2, "acc") === state(sim, "acc")
        @test trace(sim2).batches == trc.batches    # and nothing of the device's is recorded

        # …and the drop is loud: one report, on the device's own cell (§11.8's
        # attribution), naming the faces it cost. Wherever the device's timing put
        # it — the account's totals, or the run's-end sweep — it is accounted once.
        who = "device 1 (Nudge)"
        @test accounted(sim2, logs, who, :replay_discarded, "ReplayDiscardedStaging")
        report = only(discard_reports(sim2, logs, who))
        @test occursin("{rate}", report)
        seen = [d for status in status_series(sim2).status for w in status.writers
                  if w.who == who for d in w.recent if d isa ReplayDiscardedStaging]
        @test all(d -> d.faces == [:rate] && 0 ≤ d.t ≤ trc.last_drain, seen)
    end
end

# A `Nudge` that stages on its exit path: it parks until the run stops, so its
# batch lands past the replay's last step's start on every thread layout.
mutable struct ExitNudge <: AbstractDevice
    face::String
    v::Float64
end
loop(dev::ExitNudge, handle) = (while running(handle); wait_next_snapshot(handle); end;
                                stage!(handle, dev.face => dev.v); nothing)

function trace_discarded_late_staging()
    @testset "staging past a replay's last step's start is discarded at the halt (§12.7, D-451)" begin
        (sim, trc) = recorded_run()
        sim2 = built_twin()
        handle = attach!(sim2, ExitNudge("rate", 99.0), Enumerated("rate"))
        logs, _ = Test.collect_test_logs() do
            replay!(sim2, trc)
            run!(sim2)
        end
        @test lifecycle(sim2) === :initialized && mode(sim2) === :live
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))

        # The batch reaches no snapshot: the halt's take reports it, and the sweep
        # presents it once.
        who = "device 1 (ExitNudge)"
        @test writer_status(latest(sim2), who).totals.replay_discarded == 0
        @test length(discard_reports(sim2, logs, who)) == 1
        @test staged_batch(handle.writer) === nothing

        # …and the live continuation does not apply it.
        batch_count = length(trace(sim2).batches)
        step!(sim2)
        @test length(trace(sim2).batches) == batch_count
    end
end

# It asks for a stop on its way out, so past the run it left.
struct ExitStopper <: AbstractDevice end
loop(::ExitStopper, handle) = (while running(handle); wait_next_snapshot(handle); end; stop!(handle))

# It asks for a stop once the device behind `ahead` has left, at the run's end too.
struct LastStopper <: AbstractDevice
    ahead::DeviceHandle
end
function loop(dev::LastStopper, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    timedwait(() -> istaskdone(dev.ahead.writer.task), 10.0) === :ok && stop!(handle)
    nothing
end

function trace_departure_past_halt()
    @testset "a departure at a replay's halt leaves the next step! alone, and a stop! ends it (§12.1, §12.4, §12.7)" begin
        (_, trc) = recorded_run()
        for (dev, taken, source) in ((TailProbe(), 3, nothing),
                                      (ExitStopper(), 0, ControlRequestedStop("device 1 (ExitStopper)")))
            sim = built_twin()
            attach!(sim, dev, Enumerated())
            replay!(sim, trc)
            run!(sim)
            @test lifecycle(sim) === :initialized && mode(sim) === :live
            @test step!(sim; steps = 3) == taken
            record = termination(sim)
            @test (record === nothing ? nothing : record.source) === source
        end
    end

    # Paused, so the departure lands ahead of the recording's end on every layout.
    @testset "a required device that leaves or fails its init! ends a replay (§12.4, §12.7, D-569)" begin
        (_, trc) = recorded_run()
        for (dev, how) in ((Pad("p"), :returned), (BadInit(), :init_failed))
            sim = built_twin()
            attach!(sim, dev, Enumerated())
            replay!(sim, trc)
            pause!(sim)
            _, ended = Test.collect_test_logs(() -> ends_while_paused!(sim))
            @test ended
            @test lifecycle(sim) === :stopped && mode(sim) === :replay
            @test latest(sim).t === trc.header.state.t
            @test termination(sim).source === DeviceDeparted("device 1 ($(nameof(typeof(dev))))", how)
        end
    end

    @testset "a stop! issued at a replay's halt stands though a required device left first (§12.1, §12.7, D-570)" begin
        (_, trc) = recorded_run()
        sim = built_twin()
        ahead = attach!(sim, TailProbe(), Enumerated())
        attach!(sim, LastStopper(ahead), Enumerated())
        replay!(sim, trc)
        run!(sim)
        @test lifecycle(sim) === :initialized && mode(sim) === :live
        @test step!(sim; steps = 3) == 0
        @test termination(sim).source === ControlRequestedStop("device 2 (LastStopper)")
    end
end

# The simulation `late_stage` stages into, once, from inside a step: on the
# loop task, so the batch lands past that step's start on every thread layout.
const LATE_STAGE_TARGET = Ref{Any}(nothing)
function late_stage(u)
    sim = LATE_STAGE_TARGET[]
    sim === nothing || (LATE_STAGE_TARGET[] = nothing; stage!(sim, "in" => 5.0))
    u
end
late_stage_model() = Group((; c = Fn{Float64}(late_stage));
                           input_wires = ("in" => "c/u",), output_wires = ("c/y" => "y",))

function trace_discarded_stepped_staging()
    @testset "a stepped replay's halt discards late staging, reported at the next step's start (§12.7, D-451)" begin
        sim = Simulation(late_stage_model(); h_max = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        stage!(sim, "in" => 1.0)
        step!(sim; steps = 4)
        trc = trace(sim)

        sim2 = Simulation(late_stage_model(); h_max = 1//10)
        init!(sim2, set(u = (in = 0.0,)))
        replay!(sim2, trc)
        step!(sim2; steps = 3)
        LATE_STAGE_TARGET[] = sim2                  # armed for the recording's last step
        @test step!(sim2; steps = 2) == 1          # the recording bounds the advance
        @test LATE_STAGE_TARGET[] === nothing && mode(sim2) === :live
        @test lifecycle(sim2) === :initialized

        # No sweep ran, so the report waits in the harness writer's cell: the
        # live continuation's first step folds it, and drains no batch.
        batch_count = length(trace(sim2).batches)
        boundary = latest(sim2).boundary
        step!(sim2)
        @test length(trace(sim2).batches) == batch_count
        @test writer_status(latest(sim2), "harness").totals.replay_discarded == 1
        history = status_series(sim2)
        seen = [d for (b, status) in zip(history.boundary, history.status) if b > boundary
                  for d in writer_status(status, "harness").recent
                  if d isa ReplayDiscardedStaging]
        @test only(seen).faces == [:in] && only(seen).t === 0.4
    end
end

# The writer whose word `release_held` leaves pending, once, from inside a step: on the loop
# task, past that step's start, as a stage in flight on another task would land.
const HELD_WRITER = Ref{Any}(nothing)
function release_held(u)
    writer = HELD_WRITER[]
    writer === nothing || (HELD_WRITER[] = nothing; leave_word!(writer))
    u
end
release_model() = Group((; c = Fn{Float64}(release_held));
                        input_wires = ("in" => "c/u",), output_wires = ("c/y" => "y",))

# The same, through a task scheduled from inside the advance's last step. Queued
# on the loop task's thread, it first runs once the advance's tail yields.
function release_from_tail(u)
    writer = HELD_WRITER[]
    writer === nothing || (HELD_WRITER[] = nothing; @async leave_word!(writer))
    u
end
tail_release_model() = Group((; c = Fn{Float64}(release_from_tail));
                             input_wires = ("in" => "c/u",), output_wires = ("c/y" => "y",))

function trace_discarded_inflight_staging()
    @testset "a replaying step's start skips a stage in flight, and the next one discards it under its own time (§11.4, §12.7)" begin
        sim = Simulation(release_model(); h_max = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        stage!(sim, "in" => 1.0)
        step!(sim; steps = 4)
        trc = trace(sim)

        sim2 = Simulation(release_model(); h_max = 1//10)
        init!(sim2, set(u = (in = 0.0,)))
        replay!(sim2, trc)
        step!(sim2; steps = 1)
        stage!(sim2, "in" => 9.0)
        writer = harness(sim2)
        hold_word!(writer)                          # a stage in flight at the second step's start
        HELD_WRITER[] = writer                      # that lands inside the step
        @test step!(sim2; steps = 2) == 2
        @test HELD_WRITER[] === nothing
        seen = [d for status in status_series(sim2).status
                  for d in writer_status(status, "harness").recent if d isa ReplayDiscardedStaging]
        @test only(seen).faces == [:in] && only(seen).t === 0.2
        @test staged_batch(harness(sim2)) === nothing
        @test signal(sim2, "", :in) === 1.0         # the recording's level, never 9.0
    end

    @testset "a replaying advance's tail waits out a stage in flight and discards its batch (§11.4, §12.7)" begin
        sim = Simulation(tail_release_model(); h_max = 1//10)
        init!(sim, set(u = (in = 0.0,)))
        stage!(sim, "in" => 1.0)
        step!(sim; steps = 4)
        trc = trace(sim)

        sim2 = Simulation(tail_release_model(); h_max = 1//10)
        init!(sim2, set(u = (in = 0.0,)))
        replay!(sim2, trc)
        step!(sim2; steps = 1)
        stage!(sim2, "in" => 9.0)
        writer = harness(sim2)
        hold_word!(writer)                          # a stage in flight through the second step
        HELD_WRITER[] = writer                      # that lands in the tail's wait
        @test step!(sim2; steps = 1) == 1
        @test staged_batch(harness(sim2)) === nothing
        step!(sim2)                                 # whose start reports the tail's discard
        seen = [d for status in status_series(sim2).status
                  for d in writer_status(status, "harness").recent if d isa ReplayDiscardedStaging]
        @test only(seen).faces == [:in] && only(seen).t === 0.2
        @test signal(sim2, "", :in) === 1.0
    end
end

# The harness arm of the same discard, with a concurrent route into it: a
# spawned device whose `stage!(sim, …)` — the harness writer's own surface,
# not the device's claim — lands mid-replay, step after step, from its own
# task beside the loop on the calling task (§11.1). It waits after each stage, since a
# step skips a cell with a stage in flight, and a suspended poker could hide every one.
mutable struct HarnessPoker <: AbstractDevice
    sim::Any
    @atomic stages::Int
end
HarnessPoker() = HarnessPoker(nothing, 0)
loop(dev::HarnessPoker, handle) = (while running(handle);
                                   stage!(dev.sim, "ref" => 99.0); @atomic dev.stages += 1;
                                   wait_next_snapshot(handle); end;
                                   nothing)

function trace_discarded_harness()
    @testset "live staging into the harness is discarded on its own cell (§12.7, §11.8)" begin
        sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        stage!(sim, "ref" => 2.0)
        step!(sim; steps = 400)
        trc = trace(sim)

        sim2 = built_twin()
        dev = HarnessPoker()
        attach!(sim2, dev, Enumerated("rate"))     # the device claims `rate`; `ref` stays the harness's
        dev.sim = sim2
        # The replay starts paused and resumes once the poker has staged, so the
        # stage lands inside the recording however late the poker's task starts
        # (§12.1). The timeout only bounds a poker that never stages.
        pause!(sim2)
        gate = Threads.@spawn (timedwait(() -> (@atomic dev.stages) > 0, 60.0; pollint = 0.001);
                               resume!(sim2))
        logs, _ = Test.collect_test_logs() do
            replay!(sim2, trc)
            run!(sim2)
        end
        wait(gate)
        @test lifecycle(sim2) === :initialized

        # The same property the device arm buys, through the other writer: the
        # trajectory is the recording's bit for bit, and none of the poker's 99.0 is
        # recorded — the header's `ref` survives to the end.
        @test same_trajectory(logged_cells(sim2), logged_cells(sim))
        @test trace(sim2).batches == trc.batches
        @test signal(sim2, "", :ref) == 2.0

        # …and the drop is loud on the *harness* cell (§11.8's attribution), naming
        # the faces it cost — the device's own account untouched, it never staged.
        seen = [d for status in status_series(sim2).status for w in status.writers
                  if w.who == "harness" for d in w.recent if d isa ReplayDiscardedStaging]
        @test !isempty(discard_reports(sim2, logs, "harness"))
        @test all(d -> d.faces == [:ref] && 0 ≤ d.t ≤ trc.last_drain, seen)
        @test writer_status(latest(sim2), "harness").totals.replay_discarded ≥ length(seen) ≥ 1
        @test writer_status(latest(sim2), "device 1 (HarnessPoker)").totals.replay_discarded == 0
    end

    @testset "a changed parameter replays deterministically: the what-if replay (§12.7, D-274)" begin
        (sim, trc) = recorded_run()
        # Same structure, a different gain — *parametric* difference, on the
        # non-error side of §12.7's line: the recorded inputs re-driven through a
        # modified model. The trace's header holds the recording model's state, so
        # the modified model is initialized under the authored condition, which
        # comes from outside the trace, and the feed restores nothing.
        # Determinism is promised; reproduction is not.
        what_if() = (candidate = Simulation(replay_model(9.0); h_max = 1//10, Δt_base = 1//10);
                     init!(candidate, set(u = (ref = 1.0, rate = 0.0)));
                     candidate)
        first_run = what_if()
        replay!(first_run, trc; from = checkpoint(first_run))
        run!(first_run)
        @test lifecycle(first_run) === :initialized && mode(first_run) === :live
        @test latest(first_run).t === trc.last_boundary
        @test state(first_run, "plant").q != state(sim, "plant").q
        # the new trace opens from the simulation's own state and re-records the feed
        @test trace(first_run).header.state.t === 0.0 && trace(first_run).batches == trc.batches

        # Deterministic: the same what-if twice is the same trajectory.
        second_run = what_if()
        replay!(second_run, trc; from = checkpoint(second_run))
        run!(second_run)
        @test same_trajectory(logged_cells(second_run), logged_cells(first_run))
        @test series(second_run, reads()).boundary == series(first_run, reads()).boundary

        # The entry pass runs under this form too: a deployment change is never a
        # what-if (§12.7).
        coarse = Simulation(replay_model(9.0); h_max = 1//20, Δt_base = 1//20)
        init!(coarse, set(u = (ref = 1.0, rate = 0.0)))
        err = failure(() -> replay!(coarse, trc; from = checkpoint(coarse)))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        @test any(d.what === :deployment && d.name === :h_max for d in diagnostics(err))
        @test coarse.model.steps == 0 && lifecycle(coarse) === :initialized

        # …and a simulation with no state yet has none to start from.
        raw = Simulation(replay_model(9.0); h_max = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} replay!(raw, trc; from = checkpoint(raw)))
        @test d.op === :checkpoint && d.status === :built
    end

    @testset "the lifecycle and range refusals of `replay!` (§12.7, §12.6)" begin
        (_, trc) = recorded_run()
        # The recording keywords are the door's own, collected under its name.
        target = replay_twin()
        err = failure(() -> replay!(target, trc; trace = nothing, log_every = 0))
        @test err isa DiagnosticError && all(d isa ArgumentInvalid && d.call === :replay! &&
                                             d.reason === :range for d in diagnostics(err))
        @test [(d.argument, d.value) for d in diagnostics(err)] ==
              [(:trace, nothing), (:log_every, 0)]
        @test lifecycle(target) === :initialized && target.model.steps == 0 &&
              mode(target) === :live

        # `errored` is terminal (§13.6): never resumable, never re-initialized, and
        # `replay!` is refused there exactly as `init!` is — reproduction is
        # replaying the trace on a *fresh* simulation, which is the arm above.
        crashed = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(crashed, set(u = (in = 0.0,)))
        own = trace(crashed)
        stage!(crashed, "in" => true)
        @test_throws StepError run!(crashed; t_end = 5.0)        # §13.4's wrap, the cause one level down
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} replay!(crashed, own))
        @test d.op === :replay! && d.status === :errored
        @test d.legal == [:built, :initialized, :stopped]   # §12.6's stopped-sim row
        # (`replay!` from `:running` is the same gate one line above it, and reaching
        # it needs the spawned-run idiom `test_lifecycle.jl` exercises for `init!`
        # and `run!`; it is asserted there, for those two entries, and not here.)
    end

    @testset "a replay runs under the kill switch, and records nothing (§11.5, §12.7)" begin
        (sim, trc) = recorded_run()
        off = replay_twin(; trace = false)
        replay!(off, trc; trace = false)
        run!(off)       # the replay's own run takes the switch (D-261); the feed
        @test lifecycle(off) === :initialized   # is compiled from the `Trace` in hand, never the target's
        @test same_trajectory(logged_cells(off), logged_cells(sim))
        @test off.run.trace === nothing        # the switch rides on the run (D-260)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trace(off))
        @test d.reason === :disabled
    end
end

# --- checkpoints and the restoring doors (§12.6, §12.7, D-274) ------------------
# `checkpoint` takes the executor's state at rest, `restore!` puts it back
# as a door, and replay is a restore plus the feed — which is what makes a seek.

# A session over `replay_model()` out to t = 1.0, staged across steps: batches
# at 0, 0.3 and 0.7 s.
function long_recorded_run()
    sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
    init!(sim, set(u = (ref = 1.0, rate = 0.0)))
    stage!(sim, "ref" => 2.0)
    step!(sim; steps = 3)
    stage!(sim, "rate" => 1.0)
    step!(sim; steps = 4)
    stage!(sim, "ref" => 3.0)
    step!(sim; steps = 3)
    (sim, trace(sim))
end

# The pendulum with a third continuous state, its ports unchanged, and with its
# two ports declared in the other order: each agrees with `Pendulum` on every
# path, cell size and store type, and a restore that copies by position has to
# refuse it all the same.
struct ClockedPendulum <: AbstractComponent end
x_init(::ClockedPendulum) = (θ = 0.0, ω = 0.0, e = 0.0)
u_types(::ClockedPendulum) = (u = Float64,)
y_types(::ClockedPendulum) = (θ = Float64, ω = Float64)
y_state(::ClockedPendulum, (; x)) = (θ = x.θ, ω = x.ω)
x_deriv(::ClockedPendulum, (; x, u)) =
    (θ = x.ω, ω = -9.81 * sin(x.θ) - 0.5 * x.ω + u.u, e = 1.0)

struct SwappedPendulum <: AbstractComponent end
x_init(::SwappedPendulum) = (θ = 0.0, ω = 0.0)
u_types(::SwappedPendulum) = (u = Float64,)
y_types(::SwappedPendulum) = (ω = Float64, θ = Float64)
y_state(::SwappedPendulum, (; x)) = (ω = x.ω, θ = x.θ)
x_deriv(::SwappedPendulum, (; x, u)) = (θ = x.ω, ω = -9.81 * sin(x.θ) - 0.5 * x.ω + u.u)

# The pendulum with its two states declared in the other order, its ports
# unchanged: the same block width, each position holding the other state.
struct ReorderedPendulum <: AbstractComponent end
x_init(::ReorderedPendulum) = (ω = 0.0, θ = 0.0)
u_types(::ReorderedPendulum) = (u = Float64,)
y_types(::ReorderedPendulum) = (θ = Float64, ω = Float64)
y_state(::ReorderedPendulum, (; x)) = (θ = x.θ, ω = x.ω)
x_deriv(::ReorderedPendulum, (; x, u)) =
    (ω = -9.81 * sin(x.θ) - 0.5 * x.ω + u.u, θ = x.ω)

# A ramp `q̇ = 1` counting its firings in `n`, declaring the guards `names` in
# that order: `low` holds from q = 0.25 on, `high` never within a test. Every
# other declaration is shared, so two ramps agree on everything the fingerprint
# holds but the events.
struct GuardedRamp{names} <: AbstractComponent end
x_init(::GuardedRamp) = (q = 0.0,)
m_init(::GuardedRamp) = (n = 0,)
y_types(::GuardedRamp) = (q = Float64, n = Int)
y_state(::GuardedRamp, (; x, m)) = (q = x.q, n = m.n)
x_deriv(::GuardedRamp, (; x)) = (q = one(x.q),)
ramp_low(::GuardedRamp, (; x)) = x.q ≥ 0.25
ramp_high(::GuardedRamp, (; x)) = x.q ≥ 10.0
ramp_count(::GuardedRamp, (; m)) = (m = (n = m.n + 1,),)
state_events(::GuardedRamp{names}) where {names} =
    NamedTuple{names}(Tuple(StateEvent(name === :low ? ramp_low : ramp_high, ramp_count; localized = false)
                            for name in names))

# A tick that raises an `InterruptException` when armed: a synchronous throw from
# a boundary phase, after the step's integration and before its publication, so
# the step is cut with the clock at its end (§12.4, §13.4).
struct TickInterrupter <: AbstractComponent end
s_init(::TickInterrupter) = (n = 0,)
u_types(::TickInterrupter) = (arm = Bool,)
y_types(::TickInterrupter) = (n = Int,)
y_state(::TickInterrupter, (; s)) = (n = s.n,)
s_update(::TickInterrupter, (; s, u)) = u.arm ? throw(InterruptException()) : (n = s.n + 1,)

# The model state `state` with its clock moved to `t`, as only a hand can build it.
retimed(state::ModelState, t) =
    ModelState(state.x, state.s, state.m, state.table, state.prior, state.stepper, t,
               state.t₀, state.deployment)

# A refused call writes nothing: the simulation against a checkpoint taken
# before it, field by field.
function assert_unwritten(sim, before::Checkpoint)
    after = checkpoint(sim)
    @test after.state.x == before.state.x && after.state.s == before.state.s && after.state.m == before.state.m
    @test after.state.prior == before.state.prior && sim.model.executor.events.last == before.state.prior
    @test same_table(after.state.table, before.state.table)
    @test (after.state.t, after.boundary, after.state.t₀, after.land_at, after.last_drain) ==
          (before.state.t, before.boundary, before.state.t₀, before.land_at, before.last_drain)
end

function trace_restore()
    @testset "`restore!` is a door: a fresh run from the checkpoint, one snapshot (§12.6, D-274)" begin
        (sim, _) = recorded_run()
        cp = checkpoint(sim)
        @test cp isa Checkpoint
        @test cp.state.t === 0.8 && cp.boundary == sim.run.boundary == latest(sim).boundary + 1

        twin = replay_twin()                       # another state, another run
        stage!(twin, "ref" => 99.0)                # staged before the door: dropped by it
        old_run = twin.run
        restore!(twin, cp)
        @test lifecycle(twin) === :initialized && mode(twin) === :live
        @test termination(twin) === nothing
        @test twin.run !== old_run && twin.run.log !== old_run.log &&
              twin.run.trace !== old_run.trace

        # the trace's header is the checkpoint restored, field by field and detached
        header = trace(twin).header
        @test header !== cp && header.state.x !== cp.state.x && header.state.x == cp.state.x
        @test header.state.s == cp.state.s && header.state.m == cp.state.m && header.state.prior == cp.state.prior
        @test same_table(header.state.table, cp.state.table)
        @test (header.state.t, header.boundary, header.state.t₀) ==
              (cp.state.t, cp.boundary, cp.state.t₀)
        @test header.state.deployment == cp.state.deployment
        # and it has drained nothing yet
        @test trace(twin).last_drain === nothing && isempty(trace(twin).batches)
        @test trace(twin).last_boundary === cp.state.t

        # One snapshot, at the checkpoint's `t`, re-publishing the checkpoint's
        # boundary under its own ordinal: the run counts `cp.boundary` after it.
        @test length(series(twin, reads()).t) == 1
        @test latest(twin).t === cp.state.t
        @test latest(twin).boundary == cp.boundary - 1 == latest(sim).boundary
        @test snap_cells(latest(twin)) == snap_cells(latest(sim))
        @test twin.run.boundary == cp.boundary
        @test state(twin, "plant").q === state(sim, "plant").q
        @test state(twin, "acc") === state(sim, "acc") && modes(twin, "b") === modes(sim, "b")

        # The staged batch is gone, and the next step is the original's next step.
        @test step!(twin) == 1 && step!(sim) == 1
        @test signal(twin, "", :ref) == 2.0
        @test snap_cells(latest(twin)) == snap_cells(latest(sim))
        @test latest(twin).boundary == latest(sim).boundary

        # `run!` is legal from the door, and the restored run's trace replays: its
        # header is restored and its records apply at their own times.
        run!(twin; t_end = 1.4)
        @test lifecycle(twin) === :stopped
        third = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        replay!(third, trace(twin))
        run!(third)
        @test same_trajectory(logged_cells(third), logged_cells(twin))
        @test series(third, reads()).boundary == series(twin, reads()).boundary

        # Under the door's kill switch the run has no trace at all (§11.5, D-261).
        untraced = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        restore!(untraced, cp; trace = false)
        @test untraced.run.trace === nothing && lifecycle(untraced) === :initialized
        restore!(untraced, cp.state; trace = false)    # and so does the state's door
        @test untraced.run.trace === nothing && lifecycle(untraced) === :initialized
    end

    @testset "bare and named stores and ports checkpoint and replay bitwise (§12.6, §12.7, D-437, D-438)" begin
        (sim, cp) = mixed_bare_run()
        @test modes(sim, "stores/latch") === true      # the reset landed inside the recording
        twin = Simulation(mixed_bare_model(); h_max = 1//10, Δt_base = 1//10)
        init!(twin, set(u = (u = 0.0, p = 0.0)))
        replay!(twin, trace(sim))
        run!(twin)
        @test same_trajectory(logged_cells(twin), logged_cells(sim))
        @test (state(twin, "stores/acc"), state(twin, "stores/latch"), state(twin, "stores/tick")) ===
              (state(sim, "stores/acc"), state(sim, "stores/latch"), state(sim, "stores/tick"))
        @test state(twin, "stores/plant").q === state(sim, "stores/plant").q
        @test (signal(twin, "ports/plant/spin"), signal(twin, "ports", :total)) ===
              (signal(sim, "ports/plant/spin"), signal(sim, "ports", :total))
        # Restored at 0.3 s and fed the same, the run lands on the same cells.
        restored = Simulation(mixed_bare_model(); h_max = 1//10, Δt_base = 1//10)
        restore!(restored, cp)
        stage!(restored, "p" => 1.0)
        step!(restored; steps = 11)
        @test latest(restored).t === latest(sim).t && snap_cells(latest(restored)) == snap_cells(latest(sim))
        @test state(restored, "stores/acc") === state(sim, "stores/acc") &&
              modes(restored, "stores/latch") === modes(sim, "stores/latch")
    end

    @testset "the refusals of `checkpoint` and `restore!` (§12.6, D-274)" begin
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(
            Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)))
        @test d.op === :checkpoint && d.status === :built && d.legal == [:initialized, :stopped]

        crashed = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(crashed, set(u = (in = 0.0,)))
        before = checkpoint(crashed)
        stage!(crashed, "in" => true)
        @test_throws StepError run!(crashed; t_end = 5.0)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(crashed))
        @test d.op === :checkpoint && d.status === :errored
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} restore!(crashed, before))
        @test d.op === :restore! && d.status === :errored
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} restore!(crashed,
                                                                            before.state))
        @test d.op === :restore! && d.status === :errored

        # `running` is the §11.3 freeze, reached with `test_lifecycle.jl`'s idiom:
        # both ends of the run are test-controlled.
        spinning = Simulation(armed(); h_max = 1//100)
        attach!(spinning, TailProbe(), NoClaim())
        init!(spinning, set(u = (in = 0.0,)))
        task = Threads.@spawn run!(spinning; t_end = 3.0e5)
        while lifecycle(spinning) !== :running && !istaskdone(task)
            yield()
        end
        running_checkpoint = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(spinning))
        stage!(spinning, "in" => 1.0)
        wait(task)
        @test running_checkpoint.op === :checkpoint && running_checkpoint.status === :running

        # A run that a request stopped at a `t*` rests there, inside its step, and
        # is checkpointed like any other.
        sim = Simulation(overloaded(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 5.0)
        @test lifecycle(sim) === :stopped
        @test checkpoint(sim).state.t === latest(sim).t
        @test latest(sim).t ≈ 0.315 atol = 1e-6

        # An interrupt from model code cuts its step like any throw and ends the
        # run `errored`. Thrown from a boundary phase it leaves the clock at the
        # step's end, the stores possibly mid-boundary, and thrown mid-integration
        # inside the step: the lifecycle refuses both, wherever the clock stands, and
        # `linearize`'s default form with them.
        for (model, at_end) in ((fed(TickInterrupter(), "arm"), true),
                                      (fed(Interrupter(), "arm"), false))
            abandoned = Simulation(model; h_max = 1//10, Δt_base = 1//10)
            init!(abandoned, set(u = (in = false,)))
            step!(abandoned; steps = 2)
            stage!(abandoned, "in" => true)
            err = failure(() -> run!(abandoned; t_end = 5.0))
            @test err isa StepError{InterruptException} && err.t_entry === 0.2
            @test lifecycle(abandoned) === :errored
            @test termination(abandoned).source isa LoopError
            @test latest(abandoned).t === 0.2
            @test (abandoned.model.executor.clock.t == 0.3) == at_end    # the third step's
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(abandoned))
            @test d.op === :checkpoint && d.status === :errored
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(abandoned, taps()))
            @test d.op === :linearize && d.status === :errored
        end

        # A checkpoint holds the clock the loop wrote, at any origin: near zero,
        # where `t` has few ulps to spare, and far from it.
        for (t0, steps) in ((-0.3, 3), (-0.30000000000000004, 3), (1.0e9, 5))
            anchored = Simulation(fed(Plant(), "u"); h_max = 1//10)
            init!(anchored, set(u = (in = 0.0,)); t0 = t0)
            step!(anchored; steps)
            @test checkpoint(anchored).state.t === Float64(Rational(t0) + steps // 10)
        end

        # Another deployment is a fingerprint mismatch, collected before any write.
        (recorded, _) = recorded_run()
        cp = checkpoint(recorded)
        fine = Simulation(replay_model(); h_max = 1//20, Δt_base = 1//20)
        err = failure(() -> restore!(fine, cp))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        d = only(x for x in diagnostics(err) if x.name === :h_max)
        @test d.what === :deployment && d.expected === 1//10 && d.found === 1//20
        @test lifecycle(fine) === :built

        # A state taken on a model at another scalar is refused by dispatch, with
        # the same kind, by a simulation and by a model (D-317, D-319).
        dual_model = Model(replay_model(), D8; h_max = 1//10, Δt_base = 1//10)
        init!(dual_model, set(u = (ref = 1.0, rate = 0.0)))
        dual_state = checkpoint(dual_model)
        d = carried(@test_throws DiagnosticError{CheckpointMismatch} restore!(
            Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10), dual_state))
        @test d.what === :scalar && d.expected === D8 && d.found === Float64
        d = carried(@test_throws DiagnosticError{CheckpointMismatch} restore!(
            Model(replay_model(); h_max = 1//10, Δt_base = 1//10), dual_state))
        @test d.what === :scalar && d.expected === D8 && d.found === Float64

        # The recording keywords are the door's own, validated under its name.
        d = only(diagnostics(failure(() -> restore!(Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10), cp;
                                                    log_every = 0))))
        @test d isa ArgumentInvalid && d.call === :restore!
        @test d.argument === :log_every && d.value == 0
    end
end

function trace_resumed_replay()
    @testset "a seek: the feed `from` a checkpoint the recording passed through (§12.7, D-274)" begin
        (sim, trc) = long_recorded_run()
        # the checkpoint at 0.5, from a second run of the recording halted there
        halted = replay_twin()
        replay!(halted, trc)
        step!(halted; steps = 5)
        cp = checkpoint(halted)
        @test cp.state.t === 0.5

        seeker = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        replay!(seeker, trc; from = cp)
        run!(seeker)
        @test lifecycle(seeker) === :initialized && mode(seeker) === :live
        @test latest(seeker).t === trc.last_boundary
        # bitwise the original from 0.5, ordinals included
        cells = logged_cells(sim)
        from_seek = retained_part(cells, cells.boundary .≥ cp.boundary - 1)
        @test same_trajectory(logged_cells(seeker), from_seek)
        @test series(seeker, reads()).boundary == from_seek.boundary
        @test state(seeker, "plant").q === state(sim, "plant").q
        @test state(seeker, "acc") === state(sim, "acc")
        # the re-recorded trace holds the records from 0.5 s on
        @test trace(seeker).batches == [b for b in trc.batches if b.t ≥ 0.5]
    end

    @testset "a halt before the time a replay opened at is refused (§12.7, D-274, D-584)" begin
        (_, trc) = long_recorded_run()
        halted = replay_twin()
        replay!(halted, trc)
        step!(halted; steps = 5)
        cp = checkpoint(halted)
        opened = built_twin()
        restore!(opened, cp)
        step!(opened; steps = 3)
        late = trace(opened)
        @test late.header.state.t === 0.5 && late.last_boundary === 0.8

        # The trace opens at 0.5 s, so an instant short of it is one the replay
        # never stands at, and that time itself halts at once.
        target = built_twin()
        replay!(target, late)
        for bad in (0.2, 0.45)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(target; t_until = bad))
            @test d.argument === :t_until && d.value === bad
        end
        @test step!(target; t_until = 0.5) == 0
        @test lifecycle(target) === :initialized && latest(target).t === 0.5
        @test mode(target) === :replay
    end

    @testset "a paced replay with a device that `t_end` stopped goes on from its own checkpoint (§12.6, §12.7, D-274)" begin
        (sim, trc) = recorded_run()
        stopped = built_twin()
        probe = TailProbe()
        attach!(stopped, probe, NoClaim())
        replay!(stopped, trc)
        run!(stopped; pace = 10, t_end = 0.5)
        @test lifecycle(stopped) === :stopped && mode(stopped) === :replay
        @test latest(stopped).t === 0.5
        first_part = logged_cells(stopped)

        # The rest of the recording, in a second run.
        replay!(stopped, trc; from = checkpoint(stopped))
        run!(stopped; pace = 10)
        @test lifecycle(stopped) === :initialized && mode(stopped) === :live
        @test probe.log == [:init, :shutdown, :init, :shutdown]
        cells, second_part = logged_cells(sim), logged_cells(stopped)
        @test same_trajectory(first_part, retained_part(cells, cells.t .≤ 0.5))
        @test same_trajectory(second_part, retained_part(cells, cells.boundary .≥ last(first_part.boundary)))

        # Or live from the stop, the rest of the recording dropped.
        replay!(stopped, trc)
        run!(stopped; t_end = 0.5)
        restore!(stopped, checkpoint(stopped))
        stage!(stopped, "rate" => 9.0)
        run!(stopped; t_end = 0.8)
        @test signal(stopped, "", :rate) == 9.0
        # The second run's trace opens at the stop.
        @test trace(stopped).header.state.t === 0.5 === only(trace(stopped).batches).t
    end
end

function trace_fingerprint()
    @testset "the fingerprint covers what the restore copies by position (§12.6, §12.7, D-274)" begin
        source = Simulation(fed(Pendulum(), "u"); h_max = 1//10)
        init!(source, combine(at("c", condition(Pendulum(); θ = 0.3)),
                              set(u = (in = 0.0,))))
        step!(source; steps = 2)
        cp = checkpoint(source)

        # One continuous state more: the component's `x` type, which fixes its
        # block in the flat buffer, and the refusal names it before any write,
        # at both doors.
        pendulum_x = @NamedTuple{θ::Float64, ω::Float64}
        clocked_x = @NamedTuple{θ::Float64, ω::Float64, e::Float64}
        wider = Simulation(fed(ClockedPendulum(), "u"); h_max = 1//10)
        init!(wider, set(u = (in = 0.0,)))
        d = only(diagnostics(failure(() -> restore!(wider, cp))))
        @test d isa CheckpointMismatch && d.what === :layout
        @test d.path == "c" && d.name === :x && d.expected === pendulum_x && d.found === clocked_x
        @test wider.model.executor.xbuf == [0.0, 0.0, 0.0] && wider.model.steps == 0
        replayed = Simulation(fed(ClockedPendulum(), "u"); h_max = 1//10)
        d = only(diagnostics(failure(() -> replay!(replayed, trace(source)))))
        @test d isa CheckpointMismatch && d.name === :x && lifecycle(replayed) === :built
        # …and one fewer is the same refusal, never a copy out of bounds
        d = only(diagnostics(failure(() -> restore!(source, checkpoint(wider)))))
        @test d isa CheckpointMismatch && d.name === :x
        @test d.expected === clocked_x && d.found === pendulum_x
        @test latest(source).t === 0.2

        # The same width with the states in the other order: each position would
        # take the other state, so the type is compared, not the width.
        reordered = Simulation(fed(ReorderedPendulum(), "u"); h_max = 1//10)
        init!(reordered, set(u = (in = 0.0,)))
        before = checkpoint(reordered)
        d = only(diagnostics(failure(() -> restore!(reordered, cp))))
        @test d isa CheckpointMismatch && d.what === :layout && d.path == "c" && d.name === :x
        @test d.expected === pendulum_x && d.found === @NamedTuple{ω::Float64, θ::Float64}
        assert_unwritten(reordered, before)
        d = only(diagnostics(failure(() -> replay!(reordered, trace(source)))))
        @test d isa CheckpointMismatch && d.name === :x
        assert_unwritten(reordered, before)

        # The same ports in another order: every cell has its type, not its place.
        swapped = Simulation(fed(SwappedPendulum(), "u"); h_max = 1//10)
        init!(swapped, set(u = (in = 0.0,)))
        err = failure(() -> restore!(swapped, cp))
        @test err isa DiagnosticError &&
              all(d -> d isa CheckpointMismatch && d.what === :port && d.path == "c",
                  diagnostics(err))
        @test [d.name for d in diagnostics(err)] == [:θ, :ω]
        @test diagnostics(err)[1].expected == (Float64, (0,)) &&
              diagnostics(err)[1].found == (Float64, (1,))
        @test swapped.model.steps == 0 && lifecycle(swapped) === :initialized

        # Other ports altogether, one leaf wider: the cells that differ are named,
        # and the root input they shift is not reported, having kept its type.
        err = failure(() -> restore!(Simulation(fed(VectorPlant(), "u"); h_max = 1//10), cp))
        ports = [d.name for d in diagnostics(err)
                 if d isa CheckpointMismatch && d.what === :port]
        @test ports == [:power, :q, :θ, :ω]
        d = only(d for d in diagnostics(err) if d.what === :port && d.name === :q)
        @test d.path == "c" && d.expected === nothing && d.found == (SVector{2,Float64}, (0,))
    end

    @testset "the fingerprint covers the guards: the priors are copied by position (§12.6, D-274)" begin
        # Five steps in, `low` has fired at the third and holds: its prior is set.
        ramp(names) =
            (sim = Simulation(single(GuardedRamp{names}()); h_max = 1//10);
             init!(sim); step!(sim; steps = 5); sim)
        low_high = ramp((:low, :high))
        cp = checkpoint(low_high)
        @test cp.state.prior == [true, false]

        # A guard more, a guard fewer, the same guards in the other order: each
        # refused before any write, never a stale prior, a `BoundsError` or a
        # holding guard firing again.
        for (names, found) in (((:low,), [("c", :low)]),
                               ((:high, :low), [("c", :high), ("c", :low)]))
            target = ramp(names)
            before = checkpoint(target)
            d = only(diagnostics(failure(() -> restore!(target, cp))))
            @test d isa CheckpointMismatch && d.what === :layout && d.name === :events
            @test d.path == "" && d.expected == [("c", :low), ("c", :high)] && d.found == found
            assert_unwritten(target, before)
        end
        target = ramp((:low, :high))
        low_only = checkpoint(ramp((:low,)))
        before = checkpoint(target)
        d = only(diagnostics(failure(() -> restore!(target, low_only))))
        @test d.name === :events && d.expected == [("c", :low)] && d.found == [("c", :low), ("c", :high)]
        assert_unwritten(target, before)
        # …at replay's entry pass too
        target = ramp((:high, :low))
        before = checkpoint(target)
        d = only(diagnostics(failure(() -> replay!(target, trace(low_high)))))
        @test d isa CheckpointMismatch && d.name === :events
        assert_unwritten(target, before)

        # Off the nominal activation the events compile out, so the list is
        # empty, and a `Dual` model's state goes back into its twin (D-317, D-319).
        dual = Model(single(GuardedRamp{(:low, :high)}()), D8; h_max = 1//10)
        init!(dual); steps!(dual, 5)
        dual_state = checkpoint(dual)
        @test isempty(dual_state.prior)
        # The restore is a model door: a twin never initialized leaves it
        # consistent.
        twin = Model(single(GuardedRamp{(:low, :high)}()), D8; h_max = 1//10)
        @test !twin.consistent
        restore!(twin, dual_state)
        @test twin.consistent
        @test state(twin, "c") == state(dual, "c")
        # The executor's method is typed by scalar, so a `D8` state never
        # enters a `Float64` executor.
        @test_throws MethodError _restore_state!(low_high.model.executor, dual_state)
    end
end

function trace_model_checkpoints()
    @testset "`checkpoint` and `restore!` on a model: the state alone, and a standalone state entering a simulation (§12.6, D-319)" begin
        initial_condition = set(u = (ref = 1.0, rate = 0.0))
        model = Model(replay_model(); h_max = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(model))
        @test d.op === :checkpoint && d.status === :inconsistent && d.legal == [:consistent]
        init!(model, initial_condition)
        steps!(model, 3)
        model_state = checkpoint(model)
        @test model_state isa ModelState{Float64}
        @test model_state.t === 0.3 && model_state.t₀ === 0//1   # the float nearest 3//10 (D-456)

        # The state opens a fresh trajectory at its own time: the restored
        # boundary under boundary zero's ordinal, the run's counter one past it.
        sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        restore!(sim, model_state)
        @test lifecycle(sim) === :initialized && mode(sim) === :live
        @test sim.run.boundary == 1 && latest(sim).boundary == 0
        @test latest(sim).t === model_state.t === trace(sim).last_boundary
        @test state(sim, "plant") === state(model, "plant")

        # It goes on as the trajectory `init!` opens under the same condition.
        reference = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        init!(reference, initial_condition)
        run!(sim; t_end = 0.6)
        run!(reference; t_end = 0.6)
        for path in ("plant", "ctl", "sum", "acc", "b")
            @test state(sim, path) === state(reference, path)
        end
        @test snap_cells(latest(sim)) == snap_cells(latest(reference))

        # A state from another deployment is refused before any write.
        before = checkpoint(sim)
        fine = Model(replay_model(); h_max = 1//20, Δt_base = 1//20)
        init!(fine, initial_condition)
        err = failure(() -> restore!(sim, checkpoint(fine)))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        @test lifecycle(sim) === :stopped
        assert_unwritten(sim, before)
        # …and by a model, which stays as it was.
        twin = Model(replay_model(); h_max = 1//10, Δt_base = 1//10)
        err = failure(() -> restore!(twin, checkpoint(fine)))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        @test !twin.consistent

        # A state built by hand is refused where its clock lies before its origin, is
        # not finite, or lies past what the clock's integers count. Every restore
        # door refuses it, the model's and the checkpoint's too.
        for t in (-0.1, prevfloat(0.0), NaN, Inf, 1.0e30)
            bent = retimed(model_state, t)
            twin = Model(replay_model(); h_max = 1//10, Δt_base = 1//10)
            for refused in (() -> restore!(sim, bent), () -> restore!(twin, bent),
                            () -> restore!(sim, Checkpoint(bent, 1, Float64[], nothing)))
                d = only(diagnostics(failure(refused)))
                @test d isa ArgumentInvalid && d.call === :restore! && d.reason === :range &&
                      d.argument === :t && d.value === t
            end
            @test !twin.consistent
            @test lifecycle(sim) === :stopped
            assert_unwritten(sim, before)
        end
        # An adaptive method with nothing discrete counts nothing, so no finite time
        # past the origin is out of its reach.
        free = oscillating(1.0)
        init!(free, set(u = (in = 0.0,)))
        restore!(free, retimed(checkpoint(free).state, 1.0e30))
        @test latest(free).t === 1.0e30
        d = only(diagnostics(failure(() -> restore!(free, retimed(checkpoint(free).state, Inf)))))
        @test d isa ArgumentInvalid && d.argument === :t && d.value === Inf
        # The checks collect: a state before its origin and from another deployment is
        # one throw carrying both kinds.
        err = failure(() -> restore!(sim, retimed(checkpoint(fine), -0.1)))
        @test err isa DiagnosticError && any(d isa CheckpointMismatch for d in diagnostics(err)) &&
              any(d isa ArgumentInvalid for d in diagnostics(err))
        @test lifecycle(sim) === :stopped
        assert_unwritten(sim, before)
        # The origin itself is the least legal time, and one inside a step is as
        # legal as a step's end: the next step runs to the next planned end.
        placed = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
        for (t, next) in ((0.0, 0.1), (0.25, 0.3))
            restore!(placed, retimed(model_state, t))
            @test latest(placed).t === t
            step!(placed)
            @test latest(placed).t === next
        end

        # The recording keywords are this door's own too.
        d = only(diagnostics(failure(() -> restore!(sim, model_state; log_every = 0))))
        @test d isa ArgumentInvalid && d.call === :restore! && d.argument === :log_every
        @test lifecycle(sim) === :stopped
        assert_unwritten(sim, before)
    end
end

function trace_replay_from()
    @testset "`from` stands on the recording's clock (§12.7, D-274)" begin
        (_, trc) = recorded_run()        # t₀ = 0, eight steps to 0.8 s

        # Another origin: the clock would count from elsewhere.
        shifted = replay_twin(; t0 = 0.05)
        before, old_run = checkpoint(shifted), shifted.run
        d = only(diagnostics(failure(() -> replay!(shifted, trc; from = before))))
        @test d isa CheckpointMismatch && d.what === :clock && d.name === :t₀
        @test d.expected === 0//1 && d.found === Rational(0.05)   # exact (D-457)
        assert_unwritten(shifted, before)
        @test shifted.run === old_run
        # Two origins that round to one float are two clocks: a recording from
        # the float `0.3` refuses a state from `3//10`.
        float_origin = replay_twin(; t0 = 0.3)
        step!(float_origin; steps = 2)
        exact_origin = replay_twin(; t0 = 3//10)
        d = only(diagnostics(failure(() -> replay!(exact_origin, trace(float_origin);
                                                   from = checkpoint(exact_origin)))))
        @test d isa CheckpointMismatch && d.what === :clock && d.name === :t₀
        @test d.expected === Rational(0.3) && d.found === 3//10

        # The state's time lies from the header's to the recording's last boundary's.
        # Outside them the feed would run a stretch the recording never covered. A
        # refusal keeps the run and its log. The trace below spans 0.5 to 0.8 s.
        (_, long_trc) = long_recorded_run()
        halted = replay_twin()
        replay!(halted, long_trc)
        step!(halted; steps = 5)
        opened = built_twin()
        restore!(opened, checkpoint(halted))
        step!(opened; steps = 3)
        late = trace(opened)
        @test late.header.state.t === 0.5 && late.last_boundary === 0.8
        for steps in (4, 9)
            outside = replay_twin()
            replay!(outside, long_trc)
            step!(outside; steps)
            before, old_run, old_log = checkpoint(outside), outside.run, logged_cells(outside)
            d = only(diagnostics(failure(() -> replay!(outside, late; from = before))))
            @test d isa CheckpointMismatch && d.what === :clock && d.name === :t
            @test d.expected === (0.5, 0.8) && d.found === Float64(steps // 10)
            assert_unwritten(outside, before)
            @test outside.run === old_run && same_snapshots(logged_cells(outside), old_log)
        end
        # Its start, a time in the middle, and its end, from where no step is left.
        for steps in (5, 7, 8)
            inside = replay_twin()
            replay!(inside, long_trc)
            step!(inside; steps)
            replay!(inside, late; from = checkpoint(inside))
            @test mode(inside) === :replay
            run!(inside)
            @test inside.model.steps == 8 - steps
            @test latest(inside).t === 0.8 && mode(inside) === :live
            @test trace(inside).header.state.t === Float64(steps // 10)
        end

        # Every refusal collects in one pass, the fingerprint's and the clock's.
        both = Simulation(replay_model(); h_max = 1//20, Δt_base = 1//20)
        init!(both, set(u = (ref = 1.0, rate = 0.0)); t0 = 0.05)
        step!(both; steps = 17)
        before = checkpoint(both)
        err = failure(() -> replay!(both, trc; from = before))
        @test err isa DiagnosticError && all(d isa CheckpointMismatch for d in diagnostics(err))
        @test [d.name for d in diagnostics(err) if d.what === :clock] == [:t₀, :t]
        @test any(d.what === :deployment && d.name === :h_max for d in diagnostics(err))
        assert_unwritten(both, before)

        # `from` meets `restore!`'s own checks too, its deployment and its clock.
        d = only(d for d in diagnostics(failure(() -> replay!(replay_twin(), trc; from = before)))
                 if d isa CheckpointMismatch && d.name === :h_max)
        @test d.expected === 1//20 && d.found === 1//10
        early = Checkpoint(retimed(checkpoint(halted).state, -0.1), 6, Float64[], nothing)
        err = failure(() -> replay!(replay_twin(), trc; from = early))
        @test [nameof(typeof(d)) for d in diagnostics(err)] == [:ArgumentInvalid, :CheckpointMismatch]
        @test first(diagnostics(err)).call === :replay!
    end
end

function trace_last_drain()
    @testset "a checkpoint holds the last drain its state has seen, through every door and with no trace, and a trace the last of its own run (§11.5, §12.6, §12.7, D-274, D-584)" begin
        point = set(u = (ref = 1.0, rate = 0.0))
        for trace in (true, false)
            sim, twin = built_twin(), built_twin()
            init!(sim, point; trace)
            @test checkpoint(sim).last_drain === nothing
            step!(sim; steps = 3)
            @test checkpoint(sim).last_drain === 0.2
            run!(sim; t_end = 0.35)
            cp = checkpoint(sim)
            @test cp.state.t === 0.35 && cp.last_drain === 0.3
            restore!(twin, cp; trace)
            @test checkpoint(twin).last_drain === 0.3
            step!(twin)
            @test checkpoint(twin).last_drain === 0.35
            overlay!(sim, set(u = (ref = 2.0,)); trace)
            @test checkpoint(sim).last_drain === 0.3
            restore!(twin, cp.state; trace)          # a bare state says nothing of a run
            @test checkpoint(twin).last_drain === nothing
            step!(twin)
            init!(twin, point; trace)
            @test checkpoint(twin).last_drain === nothing
            for _ in 1:2
                drain!(twin)
            end
            @test allocated_bytes(drain!, twin) == 0
        end

        (sim, _) = recorded_run()
        cp, twin = checkpoint(sim), built_twin()
        restore!(twin, cp)
        still = trace(twin)
        @test still.header.last_drain === cp.last_drain === 0.7 && still.last_drain === nothing
        # A recording of no step replays none, whatever drain its start has seen.
        for last_drain in (nothing, 0.1, 0.7)
            from = Checkpoint(cp.state, cp.boundary, cp.land_at, last_drain)
            replay!(twin, still; from)
            @test checkpoint(twin).last_drain === last_drain
            run!(twin)
            @test twin.model.steps == 0 && mode(twin) === :live
        end
    end

    @testset "a checkpoint built by hand is refused where its last drain is no start of a step before its time, or its origin is not finite, before any write (§12.6, §12.7, D-274, D-584)" begin
        sim = replay_twin(; t0 = 1//10)
        step!(sim; steps = 3)
        (; state, boundary, land_at), trc, run = checkpoint(sim), trace(sim), sim.run
        before = checkpoint(sim)
        headed(header) = Trace(header, trc.schemas, trc.batches, trc.end_times, trc.last_drain, trc.last_boundary)
        doors(cp) = ((:restore!, () -> restore!(sim, cp)), (:replay!, () -> replay!(sim, trc; from = cp)),
                     (:replay!, () -> replay!(sim, headed(cp))))
        for bad in (NaN, Inf, -Inf, prevfloat(0.1), 0.4, 0.5),
            (call, door) in doors(Checkpoint(state, boundary, land_at, bad))

            d = only(diagnostics(failure(door)))
            @test d isa ArgumentInvalid && d.call === call && d.reason === :range &&
                  d.argument === :last_drain && d.value === bad
            @test sim.run === run && lifecycle(sim) === :initialized
        end
        assert_unwritten(sim, before)
        # The origin is the first drain a run can make.
        for good in (nothing, 0.1, prevfloat(0.4)), (_, door) in doors(Checkpoint(state, boundary, land_at, good))
            door()
            @test checkpoint(sim).last_drain === good
        end

        # An infinite origin is refused alone, by the model's door too.
        endless = ModelState(state.x, state.s, state.m, state.table, state.prior, state.stepper, state.t,
                             1//0, state.deployment)
        model, run = Model(sim.model.deployment), sim.run
        for (call, door) in ((:restore!, () -> restore!(model, endless)), (:restore!, () -> restore!(sim, endless)),
                             doors(Checkpoint(endless, boundary, land_at, 0.2))...)
            refusals = filter(d -> d isa ArgumentInvalid, diagnostics(failure(door)))
            d = only(refusals)
            @test d.call === call && d.reason === :range && d.argument === :t0 && d.value === 1//0
        end
        @test !model.consistent && sim.run === run && lifecycle(sim) === :initialized
    end
end

function trace_overlay()
    @testset "`overlay!` is a door: a fresh run whose header is the post-settling checkpoint (§11.5, §12.6, D-429)" begin
        sim = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, resume_condition())
        step!(sim; steps = 3)
        @test signal(sim, "ctl", :u) ≈ 4.15 && state(sim, "ctl").acc ≈ 4.20
        stage!(sim, "in" => 99.0)                  # staged before the door: dropped by it
        old_run = sim.run
        last_ordinal = latest(sim).boundary
        overlay!(sim, combine(at("ctl", set(s = (acc = 9.0,))), at("c", set(x = (θ = 0.0,)))))
        @test lifecycle(sim) === :initialized && mode(sim) === :live
        @test termination(sim) === nothing
        @test sim.run !== old_run && sim.run.log !== old_run.log && sim.run.trace !== old_run.trace

        # One snapshot at the stopped run's `t`, under its last ordinal as
        # `restore!` re-publishes: the discrete cell held, the continuous refreshed.
        @test length(series(sim, reads()).t) == 1
        @test latest(sim).t === 0.3
        @test latest(sim).boundary == last_ordinal && sim.run.boundary == last_ordinal + 1
        @test signal(sim, "ctl", :u) ≈ 4.15 && state(sim, "ctl").acc == 9.0
        @test state(sim, "c").θ == 0.0 && signal(sim, "c", :θ) == 0.0

        # The header is the checkpoint after the settling, field by field.
        cp = checkpoint(sim)
        header = trace(sim).header
        @test header.state.x == cp.state.x && header.state.s == cp.state.s &&
              header.state.m == cp.state.m && header.state.prior == cp.state.prior
        @test same_table(header.state.table, cp.state.table)
        @test (header.state.t, header.boundary, header.state.t₀) ==
              (cp.state.t, cp.boundary, cp.state.t₀)
        @test trace(sim).last_drain === nothing && isempty(trace(sim).batches)

        # The staged batch is gone; the next tick decodes the overlaid store.
        step!(sim)
        @test signal(sim, "", :in) == 0.5 && signal(sim, "ctl", :u) ≈ 9.0
        run!(sim; t_end = 0.8)
        @test lifecycle(sim) === :stopped

        # Replay reproduces the overlaid trajectory, ordinals included, with no
        # record of the overlay: the header carries the settled state.
        twin = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        replay!(twin, trace(sim))
        run!(twin)
        @test same_trajectory(logged_cells(twin), logged_cells(sim))
        @test series(twin, reads()).boundary == series(sim, reads()).boundary

        # Under the door's kill switch the run has no trace at all (§11.5, D-261).
        untraced = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        init!(untraced, resume_condition())
        step!(untraced)
        overlay!(untraced, set(u = (in = 0.1,)); trace = false)
        @test untraced.run.trace === nothing && lifecycle(untraced) === :initialized
    end
end

# --- the recording's times, and the two halts of a replay (§11.5, §12.7) ---------

# An undamped oscillator with nothing discrete, under an adaptive method, whose
# steps follow `ω`. At `ω = 0` it stands still and takes steps of `h_max`.
oscillating(ω; algorithm = BS3()) =
    Simulation(fed(Plant(; ω, ζ = 0.0, q₀ = SVector(1.0, 0.0)), "u"); h_max = 1, h_min = 1//10^6, algorithm)

# `replay_model()` under the two methods the end times are pinned on.
timed_model(algorithm) =
    Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10,
               (algorithm isa BS3 ? (; h_min = 1//10^6) : (;))..., algorithm)

# A replay of `trc` on `sim`, run to its halt.
replayed!(sim, trc; kw...) = (replay!(sim, trc; kw...); run!(sim); sim)

# Two recordings of one run: equal but for the header, which `same_snapshots`
# covers as the first boundary logged.
same_recording(a::Trace, b::Trace) =
    a.batches == b.batches && a.end_times == b.end_times &&
    a.last_drain === b.last_drain && a.last_boundary === b.last_boundary

function trace_end_times()
    @testset "the trace holds each end time from the clock its advance began at, and says how far the run went (§11.5, §12.7, D-584)" begin
        sim = timed_model(RK4())
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        # An advance of no step leaves no entry, and neither does a first `Inf`.
        @test step!(sim; t_until = 0.0, t_end = 0.75) == 0
        trc = trace(sim)
        @test isempty(trc.end_times) && trc.last_drain === nothing && trc.last_boundary === 0.0
        step!(sim; steps = 2)
        @test isempty(trace(sim).end_times)
        step!(sim; t_end = 1.0)
        step!(sim; t_end = 1.0)                     # the same again is no entry
        step!(sim; t_end = 0.75)
        step!(sim)
        ended = trace(sim)
        @test ended.end_times == [0.2 => 1.0, 0.4 => 0.75, 0.5 => Inf]
        @test ended.last_drain === 0.5 && ended.last_boundary === 0.6
        # …and the value is detached from the run.
        push!(ended.end_times, 9.0 => 9.0)
        @test length(trace(sim).end_times) == 3

        # An end inside a step is the last boundary, and no drain stands there.
        run!(sim; t_end = 0.75)
        trc = trace(sim)
        @test last(trc.end_times) == (0.6 => 0.75)
        @test trc.last_drain === 0.7 && trc.last_boundary === 0.75

        # A step that failed drained at its start and published nothing after it.
        crashed = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(crashed, set(u = (in = false,)))
        step!(crashed; steps = 2)
        stage!(crashed, "in" => true)
        @test_throws StepError run!(crashed; t_end = 5.0)
        trc = trace(crashed)
        @test only(trc.batches).t === trc.last_drain === trc.last_boundary === 0.2
        @test trc.end_times == [0.2 => 5.0]
        # One that failed past a `t*` had published that.
        diverged = Simulation(single(LateDiverger(1.0, 0.15)); h_max = 1//10)
        init!(diverged)
        @test_throws StepError run!(diverged; t_end = 5.0)
        trc = trace(diverged)
        @test trc.last_drain === 0.1 && trc.last_boundary === latest(diverged).t
        @test trc.last_boundary ≈ 0.15 atol = 1e-6
    end

    @testset "a replay is bit-identical where `t_end` cut the last step, declared by a later advance (§12.7, §13.5, D-584)" begin
        for algorithm in (RK4(), BS3())
            sim = timed_model(algorithm)
            init!(sim, set(u = (ref = 1.0, rate = 0.0)))
            stage!(sim, "ref" => 2.0)
            step!(sim; t_until = 0.3)
            stage!(sim, "rate" => 1.0)
            run!(sim; t_end = 0.777)
            trc = trace(sim)
            @test trc.end_times == [0.3 => 0.777] && trc.last_boundary === latest(sim).t === 0.777
            twin = replayed!(timed_model(algorithm), trc)
            # The recorded end halts the replay and never ends the run.
            @test lifecycle(twin) === :initialized && termination(twin) === nothing
            @test mode(twin) === :live
            @test same_snapshots(logged_cells(twin), logged_cells(sim))
            @test state(twin, "plant").q === state(sim, "plant").q
            @test same_recording(trace(twin), trc)
        end
    end

    @testset "a recorded end time holds from its own clock on, so an attempt that crossed it before is not cut (§10.2, §12.7, D-584)" begin
        watched() = oscillating(3.0; algorithm = Watched(BS3()))
        condition_at_rest = set(u = (in = 0.0,))
        probe = watched()
        init!(probe, condition_at_rest)
        run!(probe; t_end = 30.0)
        # Every attempt that failed, and the step that its start took in the end. An
        # end time between the two was crossed before it could be declared.
        attempts = probe.model.stepper.attempts
        crossed = [(t + h′, (2t + h + h′) / 2)
                   for ((t, h, accepted), (_, h′, retaken)) in zip(attempts, attempts[2:end])
                   if !accepted && retaken]
        @test length(crossed) ≥ 5
        for (declared, t_end) in crossed
            sim = watched()
            init!(sim, condition_at_rest)
            step!(sim; t_until = declared)
            run!(sim; t_end)
            trc = trace(sim)
            @test only(trc.end_times) == (declared => t_end)
            twin = replayed!(watched(), trc)
            @test same_snapshots(logged_cells(twin), logged_cells(sim))
            @test twin.model.stepper.attempts == sim.model.stepper.attempts
        end
    end

    @testset "a modified model that starts no step at or past the last drain halts at the recorded end, and one that a later advance replaced does not halt it (§12.7, D-218, D-584)" begin
        at_rest = set(u = (in = 0.0,))
        recorded = oscillating(20.0)
        init!(recorded, at_rest)
        step!(recorded; t_until = 1.4, t_end = 1.5)
        stage!(recorded, "in" => 1.0)
        run!(recorded; t_end = 1.5)
        trc = trace(recorded)
        @test trc.end_times == [0.0 => 1.5] && trc.last_boundary === 1.5
        @test 1.4 ≤ only(trc.batches).t < trc.last_drain < 1.5
        # Steps of 1 s: none starts between the batch and the end, which cuts the
        # second, and the batch is never applied.
        still = oscillating(0.0)
        init!(still, at_rest)
        replayed!(still, trc; from = checkpoint(still))
        @test series(still, reads()).t == [0.0, 1.0, 1.5]
        @test lifecycle(still) === :initialized && termination(still) === nothing
        @test mode(still) === :live
        @test isempty(trace(still).batches) && signal(still, "", :in) === 0.0
        @test trace(still).end_times == trc.end_times && trace(still).last_drain === 1.0

        # An end time replaced twice before the run reached it.
        recorded = oscillating(20.0)
        init!(recorded, at_rest)
        step!(recorded; t_until = 0.3, t_end = 0.75)
        first_change = latest(recorded).t
        step!(recorded; t_until = 0.5, t_end = 0.9)
        second_change = latest(recorded).t
        run!(recorded; t_end = 1.25)
        trc = trace(recorded)
        @test trc.end_times == [0.0 => 0.75, first_change => 0.9, second_change => 1.25]
        @test 0.3 ≤ first_change < second_change < 0.75
        twin = replayed!(oscillating(20.0), trc)
        @test same_snapshots(logged_cells(twin), logged_cells(recorded))
        # The modified model's first step is cut at the end in force as it starts, and
        # the clock then stands past both replacements, which apply before the halt.
        still = oscillating(0.0)
        init!(still, at_rest)
        replayed!(still, trc; from = checkpoint(still))
        @test series(still, reads()).t == [0.0, 0.75, 1.25]
        @test trace(still).end_times == [0.0 => 0.75, 0.75 => 1.25]
    end

    @testset "a batch lands at a modified model's first step's start at or past its time (§12.7, D-447, D-584)" begin
        recorded = oscillating(20.0)
        init!(recorded, set(u = (in = 0.0,)))
        step!(recorded; t_until = 0.5)
        stage!(recorded, "in" => 1.0)
        step!(recorded; t_until = 2.5)
        trc = trace(recorded)
        @test 0.5 ≤ only(trc.batches).t < 1.0 && 2.0 < trc.last_drain < 3.0
        still = oscillating(0.0)
        init!(still, set(u = (in = 0.0,)))
        replayed!(still, trc; from = checkpoint(still))
        # With no end time recorded, it halts after the step past the last drain.
        @test series(still, reads()).t == [0.0, 1.0, 2.0, 3.0, 4.0] && mode(still) === :live
        @test only(trace(still).batches) == TraceBatch(1.0, 1, Pair{Int,Any}[1 => 1.0])
    end

    @testset "a replaying advance is cut at the lesser of its own `t_end` and the recorded one, which its trace holds: its own ends the run, the recorded one halts (§12.7, §13.5, D-218, D-584)" begin
        sim = timed_model(RK4())
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        stage!(sim, "ref" => 2.0)
        run!(sim; t_end = 0.75)
        trc = trace(sim)
        for (own, ended, source, left) in ((0.55, 0.55, EndTimeReached(), :replay),
                                           (0.75, 0.75, EndTimeReached(), :live),
                                           (2.0, 0.75, nothing, :live), (Inf, 0.75, nothing, :live))
            replaying = timed_model(RK4())
            replay!(replaying, trc)
            run!(replaying; t_end = own)
            @test latest(replaying).t === ended && mode(replaying) === left
            record = termination(replaying)
            @test (record === nothing ? nothing : record.source) === source
            @test trace(replaying).end_times == [0.0 => ended]
            # The new trace replays the run it recorded.
            twin = replayed!(timed_model(RK4()), trace(replaying))
            @test same_snapshots(logged_cells(twin), logged_cells(replaying))
        end
        # A live continuation declares its own end from the halt on.
        continued = replayed!(timed_model(RK4()), trc)
        run!(continued; t_end = 1.05)
        @test trace(continued).end_times == [0.0 => 0.75, 0.75 => 1.05]
        # The step that the recorded end cut is finished, and every later end stays.
        times = series(continued, reads()).t
        @test filter(≥(0.75), times) ⊇ [0.75, 0.8, 0.9, 1.0, 1.05]
        @test continued.model.steps == 8 + 4
        twin = replayed!(timed_model(RK4()), trace(continued))
        @test same_snapshots(logged_cells(twin), logged_cells(continued))
    end

    @testset "a replay that its own `t_end` cut inside the recording's last step goes on to the recording's end, resumed from its checkpoint (§12.7, D-218, D-584)" begin
        # One recording ends where its last step does, the other at an end time.
        for algorithm in (RK4(), BS3()), record! in (sim -> step!(sim; t_until = 0.72), sim -> run!(sim; t_end = 0.75))
            sim = timed_model(algorithm)
            init!(sim, set(u = (ref = 1.0, rate = 0.0)))
            stage!(sim, "ref" => 2.0)
            record!(sim)
            trc = trace(sim)
            halfway = (trc.last_drain + trc.last_boundary) / 2
            twin = timed_model(algorithm)
            replay!(twin, trc)
            run!(twin; t_end = halfway)
            @test latest(twin).t === halfway && lifecycle(twin) === :stopped
            @test trace(twin).last_drain === trc.last_drain && mode(twin) === :replay
            replay!(twin, trc; from = checkpoint(twin))
            run!(twin)
            @test twin.model.steps ≥ 1 && lifecycle(twin) === :initialized && mode(twin) === :live
            @test signal(twin, "", :ref) === 2.0
            # A fixed step keeps its end, and so does a recorded end time. An
            # adaptive step ends where it proposes, the first end past the recording.
            if algorithm isa RK4 || !isempty(trc.end_times)
                @test latest(twin).t === trc.last_boundary
            else
                times = series(twin, reads()).t
                @test times[end-1] < trc.last_boundary ≤ times[end]
            end
        end
    end

    @testset "a replay that its own `t_end` cut anywhere, resumed from its checkpoint, publishes to the bit what the same replay does as it goes on, and loses no batch (§12.6, §12.7, D-274, D-584)" begin
        at_rest = set(u = (in = 0.0,))
        deployed(algorithm, ω) =
            Simulation(fed(Plant(; ω, ζ = 0.0), "u"); h_max = 1//4,
                       (algorithm isa BS3 ? (; h_min = 1//10^6) : (;))..., algorithm)
        for algorithm in (RK4(), Heun(), BS3()), land_at in ((), (0.3, 0.8)), t_end in (Inf, 1.1)
            # The first step is quiet and `h_max` long. The first input after it makes
            # `BS3` reject an attempt as long, which a cut inside it can shorten to a step
            # that passes over the next drains.
            recorded = deployed(algorithm, 20.0)
            init!(recorded, at_rest; land_at)
            step!(recorded)
            for k in 1:(algorithm isa BS3 ? 12 : 3)
                stage!(recorded, "in" => 50.0 * (-1)^k)
                step!(recorded; t_end)
            end
            t_end == Inf ? step!(recorded) : run!(recorded; t_end)
            trc = trace(recorded)
            (; last_drain, last_boundary) = trc
            drains = [b.t for b in trc.batches]
            cuts = [last_boundary * (1:12) / 13; drains; (drains[1:end-1] + drains[2:end]) / 2; last_drain; last_boundary;
                    prevfloat(last_drain, 9); nextfloat(last_drain, 9); (last_drain + last_boundary) / 2]
            # The recorded model, then one that takes other steps under `BS3`.
            for ω in (20.0, 7.0)
                parted, passed = Float64[], 0
                for own in cuts
                    opened(recording) = begin
                        sim = deployed(algorithm, ω)
                        init!(sim, at_rest)
                        replay!(sim, recording; from = ω == 20.0 ? recording.header : checkpoint(sim))
                        sim
                    end
                    # An instant of `land_at` cuts the step that `t_end` does, and the run goes on.
                    going_on = trace(recorded)
                    push!(going_on.header.land_at, own)
                    whole = opened(going_on)
                    run!(whole)
                    sim = opened(trc)
                    run!(sim; t_end = own)
                    first_part, first_trace = logged_cells(sim), trace(sim)
                    replay!(sim, trc; from = checkpoint(sim))
                    run!(sim)
                    cells = logged_cells(whole)
                    halt = last(first_part.boundary)
                    same_snapshots(first_part, retained_part(cells, cells.boundary .≤ halt)) &&
                        same_snapshots(logged_cells(sim), retained_part(cells, cells.boundary .≥ halt)) &&
                        [first_trace.batches; trace(sim).batches] == trace(whole).batches &&
                        mode(sim) === mode(whole) === :live || push!(parted, own)
                    passed += any(b -> first_trace.last_drain < b.t < latest(whole).t && b.t < own, trc.batches)
                end
                @test isempty(parted)
                # The case is met: a cut step has passed over recorded drains.
                algorithm isa BS3 && @test passed ≥ 3
            end
        end
    end

    @testset "a checkpoint taken again before any step owes the batches that the first one did, and one that knows no drain goes by its clock (§12.6, §12.7, D-274, D-584)" begin
        # Recorded in short steps, and replayed on a model whose first step passes over both batches.
        recorded = oscillating(20.0)
        init!(recorded, set(u = (in = 0.0,)))
        for value in (1.0, 2.0)
            step!(recorded; t_plus = 0.2)
            stage!(recorded, "in" => value)
        end
        step!(recorded; t_until = 1.5)
        trc = trace(recorded)
        @test length(trc.batches) == 2 && last(trc.batches).t < 0.9
        still = oscillating(0.0)
        init!(still, set(u = (in = 0.0,)))
        replay!(still, trc; from = checkpoint(still))
        run!(still; t_end = 0.9)
        cp, other = checkpoint(still), oscillating(0.0)
        @test cp.state.t === 0.9 && cp.last_drain === 0.0 && isempty(trace(still).batches)
        restore!(other, cp; trace = false)
        overlay!(still)
        unknown = Checkpoint(cp.state, cp.boundary, cp.land_at, nothing)
        for (from, input) in ((cp, 2.0), (checkpoint(other), 2.0), (checkpoint(still), 2.0), (unknown, 0.0))
            target = replayed!(oscillating(0.0), trc; from)
            @test [b.t for b in trace(target).batches] == (input == 2.0 ? [0.9, 0.9] : [])
            @test signal(target, "", :in) === input && mode(target) === :live
        end
    end

    @testset "a replay whose clock stands within 4 ulps of the recording's last boundary has reached it (§12.7, D-218, D-584)" begin
        sim = timed_model(RK4())
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        step!(sim; steps = 8)
        trc = trace(sim)
        later(ulps) = Trace(trc.header, trc.schemas, trc.batches, trc.end_times, trc.last_drain,
                            trc.last_boundary + ulps * eps(trc.last_boundary))
        @test [replayed!(timed_model(RK4()), later(ulps)).model.steps for ulps in (0, 4, 5)] == [8, 8, 9]
    end

    @testset "a modified model covers the recording to its last boundary, however short the step that makes the last drain (§12.7, D-218, D-584)" begin
        # Recorded in steps of 1 s, the last from 2 s, and replayed in short ones.
        for t_end in (3.0, 2.5)
            still = oscillating(0.0)
            init!(still, set(u = (in = 0.0,)))
            step!(still; steps = 2)
            stage!(still, "in" => 1.0)
            t_end == 3.0 ? step!(still) : run!(still; t_end)
            trc = trace(still)
            @test trc.last_drain === only(trc.batches).t === 2.0 && trc.last_boundary === t_end
            quick = oscillating(20.0)
            init!(quick, set(u = (in = 0.0,)))
            replayed!(quick, trc; from = checkpoint(quick))
            times = series(quick, reads()).t
            @test count(>(2.1), times) > 5
            @test times[end-1] < t_end ≤ times[end] && (t_end == 3.0 || times[end] === t_end)
            @test lifecycle(quick) === :initialized && mode(quick) === :live
        end
    end

    @testset "a recording that failed inside its last step replays into the failure, `from` its last boundary too (§12.7, §13.4, D-584)" begin
        # It fails in the step from 0.3 s, at its first attempt or past the `t*` at
        # 0.315 s that arms the fault.
        tripwired = Group((; w = Tripwire(0.35)); input_wires = ("arm" => "w/arm",))
        crossed = Group((; src = Sawtooth(1.0), c = Comparator(threshold = 0.315), w = Exploder());
                        local_wires = ("src/q" => "c/u", "c/y" => "w/arm"))
        for (rig, point, cause, last_boundary) in ((tripwired, set(u = (arm = true,)), Tripped, 0.3),
                                                   (crossed, set(), Exploded, 0.315)),
            method in ((; algorithm = RK4()), (; algorithm = BS3(), h_min = 1//10^6))

            deployed() = Simulation(rig; h_max = 1//10, Δt_base = 1//10, method...)
            sim = deployed()
            init!(sim, point; land_at = 0.3)
            err = failure(() -> run!(sim; t_end = 1.0))
            trc = trace(sim)
            @test err isa StepError{cause} && err.t_entry === trc.last_drain
            @test trc.last_boundary ≈ last_boundary atol = 1e-6
            twin = deployed()
            again = failure(() -> replayed!(twin, trc))
            @test again isa StepError{cause} && again.t_entry === err.t_entry && again.t === err.t
            @test same_snapshots(logged_cells(twin), logged_cells(sim))
            twin = deployed()
            replay!(twin, trc)
            step!(twin; t_until = err.t_entry)
            @test latest(twin).t === err.t_entry && mode(twin) === :replay
            replay!(twin, trc; from = checkpoint(twin))
            again = failure(() -> run!(twin))
            @test again isa StepError{cause} && again.t_entry === err.t_entry
        end
    end

    @testset "a replay `from` the recording's end takes no step, and one past it is refused (§12.7, D-274, D-584)" begin
        sim = timed_model(RK4())
        init!(sim, set(u = (ref = 1.0, rate = 0.0)))
        run!(sim; t_end = 0.75)
        trc = trace(sim)                            # its last drain at 0.7 s
        at_end = timed_model(RK4())
        replay!(at_end, trc; from = checkpoint(sim))
        @test mode(at_end) === :replay
        run!(at_end)
        @test at_end.model.steps == 0 && lifecycle(at_end) === :initialized && mode(at_end) === :live
        @test trace(at_end).header.state.t === 0.75 && trace(at_end).last_drain === nothing
        past = timed_model(RK4())
        restore!(past, retimed(checkpoint(sim).state, nextfloat(0.75)))
        d = only(diagnostics(failure(() -> replay!(past, trc; from = checkpoint(past)))))
        @test d isa CheckpointMismatch && d.what === :clock && d.name === :t
        @test d.expected === (0.0, 0.75) && d.found === nextfloat(0.75)
    end
end

# --- a run at rest at a `t*` (§12.6, D-274) ---------------------------------------

# A pendulum beside a sawtooth whose overload asks for a stop at 0.315 s, inside
# the step from 0.3 s.
tripping() = Group((; p = Pendulum(), trip = overloaded()); input_wires = ("in" => "p/u",))
tripping_sim(algorithm) =
    Simulation(tripping(); h_max = 1//10, (algorithm isa BS3 ? (; h_min = 1//10^6) : (;))..., algorithm)
tripping_condition() = combine(at("p", condition(Pendulum(); θ = 0.3)), set(u = (in = 0.5,)))

# One stopped by the request at its `t*`.
function tripped(algorithm)
    sim = tripping_sim(algorithm)
    init!(sim, tripping_condition(); land_at = [0.31, 0.55])
    run!(sim; t_end = 5.0)
    sim
end

function trace_rest_at_crossing()
    @testset "a run that a request stopped at a `t*` is checkpointed, restored, overlaid and linearized there (§12.6, §14, D-274, D-581)" begin
        for algorithm in (RK4(), BS3())
            sim = tripped(algorithm)
            t★, cp, trc = latest(sim).t, checkpoint(sim), trace(sim)
            @test termination(sim).source isa ModelRequestedStop
            @test t★ ≈ 0.315 atol = 1e-6
            @test cp.state.t === t★ === trc.last_boundary > trc.last_drain ≥ 0.31

            # The restored run opens a step at the `t*`, with its drain.
            restored = tripping_sim(algorithm)
            restore!(restored, cp)
            @test latest(restored).t === t★ && latest(restored).boundary == latest(sim).boundary
            @test same_table(latest(restored).table, latest(sim).table)
            stage!(restored, "in" => 0.0)
            run!(restored; t_end = 0.8, ignore_stop_requests = :all)
            @test only(trace(restored).batches).t === t★ && 0.55 in series(restored, reads()).t
            twin = tripping_sim(algorithm)
            replay!(twin, trace(restored))
            run!(twin; ignore_stop_requests = :all)
            @test same_snapshots(logged_cells(twin), logged_cells(restored))

            # The recording covers its `t*`, so a replay starts there, at its end.
            seeker = tripping_sim(algorithm)
            replay!(seeker, trc; from = cp)
            run!(seeker; ignore_stop_requests = :all)
            @test seeker.model.steps == 0 && mode(seeker) === :live && latest(seeker).t === t★

            # The query reads the state there: `∂ω̇/∂θ = -g/l · cos θ`.
            θ = state(sim, "p").θ
            lin = linearize(sim, taps(x = (θ = get_state("p", :θ), ω = get_state("p", :ω)),
                                      u = (; in = get_input("", :in)), y = (;)))
            @test lin.A ≈ [0.0 1.0; -9.81 * cos(θ) -0.5] atol = 1e-12
            @test !isapprox(cos(θ), cos(0.3); atol = 1e-3)

            # An overlay settles there, and the run goes on from it.
            overlay!(sim, at("p", set(x = (θ = 0.1,))))
            @test latest(sim).t === t★ === trace(sim).header.state.t && state(sim, "p").θ === 0.1
            run!(sim; t_end = 0.4, ignore_stop_requests = :all)
            @test latest(sim).t === 0.4 && state(sim, "p").θ != 0.1
        end
    end

    @testset "a fixed-step run restored at a `t*` keeps its later step ends, and matches the run that ignored the request (§10.5, §12.6, D-274, D-581)" begin
        ignoring = tripping_sim(RK4())
        init!(ignoring, tripping_condition(); land_at = [0.31, 0.55])
        run!(ignoring; t_end = 0.8, ignore_stop_requests = :all)
        cp = checkpoint(tripped(RK4()))
        restored = tripping_sim(RK4())
        restore!(restored, cp)
        run!(restored; t_end = 0.8, ignore_stop_requests = :all)
        @test series(restored, reads()).t == [cp.state.t, 0.4, 0.5, 0.55, 0.6, 0.7, 0.8]
        cells = logged_cells(ignoring)
        @test same_snapshots(logged_cells(restored), retained_part(cells, cells.t .≥ cp.state.t))
    end
end

function test_trace()
    trace_recording()
    trace_storage()
    trace_entry_pass()
    trace_replay_opening()
    trace_replay_fidelity()
    trace_partial_replay()
    trace_replay_end()
    trace_continuations()
    trace_discarded_staging()
    trace_discarded_late_staging()
    trace_departure_past_halt()
    trace_discarded_stepped_staging()
    trace_discarded_inflight_staging()
    trace_discarded_harness()
    trace_restore()
    trace_resumed_replay()
    trace_fingerprint()
    trace_model_checkpoints()
    trace_replay_from()
    trace_last_drain()
    trace_overlay()
    trace_end_times()
    trace_rest_at_crossing()
end
