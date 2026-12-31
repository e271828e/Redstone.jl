# The derivatives of a model's flow by its state and by the time, in mid-run (§10.2,
# §14.10), for a backend that solves with them. It holds the scratch executor at a `Dual`,
# the copies that keep the scratch in step with the model, the seeded passes, and the call
# that a backend makes, which reads as zero what is not finite and reports it. The backends
# are `stepper.jl`'s and `rosenbrock.jl`'s.

# Design: §10.2, §14.10, D-595, D-598.
# A model at a `Dual` nests, and a tag of its own keeps these partials apart from those
# of the model's scalar.
"""The tag of the partials that seed the Jacobian of a model at a `Dual`."""
struct JacobianTag end
"""The scalar whose partials give the Jacobian of a model at `T`."""
_jacobian_scalar(::Type{Float64}) = ServiceDual
_jacobian_scalar(::Type{T}) where {T} = ForwardDiff.Dual{JacobianTag,T,SERVICE_WIDTH}

# A type above the leaves' would compile once per model, so the copies go by leaf.
"""The leaves of one type that a table takes from another's, `source[from[k]]` to `target[to[k]]`."""
struct LeafCopies{L,M}
    source::Vector{L}
    target::Vector{M}
    from::Vector{Int}
    to::Vector{Int}
end
function _copy_leaves!((; source, target, from, to)::LeafCopies)
    @inbounds for k in eachindex(from, to)
        target[to[k]] = source[from[k]]
    end
    nothing
end

"""The key of the block and the place in it of each leaf of a cell, in the leaves' order."""
function _leaf_slots(@nospecialize(addr::CellAddr))
    port_type = _port_type(addr)
    last_slot = Dict{Type,Int}(zip(leaf_eltypes(port_type), addr.offsets))
    [(_cell_key(L), last_slot[L] += 1) for L in cell_types(port_type)]
end

# Design: §9.4, §10.2, D-213, D-595.
"""
The copies that give `target` the cells that its continuous sweep reads and does not write,
the root inputs and the discrete components' outputs, from the model's `source`.
"""
function _held_copies(target::Executor, source::Executor, build::Build)
    held = Tuple{String,Symbol}[("", face) for face in build.structure.root_inputs]
    for (entry, ports) in zip(build.structure.components, build.outputs.components)
        entry.tier === DISCRETE && append!(held, [(entry.path, name) for name in _ports(ports)])
    end
    copies = Dict{Tuple{Symbol,Symbol},LeafCopies}()
    for key in held
        slots = zip(_leaf_slots(source.act.layout.addr[key]), _leaf_slots(target.act.layout.addr[key]))
        for ((from_block, from), (to_block, to)) in slots
            group = get!(copies, (from_block, to_block)) do
                LeafCopies(source.table.blocks[from_block], target.table.blocks[to_block], Int[], Int[])
            end
            push!(group.from, from); push!(group.to, to)
        end
    end
    collect(LeafCopies, values(copies))
end

# Design: §9.4, §10.2, §14.10, D-595.
"""
The derivatives of a model's flow by its state, `by_state`, and by the time, `by_time`,
with the `scratch` that computes them and the copies into it of what a boundary can change.
"""
struct FlowJacobian{T,E<:Executor}
    by_state::Matrix{T}
    by_time::Vector{T}
    scratch::E
    held::Vector{LeafCopies}
end

# The scratch holds the model's own mode stores and cursor, so no mode is copied and a
# throw in it is framed at its component.
"""The derivatives of the flow that `executor` runs, their scratch made from its `deployment`."""
function FlowJacobian(deployment::Deployment, executor::Executor{T}) where {T}
    (; build, schedule) = deployment
    scratch = compile(build, activation(build, _jacobian_scalar(T)), schedule;
                      executor.chunk_size, executor.mstores, executor.cursor)
    n_x = length(executor.xbuf)
    FlowJacobian(zeros(T, n_x, n_x), zeros(T, n_x), scratch, _held_copies(scratch, executor, build))
end

# Design: §9.4, §10.2, §14.10, D-595, D-598, D-600.
# It evaluates the scratch alone, and so leaves the model's buffers and table as they are.
# The caller sets the cursor's phase, and `evaluate!` counts the passes in it.
"""Write into `jacobian` the derivatives of the flow at `executor`'s state and clock."""
function flow_jacobian!(jacobian::FlowJacobian{T,<:Executor{D}}, executor::Executor{T}) where {T,D}
    (; by_state, by_time, scratch, held) = jacobian
    (; xbuf, clock) = executor
    foreach(_copy_leaves!, held)
    n_x = length(xbuf)
    for before in 0:SERVICE_WIDTH:n_x      # the time is the direction after the states
        @inbounds for i in eachindex(xbuf)
            scratch.xbuf[i] = _seed_slot(D, xbuf[i], i - before)
        end
        scratch.clock.t = _seed_slot(D, clock.t, n_x + 1 - before)
        evaluate!(scratch)
        for slot in 1:min(SERVICE_WIDTH, n_x + 1 - before)
            column = before + slot
            @inbounds for i in eachindex(xbuf)
                partial = ForwardDiff.partials(scratch.ẋbuf[i], slot)
                column > n_x ? (by_time[i] = partial) : (by_state[i, column] = partial)
            end
        end
    end
    jacobian
end

# Design: §10.2, §13.4, D-595, D-596, D-597, D-600, D-604.
# It leaves the cursor in its own phase, which the Model sets anew before `start!` and before each
# attempt. A call inside either would frame the evaluations after it as the Jacobian's.
"""
Write into `jacobian` the derivatives of the flow at the substep's start, for a backend to solve
with, zero in place of what is not finite, and report the state of each row that had such a partial.
"""
function evaluate_jacobian!(jacobian::FlowJacobian, model::Model)
    (; executor) = model
    (; cursor) = executor
    # not `_phase!`, which would clear the attempt
    cursor.phase, cursor.index = :jacobian, 0
    flow_jacobian!(jacobian, executor)
    _zero_nonfinite!(model, jacobian.by_state)
    _zero_nonfinite!(model, jacobian.by_time)
    nothing
end

# Design: §10.2, D-597.
# `norm(v)·v` at rest gives `0·Inf`, though its slope is zero. The test of the value alone
# makes a run at a `Dual` report what its `Float64` twin does.
"""Put zero for what is not finite in `partials`, a row to a state, and report the row's state."""
function _zero_nonfinite!(model::Model, partials::VecOrMat)
    @inbounds for index in eachindex(partials)
        value = _seconds(partials[index])
        isfinite(value) || _report_partial!(model, mod1(index, size(partials, 1)), value)
        partials[index] = _finite_part(partials[index])
    end
    nothing
end

# At a `Dual` the value can be finite and a partial of it not.
"""`partial` with zero in place of what is not finite in it."""
_finite_part(partial::Float64) = isfinite(partial) ? partial : 0.0
_finite_part(partial::ForwardDiff.Dual{Tag}) where {Tag} =
    isfinite(partial) ?
    ForwardDiff.Dual{Tag}(_finite_part(ForwardDiff.value(partial)),
                          ForwardDiff.Partials(map(_finite_part, ForwardDiff.partials(partial).values))) :
    zero(partial)

# Design: §10.2, §11.8, D-583, D-597.
# One such partial makes `NaN` of others in its row, so a column can blame a state that has
# no part in it, and only the row is named. The substeps of a step are one fault.
@noinline function _report_partial!(model::Model, row::Int, value::Float64)
    _opens_episode!(model.partial_steps, row, model.steps) || return nothing
    (path, leaf) = _state_leaf(model, row)
    report_cell!(model.step_diag, NonfinitePartial(path, leaf, value, _seconds(model.executor.clock.t)))
end
