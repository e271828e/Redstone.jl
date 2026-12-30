# The compiled executor (§9.7). It holds the execution cursor, the one kind of
# entry the schedule compiles to, the gate, the chunked walks and the event set.

# --- the execution cursor (§13.4, D-059) ---------------------------------------

# Design: §13.4.
# An enum, since a `Symbol` field holds a reference, which Julia writes with
# an ordered atomic store the compiler neither merges nor drops.
"""The function a dispatch runs, as the cursor holds it."""
@enum CursorFn::Int FN_NONE FN_Y_STATE FN_Y_FEEDTHROUGH FN_X_DERIV FN_S_UPDATE FN_GUARD FN_HANDLER FN_X_PROJECTION

const FN_NAMES = (:none, :y_state, :y_feedthrough, :x_deriv, :s_update, :guard, :handler,
                  :x_projection)
_fn_name(fn::CursorFn) = FN_NAMES[Int(fn) + 1]

# Design: §10.5, D-147, D-185.
# Negative, as no base-tick index is. A boundary at it takes the interior walk,
# so no gate meets it.
"""The tick of a boundary where nothing is due."""
const OFF_TICK = -1

# Design: §14.5, D-205.
# The `s_update` updates never take it, and stay gated by `Φ₀` at index 0.
"""Boundary zero's tick, which every gate admits."""
const ESTABLISH = -2

# Design: §13.4, §13.5, D-261, D-317, D-595.
# Every dispatch writes the executor's one cursor, and the dispatch fields are
# plain words. Both let the compiler merge a dispatch's clear into the next
# one's store.
"""Where in the compiled schedule execution is, read at the catch site `_wrap_step`."""
mutable struct ExecutionCursor
    comp::Int        # the component's index in the flat, 0 = none
    fn::CursorFn     # the function the dispatch runs, FN_NONE = none
    phase::Symbol    # :drain | :start | :integrate | :jacobian | :arrival | :validation | :trial | :project |
                     # :round | :ticks | :evaluation, a service's bare evaluation | :restore
    index::Int       # the RK stage, the event round, the trial ordinal, the evaluation ordinal;
                     # 0 where none applies
    attempt::Int     # the substep's attempt ordinal, from 1 inside `:integrate` and `:jacobian`, 1 under
                     # `:start` once the backend is handed the start; 0 elsewhere
    tick::Int        # the tick the boundary walk's gates read (see `_walk`)
end
ExecutionCursor() = ExecutionCursor(0, FN_NONE, :drain, 0, 0, OFF_TICK)

# Design: §13.4, D-317, D-452.
# The Model writes the attempt after it enters the phase of a substep.
"""Enter `phase` at `index` and clear the attempt."""
@inline function _phase!(cursor::ExecutionCursor, phase::Symbol, index::Int = 0)
    cursor.phase = phase
    cursor.index = index
    cursor.attempt = 0
    nothing
end

# Design: §13.4, D-502.
# Every dispatch ends here, so a throw of the framework's own code between
# dispatches is framed as no stage's. A throw skips the clear, which leaves the
# failing stage in the cursor.
@inline function _clear_dispatch!(cursor::ExecutionCursor)
    cursor.comp = 0
    cursor.fn = FN_NONE
    nothing
end

# --- the entries (§5.2, §5.3, §9.7, D-220) ------------------------------------

# Design: D-437.
"""A side's addresses, a `NamedTuple` group or a bare side's one `CellAddr`."""
const SideAddrs = Union{NamedTuple,CellAddr}

# Design: §9.7, D-261.
"""What the entries of one executor read and write, held by each chunk as one reference."""
mutable struct Buffers{T,S}
    const table::S
    const xbuf::Vector{T}
    const ẋbuf::Vector{T}
    const clock::Clock{T}
    const cursor::ExecutionCursor
    const now::Vector{Bool}       # the event registers a guard and a handler use (see `EventSet`)
    const σ::Vector{Float64}
    const fire::Vector{Bool}
end

# `FN` is a parameter, so the bundle's gather and the commit resolve at compile
# time. `XT` is the state's type and `BN` the bundle's names.
"""One call of a component's function: what its bundle gathers and where its return goes."""
struct Entry{FN,XT,BN,F,Comp,IA<:SideAddrs,YA<:SideAddrs,O,SS,MS,WS}
    fn::F
    comp::Comp
    inputs::IA      # input face => cell address (the wiring's name binding), or a bare input's one
    y::YA           # own port => cell address, stage 1's for a stage and every port for the rest (§5.3)
    out::O          # a stage's written ports, a guard's `GuardOut`, a handler's `HandlerOut`
    x_off::Int      # continuous state offset into the flat buffer
    sstore::SS      # discrete state store, or nothing on the continuous tier
    mstore::MS      # mode store, or nothing
    ws::WS          # workspace, or nothing
    Δt::Float64     # sample period; unused on the continuous tier
    path::String    # the component's path, for the write's diagnostic (§9.5)
    ci::Int         # the schedule index, for the cursor's store (§13.4)
end
# Through `_new`, since a constructor compiles per entry type.
"""The `Entry` of these `fields`, in the struct's order, its field types read off them."""
_typed_entry(FN, @nospecialize(XT::Type), @nospecialize(BN::Tuple), fields::Vector{Any}) =
    _new(Entry{FN,XT,BN,Any[typeof(fields[i]) for i in (1:5..., 7:9...)]...}, fields)

"""The type the guard of an event declared `localized` returns."""
_guard_type(localized::Bool) = localized ? Float64 : Bool

"""A guard's `out`: its event, and in `S` the type its policy asks for."""
struct GuardOut{S}
    index::Int      # the global event index into the register vectors
    event::Symbol
end
_guard_type(::GuardOut{S}) where {S} = S

"""A handler's `out`: its event, and the component's projection entry or `nothing`."""
struct HandlerOut{P}
    index::Int      # the global event index into the register vectors
    event::Symbol
    projection::P
end

# Design: §5.2, D-195, D-437.
# The update and handler bundles gather through `gather_input_barrier`, since
# their consumers write a store by field store alone, the shape the compiler's
# escape analysis runs on. The others gather inline and write a buffer.
@generated function make_bundle(entry::Entry{FN,XT,BN}, buffers::Buffers) where {FN,XT,BN}
    gather = FN in (FN_S_UPDATE, FN_HANDLER) ? :gather_input_barrier : :gather_input
    args = Expr[]
    for field in BN::Tuple{Vararg{Symbol}}    # a loop, not a closure over `XT` (code_rules.md, "Source")
        push!(args,
              field === :x   ? :(reconstruct($XT, buffers.xbuf, entry.x_off)) :
              field === :s   ? :(entry.sstore[]) :
              field === :m   ? :(entry.mstore[]) :
              field === :u   ? :($gather(entry.inputs, buffers.table)) :
              field in (:y, :y_x, :y_s) ? :($gather(entry.y, buffers.table)) :
              field === :ws  ? :(entry.ws) :
              field === :t   ? :(buffers.clock.t) :
              field === :Δt  ? :(entry.Δt) :
              throw(InternalInvariant("no source for bundle field $field")))
    end
    quote
        $(Expr(:meta, :inline))
        NamedTuple{$BN}(($(args...),))
    end
end

# Design: §9.7, §13.4.
@inline function run_entry!(entry::Entry{FN}, buffers::Buffers) where {FN}
    FN === FN_HANDLER && !buffers.fire[entry.out.index] && return nothing
    _dispatch!(entry, buffers)
    nothing
end

"""Call `entry`'s function, commit its return and return it, whether or not its event fires."""
@inline function _dispatch!(entry::Entry{FN}, buffers::Buffers) where {FN}
    cursor = buffers.cursor
    cursor.comp = entry.ci; cursor.fn = FN
    bundle = make_bundle(entry, buffers)
    # `x_projection` takes the state itself (§5.3)
    returned = entry.fn(entry.comp, FN === FN_X_PROJECTION ? bundle.x : bundle)
    _commit!(entry, returned, buffers)
    _clear_dispatch!(cursor)
    returned
end

# Design: §9.5, D-235.
"""Write what `entry`'s function returned where it goes, checked against its declared shape."""
@inline _commit!(entry::Entry{FN}, y, buffers::Buffers{T}) where {FN,T} =
    scatter_group!(buffers.table, entry.out, y, T, entry.path, _fn_name(FN))
@inline _commit!(entry::Entry{FN_X_DERIV,XT}, ẋ, buffers::Buffers{T}) where {XT,T} =
    flatten_state!(buffers.ẋbuf, entry.x_off, ẋ, XT, T, entry.path, :x_deriv, :x_init, nothing)
@inline _commit!(entry::Entry{FN_X_PROJECTION,XT}, x, buffers::Buffers{T}) where {XT,T} =
    flatten_state!(buffers.xbuf, entry.x_off, x, XT, T, entry.path, :x_projection, :state, nothing)
@inline _commit!(entry::Entry{FN_S_UPDATE}, s⁺, ::Buffers) =
    _store_successor!(entry.sstore, s⁺, entry.path, :s_update)
@inline function _commit!(entry::Entry{FN_GUARD}, σ, buffers::Buffers)
    (; index, event) = entry.out
    S = _guard_type(entry.out)      # a constant, so the check folds away where `σ` is inferred
    σ isa S || _refuse_guard(entry.path, event, S, typeof(σ))
    buffers.now[index] = _holding(σ)
    # The numeric sample, for the localization brackets (§10.4).
    σ isa Bool || (buffers.σ[index] = σ)
    nothing
end
@inline function _commit!(entry::Entry{FN_HANDLER,XT}, returned, buffers::Buffers{T}) where {XT,T}
    (; event, projection) = entry.out
    returned isa NamedTuple || _refuse_handler_return(entry.path, event, typeof(returned))
    _check_handler_keys(returned, XT, entry.mstore, entry.path, event)
    haskey(returned, :x) && flatten_state!(buffers.xbuf, entry.x_off, returned.x, XT, T,
                                           entry.path, :handler, :state, event)
    haskey(returned, :m) && _merge_modes!(entry.mstore, returned.m, entry.path, :handler, event)
    projection === nothing || _dispatch!(projection, buffers)
    nothing
end

# Design: §9.5, §10.4, D-053, D-566.
@noinline _refuse_guard(path::String, event::Symbol, declared::Type, observed::Type) =
    refuse(GuardForm(; path, event, localized = declared === _guard_type(true), observed))

# Design: §9.3, §9.5.
@noinline _refuse_handler_return(path::String, event::Symbol, observed::Type) =
    refuse(ConformanceFailure(; path, what = "handler", event, reason = :return_type,
                              shape = :stores, observed))

# Design: §5.2, §9.5, D-287.
"""
A `HandlerReturnKey` for each key of the return type `observed` that names no
store, where a store's type, `X` or `M`, is `Nothing` if the component lacks it.
"""
Base.@nospecializeinfer function _undeclared_keys(path::String, event::Symbol,
                                                  @nospecialize(X::Type), @nospecialize(M::Type),
                                                  @nospecialize(observed::Type))
    stores = Symbol[]
    X === Nothing || push!(stores, :x)
    M === Nothing || push!(stores, :m)
    Diagnostic[HandlerReturnKey(; path, event, key, stores)
               for key in _field_names(observed) if key ∉ stores]
end

# Design: §9.5, D-235, D-287.
"""Throw the first `HandlerReturnKey` of `returned`, or do nothing where every key names a store."""
@generated function _check_handler_keys(returned::NamedTuple, ::Type{XT}, mstore::MS, path::String,
                                        event::Symbol) where {XT,MS}
    isempty(_undeclared_keys("", :_, XT, MS, returned)) ||
        return :(_refuse_handler_keys(path, event, XT, MS, typeof(returned)))
    nothing
end
@noinline _refuse_handler_keys(path::String, event::Symbol, @nospecialize(X::Type),
                               @nospecialize(M::Type), @nospecialize(observed::Type)) =
    refuse(first(_undeclared_keys(path, event, X, M, observed)))

# Design: §9.5, D-151, D-235.
"""
Store the successor `s⁺` in `sstore`, or throw a `ConformanceFailure` where it
does not hold the store's fields at their types exactly.
"""
@inline _store_successor!(sstore::Base.RefValue{S}, s⁺::S, path, what) where {S} =
    (sstore[] = s⁺; nothing)
@generated function _store_successor!(sstore::Base.RefValue{S}, s⁺, path, what) where {S}
    isempty(_mismatches("", "", nothing, :s_init, S, s⁺, Float64)) ||
        return :(_refuse_write(path, what, nothing, :s_init, S, typeof(s⁺), Float64))
    :(sstore[] = NamedTuple{$(fieldnames(S))}(s⁺); nothing)
end

# Design: §9.5, D-438.
"""
Write the modes `m` into `mstore`, or throw a `ConformanceFailure` where they
do not fit the store's declared shape.
"""
@generated function _merge_modes!(mstore::Base.RefValue{M}, m, path::String, what::Symbol,
                                  event::Union{Nothing,Symbol}) where {M}
    isempty(_mismatches("", "", nothing, :mode, M, m, Float64)) ||
        return :(_refuse_write(path, what, event, :mode, M, typeof(m), Float64))
    M <: NamedTuple ? :(mstore[] = merge(mstore[], m); nothing) : :(mstore[] = m; nothing)
end

# --- the gate (§6.3, §10.5, D-185, D-205) ---------------------------------------

"""A discrete entry, run at a tick `n` where `(n − Φ) % D == 0`."""
struct Gated{E<:Entry}
    entry::E
    D::Int
    Φ::Int
end

@inline function run_entry!(gated::Gated, buffers::Buffers)
    tick = buffers.cursor.tick
    # Relies on the canonical residue 0 ≤ Φ₀ < D₀. `%` truncates, so a negative
    # difference before the first tick never gives 0 (§6.3, §10.5).
    (tick == ESTABLISH || (tick - gated.Φ) % gated.D == 0) && run_entry!(gated.entry, buffers)
    nothing
end

# --- the walk -----------------------------------------------------------------

# Design: §9.7, D-289.
# Mutable with `const` fields, so a chunk passes as one pointer and the compiler
# reuses its loads. An assignable `entries` costs component models 15 % of the
# loop, and an immutable chunk costs models with events as much.
"""Up to `chunk_size` entries whose calls compile into one body."""
mutable struct Chunk{E<:Tuple,B<:Buffers}
    const entries::E
    const buffers::B
end

_chunks(entries::Vector, buffers::Buffers, chunk_size::Int) =
    Chunk[Chunk(tuple(entries[lo:min(lo + chunk_size - 1, length(entries))]...), buffers)
          for lo in 1:chunk_size:length(entries)]

# Julia finds a dynamic call's method in 9 ns at a call site that meets one type
# and in up to 70 ns at one that meets several. So each chunk of a walk has its
# own site, and each walk its own copy of them, inlined.
const CALL_SITES = 32
@generated _run_chunks(chunks::Vector{Chunk}, chunk_offset::Int) =
    _unrolled(i -> :(chunk_offset + $i > length(chunks) && return nothing;
                     _run_chunk(chunks[chunk_offset + $i])::Nothing), CALL_SITES)

# Design: §9.7, D-289.
# No type above a chunk names a model's entries, so the loop compiles once for
# all models. A chunk's dynamic call would box an `Int`, so the tick travels in
# the cursor.
"""Run every entry of `chunks` in order."""
@inline function _walk(chunks::Vector{Chunk})
    for chunk_offset in 0:CALL_SITES:length(chunks)-1
        _run_chunks(chunks, chunk_offset)
    end
end
@noinline _run_chunk(chunk::Chunk) = _run_entries(chunk.entries, chunk.buffers)
@generated _run_entries(entries::Tuple, buffers) =
    _unrolled(i -> :(run_entry!(entries[$i], buffers)), fieldcount(entries))

# Design: §9.7, D-556.
# The walk reaches a chunk by a dynamic call, so one left uncompiled compiles
# inside the first step that walks it. A handler's is the first that fires.
"""Compile the call of every chunk of `executor`, for a door."""
function _compile_chunks!(executor)
    (; guards, handlers, projections) = executor.events
    bodies = Iterators.flatten((body.interior, body.boundary) for body in executor.bodies)
    _compile_walks!(Iterators.flatten((bodies, (guards, handlers, projections))))
end
function _compile_walks!(walks)
    for chunks in walks, chunk in chunks
        precompile(_run_chunk, (typeof(chunk),))
    end
    nothing
end

# Design: §9.7, §10.5, §14.5, D-147, D-185, D-205.
"""
A phase body, whose call `body()` walks the continuous entries and whose call
`body(tick)` walks every entry, the discrete ones gated.
"""
struct PhaseBody
    interior::Vector{Chunk}
    boundary::Vector{Chunk}     # `interior` itself where no entry is gated
    cursor::ExecutionCursor
end
function PhaseBody(entries::Vector, buffers::Buffers, chunk_size::Int)
    interior = _chunks(filter(entry -> !(entry isa Gated), entries), buffers, chunk_size)
    boundary = any(entry -> entry isa Gated, entries) ? _chunks(entries, buffers, chunk_size) :
                                                        interior
    PhaseBody(interior, boundary, buffers.cursor)
end

@inline (body::PhaseBody)() = _walk(body.interior)
@inline (body::PhaseBody)(tick::Int) = (body.cursor.tick = tick; _walk(body.boundary))

# --- the event set (§5.2, §10.4, §10.6, D-261) ----------------------------------

# Design: §10.4, §10.6.
"""The last step with a fault of an event or a model that has had none (see `_opens_episode!`)."""
const NO_STEP = typemin(Int)

# Design: §9.7, §10.4, §10.6.
# The global event index runs in component order, then declaration order within
# a component, and so fixes the dispatch order. Trials clobber `σ`, so `σ0` and
# `σ1` keep the θ = 0 validation's and the arrival's samples.
"""The per-`Model` compiled event set, its walks and its registers, one per event."""
mutable struct EventSet
    guards::Vector{Chunk}
    handlers::Vector{Chunk}
    projections::Vector{Chunk}           # every component's `x_projection`, events or none
    owner::Vector{Int}                   # component index per event
    names::Vector{Tuple{String,Symbol}}  # (path, event name), for the degradation warnings
    localized::Vector{Bool}              # detection policy per event (§10.4)
    now::Vector{Bool}
    prior::Vector{Bool}
    last::Vector{Bool}
    fire::Vector{Bool}
    count::Vector{Int}
    spent::Vector{Int}                   # the last step that spent the firing budget, per event (§10.6)
    comp_fired::Vector{Bool}             # per component, round-scoped
    σ::Vector{Float64}
    σ0::Vector{Float64}
    σ1::Vector{Float64}
    triggered::Vector{Bool}
    unlocalized::Vector{Int}             # the last step that left a crossing unlocalized, per event (§10.4)
end

function EventSet(guards::Vector, handlers::Vector, projections::Vector, owner::Vector{Int},
                  names::Vector{Tuple{String,Symbol}}, localized::Vector{Bool},
                  n_components::Int, buffers::Buffers, chunk_size::Int)
    flags() = fill(false, length(names))
    EventSet(_chunks(guards, buffers, chunk_size), _chunks(handlers, buffers, chunk_size),
             _chunks(projections, buffers, chunk_size), owner, names, localized,
             buffers.now, flags(), flags(), buffers.fire, zeros(Int, length(names)),
             fill(NO_STEP, length(names)), fill(false, n_components), buffers.σ, zeros(length(names)), zeros(length(names)),
             flags(), fill(NO_STEP, length(names)))
end

# Design: §9.8.
"""The closure that runs `entry` alone and returns what `returned` makes of its return."""
_entry_body(entry::Entry, buffers::Buffers, returned = Returns(nothing)) =
    () -> returned(_dispatch!(entry, buffers))
