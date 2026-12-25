# --- the artifacts' renderings (§9.2, §11.8, §13.7, D-257, D-471) -------------
# Each artifact has a one-line compact `show` and a `MIME"text/plain"` form
# built as lines, with no trailing newline and no trailing whitespace. Tables
# align with `rpad` over `textwidth`, two spaces between columns, and each block
# or nested artifact sits two spaces further in. The grid block is in
# `diagnostics.jl`.

const _SUBSCRIPTS = collect("₀₁₂₃₄₅₆₇₈₉")

"""`A₀`, `A₁`, …, the anchor by its index, 0 the base grid."""
_anchor_name(anchor::Int) = "A" * join(_SUBSCRIPTS[c - '0' + 1] for c in string(anchor))

_count(number::Integer, noun::String, plural::String = noun * "s") =
    number == 0 ? "no $plural" : number == 1 ? "1 $noun" : "$number $plural"

_path_label(path::String) = isempty(path) ? "root" : path

# Not the default `show`, whose qualification of the type name depends on the
# printing module.
_entry_label(entry::Relative) = "Relative($(entry.D), $(entry.Φ))"
_entry_label(entry::Absolute) = "Absolute($(entry.Δt), $(entry.τ))"

_rates_label(rates::Vector{RateLink}) =
    isempty(rates) ? "—" :
    join(("$(link.key) = $(_entry_label(link.entry))" for link in rates), " → ")

_names_label(name_list) = isempty(name_list) ? "—" : join(name_list, ", ")

"""The aligned lines of a table, `header` first, each under `indent`."""
function _table(indent::String, header::Vector{String}, rows::Vector{Vector{String}})
    widths = [maximum(textwidth(line[j]) for line in (header, rows...)) for j in eachindex(header)]
    String[rstrip(indent * join((rpad(cell, width) for (cell, width) in zip(line, widths)), "  "))
     for line in (header, rows...)]
end

_indented(lines::Vector{<:AbstractString}) = String["  " * String(line)::String for line in lines]

_warning_lines(warning_list::Vector{Diagnostic}) =
    isempty(warning_list) ? ["warnings: none"] :
    vcat(["warnings:"],
         (_indented(split(logline(warning), '\n')) for warning in warning_list)...)

# --- Group ------------------------------------------------------------------------

# The children by name alone, since a tree of any size prints on one line and a
# malformed wire list still prints.
Base.show(io::IO, group::Group) = print(io, "Group(", _names_label(keys(group.children)), ")")

# --- Structure --------------------------------------------------------------------

_structure_counts(structure::Structure) =
    join((_count(length(structure.components), "component"),
          _count(length(structure.anchors), "anchor"),
          _count(length(structure.scopes), "rate scope")), ", ")

Base.show(io::IO, structure::Structure) = print(io, "Structure(", _structure_counts(structure), ")")

# Design: §13.7.
_route_label(face::Symbol, route::Vector{Tuple{String,Symbol}}) =
    join([String(face); [_named(path, name, "/") for (path, name) in route]], " → ")

# Design: D-555.
function _route_lines(heading::String, structure::Structure, faces::Vector{Symbol},
                      marks::Dict{Tuple{String,Symbol},String} = Dict{Tuple{String,Symbol},String}())
    routes = [(face, route) for face in faces for route in face_routes(structure, ("", face))]
    isempty(routes) && return String[]
    labels = [_route_label(face, route) for (face, route) in routes]
    width = maximum(textwidth, labels)
    vcat(["  " * heading],
         String[rstrip("    " * rpad(label, width) * "  " * get(marks, last(route), ""))
                for (label, (_, route)) in zip(labels, routes)])
end

# Design: §13.7, D-468.
_pin_marks(structure::Structure) =
    Dict{Tuple{String,Symbol},String}(
        (consumer.path, consumer.port) =>
            (consumer.tier === DISCRETE ? "pinned by tier" : "pinned by declaration")
        for consumers in pinning_consumers(structure) for consumer in consumers)

# Design: §9.2, D-466, D-468.
function _lines(structure::Structure)
    lines = ["Structure: " * _structure_counts(structure) * "; root inputs: " *
             (isempty(structure.root_inputs) ? "none" : join(structure.root_inputs, ", ")),
             "  components:"]
    append!(lines, _table("    ", ["path", "tier", "anchor", "Dₐ", "Φₐ", "rates"],
                          [[_path_label(entry.path), tier_word(entry.tier),
                            _anchor_name(entry.timing.anchor), string(entry.timing.D),
                            string(entry.timing.Φ), _rates_label(entry.rates)]
                           for entry in structure.components]))
    if !isempty(structure.scopes)
        push!(lines, "  rate scopes:")
        append!(lines, _table("    ", ["path", "key", "anchor", "Dₐ", "Φₐ"],
                              [[_path_label(scope.path), string(scope.key),
                                _anchor_name(scope.timing.anchor), string(scope.timing.D),
                                string(scope.timing.Φ)]
                               for scope in structure.scopes]))
    end
    push!(lines, "  anchors:")
    append!(lines, _table("    ", ["anchor", "Δt", "τ", "scope", "key"],
                          vcat([[_anchor_name(0), "Δt_base", string(zero(Rational{Int})), "—", "—"]],
                               [[_anchor_name(k), string(anchor.Δt), string(anchor.τ),
                                 _path_label(anchor.scope), string(anchor.key)]
                                for (k, anchor) in enumerate(structure.anchors)])))
    block = _grid_block(_grid_report(structure.anchors))
    isempty(block) || append!(lines, ["  grid:"; _indented(split(block, '\n')[2:end])])
    root_level = first(structure.levels)
    append!(lines, _route_lines("input routes:", structure, root_level.inputs,
                                _pin_marks(structure)))
    append!(lines, _route_lines("output routes:", structure, root_level.outputs))
    lines
end

# --- Outputs ----------------------------------------------------------------------

Base.show(io::IO, outputs::Outputs) =
    print(io, "Outputs(", _count(length(outputs.order), "component"), ")")

function _lines(outputs::Outputs)
    rows = [[_path_label(outputs.components[ci].path),
             _names_label(outputs.components[ci].stage1),
             _names_label(outputs.components[ci].stage2)]
            for ci in outputs.order]
    vcat(["Outputs: execution order over " * _count(length(outputs.order), "component")],
         _table("  ", ["component", "stage 1", "stage 2"], rows))
end

# --- Events -----------------------------------------------------------------------

_events_counts(events::Events) =
    _count(sum(row -> length(row.policies), events.components; init = 0), "event") *
    " over " * _count(length(events.components), "component")

Base.show(io::IO, events::Events) = print(io, "Events(", _events_counts(events), ")")

function _lines(events::Events)
    rows = [[_path_label(row.path),
             join(String["$(name::Symbol) => $(policy::Symbol)" for (name, policy) in pairs(row.policies)], ", "),
             isempty(row.bundle) ? "—" : "(" * join(String[String(name::Symbol) for name in row.bundle], ", ") * ")"]
            for row in events.components if !isempty(row.policies)]
    lines = ["Events: " * _events_counts(events)]
    isempty(rows) || append!(lines, _table("  ", ["component", "events", "bundle"], rows))
    lines
end

# --- Schedule ---------------------------------------------------------------------

# Design: §9.2.
# A `BigInt`, since coprime periods can take it past `Int`. It is printed, and
# indexed only under the chart's guard.
_hyperperiod(schedule::Schedule) = lcm(big.([row.D for row in schedule.rows]))

function Base.show(io::IO, schedule::Schedule)
    isempty(schedule.rows) && return print(io, "Schedule(no rows)")
    print(io, "Schedule(", _count(length(schedule.rows), "row"), ", hyperperiod ",
          _count(_hyperperiod(schedule), "base tick"), ")")
end

_schedule_counts(schedule::Schedule) =
    (isempty(schedule.rows) ? "no rows" : _count(length(schedule.rows), "row")) *
    (isempty(schedule.scopes) ? "" : ", " * _count(length(schedule.scopes), "rate scope")) *
    (isempty(schedule.rows) ? "" : ", hyperperiod " * _count(_hyperperiod(schedule), "base tick"))

function _chart_ruler(columns::Int)
    ruler = ""
    for k in 0:10:columns-1
        ruler = rpad(ruler, k) * string(k)
    end
    ruler
end

# Design: D-257.
function _lines(schedule::Schedule)
    rows = schedule.rows
    lines = ["Schedule: " * _schedule_counts(schedule)]
    isempty(rows) ||
        append!(lines, _table("  ", ["path", "anchor", "D₀", "Φ₀", "Δt", "rates"],
                              [[_path_label(row.path), _anchor_name(row.anchor), string(row.D),
                                string(row.Φ), repr(row.Δt), _rates_label(row.rates)]
                               for row in rows]))
    if !isempty(schedule.scopes)
        push!(lines, "  rate scopes:")
        append!(lines, _table("    ", ["path", "key", "anchor", "D₀", "Φ₀"],
                              [[_path_label(scope.path), string(scope.key), _anchor_name(scope.anchor),
                                string(scope.D), string(scope.Φ)]
                               for scope in schedule.scopes]))
    end
    isempty(rows) && return lines
    hyperperiod = _hyperperiod(schedule)
    hyperperiod > 100 &&
        return push!(lines, "  hyperperiod: $hyperperiod base ticks, chart omitted")
    hyperperiod = Int(hyperperiod)
    push!(lines, "  hyperperiod chart, " * _count(hyperperiod, "base tick") * ":")
    width = maximum(textwidth(_path_label(row.path)) for row in rows)
    push!(lines, " "^(4 + width + 2) * _chart_ruler(hyperperiod))
    for row in rows
        push!(lines, "    " * rpad(_path_label(row.path), width) * "  " *
                     join(((n - row.Φ) % row.D == 0 ? '●' : '·') for n in 0:hyperperiod-1))
    end
    lines
end

# --- Build ------------------------------------------------------------------------

# Design: §9.4.
_activations_label(build::Build) =
    lock(build.lock) do
        others = sort([string(T) for T in keys(build.activations) if T !== Float64])
        join(["Float64"; others], ", ")
    end

Base.show(io::IO, build::Build) =
    print(io, "Build(", _count(length(build.structure.components), "component"),
          ", activations: ", _activations_label(build), ")")

# Design: §5.3, §8.2, D-261.
"""
The feedthrough edges the execution order was computed over, each as
`path/name → path/name`.
"""
function _feedthrough(structure::Structure, outputs::Outputs)
    edges = String[]
    for ci in outputs.order
        isempty(outputs.components[ci].stage2) && continue
        consumer = structure.components[ci]
        for face in feedthrough_faces(consumer.declared)
            (producer, port_name) = terminal_producer(structure, (consumer.path, face))
            isempty(producer) && continue
            port_name in outputs.components[index_of(structure, producer)].stage2 || continue
            push!(edges, _named(producer, port_name, "/") * " → " *
                         _named(_path_label(consumer.path), face, "/"))
        end
    end
    edges
end

function _lines(build::Build)
    components = build.structure.components
    continuous = count(entry.tier === CONTINUOUS for entry in components)
    edges = _feedthrough(build.structure, build.outputs)
    vcat(["Build: " * _count(length(components), "component") *
          " ($continuous continuous, $(length(components) - continuous) discrete); activations: " *
          _activations_label(build) * "; " * _count(length(build.warnings), "warning")],
         _indented(_lines(build.structure)),
         _indented(_lines(build.outputs)),
         ["  feedthrough: " * (isempty(edges) ? "none" : join(edges, ", "))],
         _indented(_lines(build.events)),
         _indented(_warning_lines(build.warnings)))
end

# --- Deployment -------------------------------------------------------------------

# Design: D-442, D-449, D-454, D-460, D-484.
_deployment_parameters(deployment::Deployment) =
    "Δt_frame = $(repr(deployment.Δt_frame)), " *
    (deployment.Δt_base === nothing ? "" : "Δt_base = $(repr(deployment.Δt_base)), ") *
    "h_max = $(repr(deployment.h_max)), " *
    (deployment.h_min === nothing ? "" : "h_min = $(repr(deployment.h_min)), ") *
    sprint(show, deployment.algorithm)

Base.show(io::IO, deployment::Deployment) =
    print(io, "Deployment(", _deployment_parameters(deployment), ")")

# Design: §9.2, §10.5, D-449, D-460.
# The products fit `Int`, since `_lattice` fits `D₀·base` past a frame top and
# `Φ₀ < D₀`.
function _steps_line(deployment::Deployment)
    lattice = deployment.lattice
    steps = cld(lattice.frame * denominator(lattice.bound), numerator(lattice.bound))
    ratio = proposes(deployment.algorithm) ?
            Rational{Int128}(deployment.Δt_frame) / deployment.h_min : nothing
    steps_text = ratio === nothing ? string(steps) :
                 "$steps to $(max(steps, fld(numerator(ratio), denominator(ratio)))), as proposed"
    splitting = [_path_label(row.path) for row in deployment.schedule.rows
                 if (row.Φ * lattice.base) % lattice.frame != 0 ||
                    (row.D * lattice.base) % lattice.frame != 0]
    isempty(splitting) ? "steps per frame: $steps_text" :
        "steps per unsplit frame: $steps_text; due instants of " * join(splitting, ", ") *
        " split frames"
end

# Design: D-471.
# `Int128` holds the product of two `Int`s, and a `Rational` prints alike at
# every width.
_seconds_label(ticks::Int, Δt_base::Rational{Int}) = repr(ticks * Rational{Int128}(Δt_base))

# Design: §9.2, D-471.
function _chart_lines(deployment::Deployment)
    rows, lattice = deployment.schedule.rows, deployment.lattice
    span = lcm(_hyperperiod(deployment.schedule) * lattice.base, big(lattice.frame))
    extent = _count(span, "column") * " of $(repr(lattice.unit)) s over " *
             _count(span ÷ lattice.base, "base tick") * " and " *
             _count(span ÷ lattice.frame, "frame")
    span > 100 && return ["chart omitted: " * extent]
    columns = 0:Int(span)-1
    labels = [_path_label(row.path) for row in rows]
    width = maximum(textwidth, ["frame tops"; labels])
    chart_row(label, marks) = rstrip("  " * rpad(label, width) * "  " * join(marks))
    lines = ["chart, " * extent * ":", " "^(2 + width + 2) * _chart_ruler(length(columns)),
             chart_row("frame tops", (k % lattice.frame == 0 ? '│' : ' ' for k in columns))]
    for (row, label) in zip(rows, labels)
        push!(lines, chart_row(label, (k % lattice.base != 0 ? ' ' :
                                       (k ÷ lattice.base - row.Φ) % row.D == 0 ? '●' : '·'
                                       for k in columns)))
    end
    lines
end

# Design: §9.2, D-471, D-479.
# A bound deployment's base tick divides every pool entry, so `Q` is whole. The
# division runs in `Int128`, as the anchors' counts do.
"""The base tick against the coarsest admissible one, or `nothing` with no anchors."""
function _admissible_line(structure::Structure, Δt_base::Rational{Int})
    admissible = _grid_report(structure.anchors).admissible
    admissible === nothing && return nothing
    Q = something(_as_int(Rational{Int128}(admissible) / Δt_base))
    "Δt_base: $(repr(Δt_base)), the coarsest admissible" *
        (Q == 1 ? "" : " $(repr(admissible)) divided by $Q")
end

# Design: §9.2, D-261, D-471, D-478, D-484, D-496.
# The zips rely on the structure's discrete components and scopes standing in
# the schedule's order. A row binds a base tick, so past the heading `Δt_base`
# is a value.
function _schedule_lines(deployment::Deployment)
    schedule, structure = deployment.schedule, deployment.build.structure
    lines = ["schedule: " * _schedule_counts(schedule)]
    isempty(schedule.rows) && return lines
    Δt_base = deployment.Δt_base::Rational{Int}
    admissible_line = _admissible_line(structure, Δt_base)
    admissible_line === nothing || push!(lines, "  " * admissible_line)
    anchor_rows = [[_anchor_name(0), repr(Δt_base), string(zero(Rational{Int})), "1", "0"]]
    for (k, anchor) in enumerate(structure.anchors)
        D_anchor, Φ_anchor = _anchor_counts(anchor, Δt_base)   # whole on a bound deployment
        push!(anchor_rows, [_anchor_name(k), string(anchor.Δt), string(anchor.τ),
                            string(something(D_anchor)), string(something(Φ_anchor))])
    end
    push!(lines, "  anchors:")
    append!(lines, _table("    ", ["anchor", "Δt", "τ", "D₀", "Φ₀"], anchor_rows))
    timing_cells(timing::Timing, D_0::Int, Φ_0::Int) =
        [_anchor_name(timing.anchor), string(timing.D), string(timing.Φ), string(D_0), string(Φ_0),
         _seconds_label(D_0, Δt_base), _seconds_label(Φ_0, Δt_base)]
    discrete = [entry for entry in structure.components if entry.tier === DISCRETE]
    push!(lines, "  components:")
    append!(lines, _table("    ", ["path", "anchor", "Dₐ", "Φₐ", "D₀", "Φ₀", "Δt", "τ"],
                          Vector{String}[[_path_label(row.path); timing_cells(entry.timing, row.D, row.Φ)]
                                         for (row, entry) in zip(schedule.rows, discrete)]))
    if !isempty(schedule.scopes)
        push!(lines, "  rate scopes:")
        append!(lines, _table("    ", ["path", "key", "anchor", "Dₐ", "Φₐ", "D₀", "Φ₀", "Δt", "τ"],
                              Vector{String}[[_path_label(row.path); string(row.key);
                                              timing_cells(scope.timing, row.D, row.Φ)]
                                             for (row, scope) in zip(schedule.scopes, structure.scopes)]))
    end
    append!(lines, _indented(_chart_lines(deployment)))
end

# Design: D-466.
function _lines(deployment::Deployment)
    vcat(["Deployment: " * _deployment_parameters(deployment) *
          "; firing_budget = $(deployment.firing_budget), " *
          "localization_tol = $(repr(deployment.localization_tol)), " *
          "localization_budget = $(deployment.localization_budget), " *
          "attempt_budget = $(deployment.attempt_budget)",
          "  " * _steps_line(deployment),
          "  build: " * sprint(show, deployment.build)],
         _indented(_schedule_lines(deployment)),
         _indented(_warning_lines(deployment.warnings)))
end

# --- FrameworkStatus (§11.8) ------------------------------------------------------

# Design: §11.8.
# Presentation only. The channel's own bound is `DIAG_RING`, and the counts
# accumulate regardless.
"""
The cumulative occurrences a writer × kind prints in full before it prints a
count alone.
"""
const STATUS_MAXLOG = 25

_pace_label(p::Float64) = isinf(p) ? "unpaced" : "pace = $p"

_status_counts(status::FrameworkStatus) =
    join((_count(length(status.writers), "writer"),
          _count(sum(record -> sum(record.totals), status.writers; init = 0), "occurrence"),
          _pace_label(status.pacer.pace)), ", ")

Base.show(io::IO, status::FrameworkStatus) =
    print(io, "FrameworkStatus(", _status_counts(status), ")")

# The cap keeps no state across snapshots. The occurrences before this boundary
# are the total less its retained and suppressed ones, so a reader of every
# snapshot sees each of the first `STATUS_MAXLOG` once.
function _kind_lines(record::WriterStatus, name::Symbol, kind_type::Type)
    total = record.totals[name]
    total == 0 && return String[]
    retained = [occurrence for occurrence in record.recent if occurrence isa kind_type]
    suppressed_count = record.suppressed[name]
    earlier = total - length(retained) - suppressed_count
    lines = ["$(nameof(kind_type)): $(_count(total, "occurrence"))"]
    for (i, occurrence) in enumerate(retained)
        earlier + i ≤ STATUS_MAXLOG && append!(lines, _indented(split(logline(occurrence), '\n')))
    end
    suppressed_count > 0 && push!(lines, "  $suppressed_count suppressed this boundary")
    lines
end

# No staleness verdict, since every heartbeat read after the run is stale
# against the wall clock.
function _writer_lines(record::WriterStatus)
    facts = String[]
    record.task_state === nothing || push!(facts, string(record.task_state))
    record.heartbeat === nothing || push!(facts, "heartbeat $(record.heartbeat)")
    sum(record.totals) == 0 && push!(facts, "no occurrences")
    heading = isempty(facts) ? record.who * ":" : record.who * ": " * join(facts, ", ")
    vcat([heading],
         _indented(mapreduce(((name, kind_type),) -> _kind_lines(record, name, kind_type), vcat,
                             pairs(KINDS); init = String[])))
end

_pacer_line(pacer::PacerStatus) =
    "pacer: " * join((_pace_label(pacer.pace), "debt $(pacer.debt) s",
                      "peak $(pacer.peak_debt) s", _count(pacer.overruns, "overrun"),
                      _count(pacer.reanchors, "reanchor"), "$(pacer.forgiven) s forgiven",
                      _count(pacer.waits, "wait"), "$(pacer.waited) s waited"), ", ")

# Design: §10.7, §11.8.
_lines(status::FrameworkStatus) =
    vcat(["FrameworkStatus: " * _status_counts(status)],
         _indented(mapreduce(_writer_lines, vcat, status.writers; init = String[])),
         ["  " * _pacer_line(status.pacer)])

# --- Model, ModelState, Checkpoint, Trace, TerminationRecord ----------------------

_model_state(model::Model) =
    (@atomic model.consistent) ? "consistent at t = $(_seconds(model.exec.clock.t))" : "not consistent"

Base.show(io::IO, model::Model{T}) where {T} =
    print(io, "Model(", _count(length(model.deployment.build.structure.components), "component"),
          " at ", T, ", ", _model_state(model), ")")

_lines(model::Model{T}) where {T} =
    ["Model: " * _model_state(model),
     "  scalar: $T",
     "  build: " * sprint(show, model.deployment.build),
     "  deployment: " * sprint(show, model.deployment)]

Base.show(io::IO, model_state::ModelState) = print(io, "ModelState(t = $(_seconds(model_state.t)))")

Base.show(io::IO, cp::Checkpoint) =
    print(io, "Checkpoint(frame $(cp.frame) at t = $(cp.state.t))")

Base.show(io::IO, trc::Trace) =
    print(io, "Trace(", _count(trc.frames, "frame"), " from t = $(trc.header.state.t), ",
          _count(length(trc.batches), "batch", "batches"), ")")

# --- Simulation, Series, StatusSeries, TrimReport, Linearization (§11.2, §14.10, D-476)

_value_label(value) = sprint(show, value; context = :compact => true)

"""The column of `value_labels` under `header`, aligned on the decimal point."""
function _number_column(header::String, value_labels::Vector{String})
    splits = [match(r"^([^.]*)(.*)$", label).captures for label in value_labels]
    whole_width = maximum(textwidth(whole) for (whole, _) in splits; init = 0)
    fraction_width = maximum(textwidth(fraction) for (_, fraction) in splits; init = 0)
    [lpad(header, whole_width);
     [lpad(whole, whole_width) * rpad(fraction, fraction_width) for (whole, fraction) in splits]]
end

"""The aligned lines of a table given as `columns`, each a header over its cells."""
_column_table(indent::String, columns::Vector{Vector{String}}) =
    _table(indent, first.(columns),
           [[column[i] for column in columns] for i in 2:length(first(columns))])

function _simulation_state(sim::Simulation, state_label::Symbol)
    state_label === :built && return String(state_label)
    "$state_label, frame $(sim.run.frame) at t = $(sim.model.exec.clock.t)"
end

Base.show(io::IO, sim::Simulation) = print(io, "Simulation(", _simulation_state(sim, lifecycle(sim)), ")")

_source_detail(::TerminationSource) = ""
_source_detail(source::ModelRequestedStop) =
    ", by $(_named(source.path, source.port, "/")), reason \"$(source.reason)\""
_source_detail(source::ControlRequestedStop) = ", by $(source.issuer)"
_source_detail(source::LoopError) = ", $(nameof(typeof(source.exception)))"

function _termination_label(record::TerminationRecord)
    label = "$(nameof(typeof(record.source))) at t = $(record.t)" * _source_detail(record.source)::String
    isempty(record.residue) ? label : label * ", " * _count(length(record.residue), "residue record")
end

Base.show(io::IO, record::TerminationRecord) =
    print(io, "TerminationRecord(", _termination_label(record), ")")

# Design: §11.2, §12.6.
# A running loop owns the log, so the caller skips the line then. A run can start
# after that check, so the line reads the log's counters alone.
function _log_line(sim::Simulation)
    run_log = sim.run.log
    run_log.signals || run_log.status || return "log: off"
    retained = _retained_count(run_log)
    reserved, written = _reservation_bytes(run_log), retained * run_log.slot_bytes
    "log: " * _count(retained, "boundary", "boundaries") *
        ", $(Base.format_bytes(written)) written, $(Base.format_bytes(reserved)) reserved"
end

function _devices_line(sim::Simulation)
    isempty(sim.data_plane.roster) && return "devices: none"
    "devices: " * join(("device $(entry.id) ($(_typename(entry.dev)))" for entry in sim.data_plane.roster), ", ")
end

# Design: §11.8, D-497.
# A built simulation shows none, since a snapshot a failed door left behind is
# an earlier run's.
function _status_lines(sim::Simulation, state_label::Symbol)
    snapshot = latest(sim)
    state_label === :built || snapshot === nothing ? String[] :
        ["  status: " * sprint(show, snapshot.status)]
end

# The lifecycle is read once, so the lines agree. A running simulation's log is
# the loop's and goes unread (see `_log_line`).
function _lines(sim::Simulation)
    state_label = lifecycle(sim)
    record = termination(sim)
    vcat(["Simulation: " * _simulation_state(sim, state_label),
          "  input mode: $(mode(sim))",
          "  deployment: " * sprint(show, sim.model.deployment)],
         record === nothing ? String[] : ["  termination: " * _termination_label(record)],
         state_label === :running ? String[] : ["  " * _log_line(sim)],
         ["  " * _devices_line(sim)],
         _status_lines(sim, state_label),
         _indented(_warning_lines(warnings(sim))))
end

# The boundaries are numbered as they settle, so the ends of `boundary` tell how
# many the log thinned out.
"""The count of retained boundaries, of how many where some are not, and their span of `t`."""
function _series_counts(log_series::Union{Series,StatusSeries})
    t, boundary = log_series.t, log_series.boundary
    isempty(t) && return "no boundaries"
    settled = last(boundary) - first(boundary) + 1
    count_label = length(t) == settled ? _count(settled, "boundary", "boundaries") :
                                         "$(length(t)) of $settled boundaries"
    count_label * ", t = $(first(t)) to $(last(t))"
end

Base.show(io::IO, log_series::Series) =
    print(io, "Series(", _series_counts(log_series), "; ", _names_label(keys(log_series.columns)), ")")

_lines(log_series::Series) =
    vcat(["Series: " * _series_counts(log_series)],
         isempty(log_series.columns) ? String[] :
         _table("  ", ["column", "eltype"],
                Vector{String}[String[String(label), string(eltype(column))::String]
                               for (label, column) in pairs(log_series.columns)]))

Base.show(io::IO, statuses::StatusSeries) =
    print(io, "StatusSeries(", _series_counts(statuses), ")")

_lines(statuses::StatusSeries) = ["StatusSeries: " * _series_counts(statuses)]

_verdict_label(report::TrimReport) =
    (report.converged ? "converged" : "not converged") * ", " *
    (report.committed_residuals === nothing ? "nothing committed" : "committed")

Base.show(io::IO, report::TrimReport) =
    print(io, "TrimReport(", _verdict_label(report), ", ", _count(report.n_iterations, "iteration"), ")")

# Not `[header; [String(name) for …]]`, whose vector has no inferred type and whose
# `vcat` a package's methods can reach (see `_as_type`).
_name_column(header::String, name_list) = pushfirst!(String[String(name) for name in name_list], header)

_number_column(header::String, labeled_values::NamedTuple) =
    _number_column(header, String[_value_label(value) for value in labeled_values])

function _lines(report::TrimReport)
    bounds = Dict(report.saturated)
    bound_marks = [""; [haskey(bounds, name) ? "at the $(bounds[name]) bound" : ""
                        for name in keys(report.solution)]]
    committed = report.committed_residuals
    residual_columns = [_name_column("residual", keys(report.residuals)),
                        _number_column("value", report.residuals),
                        _number_column("tolerance", report.tolerances[keys(report.residuals)])]
    # In the common case the commit moves nothing, and the two columns are one.
    # (see `_as_type`)
    committed === nothing || invokelatest(==, committed, report.residuals)::Bool ||
        push!(residual_columns, _number_column("committed", committed[keys(report.residuals)]))
    checks = report.committed_checks
    vcat(["TrimReport: " * _verdict_label(report),
          "  solver: status $(report.status), " * _count(report.n_iterations, "iteration") * ", " *
          _count(report.n_evaluations, "evaluation")],
         isempty(report.solution) ? String[] :
         _column_table("  ", [_name_column("decision", keys(report.solution)),
                              _number_column("value", report.solution), bound_marks]),
         isempty(report.residuals) ? String[] : _column_table("  ", residual_columns),
         checks === nothing || isempty(checks) ? String[] :
         _column_table("  ", [_name_column("check", keys(checks)), _number_column("committed", checks)]),
         isempty(report.fired_events) ? String[] :
         ["  fired events: " * join((_named(path, name, "/") for (path, name) in report.fired_events), ", ")])
end

_linearization_counts(linearization::Linearization) =
    join((_count(length(linearization.x_labels), "state"),
          _count(length(linearization.u_labels), "input"),
          _count(length(linearization.y_labels), "output")), ", ")

Base.show(io::IO, linearization::Linearization) =
    print(io, "Linearization(", _linearization_counts(linearization), ")")

# Design: §14.10.
# Read by integer index, so a plain and a labeled value print alike.
function _matrix_lines(heading::String, matrix::AbstractMatrix{Float64},
                       row_labels::Tuple{Vararg{Symbol}}, column_labels::Tuple{Vararg{Symbol}})
    isempty(matrix) && return String[]
    vcat([heading * ":"],
         _column_table("  ", [[_name_column("", row_labels)];
                              [_number_column(String(column_labels[j]),
                                              [_value_label(matrix[i, j]) for i in eachindex(row_labels)])
                               for j in eachindex(column_labels)]]))
end

"""One list's operating point under `labels`, `columns` holding `header => values` pairs."""
function _point_lines(heading::String, labels::Tuple{Vararg{Symbol}}, columns::Vector)
    isempty(labels) && return String[]
    vcat([heading * ":"],
         _column_table("  ", [[_name_column("", labels)];
                              [_number_column(header, [_value_label(point[i]) for i in eachindex(labels)])
                               for (header, point) in columns]]))
end

function _lines(linearization::Linearization)
    (; ẋ₀, x₀, u₀, y₀, A, B, C, D, x_labels, u_labels, y_labels) = linearization
    vcat(["Linearization: " * _linearization_counts(linearization)],
         _indented(_point_lines("states", x_labels, ["x₀" => x₀, "ẋ₀" => ẋ₀])),
         _indented(_point_lines("inputs", u_labels, ["u₀" => u₀])),
         _indented(_point_lines("outputs", y_labels, ["y₀" => y₀])),
         _indented(_matrix_lines("A", A, x_labels, x_labels)),
         _indented(_matrix_lines("B", B, x_labels, u_labels)),
         _indented(_matrix_lines("C", C, y_labels, x_labels)),
         _indented(_matrix_lines("D", D, y_labels, u_labels)))
end

# --- the REPL forms ---------------------------------------------------------------

for Artifact in (Structure, Outputs, Events, Schedule, Build, Deployment, FrameworkStatus,
                 Model, Simulation, Series, StatusSeries, TrimReport, Linearization)
    @eval Base.show(io::IO, ::MIME"text/plain", artifact::$Artifact) =
        join(io, _lines(artifact), "\n")
end
