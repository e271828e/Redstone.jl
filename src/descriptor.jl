# --- the descriptor (§13.9, D-432, D-434, D-467) --------------------------------
# `src/descriptor.json` fixes the shape, and `test_descriptor.jl` validates the
# round trip. A field that does not apply is omitted, never `nothing`, and a
# collection keyed by data is a vector of objects carrying `name`.

# Design: §13.9.
"""The format's own version, independent of the package's."""
const DESCRIPTOR_FORMAT = (major = 6, minor = 1)

"""The declarations whose method locations a type's row carries, in this order."""
const LOCATED_DECLARATIONS = (u_types, y_types, x_init, s_init, m_init, sample_times,
                              state_events, local_wires, input_wires, output_wires,
                              stop_reason, transparent_container)

# Design: §13.9, D-432, D-434, D-467, D-468, D-585.
"""
    descriptor(build::Build) -> NamedTuple
    descriptor(deployment::Deployment) -> NamedTuple
    descriptor(err::DiagnosticError) -> NamedTuple

Return a build, a deployment or a `DiagnosticError` as plain data, its
[descriptor](@ref g-descriptor).

Use it to hand the result to a tool outside Julia. The value is a tree of `NamedTuple`s and
vectors, ready for any JSON encoder, and encoding it is the caller's job. It conforms to the
schema the package ships as `src/descriptor.json`.

The descriptor holds the fields `format_version`, `redstone_version` and `kind`,
and the body under the key the kind names.

- `build`: the [`Structure`](@ref), the [`Outputs`](@ref), the [`Events`](@ref) and the
  warnings of the [`Build`](@ref).
- `deployment`: the build's whole body, beside the [`Deployment`](@ref)'s parameters, its
  [`Schedule`](@ref) and its warnings.
- `failure`: the diagnostics and warnings that the `DiagnosticError` carries, each as its
  [kind](@ref g-kind), severity, path and rendered message. It also holds the complete
  `Structure` when the build failed past the [structure step](@ref g-structure), so a tool
  can draw the tree with the error marked on it.

To describe a failed build, catch its error, as in
`try descriptor(build(root)) catch err; descriptor(err) end`.
"""
descriptor(build::Build) = _envelope("build", _build_body(build))
descriptor(deployment::Deployment) = _envelope("deployment", _deployment_body(deployment))
descriptor(err::DiagnosticError) = _envelope("failure", _failure_body(err))

_envelope(kind::String, body) =
    (; format_version = DESCRIPTOR_FORMAT,
       redstone_version = string(pkgversion(@__MODULE__)),
       kind,
       NamedTuple{(Symbol(kind),)}((body,))...)

_build_body(build::Build) =
    (structure = _structure_section(build.structure), outputs = _outputs_section(build.outputs),
     events = _events_section(build.events), warnings = [_diagnostic(d) for d in build.warnings])

# --- the deployment body (D-467) ------------------------------------------------

# Design: D-484, D-585, D-590.
# Flat, in the order of the `Deployment`'s fields.
function _deployment_body(deployment::Deployment)
    body = (build = _build_body(deployment.build), h_max = _rational(deployment.h_max))
    deployment.Δt_base === nothing || (body = merge(body, (dt_base = _rational(deployment.Δt_base),)))
    deployment.h_min === nothing || (body = merge(body, (h_min = _rational(deployment.h_min),)))
    deployment.h_max_start === nothing ||
        (body = merge(body, (h_max_start = _rational(deployment.h_max_start),)))
    tolerance = deployment.localization_abstol === nothing ?
                (localization_reltol = deployment.localization_reltol,) :
                (localization_abstol = deployment.localization_abstol,)
    merge(body,
          (algorithm = (text = sprint(show, deployment.algorithm),
                        proposes = proposes(deployment.algorithm)::Bool),
           firing_budget = deployment.firing_budget, tolerance...,
           localization_budget = deployment.localization_budget,
           attempt_budget = deployment.attempt_budget,
           schedule = _schedule_section(deployment),
           warnings = [_diagnostic(d) for d in deployment.warnings]))
end

# Design: D-261, D-484.
# The anchors' counts are `bind_schedule`'s, recomputed since the `Schedule`
# holds none. A bound schedule fits every count, and a deployment with no base
# tick has no anchor.
function _schedule_section(deployment::Deployment)
    schedule = deployment.schedule
    anchor_counts = [_anchor_counts(anchor, deployment.Δt_base)
                     for anchor in deployment.build.structure.anchors]
    (anchors = [(D = something(D), phi = something(Φ)) for (D, Φ) in anchor_counts],
     rows = [(path = row.path, D = row.D, phi = row.Φ) for row in schedule.rows],
     scopes = [(path = scope.path, key = String(scope.key), D = scope.D, phi = scope.Φ)
               for scope in schedule.scopes])
end

# --- the failure body (D-434) ---------------------------------------------------

function _failure_body(err::DiagnosticError)
    body = (policy = err.carried isa Diagnostic ? "fail-fast" : "collected",)
    err.structure === nothing ||
        (body = merge(body, (structure = _structure_section(err.structure),)))
    carried = err.carried isa Diagnostic ? [err.carried] : err.carried
    merge(body, (diagnostics = [_diagnostic(d) for d in carried],
                 warnings = [_diagnostic(d) for d in err.warnings]))
end

# Design: §13.9, D-434.
# The marks a drawing needs, never the payload.
function _diagnostic(d::Diagnostic)
    row = (kind = string(nameof(typeof(d))), severity = string(severity(d)),
           path = path(d), message = message(d))
    fn = _function(d)
    fn === nothing || (row = merge(row, (var"function" = fn,)))
    ports, wires = _marks(d)
    isempty(ports) && isempty(wires) || (row = merge(row, (marks = (ports = ports, wires = wires),)))
    d isa AlgebraicCycle ? merge(row, (cycle = _cycle(d),)) : row
end

"""The user method at fault for a probe-chain kind, or `nothing`."""
_function(::Diagnostic) = nothing
_function(d::UserCodeFraming) = d.fn
_function(d::ConformanceFailure) = d.what
_function(d::DeadStage) = d.stage
_function(d::UndeclaredReturnField) = d.stage
_function(d::BundleFieldError) = d.family

# `TwoProducers` spells its producers as text and marks its destination alone.
"""`(ports, wires)`, the endpoints and wires `d` names beyond its path."""
_marks(::Diagnostic) = (NamedTuple[], NamedTuple[])
_marks(d::UnconnectedInput) = ([_endpoint((d.path, d.face))], NamedTuple[])
_marks(d::TwoProducers) = ([_endpoint((d.path, d.port))], NamedTuple[])
_marks(d::WireTypeMismatch) = _consumer_wire(d)
_marks(d::WalkingFaceAtFrozenEntry) = _consumer_wire(d)
_consumer_wire(d) =
    ([_endpoint((d.path, d.face))],
     [(from = _endpoint((d.producer_path, d.producer_port)), to = _endpoint((d.path, d.face)))])

# Design: §13.8.
_cycle(d::AlgebraicCycle) =
    (members = d.members,
     wires = [(from = _endpoint(p), to = _endpoint(c)) for (p, c) in d.wires])

# --- the structure section ------------------------------------------------------

function _structure_section(structure::Structure)
    nodes, node_instances = _nodes(structure)
    (nodes = nodes,
     root_inputs = _root_inputs(structure),
     anchors = [(dt = _rational(anchor.Δt), tau = _rational(anchor.τ),
                 scope = anchor.scope, key = String(anchor.key))
                for anchor in structure.anchors],
     scopes = [(path = scope.path, key = String(scope.key), timing = _timing(scope.timing))
               for scope in structure.scopes],
     grid = _grid_section(structure.anchors),
     types = _type_rows(node_instances))
end

_rational(x::Rational{Int}) = (num = numerator(x), den = denominator(x))

# Design: D-478.
_timing(timing::Timing) = (anchor = timing.anchor, D = timing.D, phi = timing.Φ)

# Design: D-168, D-468.
# The fixed type carries no marker, so the face's own flag would read false.
_root_inputs(structure::Structure) =
    [merge(_primitive_face(face, root_type),
           (pinned = !isempty(consumers),
            pinned_by = [_endpoint((consumer.path, consumer.port)) for consumer in consumers]))
     for (face, root_type, consumers) in
         zip(structure.root_inputs, structure.root_types, pinning_consumers(structure))]

# Design: D-466, D-467.
# Positions count from 1, the pool's anchors and the primes' suppliers alike.
function _grid_section(anchors::Vector{Anchor})
    report = _grid_report(anchors)
    pool = NamedTuple[]
    for entry in report.pool
        anchor = findfirst(a -> a.scope == entry.scope && a.key === entry.key, anchors)
        row = (anchor = anchor, kind = String(entry.kind), factor = entry.factor)
        isempty(entry.alternatives) ||
            (row = merge(row, (alternatives = _rational.(entry.alternatives),)))
        push!(pool, row)
    end
    primes = NamedTuple[]
    for attribution in report.primes
        row = (prime = attribution.prime, power = attribution.power,
               suppliers = attribution.suppliers)
        _unfactored(attribution.prime) && (row = merge(row, (unfactored = true,)))
        push!(primes, row)
    end
    grid = report.admissible === nothing ? (;) : (admissible = _rational(report.admissible),)
    merge(grid, (pool = pool, primes = primes))
end

"""
`(nodes, instances)`, every node in the structure step's pre-order, assemblies
included, and the instance of each.
"""
function _nodes(structure::Structure)
    levels = Dict(level.path => level for level in structure.levels)
    primitives = Dict(entry.path => entry for entry in structure.components)
    nodes, node_instances = NamedTuple[], Any[]
    _push_nodes!(nodes, node_instances, levels, primitives, "", (path = "",))
    nodes, node_instances
end

function _push_nodes!(nodes::Vector{NamedTuple}, node_instances::Vector{Any},
                      levels::Dict{String,LevelEntry}, primitives::Dict{String,ComponentEntry},
                      path::String, identity::NamedTuple)
    if haskey(primitives, path)
        push!(nodes, _primitive_node(identity, primitives[path]))
        push!(node_instances, primitives[path].instance)
        return
    end
    level = levels[path]
    push!(nodes, _assembly_node(identity, level))
    push!(node_instances, level.instance)
    for child in level.children
        child_path = isempty(path) ? child.segment : path * "/" * child.segment
        _push_nodes!(nodes, node_instances, levels, primitives, child_path, _identity(child_path, child))
    end
end

# Design: §8.5, D-211.
function _identity(path::String, child::Child)
    field = String(child.field)
    joined = membership(child)
    joined === :field && return (path = path, field = field)
    key = joined === :container ? chopprefix(child.segment, field * "/") : child.segment
    (path = path, field = field, key = key)
end

function _primitive_node(identity::NamedTuple, entry::ComponentEntry)
    instance = entry.instance
    merge(identity,
          (class = "primitive", tier = tier_word(entry.tier), timing = _timing(entry.timing),
           rates = [_rate_link(link) for link in entry.rates]),
          _type_identity(typeof(instance)),
          (inputs = _primitive_faces(u_types, entry.declared.ins),
           outputs = _primitive_faces(y_types, entry.declared.outs),
           parameters = _parameters(instance)))
end

# The timing does not determine the chain, which an explicit `Relative(1)` or a
# container's bare field key leaves unchanged.
_rate_link(link::RateLink) =
    link.entry isa Relative ?
        (scope = link.scope, key = String(link.key), D = link.entry.D, phi = link.entry.Φ) :
        (scope = link.scope, key = String(link.key), dt = _rational(link.entry.Δt),
         tau = _rational(link.entry.τ))

function _assembly_node(identity::NamedTuple, level::LevelEntry)
    instance = level.instance
    merge(identity,
          (class = "assembly",),
          _type_identity(typeof(instance)),
          (inputs = [(name = String(face),) for face in level.inputs],
           outputs = [(name = String(face),) for face in level.outputs],
           wires = [(from = _endpoint(producer), to = _endpoint(consumer))
                    for (producer, consumer) in level.wires],
           parameters = _parameters(instance, Symbol[child.field for child in level.children])))
end

_endpoint((path, port)::Tuple{String,Symbol}) = (path = path, port = String(port))

# --- faces and the kind marker --------------------------------------------------

# Design: §8.2, §13.9, D-437.
function _primitive_faces(fn, contract::Keyed)
    NamedTuple[fn === u_types ?
                   merge(_primitive_face(name, _unmarked(P)), (no_feedthrough = _withholds(P),)) :
                   _primitive_face(name, P)
               for (name, P) in pairs(contract)]
end

function _primitive_face(name::Symbol, @nospecialize(declared::Type))
    pinned = _is_marker(declared)
    face_type = pinned ? declared.parameters[1] : declared
    (name = String(name), type = _type_string(face_type), kind = _kind_marker(face_type), pinned = pinned)
end

# Design: §13.9, D-433, D-507, D-512, D-518.
# The first row that matches wins: `Bool` is an `Integer`, and `BigFloat` must meet
# `refused` before the numeric rows. The `vector` row is the `SArray` cut that
# readers.jl's `resolve_leaf` takes, and the two must agree.
function _kind_marker(@nospecialize(face_type::Type))
    face_type <: Bool && return (kind = "boolean",)
    face_type <: Enum && isconcretetype(face_type) &&
        return (kind = "enum", values = String[_as_type(String, string(v)) for v in instances(face_type)::Tuple])
    (face_type <: Function || isconcretetype(face_type) && !isbitstype(face_type)) &&
        return (kind = "refused",)
    face_type <: Integer && return (kind = "integer",)
    face_type <: AbstractFloat && return (kind = "float",)
    face_type <: Real && return (kind = "number",)
    if face_type <: SArray
        shape = _static_shape(face_type)
        shape === nothing ||
            return (kind = "vector", shape = shape, element = _kind_marker(eltype(face_type)))
    end
    fields = _struct_fields(face_type)
    fields === nothing ||
        return face_type <: Tuple ? (kind = "tuple", length = fieldcount(face_type)) :
                                    (kind = "struct", fields = fields)
    isconcretetype(face_type) ? (kind = "refused",) : (kind = "abstract",)
end

"""An `SArray` type's shape as integers, or `nothing` where a dimension is free."""
function _static_shape(@nospecialize(face_type::Type))
    array_type = Base.unwrap_unionall(face_type)
    while array_type.name !== Base.typename(StaticArray)
        array_type = supertype(array_type)
    end
    sizes = array_type.parameters[1]
    sizes isa DataType && all(n -> n isa Int, sizes.parameters) || return nothing
    # Asserted, since inference forgets the tests above, and `collect` would
    # convert an untyped value (see `_as_type`).
    Int[n::Int for n in (sizes::DataType).parameters]
end

"""The field names the leaf walk opens in an isbits type with fields, or `nothing`."""
function _struct_fields(@nospecialize(face_type::Type))
    face_type isa DataType && isbitstype(face_type) && fieldcount(face_type) > 0 || return nothing
    String[string(name)::String for name in fieldnames(face_type)::Tuple]
end

# --- type identity and the instance context -------------------------------------

# Design: §13.9.
function _type_identity(@nospecialize(component_type::Type))
    alias = _alias(component_type)
    identity = (type = _qualified_name(component_type),)
    alias === nothing || (identity = merge(identity, (alias = alias,)))
    merge(identity, (signature = _type_string(component_type),))
end

# Design: §13.9.
_qualified_name(@nospecialize(component_type::Type)) =
    string(parentmodule(component_type), ".", nameof(component_type))

"""
The qualified name of the narrowest `const` of the type's module that binds a
parameterization of it, as `SumJunction`, or `nothing`.
"""
function _alias(@nospecialize(component_type::Type))
    type_module = parentmodule(component_type)
    base = Base.unwrap_unionall(component_type)
    matches = Pair{Symbol,Type}[]
    for name in names(type_module; all = true)
        bound = _constant(type_module, name)
        bound isa Type || continue
        bound_body = Base.unwrap_unionall(bound)   # a `Union` under a parametric union's `const`
        bound_body isa DataType && bound_body.name === base.name && bound !== base.name.wrapper &&
            component_type <: bound && push!(matches, name => bound)
    end
    isempty(matches) && return nothing
    sort!(matches; by = first)
    narrowest = [m for m in matches if all(m.second <: n.second for n in matches)]
    string(type_module, ".", first(isempty(narrowest) ? matches : narrowest).first)
end

# A declared but unassigned binding makes `isconst` throw.
"""The constant `name` binds in `scope`, or `nothing`."""
_constant(scope::Module, name::Symbol) =
    try
        isconst(scope, name) ? getfield(scope, name) : nothing
    catch
        nothing
    end

# Display text only. The stable identity is `_qualified_name`.
_type_string(@nospecialize(printed_type::Type)) = string(printed_type)

# Design: §8.5, D-565.
"""The rows of the inert fields of `instance`, every field but the `child_fields`."""
function _parameters(@nospecialize(instance), child_fields = Symbol[])
    parameters = NamedTuple[]
    for name in fieldnames(typeof(instance))
        name::Symbol in child_fields && continue
        _summarize!(parameters, String(name), getfield(instance, name))
    end
    parameters
end

# Design: D-439, D-565.
function _summarize!(parameters::Vector{NamedTuple}, name::String, @nospecialize(value))
    if (value isa NamedTuple || value isa AbstractComponent) && nfields(value) > 0
        for field in fieldnames(typeof(value))
            _summarize!(parameters, "$name.$field", getfield(value, field))
        end
    else
        text = repr(value; context = (:compact => true, :limit => true))
        length(text) > 80 && (text = first(text, 80) * "…")
        push!(parameters, (name = name, value = text))
    end
end

function _type_rows(node_instances::Vector{Any})
    rows = NamedTuple[]
    seen = Set{String}()
    for instance in node_instances
        component_type = typeof(instance)
        name = _qualified_name(component_type)
        name in seen && continue
        push!(seen, name)
        docstring = _docstring(component_type)
        row = (name = name,)
        docstring === nothing || (row = merge(row, (docstring = docstring,)))
        push!(rows, merge(row, (locations = _locations(instance),)))
    end
    rows
end

"""
The type's docstring as Markdown source with its bare `@ref` links targeted, or
`nothing`.
"""
function _docstring(@nospecialize(component_type::Type))
    type_module = parentmodule(component_type)
    doc_binding = Base.Docs.Binding(type_module, nameof(component_type))
    meta = Base.Docs.meta(type_module; autoinit = false)
    meta === nothing && return nothing
    haskey(meta, doc_binding) || return nothing
    multidoc = meta[doc_binding]
    signature = haskey(multidoc.docs, Union{}) ? Union{} : first(multidoc.order)
    # An interpolated docstring holds the values among its parts, and `join` alone
    # returns no `String` where one of them is annotated.
    text = sprint(join, multidoc.docs[signature].text)
    replace(text, r"\[`([^`]+)`\]\(@ref\)" => link -> _targeted_link(link, type_module))
end

# Design: D-467.
"""
`link` with the target its name resolves to from `type_module` where the owner
exports the binding, or `link` as written.
"""
function _targeted_link(link::AbstractString, type_module::Module)
    name = match(r"^\[`([^`]+)`\]", link).captures[1]
    segments = split(name, '.')
    all(Base.isidentifier, segments) || return link
    scope = type_module
    for segment in segments[1:end-1]
        symbol = Symbol(segment)
        isdefined(scope, symbol) || return link
        scope = getfield(scope, symbol)
        scope isa Module || return link
    end
    symbol = Symbol(last(segments))
    isdefined(scope, symbol) || return link
    owner = which(scope, symbol)
    Base.isexported(owner, symbol) || return link
    bound = getfield(owner, symbol)
    bound isa Module && return "[`$name`](@ref $bound)"    # a module is its own target, never `Owner.Owner`
    "[`$name`](@ref $owner.$symbol)"
end

function _locations(@nospecialize(instance))
    rows = NamedTuple[]
    for fn in LOCATED_DECLARATIONS
        _declares(fn, instance) || continue
        method = _method(fn, typeof(instance))
        push!(rows, (var"function" = String(nameof(fn)), file = String(method.file), line = Int(method.line)))
    end
    rows
end

# --- the outputs section --------------------------------------------------------

_outputs_section(outputs::Outputs) =
    (order = [outputs.components[ci].path for ci in outputs.order],
     components = [(path = row.path, stage1 = String.(row.stage1), stage2 = String.(row.stage2))
                   for row in outputs.components])

# --- the events section (D-467) -------------------------------------------------

# Every primitive keeps its row, so a position addresses a row here and in
# `outputs` alike; `show` drops the empty ones. Typed vectors, since an empty
# comprehension can be a `Vector{Union{}}`, JSON's `{}` (see `code_rules.md`).
_events_section(events::Events) =
    (components = [(path = row.path,
                    events = NamedTuple[(name = String(name), policy = String(policy))
                                        for (name, policy) in pairs(row.policies)],
                    bundle = String[String(field::Symbol) for field in row.bundle])
                   for row in events.components],)
