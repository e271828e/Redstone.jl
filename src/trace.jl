# The input trace (§11.5, §12.7, D-029, D-038, D-176, D-274, D-543), the run's
# record of it as bytes in mapped pages, and replay's entry pass at the tail of
# this file. The trace's `Simulation`-facing surface, with `trace(sim)`,
# `_compile_feed` and `replay!`, lives in sim.jl.

# Design: §11.5, D-176, D-584.
"""One batch drained at the time `t`, its touched positions as `position => value` pairs."""
struct TraceBatch
    t::Float64                        # the clock of the drain, the start of a step
    writer::Int                       # index into the trace's schema list
    entries::Vector{Pair{Int,Any}}
end

# Design: §12.7.
# Field-wise, since the default `==` is egal and compares `entries` by identity.
Base.:(==)(a::TraceBatch, b::TraceBatch) =
    a.t == b.t && a.writer == b.writer && a.entries == b.entries
Base.hash(record::TraceBatch, seed::UInt) =
    hash(record.entries, hash(record.writer, hash(record.t, seed)))

# Design: §11.5, §11.8, §12.6, §12.7, Appendix B, D-255, D-260, D-274, D-317,
# D-319, D-524, D-543, D-584.
"""
    Trace

The input recording of a run, holding the [checkpoint](@ref g-checkpoint) it
opened from and every [batch](@ref g-batch) the loop applied since.

[`trace`](@ref) builds one from the current run's [trace](@ref g-trace) at each
call, and [`replay!`](@ref) takes one to re-drive a simulation. The value is
detached from the run, so later [steps](@ref g-step) never reach it. A trace
holds these fields.

- `header`: the [`Checkpoint`](@ref) the run opened from, written once by the
  call that opened it and never again.
- `schemas`: each writer's [face](@ref g-face) names by position, as
  `writer => faces` pairs.
- `batches`: one [record](@ref g-trace-record) per drained batch, in
  [drain](@ref g-drain) order, by time and then by writer.
- `end_times`: the end times the run's steps ran under, as `t => t_end` pairs, `t`
  the time from which each held.
- `last_drain`: the time of the last drain, the start of the last step, or
  `nothing` where no step ran.
- `last_boundary`: the time of the last published [boundary](@ref g-boundary).

The call that opens the run builds `schemas`, one pair per writer of the run,
and nothing changes the list after. A trace that `replay!` recorded lists the
writers of the recording first. A writer is named as in a
[`WriterStatus`](@ref), and the [harness writer](@ref g-harness-writer) is
`"harness"`.

Each `batches` record holds the time of its drain, its writer's index into
`schemas` and its entries by position, so it reads only through its own schema
entry. In a trace that [`trace`](@ref) returns, each value has its
[root input](@ref g-root-input)'s declared type.

`end_times` leaves out an end time that repeats the last, a first `Inf`, and that
of an advance that took no step. A replaying advance records the earlier of its
own end time and the recording's in force there.

The run reserves the trace's storage as it fills. A page of it that the system
refuses ends the run `errored`, and `trace` still returns every batch recorded
before the refusal.
"""
struct Trace
    header::Checkpoint
    schemas::Vector{Pair{String,Vector{Symbol}}}   # writer tag => face-name-by-position
    batches::Vector{TraceBatch}                    # in drain order: by time, then by writer index
    end_times::Vector{Pair{Float64,Float64}}       # the clock from which each `t_end` held
    last_drain::Union{Nothing,Float64}
    last_boundary::Float64
end

# Design: §9.8, §11.5, D-543.
"""The least bytes of one page of a run's trace."""
const TRACE_PAGE_BYTES = 2^20

# Design: §9.8, §11.5, D-274, D-524, D-543, D-584.
# Only `_record!` and `_decoded_batches` read the pages' bytes, and
# `_largest_record` sizes a record beside them, so the layout changes in those
# three alone.
"""
A run's trace as it records: the header, the schemas, and the records as bytes
in pages mapped outside the collector's count.
"""
mutable struct RunTrace
    header::Union{Nothing,Checkpoint}             # written once, by the door (D-274)
    const schemas::Vector{Pair{String,Vector{Symbol}}}
    const inherited::Int                          # the schemas of a replayed recording, ahead of the run's own
    const pages::Vector{Vector{UInt8}}
    const page_bytes::Int                         # at least the largest record of any writer
    used::Int                                     # the bytes written in the last page
    const end_times::Vector{Pair{Float64,Float64}}
end

"""The bytes of a record of every position of a writer of `types`."""
_largest_record(types::Vector{Any}) = 16 + sum(T -> 4 + sizeof(T)::Int, types; init = 0)

# Design: §9.8, §11.5, D-543.
"""
A run's trace over `schemas`, the first `inherited` of them a recording's, with its first
page mapped, or throw the `SystemError` or `OutOfMemoryError` of a mapping the system refuses.
"""
function RunTrace(layout::Layout, schemas::Vector{Pair{String,Vector{Symbol}}}, inherited::Int)
    largest = maximum(((_, faces),) -> _largest_record(_face_types(layout, faces)), schemas)
    page_bytes = max(TRACE_PAGE_BYTES, largest)
    RunTrace(nothing, schemas, inherited, [_reserved(Vector{UInt8}, (page_bytes,))], page_bytes, 0,
             Pair{Float64,Float64}[])
end

# Design: §9.8, §11.5, D-543.
# The fit test is the write's one bound: a raw store has no bounds check for
# `--check-bounds=yes` to restore. A refused page throws before any byte moves.
"""Append the record of `writer`'s batch, taken at the drain `t`, at the trace's cursor, mapping a page when it does not fit."""
function _record!(trc::RunTrace, writer_index::Int, writer::Writer, t::Float64)
    (; staged, touched) = writer.taken
    n, bytes = 0, 16
    for i in eachindex(touched)
        touched[i] && (n += 1; bytes += 4 + writer.sizes[i])
    end
    if trc.used + bytes > trc.page_bytes
        push!(trc.pages, _reserved(Vector{UInt8}, (trc.page_bytes,)))
        trc.used = 0
    end
    page = trc.pages[end]
    GC.@preserve page staged begin
        address = pointer(page) + trc.used
        unsafe_store!(Ptr{Float64}(address), t)
        unsafe_store!(Ptr{Int32}(address + 8), Int32(writer_index))
        unsafe_store!(Ptr{Int32}(address + 12), Int32(n))
        address += 16
        for i in eachindex(touched)
            touched[i] || continue
            unsafe_store!(Ptr{Int32}(address), Int32(i))
            unsafe_copyto!(address + 4, Ptr{UInt8}(pointer_from_objref(staged[i])), writer.sizes[i])
            address += 4 + writer.sizes[i]
        end
    end
    trc.used += bytes
    nothing
end

# Design: §11.5, §12.7, §13.5, D-584.
"""Record that `t_end` holds from the clock `t` on, where it differs from the last one."""
function _record_end_time!(trc::RunTrace, t::Float64, t_end::Float64)
    held = isempty(trc.end_times) ? Inf : last(trc.end_times[end])
    t_end == held || push!(trc.end_times, t => t_end)
    nothing
end

# Design: §11.4, §11.5, §12.7, D-260, D-543.
# The live drain and a replay both end here, so only the coalesced batch is recorded. The
# record precedes the writes, so a page refused inside `_record!` throws before the
# table is touched.
"""Record `writer`'s batch, taken at the drain `t`, under `writer_index` where the run traces, then write it to the table."""
function _record_and_apply!(writer::Writer, trc::Union{Nothing,RunTrace}, writer_index::Int, t::Float64)
    trc === nothing || _record!(trc, writer_index, writer, t)
    (; staged, touched) = writer.taken
    for i in eachindex(touched)
        touched[i] && _write_input!(writer.ports[i], staged[i])
    end
    nothing
end

# A dynamic call boxes an `Int` or a `Ptr` argument, so the value's address
# rides in a `Ref` the decode reuses.
_loaded(::Type{T}, address::Base.RefValue{Ptr{UInt8}}) where {T} = unsafe_load(Ptr{T}(address[]))

# Design: §11.5, D-176, D-543.
"""Every record of `trc`, in the order written, each value of its face's declared type."""
function _decoded_batches(trc::RunTrace, layout::Layout)
    types = [_face_types(layout, faces) for (_, faces) in trc.schemas]
    batches = TraceBatch[]
    value_address = Ref(Ptr{UInt8}(0))
    for page in trc.pages
        GC.@preserve page begin
            address, page_end = pointer(page), pointer(page) + length(page)
            # a mapped page is zeroed, so a zero writer index marks its unwritten end
            while address + 16 ≤ page_end
                writer_index = Int(unsafe_load(Ptr{Int32}(address + 8)))
                writer_index == 0 && break
                t = unsafe_load(Ptr{Float64}(address))
                entries = Vector{Pair{Int,Any}}(undef, unsafe_load(Ptr{Int32}(address + 12)))
                writer_types = types[writer_index]
                address += 16
                for j in eachindex(entries)
                    position = Int(unsafe_load(Ptr{Int32}(address)))
                    face_type = writer_types[position]
                    value_address[] = address + 4
                    # not `=>`, which would dispatch on the value's type (and see `_as_type`)
                    entries[j] = Pair{Int,Any}(position, invokelatest(_loaded, face_type, value_address))
                    address += 4 + sizeof(face_type)::Int
                end
                push!(batches, TraceBatch(t, writer_index, entries))
            end
        end
    end
    batches
end

# Design: §12.7, D-101, D-218, D-584.
# The loop halts a replaying advance by it, without the `Trace`.
"""
The recording as `_compile_feed` hands it to the loop, a writer per schema and the records in
drain order, each value in a `Ref` as `Batch` holds it, with `next` the first not yet applied.
"""
mutable struct ReplayFeed
    const writers::Vector{Writer}
    const records::Vector{TraceBatch}
    next::Int
    const end_times::Vector{Pair{Float64,Float64}}
    next_end::Int                       # the first end time whose clock is not yet reached
    t_end::Float64                      # the recorded end time in force
    const last_drain::Float64           # `-Inf` where the recording ran no step
    const last_boundary::Float64
    drained::Bool                       # whether the state has seen a drain at `last_drain` or past it
end

# Design: §12.7, D-218, D-584.
"""
Put in force the recorded end times reached at the clock `t` of a run from `t₀`, and
return whether the replay halts there.
"""
function _halts!(feed::ReplayFeed, t::Float64, t₀::Float64)
    while feed.next_end ≤ length(feed.end_times) && first(feed.end_times[feed.next_end]) ≤ t
        feed.t_end = last(feed.end_times[feed.next_end])
        feed.next_end += 1
    end
    # A step that fails in the recording starts at its last boundary, and still runs here.
    feed.drained && _reached(t, feed.last_boundary, t₀) || _reached(t, feed.t_end, t₀)
end

# Design: §12.7, D-543.
"""Load `record` into its writer's taken batch, then record and apply it as a live drain at `t` does."""
function _apply_record!(feed::ReplayFeed, record::TraceBatch, trc::Union{Nothing,RunTrace}, t::Float64)
    writer = feed.writers[record.writer]
    (; staged, touched) = writer.taken
    fill!(touched, false)
    for (position, value) in record.entries
        staged[position] = value
        touched[position] = true
    end
    _record_and_apply!(writer, trc, record.writer, t)
end

# Design: §12.7, D-447, D-584.
# A modified model under an adaptive method can start no step at a record's
# time, so a record applies at the first start at or past it.
"""Apply the records that the clock `t` of a step's start has reached, and return whether there was one."""
function _apply_records!(feed::ReplayFeed, trc::Union{Nothing,RunTrace}, t::Float64)
    first_record = feed.next
    while feed.next ≤ length(feed.records) && feed.records[feed.next].t ≤ t
        _apply_record!(feed, feed.records[feed.next], trc, t)
        feed.next += 1
    end
    feed.drained = t ≥ feed.last_drain
    feed.next > first_record
end

# --- replay's entry pass, validation then normalization (§12.7) ---

# `sim` is untyped for include order alone. Its scalar gate is `_compile_feed`
# in sim.jl.

# Design: §12.7.
# The schemas a replay inherited are checked too, since the batches it
# re-recorded reference them.
function _check_schemas!(diags::Vector{Diagnostic}, faces::Vector{Symbol},
                         schemas::Vector{Pair{String,Vector{Symbol}}})
    for (tag, schema) in schemas
        unknown = Symbol[face for face in schema if !(face in faces)]
        isempty(unknown) ||
            push!(diags, ReplaySchemaMismatch(writer = tag, schema = schema,
                                              unknown = unknown, faces = faces))
    end
    nothing
end

# Design: §12.7, Appendix C, D-176, D-584.
"""
Every trace batch as `ReplayFeed` holds its records, over the schemas' `writers`, collecting
each failure into `diags`.
"""
function _compile_records!(diags::Vector{Diagnostic}, writers::Vector{Writer}, trc::Trace)
    schemas = trc.schemas
    records = TraceBatch[]
    opened, last_drain = trc.header.state.t, trc.last_drain
    for record in trc.batches
        # a writer index past the schemas has no name, so it is spelled as given (§11.8)
        known = 1 ≤ record.writer ≤ length(schemas)
        tag = known ? first(schemas[record.writer]) : "writer #$(record.writer)"
        if last_drain === nothing || !(opened ≤ record.t ≤ last_drain)
            # a time outside the trace's drains would apply at none of them, or never
            push!(diags, CheckpointMismatch(what = :record, name = Symbol(tag),
                                            expected = (opened, last_drain), found = record.t))
            continue
        end
        types = known ? writers[record.writer].types : Any[]
        entries = Pair{Int,Any}[]
        for (position, value) in record.entries
            if !(1 ≤ position ≤ length(types))
                push!(diags, ReplayUnknownFace(position = position, t = record.t,
                                               writer = tag))
                continue
            end
            try
                push!(entries, Pair{Int,Any}(position, Base.RefValue{types[position]}(value)))   # converts
            catch
                push!(diags, CheckpointMismatch(what = :root_input,
                                                name = last(schemas[record.writer])[position],
                                                expected = types[position], found = value))
            end
        end
        push!(records, TraceBatch(record.t, record.writer, entries))
    end
    # stable, so a trace already in drain order keeps its recorded order (§11.5)
    sort!(records; by = record -> (record.t, record.writer), alg = MergeSort)
end
