# The input trace (§11.5, §12.7, D-029, D-038, D-176, D-274, D-543), the run's
# record of it as bytes in mapped pages, and replay's entry pass at the tail of
# this file. The trace's `Simulation`-facing surface, with `trace(sim)`,
# `_compile_feed` and `replay!`, lives in sim.jl. The drain thunks that carry a
# writer's schema index compile in roster.jl's `_compile_drains!`.

# Design: §11.5, D-176.
# `frame` is the frame at whose top the batch drained. The top hook and the
# drain each advance their count to that frame before the drain records.
"""One drained batch, its touched positions as `position => value` pairs."""
struct TraceBatch
    frame::Int
    writer::Int                       # index into the trace's schema list
    entries::Vector{Pair{Int,Any}}
end

# Design: §12.7.
# Field-wise, since the default `==` is egal and compares `entries` by identity.
Base.:(==)(a::TraceBatch, b::TraceBatch) =
    a.frame == b.frame && a.writer == b.writer && a.entries == b.entries
Base.hash(record::TraceBatch, seed::UInt) =
    hash(record.entries, hash(record.writer, hash(record.frame, seed)))

# Design: §11.5, §11.8, §12.6, §12.7, Appendix B, D-255, D-260, D-274, D-317,
# D-319, D-524, D-543.
"""
    Trace

The input recording of a run, holding the [checkpoint](@ref g-checkpoint) it
opened from and every [batch](@ref g-batch) the loop applied since.

[`trace`](@ref) builds one from the current run's [trace](@ref g-trace) at each
call, and [`replay!`](@ref) takes one to re-drive a simulation. The value is
detached from the run, so later [frames](@ref g-frame) never reach it. A trace
holds these fields.

- `header`: the [`Checkpoint`](@ref) the run opened from, written once by the
  call that opened it and never again.
- `schemas`: each writer's [face](@ref g-face) names by position, as
  `writer => faces` pairs.
- `batches`: one [record](@ref g-trace-record) per drained batch, in
  [drain](@ref g-drain) order, by frame and then by writer.
- `frames`: the frame index of the last drain, which is the frame every record
  of that drain carries.

The call that opens the run builds `schemas`, one pair per writer of the run,
and nothing changes the list after. A trace that `replay!` recorded lists the
writers of the recording first. A writer is named as in a
[`WriterStatus`](@ref), and the [harness writer](@ref g-harness-writer) is
`"harness"`.

Each `batches` record holds its frame, its writer's index into `schemas` and its
entries by position, so it reads only through its own schema entry. In a trace
that [`trace`](@ref) returns, each value has its
[root input](@ref g-root-input)'s declared type.

`frames` starts at the header's frame index, so a trace opened from a restored
checkpoint keys its records by the trajectory's own frames.

The run reserves the trace's storage as it fills. A page of it that the system
refuses ends the run `errored`, and `trace` still returns every batch recorded
before the refusal.
"""
struct Trace
    header::Checkpoint
    schemas::Vector{Pair{String,Vector{Symbol}}}   # writer tag => face-name-by-position
    batches::Vector{TraceBatch}                    # in drain order: by frame, then by writer index
    frames::Int
end

# Design: §9.8, §11.5, D-543.
"""The least bytes of one page of a run's trace."""
const TRACE_PAGE_BYTES = 2^20

# Design: §9.8, §11.5, D-274, D-524, D-543.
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
    const pages::Vector{Vector{UInt8}}
    const page_bytes::Int                         # at least the largest record of any writer
    used::Int                                     # the bytes written in the last page
    frames::Int
end

"""The bytes of a record of every position of a writer of `types`."""
_largest_record(types::Vector{Any}) = 16 + sum(T -> 4 + sizeof(T), types; init = 0)

# Design: §9.8, §11.5, D-543.
"""
A run's trace over `schemas` with its first page mapped, or throw the
`SystemError` or `OutOfMemoryError` of a mapping the system refuses.
"""
function RunTrace(layout::Layout, schemas::Vector{Pair{String,Vector{Symbol}}})
    largest = maximum(((_, faces),) -> _largest_record(_face_types(layout, faces)), schemas)
    page_bytes = max(TRACE_PAGE_BYTES, largest)
    RunTrace(nothing, schemas, [_reserved(Vector{UInt8}, (page_bytes,))], page_bytes, 0, 0)
end

# Design: §11.5, D-543.
"""A batch's record in bytes, and its count of touched positions."""
@generated function _record_size(batch::Batch{V}) where {V}
    statements = Expr[]
    for i in 1:fieldcount(V)    # a loop, not a closure over `V` (code_rules.md, "Source")
        push!(statements,
              :(batch.mask[$i] && (n += 1; bytes += $(4 + sizeof(fieldtype(V, i))))))
    end
    quote
        n, bytes = 0, 16
        $(statements...)
        (bytes, n)
    end
end

# Design: §11.5, D-543.
"""Write each touched position and its value from `address` on."""
@generated function _store_entries!(address::Ptr{UInt8}, batch::Batch{V}) where {V}
    statements = Expr[]
    for i in 1:fieldcount(V)    # a loop, as in `_record_size`
        T = fieldtype(V, i)
        push!(statements, :(if batch.mask[$i]
                                unsafe_store!(Ptr{Int32}(address), Int32($i))
                                unsafe_store!(Ptr{$T}(address + 4), batch.staged[$i])
                                address += $(4 + sizeof(T))
                            end))
    end
    quote
        $(statements...)
        nothing
    end
end

# Design: §9.8, §11.5, D-543.
# The fit test is the write's one bound: a raw store has no bounds check for
# `--check-bounds=yes` to restore. A refused page throws before any byte moves.
"""Append `batch`'s record at the trace's cursor, mapping a page when it does not fit."""
function _record!(trc::RunTrace, writer_index::Int, batch::Batch)
    bytes, n = _record_size(batch)
    if trc.used + bytes > trc.page_bytes
        push!(trc.pages, _reserved(Vector{UInt8}, (trc.page_bytes,)))
        trc.used = 0
    end
    page = trc.pages[end]
    GC.@preserve page begin
        address = pointer(page) + trc.used
        unsafe_store!(Ptr{Int64}(address), trc.frames)
        unsafe_store!(Ptr{Int32}(address + 8), Int32(writer_index))
        unsafe_store!(Ptr{Int32}(address + 12), Int32(n))
        _store_entries!(address + 16, batch)
    end
    trc.used += bytes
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
                frame = Int(unsafe_load(Ptr{Int64}(address)))
                entries = Vector{Pair{Int,Any}}(undef, unsafe_load(Ptr{Int32}(address + 12)))
                writer_types = types[writer_index]
                address += 16
                for j in eachindex(entries)
                    position = Int(unsafe_load(Ptr{Int32}(address)))
                    face_type = writer_types[position]
                    value_address[] = address + 4
                    # not `=>`, which would dispatch on the value's type
                    entries[j] = Pair{Int,Any}(position, _loaded(face_type, value_address))
                    address += 4 + sizeof(face_type)
                end
                push!(batches, TraceBatch(frame, writer_index, entries))
            end
        end
    end
    batches
end

# Design: §12.7, D-543.
"""
One normalized record, the frame it applies at, its writer's index and a thunk
that records and applies its batch into the trace it is given.
"""
const ReplayRecord = @NamedTuple{frame::Int, writer::Int, thunk::Function}

# Design: §12.7, D-101, D-218.
# `frames` is the recording's own length, the cap on every advance in
# `:replay`, held here so `step!` and `run!` cap without the `Trace`.
"""
The recording as `_compile_feed` hands it to the loop, its records in drain
order with `next` the first not yet applied.
"""
mutable struct ReplayFeed
    records::Vector{ReplayRecord}
    next::Int
    frames::Int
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

# Design: §12.7, D-543.
# Captures its arguments concretely, so the batch's write and scatter
# specialize once per writer off the loop (see `_drain_thunk`).
_replay_thunk(table, addrs::Tuple, batch::Batch, writer_index::Int) =
    trc -> _record_and_apply!(table, addrs, batch, trc, writer_index)

# Design: §12.7, D-544.
# A writer's thunks share one type, so its first record compiles them all. What
# is left uncompiled here compiles inside the first frame that calls it.
"""
Compile each recorded writer's replay thunk for the run whose trace is `trc`, and
the discard of each of `plane`'s writers.
"""
function _precompile_feed(feed::ReplayFeed, plane, trc)
    compiled = BitSet()
    for record in feed.records
        record.writer in compiled && continue
        push!(compiled, record.writer)
        precompile(record.thunk, (typeof(trc),))
    end
    for entry in plane.roster
        precompile(_discard_staged!, (typeof(_handle(entry).writer), DiagCell, Int))
    end
    precompile(_discard_staged!, (typeof(plane.harness), DiagCell, Int))
    nothing
end

"""
The target's `Writer` for one recorded schema, or `nothing` with each absent
face collected into `diags`.
"""
function _replay_writer(layout::Layout, diags::Vector{Diagnostic}, tag::String,
                        schema::Vector{Symbol}, frame::Int, faces::Vector{Symbol})
    absent = Symbol[f for f in schema if !haskey(layout.addr, ("", f))]
    isempty(absent) && return Writer(layout, schema)
    for face in absent
        push!(diags, ReplayUnknownFace(face = face, frame = frame, writer = tag,
                                       faces = faces))
    end
    nothing
end

# Design: §12.7, Appendix C, D-176.
"""
The `ReplayRecord`s of every trace batch, in drain order, collecting each
failure into `diags` and skipping the batch it came from.
"""
function _compile_records!(diags::Vector{Diagnostic}, sim, trc::Trace, faces::Vector{Symbol})
    layout, table, schemas = sim.model.exec.act.layout, sim.model.exec.table, trc.schemas
    writers = Dict{Int,Writer}()
    replay_records = ReplayRecord[]
    recorded_frames = (trc.header.frame + 1):trc.frames
    for record in trc.batches
        if !(record.frame in recorded_frames)
            # an ordinal outside the trace's frames would never apply
            push!(diags, CheckpointMismatch(
                what = :frame,
                name = 1 ≤ record.writer ≤ length(schemas) ?
                       Symbol(first(schemas[record.writer])) :
                       Symbol("writer #$(record.writer)"),
                expected = recorded_frames, found = record.frame))
            continue
        end
        if !(1 ≤ record.writer ≤ length(schemas))
            # no schema, so the writer's tag is spelled by index (§11.8)
            for (face_position, _) in record.entries
                push!(diags, ReplayUnknownFace(face = face_position, frame = record.frame,
                                               writer = "writer #$(record.writer)",
                                               faces = faces))
            end
            continue
        end
        (tag, schema) = schemas[record.writer]
        if !haskey(writers, record.writer)
            writer = _replay_writer(layout, diags, tag, schema, record.frame, faces)
            writer === nothing && continue
            writers[record.writer] = writer
        end
        writer = writers[record.writer]
        batch_values, mask, resolved =
            Any[writer.blank.staged...], fill(false, length(schema)), true
        for (face_position, value) in record.entries
            if !(1 ≤ face_position ≤ length(schema))
                push!(diags, ReplayUnknownFace(face = face_position, frame = record.frame,
                                               writer = tag, faces = faces))
                resolved = false
                continue
            end
            batch_values[face_position] = try
                convert(writer.types[face_position], value)
            catch
                push!(diags, CheckpointMismatch(what = :root_input,
                                                name = schema[face_position],
                                                expected = writer.types[face_position],
                                                found = value))
                resolved = false
                continue
            end
            mask[face_position] = true
        end
        resolved || continue
        batch = Batch(convert(typeof(writer.blank.staged), (batch_values...,)), (mask...,))
        push!(replay_records,
              (frame = record.frame, writer = record.writer,
               thunk = _replay_thunk(table, writer.addrs, batch, record.writer)))
    end
    # stable, so a trace already in drain order keeps its recorded order (§11.5)
    sort!(replay_records; by = r -> (r.frame, r.writer), alg = MergeSort)
    replay_records
end
