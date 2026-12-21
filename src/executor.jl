# The compiled executor (§9.7). It holds the execution cursor, the schedule's
# entries, the event set, the gate and the chunked phase bodies the loop walks.

# --- the execution cursor (§13.4, D-059) ---------------------------------------

# Design: §13.4.
# An enum, since a `Symbol` field holds a reference, which Julia writes with
# an ordered atomic store the compiler neither merges nor drops.
"""The function a dispatch runs, as the cursor holds it."""
@enum CursorFn::Int FN_NONE FN_Y_STATE FN_Y_FEEDTHROUGH FN_X_DERIV FN_S_UPDATE FN_GUARD FN_HANDLER FN_X_PROJECTION

const FN_NAMES = (:none, :y_state, :y_feedthrough, :x_deriv, :s_update, :guard, :handler,
                  :x_projection)
_fn_name(fn::CursorFn) = FN_NAMES[Int(fn) + 1]

_cursor_fn(::typeof(y_state)) = FN_Y_STATE
_cursor_fn(::typeof(y_feedthrough)) = FN_Y_FEEDTHROUGH

# Design: §13.4, §13.5, D-261, D-317.
# Every walk passes the executor's one cursor to each dispatch, and the
# dispatch fields are plain words. Both let the compiler merge a dispatch's
# clear into the next one's store.
"""Where in the compiled schedule execution is, read at the catch site `_wrap_step`."""
mutable struct ExecutionCursor
    comp::Int        # the component's index in the flat, 0 = none
    fn::CursorFn     # the function the dispatch runs, FN_NONE = none
    phase::Symbol    # :drain | :integrate | :arrival | :validation | :trial | :project | :round | :ticks |
                     # :evaluation, a service's bare evaluation | :restore
    index::Int       # the RK stage, the event round, the trial ordinal, the evaluation ordinal;
                     # 0 where none applies
    attempt::Int     # the step's attempt ordinal, from 1 inside `:integrate`; 0 elsewhere
end
ExecutionCursor() = ExecutionCursor(0, FN_NONE, :drain, 0, 0)

# Design: §13.4, D-317, D-452.
# The Model's attempt loop writes the attempt after it enters `:integrate`.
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

# --- entries (§5.2, §9.7, D-220) ----------------------------------------------

# Design: D-437.
"""A side's addresses, a `NamedTuple` group or a bare side's one `CellAddr`."""
const SideAddrs = Union{NamedTuple,CellAddr}

struct StageEntry{F,Comp,XT,BN,IA<:SideAddrs,YA<:NamedTuple,OA<:SideAddrs,CL,SS,MS,WS}
    fn::F
    comp::Comp
    inputs::IA      # input face => cell address (the wiring's name binding), or a bare input's one
    y1::YA          # own stage-1 port => cell address (`y_x`, `y_s` on the discrete tier)
    outputs::OA     # port this entry writes => cell address, or a bare port's one
    x_off::Int      # continuous state offset into the flat buffer
    clock::CL
    sstore::SS      # discrete state store, or nothing on the continuous tier
    mstore::MS      # mode store, or nothing
    ws::WS          # workspace, or nothing
    Δt::Float64     # sample period; unused on the continuous tier
    path::String    # the component's path, for the write's diagnostic (§9.5)
    ci::Int         # the schedule index, for the cursor's store (§13.4)
    fn_name::Symbol # `nameof(fn)`, computed once in `compile`: a field read, never a call
end

struct RHSEntry{Comp,XT,BN,IA<:SideAddrs,YA<:SideAddrs,CL,MS,WS}
    comp::Comp
    inputs::IA
    y::YA           # every own port — `x_deriv` reads the complete fresh table (§5.3)
    x_off::Int
    clock::CL
    mstore::MS
    ws::WS
    path::String
    ci::Int
end

struct UpdateEntry{Comp,BN,IA<:SideAddrs,YA<:SideAddrs,CL,SS,WS}
    comp::Comp
    inputs::IA
    y::YA           # every own port — `s_update` reads the complete fresh table too
    clock::CL
    sstore::SS      # written by this entry, and by nothing else
    ws::WS
    Δt::Float64
    path::String
    ci::Int
end

StageEntry{XT,BN}(fn, comp, inputs, y1, outputs, x_off, clock, sstore, mstore, ws, Δt,
                  path, ci) where {XT,BN} =
    StageEntry{typeof(fn),typeof(comp),XT,BN,typeof(inputs),typeof(y1),typeof(outputs),
               typeof(clock),typeof(sstore),typeof(mstore),typeof(ws)}(
        fn, comp, inputs, y1, outputs, x_off, clock, sstore, mstore, ws, Δt,
        path, ci, nameof(fn))

RHSEntry{XT,BN}(comp, inputs, y, x_off, clock, mstore, ws, path, ci) where {XT,BN} =
    RHSEntry{typeof(comp),XT,BN,typeof(inputs),typeof(y),typeof(clock),
             typeof(mstore),typeof(ws)}(comp, inputs, y, x_off, clock, mstore, ws,
                                        path, ci)

UpdateEntry{BN}(comp, inputs, y, clock, sstore, ws, Δt, path, ci) where {BN} =
    UpdateEntry{typeof(comp),BN,typeof(inputs),typeof(y),typeof(clock),
                typeof(sstore),typeof(ws)}(comp, inputs, y, clock, sstore, ws, Δt,
                                           path, ci)

# Design: §5.2, D-195, D-437.
# The update and handler bundles gather through `gather_input_barrier`, since
# their consumers write a store by field store alone, the shape the compiler's
# escape analysis runs on. The others gather inline and write a buffer.
function _bundle_expr(BN, XT, gather::Symbol = :gather_input)
    args = Expr[]
    for field in BN    # a loop, not a closure over `XT` (code_rules.md, "Source")
        push!(args,
              field === :x   ? :(reconstruct($XT, xbuf, entry.x_off)) :
              field === :s   ? :(entry.sstore[]) :
              field === :m   ? :(entry.mstore[]) :
              field === :u   ? :($gather(entry.inputs, table)) :
              field === :y_x ? :($gather(entry.y1, table)) :
              field === :y_s ? :($gather(entry.y1, table)) :
              field === :y   ? :($gather(entry.y, table)) :
              field === :ws  ? :(entry.ws) :
              field === :t   ? :(entry.clock.t) :
              field === :Δt  ? :(entry.Δt) :
              throw(InternalInvariant("no source for bundle field $field")))
    end
    :(NamedTuple{$BN}(($(args...),)))
end

@generated function make_bundle(entry::StageEntry{F,Comp,XT,BN}, table,
                                xbuf) where {F,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

@generated function make_bundle(entry::RHSEntry{Comp,XT,BN}, table, xbuf) where {Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

@generated function make_bundle(entry::UpdateEntry{Comp,BN}, table, xbuf) where {Comp,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, Nothing, :gather_input_barrier))
    end
end

@inline function run_entry!(entry::StageEntry, table, xbuf, ẋbuf, cursor)
    cursor.comp = entry.ci; cursor.fn = _cursor_fn(entry.fn) # the dispatch store (§13.4)
    y = entry.fn(entry.comp, make_bundle(entry, table, xbuf))
    scatter_group!(table, entry.outputs, y, activation_scalar(entry.clock), entry.path, entry.fn_name)
    _clear_dispatch!(cursor)
end

@inline function run_entry!(entry::RHSEntry{Comp,XT}, table, xbuf, ẋbuf, cursor) where {Comp,XT}
    cursor.comp = entry.ci; cursor.fn = FN_X_DERIV
    ẋ = x_deriv(entry.comp, make_bundle(entry, table, xbuf))
    flatten_state!(ẋbuf, entry.x_off, ẋ, XT, activation_scalar(entry.clock), entry.path,
                   :x_deriv, :x_init, nothing)
    _clear_dispatch!(cursor)
end

# Design: §9.7.
@inline function run_entry!(entry::UpdateEntry, table, xbuf, ẋbuf, cursor)
    cursor.comp = entry.ci; cursor.fn = FN_S_UPDATE
    _store_successor!(entry.sstore, s_update(entry.comp, make_bundle(entry, table, xbuf)),
                      entry.path, :s_update)
    _clear_dispatch!(cursor)
end

# --- the event machinery (§5.2, §5.3, §10.6, §13.4, D-261) --------------------

# The global event index runs in executor component order, then declaration
# order within a component, and so fixes the dispatch order.
struct EventEntry{G,H,P,Comp,XT,BN,IA<:SideAddrs,YA<:SideAddrs,CL,MS,WS}
    guard::G
    handler::H
    projection::P   # the component's `x_projection`, or nothing
    comp::Comp
    event_index::Int # global event index into the register vectors
    inputs::IA
    y::YA           # every own port — guards and handlers read the complete fresh table
    x_off::Int
    clock::CL
    mstore::MS
    ws::WS
    path::String
    event::Symbol   # the event this entry declares, for a handler write's diagnostic
    ci::Int
end

EventEntry{XT,BN}(guard, handler, projection, comp, event_index, inputs, y, x_off, clock,
                  mstore, ws, path, event, ci) where {XT,BN} =
    EventEntry{typeof(guard),typeof(handler),typeof(projection),typeof(comp),XT,BN,
               typeof(inputs),typeof(y),typeof(clock),typeof(mstore),typeof(ws)}(
        guard, handler, projection, comp, event_index, inputs, y, x_off, clock, mstore, ws,
        path, event, ci)

@generated function make_bundle(entry::EventEntry{G,H,P,Comp,XT,BN}, table,
                                xbuf) where {G,H,P,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

# The guard's bundle with the sides gathered behind the barrier, since a handler
# that returns no `x` writes the mode store alone (see `_bundle_expr`).
@generated function make_handler_bundle(entry::EventEntry{G,H,P,Comp,XT,BN}, table,
                                        xbuf) where {G,H,P,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT, :gather_input_barrier))
    end
end

# Design: §5.3, §9.5, D-235.
"""A component's `x_projection`, run between a state write and its decode."""
struct ProjectEntry{Comp,XT,CL}
    comp::Comp
    x_off::Int
    clock::CL
    path::String
    ci::Int
end
ProjectEntry{XT}(comp, x_off, clock, path, ci) where {XT} =
    ProjectEntry{typeof(comp),XT,typeof(clock)}(comp, x_off, clock, path, ci)

@inline function run_project!(entry::ProjectEntry{Comp,XT}, xbuf, cursor) where {Comp,XT}
    cursor.comp = entry.ci; cursor.fn = FN_X_PROJECTION
    flatten_state!(xbuf, entry.x_off,
                   x_projection(entry.comp, reconstruct(XT, xbuf, entry.x_off)),
                   XT, activation_scalar(entry.clock), entry.path, :x_projection,
                   :state, nothing)
    _clear_dispatch!(cursor)
end

# Design: §9.7.
# Mutable for the reason `Chunk` is (see `Chunk`).
"""A chunk of an event-set walk, called behind a non-inlined barrier."""
mutable struct EventChunk{E<:Tuple}
    entries::E
end

_event_chunks(entries::Vector, chunk_size::Int) =
    tuple((EventChunk(tuple(entries[lo:min(lo + chunk_size - 1, length(entries))]...))
           for lo in 1:chunk_size:length(entries))...)

# Design: §9.7, §10.4, §10.6.
# Held by reference, as `Chunk` is (see `Chunk`). The event count is
# `length(prior)`. Trials clobber `σ`, so `σ0` and `σ1` keep the θ = 0
# validation's and the arrival's samples.
"""The per-`Model` compiled event set, its entry chunks and its registers."""
mutable struct EventSet{E<:Tuple,P<:Tuple}
    entries::E                           # event entries, chunked: `length` counts chunks
    projects::P                          # projection entries, chunked likewise
    owner::Vector{Int}                   # component index per event
    names::Vector{Tuple{String,Symbol}}  # (path, event name), for the degradation warnings
    localized::Vector{Bool}              # detection policy per event (§10.4)
    now::Vector{Bool}
    prior::Vector{Bool}
    last::Vector{Bool}
    fire::Vector{Bool}
    count::Vector{Int}
    warned::Vector{Bool}                 # `FiringBudget`, once per boundary
    comp_fired::Vector{Bool}             # per component, round-scoped
    σ::Vector{Float64}
    σ0::Vector{Float64}
    σ1::Vector{Float64}
    triggered::Vector{Bool}
    loc_warned::Vector{Bool}             # `ChatteringBudget`, once per frame
end

function EventSet(entries::Vector, projects::Vector,
                  owner::Vector{Int}, names::Vector{Tuple{String,Symbol}},
                  localized::Vector{Bool}, n_components::Int; chunk_size::Int = 16)
    n_events = length(entries)
    EventSet(_event_chunks(entries, chunk_size), _event_chunks(projects, chunk_size),
             owner, names, localized,
             fill(false, n_events), fill(false, n_events), fill(false, n_events),
             fill(false, n_events), zeros(Int, n_events), fill(false, n_events),
             fill(false, n_components), zeros(n_events), zeros(n_events),
             zeros(n_events), fill(false, n_events), fill(false, n_events))
end

_projects!(event_set::EventSet, xbuf, cursor::ExecutionCursor) =
    _project_chunks(event_set.projects, xbuf, cursor)
@generated _project_chunks(chunks::Tuple, xbuf, cursor) =
    _unrolled(i -> :(_project_chunk!(chunks[$i], xbuf, cursor)), fieldcount(chunks))
@noinline _project_chunk!(chunk::EventChunk, xbuf, cursor) =
    _project_walk(chunk.entries, xbuf, cursor)
@generated _project_walk(projects::Tuple, xbuf, cursor) =
    _unrolled(i -> :(run_project!(projects[$i], xbuf, cursor)), fieldcount(projects))

_guards!(event_set::EventSet, table, xbuf, cursor::ExecutionCursor) =
    _guard_chunks(event_set.entries, table, xbuf, event_set.now, event_set.σ, cursor)
@generated _guard_chunks(chunks::Tuple, table, xbuf, now, σs, cursor) =
    _unrolled(i -> :(_guard_chunk!(chunks[$i], table, xbuf, now, σs, cursor)), fieldcount(chunks))
@noinline _guard_chunk!(chunk::EventChunk, table, xbuf, now, σs, cursor) =
    _guard_walk(chunk.entries, table, xbuf, now, σs, cursor)
@generated _guard_walk(entries::Tuple, table, xbuf, now, σs, cursor) =
    _unrolled(i -> :(_guard_entry!(entries[$i], table, xbuf, now, σs, cursor)), fieldcount(entries))
@inline function _guard_entry!(entry, table, xbuf, now, σs, cursor)
    cursor.comp = entry.ci; cursor.fn = FN_GUARD
    σ = entry.guard(entry.comp, make_bundle(entry, table, xbuf))
    now[entry.event_index] = _holding(σ)
    # The numeric sample, for the localization brackets (§10.4).
    σ isa Bool || (σs[entry.event_index] = σ)
    _clear_dispatch!(cursor)
end

_fire!(event_set::EventSet, table, xbuf, cursor::ExecutionCursor) =
    _fire_chunks(event_set.entries, table, xbuf, event_set.fire, cursor)
@generated _fire_chunks(chunks::Tuple, table, xbuf, fire, cursor) =
    _unrolled(i -> :(_fire_chunk!(chunks[$i], table, xbuf, fire, cursor)), fieldcount(chunks))
@noinline _fire_chunk!(chunk::EventChunk, table, xbuf, fire, cursor) =
    _fire_walk(chunk.entries, table, xbuf, fire, cursor)
@generated _fire_walk(entries::Tuple, table, xbuf, fire, cursor) =
    _unrolled(i -> :(_fire_entry!(entries[$i], table, xbuf, fire, cursor)), fieldcount(entries))
@inline function _fire_entry!(entry, table, xbuf, fire, cursor)
    if fire[entry.event_index]
        cursor.comp = entry.ci; cursor.fn = FN_HANDLER
        _latch!(entry, entry.handler(entry.comp, make_handler_bundle(entry, table, xbuf)), xbuf)
        _fire_project!(entry, xbuf, cursor)
        _clear_dispatch!(cursor)
    end
    nothing
end

@inline function _latch!(entry::EventEntry{G,H,P,Comp,XT}, returned::NamedTuple,
                         xbuf) where {G,H,P,Comp,XT}
    haskey(returned, :x) && flatten_state!(xbuf, entry.x_off, returned.x, XT,
                                           activation_scalar(entry.clock), entry.path,
                                           :handler, :state, entry.event)
    haskey(returned, :m) &&
        _merge_modes!(entry.mstore, returned.m, entry.path, :handler, entry.event)
    nothing
end

# Design: §9.5, D-151, D-235.
"""
Store the successor `s⁺` in `sstore`, or throw a `ConformanceFailure` where it
does not hold the store's fields at their types exactly.
"""
@inline _store_successor!(sstore::Base.RefValue{S}, s⁺::S, path, what) where {S} =
    (sstore[] = s⁺; nothing)
@generated function _store_successor!(sstore::Base.RefValue{S}, s⁺, path, what) where {S}
    S <: NamedTuple ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), reason = :field_type, shape = :s_init,
            field = $(QuoteNode(default_name(s_init))), observed = $s⁺, declared = $S))))
    s⁺ <: NamedTuple ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), reason = :return_type, shape = :s_init,
            observed = $s⁺))))
    Set(fieldnames(s⁺)) == Set(fieldnames(S)) ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), reason = :field_set, shape = :s_init,
            observed_fields = $(collect(fieldnames(s⁺))),
            declared_fields = $(collect(fieldnames(S)))))))
    for field in fieldnames(S)
        fieldtype(s⁺, field) === fieldtype(S, field) ||
            return :(throw(DiagnosticError(ConformanceFailure(
                path = path, what = String(what), reason = :field_type, shape = :s_init,
                field = $(QuoteNode(field)), observed = $(fieldtype(s⁺, field)),
                declared = $(fieldtype(S, field))))))
    end
    :(sstore[] = NamedTuple{$(fieldnames(S))}(s⁺); nothing)
end

# Design: §9.5, D-438.
"""
Write the modes `m` into `mstore`, or throw a `ConformanceFailure` where they
do not fit the store's declared shape.
"""
@generated function _merge_modes!(mstore::Base.RefValue{M}, m, path::String, what::Symbol,
                                  event::Union{Nothing,Symbol}) where {M}
    M <: NamedTuple ||
        return m === M ? :(mstore[] = m; nothing) :
               :(throw(DiagnosticError(ConformanceFailure(
                   path = path, what = String(what), event = event, reason = :field_type,
                   shape = :mode, field = $(QuoteNode(default_name(m_init))), observed = $m,
                   declared = $M))))
    m <: NamedTuple ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), event = event, reason = :return_type,
            shape = :mode, observed = $m))))
    for mode_field in fieldnames(m)
        hasfield(M, mode_field) ||
            return :(throw(DiagnosticError(ConformanceFailure(
                path = path, what = String(what), event = event, reason = :field_set,
                shape = :mode,
                field = $(QuoteNode(mode_field)), declared_fields = $(collect(fieldnames(M)))))))
        fieldtype(M, mode_field) === fieldtype(m, mode_field) ||
            return :(throw(DiagnosticError(ConformanceFailure(
                path = path, what = String(what), event = event, reason = :field_type,
                shape = :mode,
                field = $(QuoteNode(mode_field)), observed = $(fieldtype(m, mode_field)),
                declared = $(fieldtype(M, mode_field))))))
    end
    :(mstore[] = merge(mstore[], m); nothing)
end

@inline function _fire_project!(entry::EventEntry{G,H,P,Comp,XT}, xbuf, cursor) where {G,H,P,Comp,XT}
    P === Nothing && return nothing
    cursor.fn = FN_X_PROJECTION # the component is the handler's own
    flatten_state!(xbuf, entry.x_off,
                   entry.projection(entry.comp, reconstruct(XT, xbuf, entry.x_off)), XT,
                   activation_scalar(entry.clock), entry.path, :x_projection, :state, nothing)
    nothing
end

# Design: §9.7, §9.8.
# A function barrier, so the closures see the entry typed and never as the `Any`
# the build collects it in.
"""The closures `(guard = …, handler = …)` that run `entry` as the walks do."""
function _event_bodies(entry::EventEntry, table, xbuf, cursor::ExecutionCursor)
    function guard()
        cursor.comp = entry.ci; cursor.fn = FN_GUARD
        σ = entry.guard(entry.comp, make_bundle(entry, table, xbuf))
        _clear_dispatch!(cursor)
        σ
    end
    handler() = (cursor.comp = entry.ci; cursor.fn = FN_HANDLER;
                 _latch!(entry, entry.handler(entry.comp, make_handler_bundle(entry, table, xbuf)), xbuf);
                 _fire_project!(entry, xbuf, cursor); _clear_dispatch!(cursor))
    (guard = guard, handler = handler)
end
_project_body(entry::ProjectEntry, xbuf, cursor::ExecutionCursor) =
    () -> run_project!(entry, xbuf, cursor)

# --- the gate (§6.3, §10.5, D-185, D-205) ---------------------------------------

"""A discrete entry, run at a tick `n` where `(n − Φ) % D == 0`."""
struct Gated{E}
    entry::E
    D::Int
    Φ::Int
end

# Design: §14.5, D-205.
# A marker, not an index, so the frame loop's `Int` method carries no test for
# it. The `s_update` updates never take it, and stay gated by `Φ₀` at index 0.
"""Boundary zero's wide gate, the marker a boundary walk takes in place of a tick index."""
struct Establish end
const ESTABLISH = Establish()

# The walks leave the tick untyped, since it is an `Int` or `ESTABLISH`, and
# only `run_at!` dispatches on it.
@inline run_at!(entry, table, xbuf, ẋbuf, cursor, tick) = run_entry!(entry, table, xbuf, ẋbuf, cursor)

@inline function run_at!(entry::Gated, table, xbuf, ẋbuf, cursor, tick::Int)
    # Relies on the canonical residue 0 ≤ Φ₀ < D₀. `%` truncates, so a negative
    # difference before the first tick never gives 0 (§6.3, §10.5).
    (tick - entry.Φ) % entry.D == 0 && run_entry!(entry.entry, table, xbuf, ẋbuf, cursor)
    nothing
end

# Design: §14.5, D-205.
@inline run_at!(entry::Gated, table, xbuf, ẋbuf, cursor, ::Establish) =
    (run_entry!(entry.entry, table, xbuf, ẋbuf, cursor); nothing)

# --- the walk -----------------------------------------------------------------

# Design: §9.7, D-289.
# Mutable so a phase body holds it by reference. A barrier call then loads one
# pointer, where a chunk stored inline would be copied at every call site.
"""A chunk of a phase body's walk, called behind a non-inlined barrier."""
mutable struct Chunk{E<:Tuple,S,X}
    entries::E
    table::S
    xbuf::X
    ẋbuf::X
    cursor::ExecutionCursor   # the executor's, passed to each dispatch (§13.4)
end

@noinline (chunk::Chunk)() =
    _walk(chunk.entries, chunk.table, chunk.xbuf, chunk.ẋbuf, chunk.cursor)
@noinline (chunk::Chunk)(tick) =
    _walk_at(chunk.entries, chunk.table, chunk.xbuf, chunk.ẋbuf, chunk.cursor, tick)

@generated _walk(entries::Tuple, table, xbuf, ẋbuf, cursor) =
    _unrolled(i -> :(run_entry!(entries[$i], table, xbuf, ẋbuf, cursor)), fieldcount(entries))

@generated _walk_at(entries::Tuple, table, xbuf, ẋbuf, cursor, tick) =
    _unrolled(i -> :(run_at!(entries[$i], table, xbuf, ẋbuf, cursor, tick)), fieldcount(entries))

# Design: §9.7, §10.5, §14.5, D-185, D-205.
"""
A phase body, whose call `body()` walks the continuous entries and whose call
`body(tick)` walks every entry, the discrete ones gated.
"""
struct PhaseBody{I<:Tuple,B<:Tuple}
    interior::I
    boundary::B
end

@inline (body::PhaseBody)() = _walk_chunks(body.interior)
@inline (body::PhaseBody)(tick) = _walk_chunks(body.boundary, tick)
# Equal tuple types mean equal entry lists only because `chunked_body`, the one
# constructor, wraps every discrete entry in `Gated`.
@inline (body::PhaseBody{I,I})(tick) where {I<:Tuple} = _walk_chunks(body.interior)

@generated _walk_chunks(chunks::Tuple) = _unrolled(i -> :(chunks[$i]()), fieldcount(chunks))
@generated _walk_chunks(chunks::Tuple, tick) = _unrolled(i -> :(chunks[$i](tick)), fieldcount(chunks))

# Design: §10.5, D-147.
"""
The `PhaseBody` over `entries`, where `gates` holds, entry by entry, `nothing`
for a continuous one and the `(D₀, Φ₀)` pair for a discrete one.
"""
function chunked_body(entries::Vector, gates::Vector, table, xbuf, ẋbuf, cursor::ExecutionCursor;
                      chunk_size::Int = 16)
    chunks(walk_entries) =
        tuple((Chunk(tuple(walk_entries[lo:min(lo + chunk_size - 1, length(walk_entries))]...),
                    table, xbuf, ẋbuf, cursor)
              for lo in 1:chunk_size:length(walk_entries))...)
    PhaseBody(chunks(Any[e for (e, gt) in zip(entries, gates) if gt === nothing]),
              chunks(Any[gt === nothing ? e : Gated(e, gt[1], gt[2])
                         for (e, gt) in zip(entries, gates)]))
end
