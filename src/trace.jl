# The input trace (§11.5, §12.7, D-029, D-038, D-176, D-274), and replay's
# entry pass at the tail of this file. The trace's `Simulation`-facing surface,
# with `trace(sim)`, `_compile_feed` and `replay!`, lives in sim.jl. The drain
# thunks that carry a writer's schema index compile in roster.jl's
# `_install_writers!`, the one place that grows the schema list.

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

# Design: §11.5, §11.8, §12.7, Appendix B, D-255, D-260, D-274, D-317, D-319.
"""
    Trace

The input recording of a run, holding the [checkpoint](@ref g-checkpoint) it
opened from and every [batch](@ref g-batch) the loop applied since.

[`trace`](@ref) returns a copy of the current run's [trace](@ref g-trace), and
[`replay!`](@ref) takes one to re-drive a simulation. The copy is detached, so
later [frames](@ref g-frame) never reach it. A trace holds these fields.

- `header`: the [`Checkpoint`](@ref) the run opened from, written once by the
  call that opened it and never again.
- `schemas`: each writer's [face](@ref g-face) names by position, as
  `writer => faces` pairs.
- `batches`: one [record](@ref g-trace-record) per drained batch, in
  [drain](@ref g-drain) order, by frame and then by writer.
- `frames`: the frame index of the last drain, which is the frame every record
  of that drain carries.

Every change to the [roster](@ref g-roster) appends one `schemas` pair per
current writer, and the list only grows. A writer is named as in a
[`WriterStatus`](@ref), and the [harness writer](@ref g-harness-writer) is
`"harness"`.

Each `batches` record holds its frame, its writer's index into `schemas` and its
entries by position, so it reads only through its own schema entry.

`frames` starts at the header's frame index, so a trace opened from a restored
checkpoint keys its records by the trajectory's own frames.
"""
mutable struct Trace
    header::Union{Nothing,Checkpoint}             # written once, by the door (D-274)
    const schemas::Vector{Pair{String,Vector{Symbol}}}   # writer tag => face-name-by-position
    const batches::Vector{TraceBatch}              # in drain order: by frame, then by writer index
    frames::Int
end

# Design: §12.7.
"""
One normalized record, the frame it applies at, its compiled scatter as a thunk
and the `TraceBatch` a replayed frame re-records.
"""
const ReplayRecord = @NamedTuple{frame::Int, thunk::Function, record::TraceBatch}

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

# Design: §11.5, D-176.
# Two scans of the mask, so `entries` is allocated once at its final length.
# `_normalize` drops a batch with no touched position, so no record is empty.
function _record!(trc::Trace, writer_index::Int, batch::Batch)
    mask = batch.mask
    touched = 0
    for i in 1:length(mask)
        mask[i] && (touched += 1)
    end
    entries = Vector{Pair{Int,Any}}(undef, touched)
    j = 0
    for i in 1:length(mask)
        mask[i] && (entries[j += 1] = i => batch.staged[i])
    end
    push!(trc.batches, TraceBatch(trc.frames, writer_index, entries))
    nothing
end

# --- replay's entry pass, validation then normalization (§12.7) ---

# `sim` is untyped for include order alone. Its scalar gate is `_compile_feed`
# in sim.jl.

# Design: §12.7.
# Superseded schema entries are checked too, since a batch may still reference
# them and the scatters are built from whatever a batch names.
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

# Captures its arguments concretely, so `_apply!` specializes once per writer
# off the loop (see `_drain_thunk`).
_apply_thunk(table, addrs::Tuple, batch::Batch) = () -> _apply!(table, addrs, batch)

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
              (frame = record.frame, thunk = _apply_thunk(table, writer.addrs, batch),
               record = record))
    end
    # stable, so a trace already in drain order keeps its recorded order (§11.5)
    sort!(replay_records; by = r -> (r.frame, r.record.writer), alg = MergeSort)
    replay_records
end
