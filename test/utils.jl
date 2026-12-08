# --- helpers shared across the test files ---------------------------------------

const D8 = ForwardDiff.Dual{Nothing,Float64,8}

# The entries a phase body walks, per variant (§10.5): the boundary variant is
# the full list — its discrete entries wearing their `Gated` wrapper, unwrapped
# here — the interior one the continuous entries alone.
walked(body, variant = :boundary) =
    [e isa Gated ? e.entry : e for c in getfield(body, variant) for e in c.entries]

# The gated entries of a body's boundary variant.
gated(body) = count(e isa Gated for c in body.boundary for e in c.entries)

# A standalone model stepped `n` whole frames under no hooks, from the frame
# top its clock sits on (D-317).
function frames!(model, n)
    clock = model.exec.clock
    k₀ = round(Int, (clock.t - clock.t₀) / Float64(model.deployment.Δt_frame))
    for i in 1:n
        frame!(model, k₀ + i)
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
    (scatter_cell!(sim.model.exec.store, sim.model.exec.act.layout.addr[("", Symbol(face))], v);
     nothing)

# Two signal tables buffer by buffer: a `StoreBundle` defines no `==`, and a
# checkpoint's `==` is identity.
same_table(a::StoreBundle, b::StoreBundle) =
    all(x.buffer == y.buffer for (x, y) in zip(values(a.stores), values(b.stores)))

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

# A device-task diagnostic's single account, wherever timing put it (§11.8,
# §12.4): the reporting task may or may not beat the run's last frame top, so
# the record is either in the terminal status's totals or presented by the
# run's-end sweep — exactly one of the two, never both, never neither.
accounted(sim, logs, who::String, field::Symbol, kind::String) =
    (getfield(writer_status(latest(sim), who).totals, field) ≥ 1) ⊻
    any(occursin("$kind from $who, past the final", string(l.message)) for l in logs)

crash_accounted(sim, logs, who::String) = accounted(sim, logs, who, :crash, "DeviceCrash")

# A run only its rostered device ends. Its `t_end` is one no run reaches, so a
# device task that starts late still ends the run, never a frame budget, and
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
# `LinearizeDual`, where only the continuous stages run (§9.4).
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
    boundary!(sim, 1); offtick_boundary!(sim)
    @test allocated_bytes(boundary!, sim, 1) == 0
    @test allocated_bytes(offtick_boundary!, sim) == 0
end
