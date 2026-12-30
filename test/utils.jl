# --- helpers shared across the test files ---------------------------------------

const D8 = ForwardDiff.Dual{Nothing,Float64,8}

# The threads that the thread budget counts for a run called on this task (§12.2).
threads_for_run() = Threads.nthreads() + (Threads.threadpool() === :interactive)

# The entries a phase body walks, per variant (§10.5): the boundary variant is
# the full list — its discrete entries wearing their `Gated` wrapper, unwrapped
# here — the interior one the continuous entries alone.
walked(body, variant = :boundary) =
    [e isa Gated ? e.entry : e for c in getfield(body, variant) for e in c.entries]

# The gated entries of a body's boundary variant.
gated(body) = count(e isa Gated for c in body.boundary for e in c.entries)

# A standalone model advanced `n` steps, under no hooks unless given (D-317).
function steps!(model, n, hooks = NoHooks())
    for _ in 1:n
        step!(model, hooks)
    end
    nothing
end

# A model of one component under a wrapper assembly — kept where a fixture wants
# a named face; a bare leaf builds too (D-208).
single(c) = Group((; c = c))

# The same, with the component's one input face handed up to a root input `in`,
# or its bare input, the face `u` (D-437).
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
fed(c) = fed(c, "u")

# The drain's counterfactual: the same value written straight into a root
# input's cell at a stopped point, reaching under the data plane on purpose.
# The framework's own write paths are `init!`'s condition (stopped) and
# `stage!` (running), and neither can express a *mid-trajectory* poke — which
# is exactly what the drain-equivalence tests need as their reference. Not
# framework API, and used nowhere else.
poke!(sim, face, v) =
    (scatter_cell!(sim.model.executor.table, sim.model.executor.act.layout.addr[("", Symbol(face))], v);
     nothing)

# One accepted substep of length `h` from the clock, outside any step.
function integrate!(model, h)
    t_end = model.executor.clock.t + h
    _evaluate_start!(model, false, :integrate)
    integrate_substep!(model, h, t_end, t_end)
    nothing
end

# The first attempt, of length `h`, of a substep from the clock, outside any step. The state
# buffer and the clock are left where the backend left them.
function first_attempt!(model, h)
    _evaluate_start!(model, false, :integrate)
    attempt!(model.stepper, model.executor, h, 1)
end

# The harness writer.
harness(sim) = Redstone._harness_writer(sim.data_plane)

# Leaves `writer`'s word busy, as a stage in flight does, and returns the state it
# held. `leave_word!` ends the stage.
function hold_word!(writer)
    while true
        state = @atomic writer.word
        state != Redstone.CELL_BUSY &&
            (@atomicreplace writer.word state => Redstone.CELL_BUSY).success && return state
        yield()
    end
end
leave_word!(writer, state = Redstone.CELL_PENDING) = (@atomic writer.word = state; nothing)

# A writer's pending batch by position, its staged values, `nothing` for a face not
# staged, and its marks, or `nothing` from an empty cell (§11.4).
function staged_batch(writer)
    state = hold_word!(writer)
    (; staged, touched) = writer.pending
    batch = (staged = Tuple(mark ? value[] : nothing for (value, mark) in zip(staged, touched)),
             mask = Tuple(touched))
    leave_word!(writer, state)
    state == Redstone.CELL_EMPTY ? nothing : batch
end

# Two signal tables block by block: a `SignalTable` defines no `==`, and a
# checkpoint's `==` is identity.
same_table(a::SignalTable, b::SignalTable) =
    all(x == y for (x, y) in zip(values(a.blocks), values(b.blocks)))

# A read set of every cell of `sim`'s build, each primitive's output ports and
# each root input once, labeled by path and name: the whole table, read as a
# series for the comparisons of two logs.
function every_cell(sim)
    build = sim.model.deployment.build
    labeled = Pair{Symbol,Any}[]
    for (entry, decl) in zip(build.structure.components, activation(build, Float64).decls),
        port_name in keys(decl.outs)
        push!(labeled, Symbol("out ", entry.path, "/", port_name) => get_output(entry.path, port_name))
    end
    for face in build.structure.root_inputs
        push!(labeled, Symbol("in ", face) => get_input("", face))
    end
    Redstone._reads(NamedTuple(labeled))
end

# The log over every cell.
logged_cells(sim) = series(sim, every_cell(sim))

# The retained boundaries `keep` selects, a mask or a range, as a series of their own.
retained_part(cells::Series, keep) =
    Series(cells.t[keep], cells.boundary[keep], map(c -> c[keep], cells.columns))

# One retained boundary's cells, labeled as `every_cell` labels them, the value
# `gather(snapshot, every_cell(sim))` returns.
cells_at(cells::Series, i::Int) = map(c -> c[i], cells.columns)

# The index of the retained boundary at the clock `t`.
at_time(cells::Series, t) = findlast(==(t), cells.t)

# Two sessions' logs over every cell, boundary for boundary: the `t` stamps and
# every cell.
same_trajectory(candidate::Series, reference::Series) =
    length(candidate.t) == length(reference.t) && candidate.t == reference.t &&
    candidate.columns == reference.columns

# Two logs over every cell, bitwise: the clock by `===`, the boundary ordinal, and
# every cell.
same_snapshots(a::Series, b::Series) =
    length(a.t) == length(b.t) && all(a.t .=== b.t) &&
    a.boundary == b.boundary && a.columns == b.columns

# The structure's component paths in walk order, off its rows.
paths(structure::Structure) = [entry.path for entry in structure.components]

# The error a build raises, for the tests that read the diagnostics.
failure(f) =
    try
        f()
        nothing
    catch err
        err
    end

# The diagnostic a passed `@test_throws DiagnosticError{K}` carried: `Test.Pass`
# keeps the throw in `value`. Defined on `Pass` alone, so a failed `@test_throws`
# — already recorded by the testset — stops the body at a `MethodError` rather
# than asserting fields of nothing.
carried(p::Test.Pass) = diagnostic(p.value)

# One writer's record in a snapshot's framework status (§11.8), by name: the
# devices as "device 1 (Pad)", the harness writer as "harness", the loop as
# "loop".
writer_status(snapshot, who::String) =
    only(w for w in snapshot.status.writers if w.who == who)
writer_status(status::FrameworkStatus, who::String) =
    only(w for w in status.writers if w.who == who)

# A device-task diagnostic's single account, wherever timing put it (§11.8,
# §12.4): the reporting task may or may not beat the run's last step's start, so
# the record is either in the terminal status's totals or presented by the
# run's-end sweep — exactly one of the two, never both, never neither.
accounted(sim, logs, who::String, field::Symbol, kind::String) =
    (getfield(writer_status(latest(sim), who).totals, field) ≥ 1) ⊻
    any(occursin("$kind from $who, past the final", string(l.message)) for l in logs)

crash_accounted(sim, logs, who::String) = accounted(sim, logs, who, :crash, "DeviceCrash")

# A run only its rostered device ends. Its `t_end` is one no run reaches, so a
# device task that starts late still ends the run, never a step budget, and
# the end stays finite, so the loop raises no `UnboundedRun` (§13.5). A
# watchdog stops the run after `limit` seconds, so a device that never acts
# fails the caller's assertions rather than hangs the suite.
function run_to_device_stop!(sim; limit = 60.0)
    returned = Threads.Atomic{Bool}(false)
    watchdog = Threads.@spawn timedwait(() -> returned[], limit; pollint = 0.01) === :ok ||
                              stop!(sim)
    try
        run!(sim; t_end = 1.0e9)
    finally
        returned[] = true
        wait(watchdog)
    end
end

# The bytes one call allocates, read once, with the call's result kept (§9.8).
# `@allocated` alone drops the result, and the compiler then deletes a call that
# does nothing but allocate it, which reads 0. So the macro measures
# `keep_result`, and no test writes it bare. Keywords are passed on to the call.
# The caller warms the call up. A type as the callee or as an argument arrives
# unspecialized and reads the boxes of a dynamic call, so a site wraps such a
# call in a function.
@noinline keep_result(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} =
    (Base.donotdelete(@noinline f(args...; kwargs...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} =
    @allocated keep_result(f, args...; kwargs...)

# The four blocks' bodies allocate nothing, in both arities (§9.8). A library
# testset reads its simulation's, then those of the same deployment at
# `ServiceDual`, where only the continuous stages run (§9.4).
bodies_allocate_nothing(sim::Simulation) = bodies_allocate_nothing(sim.model)
function bodies_allocate_nothing(model::Model)
    bodies = phase_bodies(model)
    for name in (:sweep_1, :sweep_2, :rhs, :ticks)
        body = bodies[name]
        body(); body(0)
        @test allocated_bytes(body) == 0
        @test allocated_bytes(body, 1) == 0
    end
end

# A quiet boundary allocates nothing, on the tick and off it, from the given
# initial condition (§9.8).
function quiet_boundaries_allocate_nothing(sim, initial)
    init!(sim, initial)
    boundary!(sim.model, 1); offtick_boundary!(sim.model)
    @test allocated_bytes(boundary!, sim.model, 1) == 0
    @test allocated_bytes(offtick_boundary!, sim.model) == 0
end
