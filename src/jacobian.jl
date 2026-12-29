# The state Jacobian `∂ẋ/∂x` of a model in mid-run (§10.2, §14.10), for a backend that
# solves with it. It holds the scratch executor at `ServiceDual`, the copies that keep the
# scratch in step with the model, and the seeded pass. The backends are `stepper.jl`'s
# and `rosenbrock.jl`'s.

"""The leaves at `slots`, pairs of places in `target` and `source`, copied as values."""
struct LeafCopy{D,S}
    target::Vector{D}
    source::Vector{S}
    slots::Vector{Tuple{Int,Int}}
end
@inline function _copy_held!((; target, source, slots)::LeafCopy{D}) where {D}
    @inbounds for (i, j) in slots
        target[i] = D(_drop_partials(source[j]))
    end
    nothing
end

"""The copy of a block of the table whose leaves are no scalar of the model's."""
struct BlockCopy{L}
    target::Vector{L}
    source::Vector{L}
end
_copy_held!((; target, source)::BlockCopy) = (copyto!(target, source); nothing)

"""The copy of every mode store of type `M`."""
struct ModeCopy{M}
    targets::Vector{Base.RefValue{M}}
    sources::Vector{Base.RefValue{M}}
end
function _copy_held!((; targets, sources)::ModeCopy)
    @inbounds for i in eachindex(targets)
        targets[i][] = sources[i][]
    end
    nothing
end

# Design: §9.4, §10.2, §14.10, D-595.
# `others` is untyped, so no type here names a model's modes, and a stepper compiles once
# for all models.
"""
The Jacobian `matrix` of the flow over the state, with the `scratch` that computes it and
what copies into the scratch each value that a boundary can change.
"""
struct StateJacobian{T,E<:Executor{ServiceDual}}
    matrix::Matrix{Float64}
    scratch::E
    pinned::LeafCopy{Float64,Float64}
    walking::LeafCopy{ServiceDual,T}
    others::Vector{Any}
end

# The scratch shares the model's cursor, so a throw in it is framed at its component.
"""The Jacobian of the model that `executor` runs, made from its `deployment`."""
function StateJacobian(deployment::Deployment, executor::Executor{T}) where {T}
    (; build, schedule) = deployment
    scratch = compile(build, activation(build, ServiceDual), schedule;
                      chunk_size = executor.chunk_size, cursor = executor.cursor)
    pinned, walking = Tuple{Int,Int}[], Tuple{Int,Int}[]
    for key in _held_cells(build)
        targets = _leaf_slots(scratch.act.layout.addr[key])
        sources = _leaf_slots(executor.act.layout.addr[key])
        for ((leaf_type, i), (_, j)) in zip(targets, sources)
            leaf_type === Float64 && push!(pinned, (i, j))
            leaf_type === ServiceDual && push!(walking, (i, j))
        end
    end
    n_x = length(executor.xbuf)
    StateJacobian(zeros(n_x, n_x), scratch,
                  LeafCopy(_block(scratch, Float64), _block(executor, Float64), pinned),
                  LeafCopy(_block(scratch, ServiceDual), _block(executor, T), walking),
                  Any[_block_copies(scratch, executor)..., _mode_copies(scratch, executor)...])
end

"""The block of leaves `L`, or an empty one where no cell of the model holds any."""
_block(executor::Executor, ::Type{L}) where {L} =
    get(executor.table.blocks, _cell_key(L), L[])::Vector{L}

# Design: §9.4, D-213.
"""The keys of the cells that a continuous sweep reads and does not write."""
function _held_cells(build::Build)
    held = Tuple{String,Symbol}[("", face) for face in build.structure.root_inputs]
    for (entry, ports) in zip(build.structure.components, build.outputs.components)
        entry.tier === DISCRETE && append!(held, [(entry.path, name) for name in _ports(ports)])
    end
    held
end

"""The leaf type and the place in its block of each leaf of a cell, in the leaves' order."""
function _leaf_slots(addr::CellAddr)
    port_type = _port_type(addr)
    last_slot = Dict{Type,Int}(zip(leaf_eltypes(port_type), addr.offsets))
    [(L, last_slot[L] += 1) for L in cell_types(port_type)]
end

# A leaf that follows no scalar has one place at every activation, so these blocks agree whole.
function _block_copies(scratch::Executor, executor::Executor{T}) where {T}
    scalar_keys = map(_cell_key, (Float64, ServiceDual, T))
    [BlockCopy(getfield(scratch.table.blocks, key), block)
     for (key, block) in pairs(executor.table.blocks) if key ∉ scalar_keys && !isempty(block)]
end

function _mode_copies(scratch::Executor, executor::Executor)
    copies = Dict{Type,ModeCopy}()
    for (target, source) in zip(scratch.mstores, executor.mstores)
        source === nothing && continue
        M = eltype(source)
        (; targets, sources) = get!(() -> ModeCopy{M}([], []), copies, M)
        push!(targets, target); push!(sources, source)
    end
    values(copies)
end

# Design: §9.4, §10.2, §14.10, D-595, D-598.
# It evaluates the scratch alone, and so leaves the model's buffers and table as they are.
# The caller sets the cursor's phase, and `evaluate!` counts the passes in it.
"""Write into `jacobian.matrix` the partials of the flow at `executor`'s state and clock."""
function state_jacobian!(jacobian::StateJacobian, executor::Executor)
    (; matrix, scratch) = jacobian
    _copy_held!(jacobian.pinned)
    _copy_held!(jacobian.walking)
    for held in jacobian.others
        _copy_held!(held)::Nothing
    end
    x, ẋ = scratch.xbuf, scratch.ẋbuf
    @inbounds for i in eachindex(x)
        x[i] = ServiceDual(_drop_partials(executor.xbuf[i]))
    end
    scratch.clock.t = ServiceDual(_drop_partials(executor.clock.t))
    for group in Iterators.partition(eachindex(x), SERVICE_WIDTH)
        @inbounds for k in group
            x[k] = _seed(ForwardDiff.value(x[k]), k, group)
        end
        evaluate!(scratch)
        @inbounds for i in eachindex(ẋ)
            _readback!(matrix, i, ẋ[i], group)
        end
        @inbounds for k in group
            x[k] = ServiceDual(ForwardDiff.value(x[k]))
        end
    end
    matrix
end
