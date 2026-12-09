# The compiled executor (§9.7): schedule entries carrying what selects code in
# type parameters and what is plain data in fields, gathered into chunked
# statically-typed tuples behind non-inlined barriers, traversed by a
# compile-time-unrolled walk.

# --- the execution cursor (§13.4, D-059) ---------------------------------------

"""
The function a dispatch runs, as the cursor holds it (§13.4). It is an enum
and not a `Symbol` because a `Symbol` field holds a reference, and Julia
writes a reference with an ordered atomic store. That store costs more than a
plain one on ARM, and the compiler neither merges nor drops a store across
one. `_fn_name` gives the name a `CursorFrame` carries.
"""
@enum CursorFn::Int FN_NONE FN_Y_STATE FN_Y_FEEDTHROUGH FN_X_DERIV FN_S_UPDATE FN_GUARD FN_HANDLER FN_X_PROJECTION

const FN_NAMES = (:none, :y_state, :y_feedthrough, :x_deriv, :s_update, :guard, :handler,
                  :x_projection)
_fn_name(fn::CursorFn) = FN_NAMES[Int(fn) + 1]

# A stage entry's function, read off its type: a constant in each compiled walk.
_cursor_fn(::typeof(y_state)) = FN_Y_STATE
_cursor_fn(::typeof(y_feedthrough)) = FN_Y_FEEDTHROUGH

"""
Where in the compiled schedule execution is (§13.4): one plain mutable struct
the executor owns, overwritten by cheap stores as execution moves and read at
the catch site (`_wrap_step`, model.jl).
No allocation and no exception frames — framing information does not need to
be caught into existence. The cursor holds its dispatch fields alone: whether
a frame was abandoned is `frame!`'s `Bool` return, never a field here (§13.5,
D-261, D-317). The executor hands it to every walk, which passes it to each
dispatch: one value across a walk is what lets the compiler merge a
dispatch's clear into the next one's store.
"""
mutable struct ExecutionCursor
    comp::Int        # the component's index in the flat, 0 = none
    fn::CursorFn     # the function the dispatch runs, FN_NONE = none
    phase::Symbol    # :drain | :integrate | :arrival | :validation | :trial | :project | :round | :ticks |
                     # :evaluation, a service's bare evaluation
    index::Int       # the RK stage, the event round, the trial ordinal, the evaluation ordinal;
                     # 0 where none applies
    attempt::Int     # the step's attempt ordinal, from 1 inside `:integrate`; 0 elsewhere
end
ExecutionCursor() = ExecutionCursor(0, FN_NONE, :drain, 0, 0)

"""
A phase transition: written by the model's own code, never per dispatch (§13.4,
D-317). It clears the attempt, which only the Model's attempt loop writes, after
entering `:integrate` (D-452).
"""
@inline function _phase!(cursor::ExecutionCursor, phase::Symbol, index::Int = 0)
    cursor.phase = phase
    cursor.index = index
    cursor.attempt = 0
    nothing
end

"""
A dispatch's return (§13.4, D-502): the cursor names no component outside a
dispatch, so a throw of the framework's own code there is framed as no
stage's. Each dispatch writes the component and the function, runs the stage,
handles its return, and clears both here. A throw skips the clear, which is
what leaves the failing stage in the cursor. The two fields are plain words,
so the compiler merges a clear into the next dispatch's store and drops both
around a stage that cannot throw.
"""
@inline function _clear_dispatch!(cursor::ExecutionCursor)
    cursor.comp = 0
    cursor.fn = FN_NONE
    nothing
end

# --- entries ------------------------------------------------------------------
# Three kinds, by where the product comes from and where it goes: a stage entry
# writes cells (both tiers — one entry type carries either tier's output stage,
# one shared pair of names over both tiers (D-220), an RHS entry writes the flat
# `ẋ` buffer, and an update entry writes its own discrete state store. All three
# build their §5.2 bundle the same way, from `BN` — the bundle name set the law
# fixed at build time.
#
# What selects code sits in type parameters, what varies per instance in fields
# (§9.7): the state store is a `Ref` whose *type* is shared by every instance of
# a component type, so two instances still compile to one body.

# A side's addresses are a `NamedTuple` group, or one `CellAddr` where the side is
# bare (D-437).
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

# Outer constructors: only `XT`/`BN` cannot be inferred from the arguments.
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

# One bundle-expression builder, three @generated entry points. Absent names are
# absent, never `nothing`-filled: a body destructuring what it does not own
# fails at the destructuring (§5.2). The two state letters name the two homes
# outright (D-195): `x` reconstructs from the flat buffer, `s` reads the
# component's own store, and no name selects a home by tier at compile time
# because the tier already picked the name. A bare side's field is its one cell's
# value, `gather_input` dispatching on the address (D-437). `gather` names the
# gather the sides go through: `gather_input` inline for the stage, RHS and
# guard bundles, whose consumers write a buffer, and `gather_input_barrier`
# (store.jl) for the update entry's and the handler's, whose consumers write a
# store by field store alone, the shape the compiler's escape analysis runs on.
function _bundle_expr(BN, XT, gather::Symbol = :gather_input)
    args = map(BN) do field
        field === :x   ? :(reconstruct($XT, xbuf, entry.x_off)) :
        field === :s   ? :(entry.sstore[]) :
        field === :m   ? :(entry.mstore[]) :
        field === :u   ? :($gather(entry.inputs, store)) :
        field === :y_x ? :($gather(entry.y1, store)) :
        field === :y_s ? :($gather(entry.y1, store)) :
        field === :y   ? :($gather(entry.y, store)) :
        field === :ws  ? :(entry.ws) :
        field === :t   ? :(entry.clock.t) :
        field === :Δt  ? :(entry.Δt) :
        throw(InternalInvariant("no source for bundle field $field"))
    end
    :(NamedTuple{$BN}(($(args...),)))
end

@generated function make_bundle(entry::StageEntry{F,Comp,XT,BN}, store,
                                xbuf) where {F,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

@generated function make_bundle(entry::RHSEntry{Comp,XT,BN}, store, xbuf) where {Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

@generated function make_bundle(entry::UpdateEntry{Comp,BN}, store, xbuf) where {Comp,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, Nothing, :gather_input_barrier))
    end
end

@inline function run_entry!(entry::StageEntry, store, xbuf, ẋbuf, cursor)
    cursor.comp = entry.ci; cursor.fn = _cursor_fn(entry.fn) # the dispatch store (§13.4)
    y = entry.fn(entry.comp, make_bundle(entry, store, xbuf))
    scatter_group!(store, entry.outputs, y, activation_scalar(entry.clock), entry.path, entry.fn_name)
    _clear_dispatch!(cursor)
end

@inline function run_entry!(entry::RHSEntry{Comp,XT}, store, xbuf, ẋbuf, cursor) where {Comp,XT}
    cursor.comp = entry.ci; cursor.fn = FN_X_DERIV
    ẋ = x_deriv(entry.comp, make_bundle(entry, store, xbuf))
    flatten_state!(ẋbuf, entry.x_off, ẋ, XT, activation_scalar(entry.clock), entry.path,
                   :x_deriv, :x_init, nothing)
    _clear_dispatch!(cursor)
end

# The jump map: `s_update` reads the fresh table and writes only its own
# store, which is what makes the update block order-free with disjoint writes
# (§9.7).
@inline function run_entry!(entry::UpdateEntry, store, xbuf, ẋbuf, cursor)
    cursor.comp = entry.ci; cursor.fn = FN_S_UPDATE
    _store_successor!(entry.sstore, s_update(entry.comp, make_bundle(entry, store, xbuf)),
                      entry.path, :s_update)
    _clear_dispatch!(cursor)
end

# --- the event machinery (§10.6, §5.3) ------------------------------------------
# Not sweep entries: guards and handlers are driven by the boundary iteration in
# `model.jl`, against per-event registers, so their entries live in their own
# compiled set. One entry per declared event, carrying both halves plus its
# component's `x_projection` (or `nothing`), and a global index into the register
# vectors — global order is executor component order, then declaration order
# within a component, which is what makes the §13.4-style dispatch order
# deterministic. Bundles are built exactly like every other entry's, from the
# event name set the law fixed at build time (`x, m, u, y, ws, t`, §5.2).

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

@generated function make_bundle(entry::EventEntry{G,H,P,Comp,XT,BN}, store,
                                xbuf) where {G,H,P,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT))
    end
end

# The handler's bundle, the guard's with the sides gathered behind the barrier:
# a handler that returns no `x` writes the mode store alone (see `_bundle_expr`).
@generated function make_handler_bundle(entry::EventEntry{G,H,P,Comp,XT,BN}, store,
                                        xbuf) where {G,H,P,Comp,XT,BN}
    quote
        $(Expr(:meta, :inline))
        $(_bundle_expr(BN, XT, :gather_input_barrier))
    end
end

"""
Projection between a state write and its decode (§5.3): reconstruct, project,
write back wholesale — the write itself holding the return to §9.5's check
against the state's shape at this activation (D-235).
"""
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

# A chunk of an event-set walk: its entries behind a pointer and a non-inlined
# call, as the phase bodies' `Chunk` (§9.7).
mutable struct EventChunk{E<:Tuple}
    entries::E
end

# An entry list in chunks of `chunk_size`, the last one shorter, as
# `chunked_body` splits a phase body's.
_event_chunks(entries::Vector, chunk_size::Int) =
    tuple((EventChunk(tuple(entries[lo:min(lo + chunk_size - 1, length(entries))]...))
           for lo in 1:chunk_size:length(entries))...)

"""
The per-`Model` compiled event set: the entry chunks plus the §10.6
registers. The executor holds it by reference, as it holds each chunk, so no
walk's call site copies it (§9.7). `entries` and `projects` hold the event and
projection entries in `EventChunk`s, so `length` of either counts chunks; the
event count is `length(prior)`.

The three normative registers — prior, last-observed sample, firing
count — are detection bookkeeping, not model memory: plain vectors indexed by
the global event index, in no state store, reconstructed deterministically.
`now`, `fire` and `comp_fired` are the iteration's round-scoped scratch, and
`warned` implements "at most once per event per boundary" for the
`FiringBudget` degradation.

The localization registers (§10.4) sit beside them: `localized` is the
runtime's read, fixed at compilation, of the policies the `Events` rows carry;
`σ` holds each sign-form guard's numeric sample from the latest walk (`now`
holds its predicate, `σ ≥ 0`); `σ0`/`σ1` retain the θ = 0 validation and arrival
samples across the trials that clobber `σ`; `triggered` is the current segment's
triggered set, pruned by the θ = 0 validation, and `loc_warned` the
`ChatteringBudget` once-per-event-per-frame latch.
"""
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
    warned::Vector{Bool}
    comp_fired::Vector{Bool}             # per component, round-scoped
    σ::Vector{Float64}
    σ0::Vector{Float64}
    σ1::Vector{Float64}
    triggered::Vector{Bool}
    loc_warned::Vector{Bool}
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

# The three walks the iteration drives, chunked like the phase bodies' walks:
# an unrolled sequence of non-inlined calls, one per `EventChunk`, each running
# an unrolled walk over its entries. They run over the executor's buffers and
# cursor, which the caller hands them (D-261). Guard evaluation writes each
# predicate sample into `now` by global index; the fire walk runs
# `handler → x_projection` for exactly the masked entries, latching the
# returned stores — `x` into the flat buffer, `m` merged into the mode store,
# per the return law's iff shape (§5.2).

_projects!(event_set::EventSet, xbuf, cursor::ExecutionCursor) =
    _project_chunks(event_set.projects, xbuf, cursor)
@generated _project_chunks(chunks::Tuple, xbuf, cursor) =
    _unrolled(i -> :(_project_chunk!(chunks[$i], xbuf, cursor)), fieldcount(chunks))
@noinline _project_chunk!(chunk::EventChunk, xbuf, cursor) =
    _project_walk(chunk.entries, xbuf, cursor)
@generated _project_walk(projects::Tuple, xbuf, cursor) =
    _unrolled(i -> :(run_project!(projects[$i], xbuf, cursor)), fieldcount(projects))

_guards!(event_set::EventSet, store, xbuf, cursor::ExecutionCursor) =
    _guard_chunks(event_set.entries, store, xbuf, event_set.now, event_set.σ, cursor)
@generated _guard_chunks(chunks::Tuple, store, xbuf, now, σs, cursor) =
    _unrolled(i -> :(_guard_chunk!(chunks[$i], store, xbuf, now, σs, cursor)), fieldcount(chunks))
@noinline _guard_chunk!(chunk::EventChunk, store, xbuf, now, σs, cursor) =
    _guard_walk(chunk.entries, store, xbuf, now, σs, cursor)
@generated _guard_walk(entries::Tuple, store, xbuf, now, σs, cursor) =
    _unrolled(i -> :(_guard_entry!(entries[$i], store, xbuf, now, σs, cursor)), fieldcount(entries))
@inline function _guard_entry!(entry, store, xbuf, now, σs, cursor)
    cursor.comp = entry.ci; cursor.fn = FN_GUARD
    σ = entry.guard(entry.comp, make_bundle(entry, store, xbuf))
    now[entry.event_index] = _holding(σ)
    # The numeric sample, for the localization brackets (§10.4). The guard's
    # return type is in the entry's type, so the branch folds per entry: a
    # `Bool` guard never touches the register.
    σ isa Bool || (σs[entry.event_index] = σ)
    _clear_dispatch!(cursor)
end

_fire!(event_set::EventSet, store, xbuf, cursor::ExecutionCursor) =
    _fire_chunks(event_set.entries, store, xbuf, event_set.fire, cursor)
@generated _fire_chunks(chunks::Tuple, store, xbuf, fire, cursor) =
    _unrolled(i -> :(_fire_chunk!(chunks[$i], store, xbuf, fire, cursor)), fieldcount(chunks))
@noinline _fire_chunk!(chunk::EventChunk, store, xbuf, fire, cursor) =
    _fire_walk(chunk.entries, store, xbuf, fire, cursor)
@generated _fire_walk(entries::Tuple, store, xbuf, fire, cursor) =
    _unrolled(i -> :(_fire_entry!(entries[$i], store, xbuf, fire, cursor)), fieldcount(entries))
@inline function _fire_entry!(entry, store, xbuf, fire, cursor)
    if fire[entry.event_index]
        cursor.comp = entry.ci; cursor.fn = FN_HANDLER
        _latch!(entry, entry.handler(entry.comp, make_handler_bundle(entry, store, xbuf)), xbuf)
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

# §9.5: a discrete successor holds the store's fields at its own types exactly —
# the assignment that would convert is refused at generation instead (D-235).
# The names are the pairing, so a named store takes its fields in any order
# (D-151). The declared shape names the half that failed: a bare store's one
# type, a named store's return type, field set or field.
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

# §9.5's `m` predicate at the write, decided at generation like the port write.
# A named store takes a partial write: every written mode exists and keeps its
# type. A bare store is replaced whole, at its own type exactly. The declared
# shape decides which, never the return's (D-438).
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

# The §9.8 seam's view of one event and one projection (§9.7): the guard and
# the handler as the walks run them, closed over the entry and the buffers, so
# an allocation read of `body()` measures the loop's own call. The entry arrives
# typed through this barrier, never as the `Any` the build collects it in.
function _event_bodies(entry::EventEntry, store, xbuf, cursor::ExecutionCursor)
    function guard()
        cursor.comp = entry.ci; cursor.fn = FN_GUARD
        σ = entry.guard(entry.comp, make_bundle(entry, store, xbuf))
        _clear_dispatch!(cursor)
        σ
    end
    handler() = (cursor.comp = entry.ci; cursor.fn = FN_HANDLER;
                 _latch!(entry, entry.handler(entry.comp, make_handler_bundle(entry, store, xbuf)), xbuf);
                 _fire_project!(entry, xbuf, cursor); _clear_dispatch!(cursor))
    (guard = guard, handler = handler)
end
_project_body(entry::ProjectEntry, xbuf, cursor::ExecutionCursor) =
    () -> run_project!(entry, xbuf, cursor)

# --- the gate (§6.3, §10.5, D-185, D-205) ---------------------------------------
# The boundary sweep walks the full list with *discrete* entries gated by
# `(n − Φ₀) % D₀ == 0`. The gate is a wrapper only discrete entries wear, so a
# continuous entry pays nothing at a boundary, and the interior walk — compiled
# from continuous entries alone — never meets an index at all: an empty due set
# is arity selection, never a sentinel index failing every gate (D-185).

struct Gated{E}
    entry::E
    D::Int
    Φ::Int
end

"""
Boundary zero's wide gate (§14.5, D-205), spelled as the marker the boundary
walk takes in place of a tick index: every discrete output stage runs there,
due or not, publishing from the authored `s` and the `t₀` table, so no
published cell holds the probe's synthesized values.

It is a *marker*, not an index, precisely so the measured path keeps its
shape: `run_at!` against an `Int` is the method the frame loop compiles and
nothing was added to it. The `s_update` updates are not walked this way —
they take the ordinary index 0 and stay gated by `Φ₀`, an offset component's
first consumed sample remaining its `Φ₀·Δt_base` tick's.
"""
struct Establish end
const ESTABLISH = Establish()

# The walk's index parameter is unconstrained from here down: `run_at!` is the
# one site that reads it, and dispatch there is what separates the two gates.
# Every caller passes a concrete `Int` or `ESTABLISH`, so each specializes
# exactly as it did when the annotation was `::Int`.
@inline run_at!(entry, store, xbuf, ẋbuf, cursor, tick) = run_entry!(entry, store, xbuf, ẋbuf, cursor)

@inline function run_at!(entry::Gated, store, xbuf, ẋbuf, cursor, tick::Int)
    # Under the canonical residue 0 ≤ Φ₀ < D₀, truncated rem is never 0 on the
    # negative pre-first-tick differences, so one subtraction and one remainder
    # are the whole admission test — and "everything with Φ₀ = 0" is this same
    # gate at index 0, implemented by nothing (§6.3, §10.5).
    (tick - entry.Φ) % entry.D == 0 && run_entry!(entry.entry, store, xbuf, ẋbuf, cursor)
    nothing
end

# Establishment admits every gated entry (§14.5, D-205). Dueness at boundary
# zero governs the `s_update` updates alone.
@inline run_at!(entry::Gated, store, xbuf, ẋbuf, cursor, ::Establish) =
    (run_entry!(entry.entry, store, xbuf, ẋbuf, cursor); nothing)

# --- the walk -----------------------------------------------------------------

# Mutable so a phase body holds it by reference: a barrier call loads one
# pointer, where a chunk stored inline would be copied at every call site (§9.7, D-289).
mutable struct Chunk{E<:Tuple,S,X}
    entries::E
    store::S
    xbuf::X
    ẋbuf::X
    cursor::ExecutionCursor   # the executor's, passed to each dispatch (§13.4)
end

@noinline (chunk::Chunk)() =
    _walk(chunk.entries, chunk.store, chunk.xbuf, chunk.ẋbuf, chunk.cursor)
@noinline (chunk::Chunk)(tick) =
    _walk_at(chunk.entries, chunk.store, chunk.xbuf, chunk.ẋbuf, chunk.cursor, tick)

@generated _walk(entries::Tuple, store, xbuf, ẋbuf, cursor) =
    _unrolled(i -> :(run_entry!(entries[$i], store, xbuf, ẋbuf, cursor)), fieldcount(entries))

@generated _walk_at(entries::Tuple, store, xbuf, ẋbuf, cursor, tick) =
    _unrolled(i -> :(run_at!(entries[$i], store, xbuf, ẋbuf, cursor, tick)), fieldcount(entries))

"""
A phase body: **two chunk tuples compiled from one entry list** (§9.7, §10.5).

The zero-arg call is the *interior* variant, walking continuous entries only —
what RK stage evaluations and guard trial evaluations run, and what an
allocation read of `body()` measures. The ZOH therefore holds mid-step **by
construction**: discrete entries are not gated out at runtime, they are absent
from the compiled walk, and the hot path carries no gating test at all.

The one-arg call is the *boundary* variant, walking the full list with each
discrete entry gated by `(n − Φ₀) % D₀` against the index it takes (§10.5,
D-185) — or admitted outright, when the argument is `ESTABLISH` rather than an
index (§14.5, D-205). Both take the one compiled tuple; only `run_at!`'s
dispatch differs, so boundary zero's wide walk costs the measured path
nothing.

Each tuple holds its chunks by reference, one pointer per chunk (§9.7). A body
with no discrete entry has two tuples of one type, and its boundary call walks
the interior tuple.
"""
struct PhaseBody{I<:Tuple,B<:Tuple}
    interior::I
    boundary::B
end

@inline (body::PhaseBody)() = _walk_chunks(body.interior)
@inline (body::PhaseBody)(tick) = _walk_chunks(body.boundary, tick)
# Equal tuple types mean equal entry lists only because `chunked_body` is the
# one constructor and wraps every discrete entry in `Gated`: a body without a
# gated entry walks the same list in both variants, so the boundary reuses the
# interior's compiled walk.
@inline (body::PhaseBody{I,I})(tick) where {I<:Tuple} = _walk_chunks(body.interior)

@generated _walk_chunks(chunks::Tuple) = _unrolled(i -> :(chunks[$i]()), fieldcount(chunks))
@generated _walk_chunks(chunks::Tuple, tick) = _unrolled(i -> :(chunks[$i](tick)), fieldcount(chunks))

# Construction is type-opaque: entries are built into untyped buffers and
# splatted once per chunk; the compiled tuple's only consumer is the walk.
# `gates` runs parallel to `entries`: `nothing` for a continuous entry, the
# compiled `(D₀, Φ₀)` pair for a discrete one — which is also what selects the
# interior subset, discreteness being a build-time fact (§10.5, D-147).
function chunked_body(entries::Vector, gates::Vector, store, xbuf, ẋbuf, cursor::ExecutionCursor;
                      chunk_size::Int = 16)
    chunks(walk_entries) =
        tuple((Chunk(tuple(walk_entries[lo:min(lo + chunk_size - 1, length(walk_entries))]...),
                    store, xbuf, ẋbuf, cursor)
              for lo in 1:chunk_size:length(walk_entries))...)
    PhaseBody(chunks(Any[e for (e, gt) in zip(entries, gates) if gt === nothing]),
              chunks(Any[gt === nothing ? e : Gated(e, gt[1], gt[2])
                         for (e, gt) in zip(entries, gates)]))
end
