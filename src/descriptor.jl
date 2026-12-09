# --- the descriptor (§13.9, D-432, D-434, D-467) --------------------------------
# `descriptor` renders a `Build`, a `Deployment` or a carrier exception to
# data, beside `show`'s rendering to text: a tree of `NamedTuple`s, vectors, strings, numbers and
# Booleans whose shape `src/descriptor.json` fixes. A field that does not
# apply is omitted, never `nothing`, and a collection keyed by data is a vector
# of objects carrying `name`. The core encodes nothing to text; the consumer
# does, and the suite validates the round trip (`test_descriptor.jl`).

"The format's own version, independent of the package's (§13.9)."
const DESCRIPTOR_FORMAT = (major = 4, minor = 0)

# The declarations whose method locations a type's row carries, in this order.
const LOCATED_DECLARATIONS = (u_types, y_types, x_init, s_init, m_init, sample_times,
                              state_events, local_wires, input_wires, output_wires,
                              stop_reason, transparent_container)

# Design: §13.9, D-432, D-434, D-467, D-468.
"""
    descriptor(build::Build) -> NamedTuple
    descriptor(deployment::Deployment) -> NamedTuple
    descriptor(err::DiagnosticError) -> NamedTuple

Return the artifact's [descriptor](@ref g-descriptor), its
rendering to data.

The descriptor holds the fields `format_version`, `redstone_version` and `kind`,
and the body under the key the kind names, `build`, `deployment` or `failure`. A
deployment's body embeds the build's whole, beside the deployment's parameters
and its [`Schedule`](@ref).

A failure's body holds the diagnostics and warnings of the
[carrier exception](@ref g-carrier-exception), `DiagnosticError`, each as its
[kind](@ref g-kind), severity, path and rendered message. It also holds the
complete [`Structure`](@ref) when the build failed past the
[structure step](@ref g-structure), so a client can draw the tree with the error
marked on it.

The value is a tree of `NamedTuple`s and vectors, ready for any JSON encoder. It
conforms to the schema the package ships as `src/descriptor.json`. Encoding it
is the caller's job.

See also [`Build`](@ref), [`Deployment`](@ref).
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

# Flat, in the order of the `Deployment`'s fields: the build, the three time
# quantities exact, the base tick where one is bound (D-484), the floor where
# one is set, the algorithm as its token's `show` prints it with whether it
# proposes, the four budgets, the schedule and the deployment's own warnings.
function _deployment_body(deployment::Deployment)
    body = (build = _build_body(deployment.build), dt_frame = _rational(deployment.Δt_frame))
    deployment.Δt_base === nothing || (body = merge(body, (dt_base = _rational(deployment.Δt_base),)))
    body = merge(body, (h_max = _rational(deployment.h_max),))
    deployment.h_min === nothing || (body = merge(body, (h_min = _rational(deployment.h_min),)))
    merge(body,
          (algorithm = (text = sprint(show, deployment.algorithm),
                        proposes = proposes(deployment.algorithm)::Bool),
           firing_budget = deployment.firing_budget,
           localization_tol = deployment.localization_tol,
           localization_budget = deployment.localization_budget,
           attempt_budget = deployment.attempt_budget,
           schedule = _schedule_section(deployment),
           warnings = [_diagnostic(d) for d in deployment.warnings]))
end

# The `Schedule`'s rows and scopes, beside each anchor's `(D₀(a), Φ₀(a))` in the order
# of the structure's anchors, which the writer computes as `bind_schedule` does,
# the `Schedule` holding none (D-261). A bound schedule fits every count, and a
# deployment with no base tick has no anchor (D-484).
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

# The policy off the type parameter, the structure when the carrier holds one,
# then the diagnostics and the warnings. The carried value is one diagnostic or
# the collection; either way the body lists it.
function _failure_body(err::DiagnosticError)
    body = (policy = err.carried isa Diagnostic ? "fail-fast" : "collected",)
    err.structure === nothing ||
        (body = merge(body, (structure = _structure_section(err.structure),)))
    carried = err.carried isa Diagnostic ? [err.carried] : err.carried
    merge(body, (diagnostics = [_diagnostic(d) for d in carried],
                 warnings = [_diagnostic(d) for d in err.warnings]))
end

# A diagnostic as its rendering plus the marks a drawing needs, never its payload
# (§13.9, D-434): the four fields every kind carries, then `function`, `marks`
# and `cycle` from the kinds whose payload holds the fact.
function _diagnostic(d::Diagnostic)
    row = (kind = string(nameof(typeof(d))), severity = string(severity(d)),
           path = path(d), message = message(d))
    fn = _function(d)
    fn === nothing || (row = merge(row, (var"function" = fn,)))
    ports, wires = _marks(d)
    isempty(ports) && isempty(wires) || (row = merge(row, (marks = (ports = ports, wires = wires),)))
    d isa AlgebraicCycle ? merge(row, (cycle = _cycle(d),)) : row
end

# The user method at fault, for the probe-chain kinds.
_function(::Diagnostic) = nothing
_function(d::UserCodeFraming) = d.fn
_function(d::ConformanceFailure) = d.what
_function(d::DeadStage) = d.stage
_function(d::UndeclaredReturnField) = d.stage
_function(d::BundleFieldError) = d.family

# The endpoints and wires a kind names beyond its path: the consumer's input as
# a port, and the producer-to-consumer wire where the payload holds both ends.
# `TwoProducers` spells its producers as text, so it marks its destination alone.
_marks(::Diagnostic) = (NamedTuple[], NamedTuple[])
_marks(d::UnconnectedInput) = ([_endpoint((d.path, d.face))], NamedTuple[])
_marks(d::TwoProducers) = ([_endpoint((d.path, d.port))], NamedTuple[])
_marks(d::WireTypeMismatch) = _consumer_wire(d)
_marks(d::WalkingFaceAtFrozenEntry) = _consumer_wire(d)
_consumer_wire(d) =
    ([_endpoint((d.path, d.face))],
     [(from = _endpoint((d.producer_path, d.producer_port)), to = _endpoint((d.path, d.face)))])

# The cluster as data: members, and wires as terminal pairs (§13.8).
_cycle(d::AlgebraicCycle) =
    (members = d.members,
     wires = [(from = _terminal_endpoint(p), to = _terminal_endpoint(c)) for (p, c) in d.wires])

# A cycle wire's end, `path/port`, a bare port's under its default face (D-437):
# a face holds no `/`, so the last one splits the path from the port.
function _terminal_endpoint(terminal::String)
    i = findlast('/', terminal)
    (path = terminal[1:prevind(terminal, i)], port = terminal[nextind(terminal, i):end])
end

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

# A fold's timing under the format's ASCII keys, `Φ` written `phi` as the
# schedule's rows write it (D-478).
_timing(timing::Timing) = (anchor = timing.anchor, D = timing.D, phi = timing.Φ)

# The root inputs as primitive faces, typed by the wire pass, each `pinned` by
# D-168's meet and `pinned_by` its pinning consumers as endpoints (D-468). The
# fixed type carries no marker, so the face's own flag would read false.
_root_inputs(structure::Structure) =
    [merge(_primitive_face(face, root_type),
           (pinned = !isempty(consumers),
            pinned_by = [_endpoint((consumer.path, consumer.port)) for consumer in consumers]))
     for (face, root_type, consumers) in
         zip(structure.root_inputs, structure.root_types, pinning_consumers(structure))]

# The grid report as data (D-466, D-467): the coarsest admissible base tick, the
# pool in the report's order with each entry's anchor by position from 1, and
# the prime attribution, each supplier a position in the pool from 1. A cofactor
# the trial division left at or above its cap's square is flagged unfactored, as
# the grid block prints it. No anchors, no `admissible`.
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

# The nodes in walk order, assemblies included: a pre-order walk from the root's
# level row through each assembly's children, as the structure step walked them.
# Beside them the instances in the same order, for the `types` table.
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

# A node's `path`, `field` and `key`: the field alone for a component field, the
# key beside it for a container element (§8.5, D-211).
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
          (inputs = _primitive_faces(u_types, instance), outputs = _primitive_faces(y_types, instance),
           parameters = _parameters(instance)))
end

# One `sample_times` link of a primitive's chain, as the component row holds it:
# the declaring scope's path, the key as written, and the entry's own values. The
# timing does not determine the chain, which an explicit `Relative(1)` or a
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
          (inputs = [(name = String(face),) for face in _boundary_inputs(level)],
           outputs = [(name = String(face),) for face in _boundary_outputs(level)],
           wires = [(from = _endpoint(producer), to = _endpoint(consumer))
                    for (producer, consumer) in level.wires],
           parameters = _parameters(instance)))
end

_endpoint((path, port)::Tuple{String,Symbol}) = (path = path, port = String(port))

# --- faces and the kind marker --------------------------------------------------

# A primitive's faces as declared, a `Pinned` entry unwrapped and flagged, a bare
# contract's one face named `u` or `y` (§13.9, D-437). An input face also carries
# whether a `NoFeedthrough` mark withholds it from `y_feedthrough`, the mark
# unwrapped first, so a client derives the feedthrough edges exactly (§8.2).
function _primitive_faces(fn, @nospecialize(instance))
    _declares(fn, instance) || return NamedTuple[]
    decl = invoke_declaration(fn, instance)
    NamedTuple[fn === u_types ?
                   merge(_primitive_face(name, _unmarked(P)), (no_feedthrough = _withholds(P),)) :
                   _primitive_face(name, P)
               for (name, P) in pairs(_keyed(decl, default_name(fn)))]
end

function _primitive_face(name::Symbol, @nospecialize(declared::Type))
    pinned = _is_marker(declared)
    face_type = pinned ? declared.parameters[1] : declared
    (name = String(name), type = _type_string(face_type), kind = _kind_marker(face_type), pinned = pinned)
end

# §13.9's table: the first row that matches, tested in order because `Bool` is
# an `Integer`. The `struct` row is a value the leaf walk opens, an isbits value
# with fields, any static array but an `SArray` among them; a tuple the walk
# opens takes the `tuple` row with its element count (D-512); a handle the walk
# stores whole is opaque, and so is a function type whatever its captures, an
# `SArray` whose size is left free, and one the walk stores whole, its elements
# not isbits (D-237, D-433, D-507). A `Real` the walk stores whole, as
# `BigFloat`, is opaque by the row ahead of the `integer` row (D-513). The
# `vector` row is the `SArray` cut that an index step of readers.jl's
# `resolve_leaf` takes, and the two must agree (D-433, D-507).
function _kind_marker(@nospecialize(face_type::Type))
    face_type <: Bool && return (kind = "boolean",)
    face_type <: Enum && isconcretetype(face_type) &&
        return (kind = "enum", values = [string(v) for v in instances(face_type)])
    face_type <: Symbol && return (kind = "symbol",)
    face_type <: Real && _opaque(face_type) && return (kind = "opaque",)
    face_type <: Integer && return (kind = "integer",)
    face_type <: AbstractFloat && return (kind = "float",)
    face_type <: Real && return (kind = "number",)
    if face_type <: SArray
        _opaque(face_type) && return (kind = "opaque",)
        shape = _static_shape(face_type)
        shape === nothing && return (kind = "opaque",)
        return (kind = "vector", shape = shape, element = _kind_marker(eltype(face_type)))
    end
    face_type <: Function && return (kind = "opaque",)
    fields = _struct_fields(face_type)
    fields === nothing && return (kind = "opaque",)
    face_type <: Tuple ? (kind = "tuple", length = fieldcount(face_type)) :
                         (kind = "struct", fields = fields)
end

# An `SArray`'s shape as integers, read off its `StaticArray` supertype, or
# `nothing` where a dimension is a free parameter, as in `SArray{S, Float64}`.
function _static_shape(@nospecialize(face_type::Type))
    array_type = Base.unwrap_unionall(face_type)
    while array_type.name !== Base.typename(StaticArray)
        array_type = supertype(array_type)
    end
    sizes = array_type.parameters[1]
    sizes isa DataType && all(n -> n isa Int, sizes.parameters) || return nothing
    collect(Int, sizes.parameters)
end

# The field names of an isbits `NamedTuple`, tuple or struct with fields, what
# the leaf walk opens; `nothing` for anything else, a handle or an abstract type
# included.
function _struct_fields(@nospecialize(face_type::Type))
    face_type isa DataType && isbitstype(face_type) && fieldcount(face_type) > 0 || return nothing
    [string(name) for name in fieldnames(face_type)]
end

# --- type identity and the instance context -------------------------------------

# A node's `type`, `alias` when the type has one, and `signature` (§13.9).
function _type_identity(@nospecialize(component_type::Type))
    alias = _alias(component_type)
    identity = (type = _qualified_name(component_type),)
    alias === nothing || (identity = merge(identity, (alias = alias,)))
    merge(identity, (signature = _type_string(component_type),))
end

# The qualified base name (§13.9): the type's module and its unparameterized name.
_qualified_name(@nospecialize(component_type::Type)) =
    string(parentmodule(component_type), ".", nameof(component_type))

# The qualified name of the most specific `const` of the type's own module that
# binds a parameterization of it, `SumJunction` for a `Junction` at `+`, or
# `nothing`: the base binding itself never counts, and neither does a supertype.
function _alias(@nospecialize(component_type::Type))
    type_module = parentmodule(component_type)
    base = Base.unwrap_unionall(component_type)
    matches = Pair{Symbol,Type}[]
    for name in names(type_module; all = true)
        bound = _constant(type_module, name)
        bound isa DataType || bound isa UnionAll || continue
        Base.unwrap_unionall(bound).name === base.name && bound !== base.name.wrapper &&
            component_type <: bound && push!(matches, name => bound)
    end
    isempty(matches) && return nothing
    sort!(matches; by = first)
    narrowest = [m for m in matches if all(m.second <: n.second for n in matches)]
    string(type_module, ".", first(isempty(narrowest) ? matches : narrowest).first)
end

# A module's constant binding by name, or `nothing` for anything else; a binding
# that is declared but unassigned makes `isconst` throw.
_constant(scope::Module, name::Symbol) =
    try
        isconst(scope, name) ? getfield(scope, name) : nothing
    catch
        nothing
    end

# A type printed in full, parameters included, as the REPL would print it. It is
# display text: the stable identity is the qualified base name.
_type_string(@nospecialize(printed_type::Type)) = string(printed_type)

# The inert fields of an instance (§8.5): those the walk classifies as neither a
# component nor a container of components, as `repr` text cut at 80 characters.
function _parameters(@nospecialize(instance))
    parameters = NamedTuple[]
    for name in fieldnames(typeof(instance))
        value = getfield(instance, name)
        value isa AbstractComponent && continue
        _is_container(value) && nfields(value) > 0 && continue
        _summarize!(parameters, String(name), value)
    end
    parameters
end

# One entry of `repr` text cut at 80 characters, or, for a `NamedTuple` with
# fields, one entry per field named by the dotted path, a nested one opening in
# turn; an empty one keeps its entry, so no field goes unlisted (D-439).
function _summarize!(parameters::Vector{NamedTuple}, name::String, @nospecialize(value))
    if value isa NamedTuple && !isempty(value)
        for field in keys(value)
            _summarize!(parameters, "$name.$field", value[field])
        end
    else
        text = repr(value; context = (:compact => true, :limit => true))
        length(text) > 80 && (text = first(text, 80) * "…")
        push!(parameters, (name = name, value = text))
    end
end

# One row per qualified base name, in first-appearance order over the nodes.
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

# The type's docstring as its Markdown source, `nothing` when it has none, each
# bare `@ref` link that resolves to an exported binding given its target.
function _docstring(@nospecialize(component_type::Type))
    type_module = parentmodule(component_type)
    doc_binding = Base.Docs.Binding(type_module, nameof(component_type))
    meta = Base.Docs.meta(type_module; autoinit = false)
    meta === nothing && return nothing
    haskey(meta, doc_binding) || return nothing
    multidoc = meta[doc_binding]
    signature = haskey(multidoc.docs, Union{}) ? Union{} : first(multidoc.order)
    text = join(multidoc.docs[signature].text)    # an interpolated docstring holds the values among its parts
    replace(text, r"\[`([^`]+)`\]\(@ref\)" => link -> _targeted_link(link, type_module))
end

# A bare `@ref` link, `` [`name`](@ref) ``, with the target its name resolves to
# from `type_module` when the binding's owner exports it: the owner's qualified
# name, the text kept (D-467). A dotted name resolves segment by segment. Any
# other link stays as written: one naming no identifier, a macro's and an
# operator's among them, or a binding its owner does not export.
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

# The declaration methods the type defines, by the fixed order of
# `LOCATED_DECLARATIONS`, each as the file and line Julia reports.
function _locations(@nospecialize(instance))
    rows = NamedTuple[]
    for fn in LOCATED_DECLARATIONS
        _declares(fn, instance) || continue
        method = which(fn, Tuple{typeof(instance)})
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

# The `Events` as the artifact holds them, one row per primitive in walk order,
# so a position addresses a row here and in `outputs` alike: the events in
# declaration order with their policies, and the bundle's field names. The
# vectors are typed, since an empty comprehension over an empty `NamedTuple`'s
# pairs is a `Vector{Union{}}`, which JSON encodes as `{}`.
_events_section(events::Events) =
    (components = [(path = row.path,
                    events = NamedTuple[(name = String(name), policy = String(policy))
                                        for (name, policy) in pairs(row.policies)],
                    bundle = String[String(field) for field in row.bundle])
                   for row in events.components],)
