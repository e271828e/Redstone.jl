# The structure step (§9.1, D-261): the walk that turns the component tree into
# a `Structure`, and the reads over one. Endpoint resolution over the draft, the
# row types, `Structure` and `StructureDraft`, the flatten pass with its
# sample-time fold, the grid arithmetic with the trial binding (D-465), the
# wiring's resolution over the level rows (D-315) and the service walk (D-414).
# The declarations it reads are `assembly.jl`'s.

# --- endpoint resolution (§8.6, D-172) ----------------------------------------

# Design: §13.1, D-229.
"""
The route from the endpoint `path` spells to its producer, its hops in order
with the producer last, or `nothing` with the refusal collected in `diags`.
"""
function resolve_source(draft, entry::String, base::String, @nospecialize(assembly), path::AbstractString,
                        diags::Vector{Diagnostic})
    resolved = resolve_terminal(entry, base, assembly, path, diags)
    resolved === nothing && return nothing
    comp, comp_path, name = resolved
    name === nothing && return _wrong_direction(entry, path, comp_path, name, comp, "producer", diags)
    if classify(comp_path, comp) === PRIMITIVE
        haskey(_contract(y_types, comp), name) && return Tuple{String,Symbol}[(comp_path, name)]
    else
        # Children are walked before wires, so the child's output faces are
        # recorded already, and a refused one was refused there, once.
        row = findfirst(pr -> first(pr) == (comp_path, name), draft.out_faces)
        row === nothing || return pushfirst!(copy(last(draft.out_faces[row])), (comp_path, name))
        String(name) in output_faces(comp) && return nothing   # declared, refused at the child
    end
    # the parent's own typo
    _wrong_direction(entry, path, comp_path, name, comp, "producer", diags)
end

# Design: D-229.
"""
The routes from the endpoint `path` spells to its consumers, one per consumer
and each with the consumer last, or none with the refusal collected in `diags`.
"""
function resolve_dest(draft, entry::String, base::String, @nospecialize(assembly), path::AbstractString,
                      diags::Vector{Diagnostic})
    resolved = resolve_terminal(entry, base, assembly, path, diags)
    resolved === nothing && return Vector{Tuple{String,Symbol}}[]
    comp, comp_path, name = resolved
    if name === nothing
        _wrong_direction(entry, path, comp_path, name, comp, "consumer", diags)
        return Vector{Tuple{String,Symbol}}[]
    end
    if classify(comp_path, comp) === PRIMITIVE
        haskey(_contract(u_types, comp), name) && return [Tuple{String,Symbol}[(comp_path, name)]]
    else
        # The child's level wires are recorded already (see `resolve_source`).
        routes = _draft_routes(draft, (comp_path, name))
        isempty(routes) || return [pushfirst!(route, (comp_path, name)) for route in routes]
        String(name) in input_faces(comp) && return Vector{Tuple{String,Symbol}}[]   # refused at the child
    end
    # the parent's own typo
    _wrong_direction(entry, path, comp_path, name, comp, "consumer", diags)
    Vector{Tuple{String,Symbol}}[]
end

"""The routes of a walked assembly's input `face`, one per consumer in wire order."""
function _draft_routes(draft, face::Tuple{String,Symbol})
    routes = Vector{Tuple{String,Symbol}}[]
    for (producer, hop) in draft.wires[first(face)]
        producer == face || continue
        haskey(draft.wires, first(hop)) || (push!(routes, [hop]); continue)
        for route in _draft_routes(draft, hop)
            push!(routes, pushfirst!(route, hop))
        end
    end
    routes
end

_endpoints(inner::AbstractString) = (inner,)
_endpoints(inner::Tuple) = inner

# A loop, because a generator's closure would capture `comp` (see `_walk!`).
"""The routes of `inner`, an `input_wires` entry's endpoint or tuple of endpoints."""
function _fanout(draft, entry, base, @nospecialize(comp), inner, diags)
    routes = Vector{Tuple{String,Symbol}}[]
    for endpoint in _endpoints(inner)
        append!(routes, resolve_dest(draft, entry, base, comp, endpoint, diags))
    end
    routes
end

# Design: D-437.
"""
Collect into `diags` why the endpoint names no port on its `wanted` side,
`"producer"` or `"consumer"`, and return `nothing`.
"""
function _wrong_direction(entry, path, comp_path, name, @nospecialize(comp), wanted, diags)
    input_names, output_names = input_faces(comp), output_faces(comp)
    side_names, other_names = wanted == "producer" ? (output_names, input_names) :
                                                     (input_names, output_names)
    found = name !== nothing && String(name) in other_names ?
            (wanted == "producer" ? "an input" : "an output") : nothing
    if found === nothing
        push!(diags, UnknownPort(entry = entry,
                                endpoint = wanted == "producer" ? :source : :destination,
                                path = comp_path, spelling = String(path), port = name,
                                candidates = Symbol.(name === nothing ? side_names :
                                                     vcat(input_names, output_names))))
        return nothing
    end
    push!(diags, FaceDirectionConflict(entry = entry, path = comp_path,
                                      spelling = String(path),
                                      found = found == "an input" ? :input : :output,
                                      wanted = Symbol(wanted)))
    nothing
end

# --- the flatten pass ---------------------------------------------------------

# Design: §9.1, D-253.
"""One `sample_times` link, the declaring scope's path, the key and the value under it."""
const RateLink = @NamedTuple{scope::String, key::Symbol, entry::Union{Relative,Absolute}}

# Design: §9.1.
"""
The sample-time fold's value for a scope or a component, its anchor, 0 for the
base grid, and its divisor and phase in that anchor's ticks.
"""
const Timing = @NamedTuple{anchor::Int, D::Int, Φ::Int}

"""One keyed scope: the assembly an explicit `sample_times` key names, and its timing."""
const RateScope = @NamedTuple{path::String, key::Symbol, timing::Timing}

# Design: §9.1, §9.2.
# Anchor 0, the base grid, has no record.
"""
One anchor, the exact period and offset an `Absolute` entry seeds, and that
entry's scope and key.
"""
struct Anchor
    Δt::Rational{Int}
    τ::Rational{Int}
    scope::String
    key::Symbol
end

# Design: §9.1, D-315.
"""One primitive of the structure, its tier, its `sample_times` links and its timing."""
struct ComponentEntry
    path::String
    instance::AbstractComponent
    tier::Tier
    rates::Vector{RateLink}
    timing::Timing
end

# Design: §8.5, §8.7, D-315.
"""One child of an assembly, its segment, the field that contributed it and the instance."""
struct Child
    segment::String             # "trim", "loops/l1", or "l1" under a transparent container
    field::Symbol
    instance::AbstractComponent
end

# Design: §8.5, D-211.
"""How `child` joined its assembly, `:field`, `:container` or `:transparent`."""
membership(child::Child) =
    child.segment == String(child.field) ? :field :
    startswith(child.segment, String(child.field) * "/") ? :container : :transparent

# Design: §9.1, D-315.
# `wires` holds the `local_wires` pairs, then the `input_wires` ones, then the
# `output_wires` ones, and an input entry fanning out is one pair per target.
"""One assembly of the structure, its children and the one-level wires it declares."""
struct LevelEntry
    path::String                # "" for the root
    instance::AbstractComponent
    children::Vector{Child}
    wires::Vector{Pair{Tuple{String,Symbol},Tuple{String,Symbol}}}   # producer => consumer
end

# Design: §9.1, §11.3, §13.3, D-210, D-253, D-261, D-315.
# Nothing pushes into a `Structure`'s vectors after construction.
"""
    Structure

The [structure step](@ref g-structure)'s product, the declared facts the
[component](@ref g-component) tree alone fixes, held as rows.

Read it off a [`Build`](@ref) as `build.structure`. Nothing in it depends on a
scalar type. Its rows hold the component instances, and paths, names and
rationals the REPL prints as they are.

A `Structure` holds these fields.

- `components`: one entry per [primitive](@ref g-primitive), in the order the
  build walks the tree.
- `anchors`: one entry per [`Absolute`](@ref) declaration, the exact `(Δt, τ)`
  pair (period and offset in rational seconds) with the declaring
  [scope](@ref g-rate-scope) and key.
- `scopes`: one entry per [assembly](@ref g-assembly) a `sample_times` key
  names, with its path, the key and the timing the build derived for it.
- `root_inputs`: the [root inputs](@ref g-root-input), in order.
- `root_types`: the types the wire check fixed for the root inputs, in order.
- `levels`: one entry per assembly, in pre-order with the root first, holding
  its children and the wires it declares.

A primitive root's `levels` entry has no children and no wires.

A `Structure` stores no table of resolved [faces](@ref g-face). A face at any
level resolves over the `levels` wires when it is read.
"""
struct Structure
    components::Vector{ComponentEntry}     # in walk order; the index is `ci` everywhere
    anchors::Vector{Anchor}                # anchors 1…K
    scopes::Vector{RateScope}              # one row per keyed assembly, in walk order
    root_inputs::Vector{Symbol}            # root input faces, in order
    root_types::Vector{Type}               # per root input: the type the wire pass fixed (D-236, D-261)
    levels::Vector{LevelEntry}             # one per assembly, in walk pre-order, the root first (D-315)
end

# Design: D-236, D-261.
# The root-input types and the violations are arguments, never fields.
"""The structure step's accumulator, the columns and scratch a `Structure` is built from."""
struct StructureDraft
    root::AbstractComponent
    paths::Vector{String}
    instances::Vector{AbstractComponent}
    tiers::Vector{Union{Nothing,Tier}}   # per primitive, beside `paths`; `nothing` = recorded
    rates::Vector{Vector{RateLink}}      # per primitive: the links met on the way down
    timings::Vector{Timing}              # per primitive: the fold's value
    anchors::Vector{Anchor}
    scopes::Vector{RateScope}
    scope_rates::Vector{Vector{RateLink}}   # per rate scope, beside `scopes`: the links met on the way down, its own last
    root_inputs::Vector{Symbol}
    out_faces::Vector{Pair{Tuple{String,Symbol},Vector{Tuple{String,Symbol}}}}   # (path, face) => route
    feeds::Dict{Tuple{String,Symbol},Tuple{String,Symbol}}
    claims::Dict{Tuple{String,Symbol},String}                  # who claimed it, for the message
    faces::IdDict{Any,Tuple{Vector{String},Vector{String}}}   # per assembly instance, (inputs, outputs)
    child_lists::Dict{String,Tuple{Vector{Pair{String,Any}},Vector{Symbol}}}   # per assembly path: `_children`'s two lists
    level_paths::Vector{String}          # per assembly, in walk pre-order
    wires::Dict{String,Vector{Pair{Tuple{String,Symbol},Tuple{String,Symbol}}}}   # per assembly path: its declared wires
end

StructureDraft(@nospecialize(root::AbstractComponent)) =
    StructureDraft(root, String[], AbstractComponent[],
                   Union{Nothing,Tier}[],
                   Vector{RateLink}[], Timing[],
                   Anchor[], RateScope[], Vector{RateLink}[],
                   Symbol[],
                   Pair{Tuple{String,Symbol},Vector{Tuple{String,Symbol}}}[],
                   Dict{Tuple{String,Symbol},Tuple{String,Symbol}}(),
                   Dict{Tuple{String,Symbol},String}(),
                   IdDict{Any,Tuple{Vector{String},Vector{String}}}(),
                   Dict{String,Tuple{Vector{Pair{String,Any}},Vector{Symbol}}}(),
                   String[],
                   Dict{String,Vector{Pair{Tuple{String,Symbol},Tuple{String,Symbol}}}}())

function index_of(structure::Structure, path::String)
    ci = findfirst(entry -> entry.path == path, structure.components)
    ci === nothing && throw(InternalInvariant("no component at path `$path`"))
    ci
end

# --- the sample-time fold (§6.3, §8.7, §9.1, D-478) ---------------------------

# Design: §6.3, §8.7, §9.1, §13.1.
"""Collect into `diags` every constraint a scope's `sample_times` breaks."""
function _check_sample_times(path::String, rate_decl, kids, fields, diags::Vector{Diagnostic})
    record_violation(reason; kw...) =
        push!(diags, RatesViolation(; path = path, reason = reason, kw...))
    if !(rate_decl isa NamedTuple)
        record_violation(:declaration_shape)       # nothing further is iterable
        return nothing
    end
    for (key, rate) in pairs(rate_decl)
        if !(rate isa Relative || rate isa Absolute)
            record_violation(:value_vocabulary; key = key, value = rate)
            continue                               # neither residue arm applies
        end
        if rate isa Relative
            rate.D ≥ 1 ? (0 ≤ rate.Φ < rate.D ||
                          record_violation(:phase; key = key, value = rate.Φ)) :
                         record_violation(:multiplier; key = key, value = rate.D)
        else
            rate.Δt > 0 ? (0 ≤ rate.τ < rate.Δt ||
                           record_violation(:offset; key = key, value = rate.τ)) :
                          record_violation(:period; key = key, value = rate.Δt)
        end
        any(seg == String(key) for (seg, _) in kids) ||
            any(String(fld) == String(key) for fld in fields) ||
            record_violation(:unknown_child; key = key,
                             candidates = String[first(p) for p in kids])
    end
    nothing
end

# Design: §8.7, D-211.
"""The `(key, entry)` of `rate_decl` that schedules the child at `segment`, or `nothing`."""
function _rate_entry(rate_decl, segment::String, field::Symbol)
    rate_decl isa NamedTuple || return nothing         # the shape refusal is already collected
    for (k, v) in pairs(rate_decl)
        String(k) == segment && return (k, v)
    end
    for (k, v) in pairs(rate_decl)
        String(k) == String(field) && return (k, v)
    end
    nothing
end

_extend(chain::Vector{RateLink}, link::Union{Nothing,RateLink}) =
    link === nothing ? copy(chain) : push!(copy(chain), link)

# A refused or out-of-range rate keeps the enclosing timing yet returns its link.
"""
The child's timing and the link its key declared, or the enclosing timing and
`nothing` for an unlisted child.
"""
function _child_scope(draft::StructureDraft, path::String, rate_decl, segment::String,
                      field::Symbol, scope::Timing, diags::Vector{Diagnostic})
    hit = _rate_entry(rate_decl, segment, field)
    hit === nothing && return scope, nothing
    (key, rate) = hit
    # The fold runs on past a value the sample-times check refused (§13.1).
    (rate isa Relative || rate isa Absolute) || return scope, nothing
    link = RateLink((scope = path, key = key, entry = rate))
    if rate isa Relative
        1 ≤ rate.D && 0 ≤ rate.Φ < rate.D || return scope, link
        timing = _exact_or_nothing(
            () -> Timing((scope.anchor, Base.Checked.checked_mul(rate.D, scope.D),
                          Base.Checked.checked_add(scope.Φ,
                                                   Base.Checked.checked_mul(rate.Φ, scope.D)))))
        timing === nothing || return timing, link
        # The elements under a bare container key share one refusal (D-459).
        any(d -> d isa RatesViolation && d.path == path && d.key === key && d.reason === :range,
            diags) ||
            push!(diags, RatesViolation(path = path, reason = :range, key = key, value = rate))
        scope, link
    else
        # The elements under a bare container key share one anchor (§8.7, §9.1).
        anchor_index = findfirst(anchor -> anchor.scope == path && anchor.key === key,
                                 draft.anchors)
        if anchor_index === nothing
            push!(draft.anchors, Anchor(rate.Δt, rate.τ, path, key))
            anchor_index = length(draft.anchors)
        end
        Timing((anchor_index, 1, 0)), link
    end
end

# --- the walk (§6.1, §9.1) ------------------------------------------------------

# Design: §6.1, §9.1, D-208.
"""
Walk the tree from `root` into `draft`, collecting violations into `diags` and
throwing only the fail-fast ones.
"""
Base.@nospecializeinfer function flatten_tree!(draft::StructureDraft, @nospecialize(root),
                                          diags::Vector{Diagnostic})
    # The root scope is anchor 0, with no link above it and none of its own. The
    # memos are bound around the walk alone, since the loop below reads none.
    with(WALK_FACES => draft.faces,
         WALK_CHILDREN => IdDict{Any,Vector{Pair{String,Any}}}()) do
        _walk!(draft, "", root, Timing((0, 1, 0)), RateLink[], nothing, diags)
    end

    # By index, since the closure must not capture the instance (see `_walk!`).
    for (ci, path) in enumerate(draft.paths)
        at_component(path) do
            for (face, declared) in pairs(_contract(u_types, draft.instances[ci]))
                haskey(draft.feeds, (path, face)) ||
                    push!(diags, UnconnectedInput(path = path, face = face,
                                                 declared = declared,
                                                 handed = _handed(draft, (path, face))))
            end
        end
    end
    nothing
end

# Design: §6.1, §9.1.
"""The faces `input_wires` entries handed `consumer` up through, innermost first."""
function _handed(draft::StructureDraft, consumer::Tuple{String,Symbol})
    handed = Tuple{String,Symbol}[]
    while true
        current = consumer                   # one binding per pass, for the closures
        k = findfirst(level_path -> any(((segment, _),) -> _join(level_path, segment) == first(current),
                                        first(draft.child_lists[level_path])),
                      draft.level_paths)
        k === nothing && return handed
        level_path = draft.level_paths[k]
        row = findfirst(wire -> last(wire) == current, draft.wires[level_path])
        row === nothing && return handed
        producer = first(draft.wires[level_path][row])
        first(producer) == level_path || return handed
        push!(handed, producer)
        consumer = producer
    end
end

# Design: §13.1, D-229, D-261.
# Called on a clean walk alone, where no tier is `nothing`.
function Structure(draft::StructureDraft, root_types::Vector{Any})
    # The instances sit in a vector, indexed through a table, since a `Dict` of
    # them would compile its `setindex!` once per component type (§9.7, D-289).
    tree_instances = AbstractComponent[]
    push!(tree_instances, draft.root)
    index_by_path = Dict{String,Int}("" => 1)
    for (parent_path, (kids, _)) in draft.child_lists, (segment, kid) in kids
        push!(tree_instances, kid)
        index_by_path[_join(parent_path, segment)] = length(tree_instances)
    end
    levels = LevelEntry[]
    for path in draft.level_paths
        kids, fields = draft.child_lists[path]
        push!(levels, LevelEntry(path, tree_instances[index_by_path[path]],
                                 [Child(segment, field, kid)
                                  for ((segment, kid), field) in zip(kids, fields)],
                                 draft.wires[path]))
    end
    # A primitive root enters no level in the walk, yet the root has a row.
    isempty(levels) &&
        push!(levels, LevelEntry("", draft.root, Child[],
                                 Pair{Tuple{String,Symbol},Tuple{String,Symbol}}[]))
    Structure([ComponentEntry(path, instance, tier, rates, timing)
               for (path, instance, tier, rates, timing) in
                   zip(draft.paths, draft.instances, Vector{Tier}(draft.tiers),
                       draft.rates, draft.timings)],
              draft.anchors, draft.scopes, draft.root_inputs, Vector{Type}(root_types),
              levels)
end

# Design: §9.7, D-289.
# A closure created per component never captures a local holding the instance,
# since a closure is a type per type of what it captures. It captures the
# `@nospecialize` argument, or reads the instance off an entry or the draft.
"""
Walk `comp` at `path` into `draft`, `chain` the links above it, outermost first,
and `link` its own or `nothing`, returning a primitive's tier or `nothing`.
"""
Base.@nospecializeinfer function _walk!(draft::StructureDraft, path::String,
                                        @nospecialize(comp), scope::Timing,
                                        chain::Vector{RateLink}, link::Union{Nothing,RateLink},
                                        diags::Vector{Diagnostic})
    # The forgotten import first, since `classify` would throw a misleading
    # `ClassUnreadable` off the empty declaration set (§8.1, D-246).
    foreign = foreign_declarations(comp)
    isempty(foreign) || throw(DiagnosticError(DeclarationShadowed(
        path = path, names = foreign,
        parent_module = string(parentmodule(typeof(comp))))))
    if classify(path, comp) === PRIMITIVE
        # Under the component frame, where the path is known (§13.2, D-248).
        return at_component(path) do
            push!(draft.paths, path)
            push!(draft.instances, comp)
            push!(draft.timings, scope)
            push!(draft.rates, _extend(chain, link))
            # The store-form check gates the rest, since the tier classifier
            # reads `(;)` as a store (§8.2).
            if check_store_form(path, comp, diags)
                tier = classify_tier(path, comp, diags)
                check_stores(path, comp, diags)
                check_state_leaves(path, comp, diags)
                check_store_names(path, comp, diags)   # store names are identifiers too (D-511)
                check_contract_names(path, comp, diags)
            else
                tier = nothing                      # read no further
            end
            push!(draft.tiers, tier)
            # A root's `u_types` keys are its root inputs (§8.6, §11.3, D-208).
            if isempty(path)
                _check_root_faces(comp, diags)
                # A bare `u_types` is the root input `u` (D-437).
                for face in keys(_contract(u_types, comp))
                    push!(draft.root_inputs, face)
                    _claim!(draft, (path, face), ("", face),
                            "the root component's `u_types` entry `$face`", diags)
                end
            end
            tier
        end
    end
    at_component(path) do
        below = _extend(chain, link)
        if link !== nothing
            push!(draft.scopes, RateScope((path = path, key = link.key, timing = scope)))
            push!(draft.scope_rates, below)
        end
        rate_decl = invoke_declaration(sample_times, comp)
        kids, fields = draft.child_lists[path] = _children(path, comp)
        # The one place a level is entered, ahead of its children: pre-order.
        push!(draft.level_paths, path)
        level_wires = draft.wires[path] = Pair{Tuple{String,Symbol},Tuple{String,Symbol}}[]
        _check_sample_times(path, rate_decl, kids, fields, diags)
        for ((segment, kid), field) in zip(kids, fields)
            child_path = _join(path, segment)
            kid_scope, kid_link = _child_scope(draft, path, rate_decl, segment, field, scope,
                                               diags)
            tier = _walk!(draft, child_path, kid, kid_scope, below, kid_link, diags)
            # A key on a continuous child is refused (§8.7).
            kid_link !== nothing && tier === CONTINUOUS &&
                push!(diags, RatesViolation(path = path, reason = :continuous_child,
                                           key = Symbol(segment)))
        end

        # Read after the children are walked, since a computed entry classifies
        # its child and a shadowed child meets its check first (§8.8, D-246).
        # Each is read once, so a warning in one fires once (Appendix C).
        input_entries = invoke_declaration(input_wires, comp)
        output_entries = invoke_declaration(output_wires, comp)
        local_entries = invoke_declaration(local_wires, comp)
        # A malformed declaration leaves the faces undefined, so the three are
        # checked as one unit and thrown together (§13.1, D-431, D-477).
        shape_diags = Diagnostic[]
        _check_wire_shape(path, :local_wires, local_entries, shape_diags)
        _check_wire_shape(path, :input_wires, input_entries, shape_diags)
        _check_wire_shape(path, :output_wires, output_entries, shape_diags)
        isempty(shape_diags) || throw(DiagnosticError(shape_diags))
        # The evaluated face lists, read later through `WALK_FACES`.
        draft.faces[comp] = (String[String(f) for (f, _) in input_entries],
                             String[String(f) for (_, f) in output_entries])
        _check_face_names(path, input_entries, output_entries, diags)

        for pair in local_entries
            entry = _entry("local_wires", path, pair)
            route = resolve_source(draft, entry, path, comp, first(pair), diags)
            route === nothing && continue      # recorded; the destination stays unfed
            producer = last(route)
            routes = resolve_dest(draft, entry, path, comp, last(pair), diags)
            # The routes' first hops are the immediate children's faces: the wire as declared.
            isempty(routes) || push!(level_wires, first(route) => first(first(routes)))
            for consumer in last.(routes)
                _claim!(draft, consumer, producer, entry, diags)
            end
        end

        # What this level's entries hand up, consumer => (entry, face).
        handed_claims = Dict{Tuple{String,Symbol},Tuple{String,Tuple{String,Symbol}}}()
        for (face, inner) in input_entries
            entry = _entry("input_wires", path, face => inner)
            routes = _fanout(draft, entry, path, comp, inner, diags)
            # A port this level already feeds is fed twice (§6.1). The route is
            # refused here, once, and hands nothing up (D-229). At the root the
            # claims meet in `_claim!`.
            if !isempty(path)
                filter!(routes) do route
                    consumer = last(route)
                    incumbent = haskey(draft.feeds, consumer) ?
                                (draft.claims[consumer], draft.feeds[consumer]) :
                                get(handed_claims, consumer, nothing)
                    if incumbent === nothing
                        handed_claims[consumer] = (entry, (path, Symbol(face)))
                        return true
                    end
                    push!(diags, TwoProducers(path = consumer[1], port = consumer[2],
                                             incumbent = first(incumbent), entry = entry,
                                             incumbent_producer = _terminal(last(incumbent)),
                                             producer = _terminal((path, Symbol(face)))))
                    false
                end
            end
            # Only an entry declared empty is refused here (D-210). One emptied
            # by refusals is recorded already.
            if isempty(routes)
                isempty(_endpoints(inner)) &&
                    push!(diags, UnknownPort(entry = entry, endpoint = :connection,
                                            path = path, port = Symbol(face)))
                continue                       # a route with no consumer registers nothing
            end
            for hop in unique(first.(routes))
                push!(level_wires, (path, Symbol(face)) => hop)
            end
            isempty(path) || continue
            push!(draft.root_inputs, Symbol(face))
            for consumer in last.(routes)
                _claim!(draft, consumer, ("", Symbol(face)), entry, diags)
            end
        end
        for (source, face) in output_entries
            entry = _entry("output_wires", path, source => face)
            route = resolve_source(draft, entry, path, comp, source, diags)
            route === nothing && continue      # recorded; the face registers no row
            push!(draft.out_faces, (path, Symbol(face)) => route)
            push!(level_wires, first(route) => (path, Symbol(face)))
        end
    end
    nothing
end

_entry(method::String, path::String, pair::Pair) =
    "$method at $(_at_path(path)), entry `$(repr(first(pair))) => $(repr(last(pair)))`"

# Design: §6.1.
# An input handed up while also wired is refused in `_walk!`, not here.
"""Record `producer` as feeding `consumer`, or collect a `TwoProducers` if it is fed."""
function _claim!(draft::StructureDraft, consumer, producer, entry::String,
                 diags::Vector{Diagnostic})
    if haskey(draft.feeds, consumer)
        push!(diags, TwoProducers(path = consumer[1], port = consumer[2],
                                 incumbent = draft.claims[consumer], entry = entry,
                                 incumbent_producer = _terminal(draft.feeds[consumer]),
                                 producer = _terminal(producer)))
        return nothing                     # the incumbent keeps the claim
    end
    draft.feeds[consumer] = producer
    draft.claims[consumer] = entry
    nothing
end

# Design: §8.6, §9.7, D-289, D-477.
# A tuple is read as a vector (see `_elements`), so a new model compiles nothing
# here.
"""
Collect into `diags` each way `entries` is no collection of pairs of faces and
endpoints, and return `diags`.
"""
function _check_wire_shape(path::String, declaration::Symbol, @nospecialize(entries),
                           diags::Vector{Diagnostic})
    refuse(reason, @nospecialize(value)) =
        push!(diags, IllegalWireEntry(path = path, declaration = declaration, reason = reason,
                                      spelling = _spelled(value)))
    if entries isa Pair
        refuse(:bare_pair, entries)
    # A string iterates its characters, yet counts as no collection.
    elseif entries isa AbstractString || !applicable(iterate, entries)
        refuse(:not_a_collection, entries)
    else
        for entry in (entries isa Tuple ? _elements(entries) : entries)
            entry isa Pair ?
                _well_formed(declaration, entry) || refuse(:malformed, entry) :
                refuse(:not_a_pair, entry)
        end
    end
    diags
end

"""Whether each side of `entry` is the face, or the path to one, that `declaration` reads there."""
function _well_formed(declaration::Symbol, @nospecialize(entry::Pair))
    source, target = getfield(entry, 1), getfield(entry, 2)
    declaration === :input_wires && target isa Tuple &&
        return source isa Union{Symbol,AbstractString} &&
               all(path -> path isa AbstractString, _elements(target))
    (source isa AbstractString || declaration === :input_wires && source isa Symbol) &&
        (target isa AbstractString || declaration === :output_wires && target isa Symbol)
end

function _spelled(@nospecialize(value))
    text = repr(value; context = :limit => true)
    length(text) > 80 ? first(text, 80) * "…" : text
end

# Design: §8.6, D-511.
"""Collect into `diags` each face name that is no identifier or that is declared twice."""
function _check_face_names(path::String, input_entries, output_entries, diags::Vector{Diagnostic})
    input_names = String[String(face) for (face, _) in input_entries]
    output_names = String[String(face) for (_, face) in output_entries]
    for (declaration, declared_names) in ((:input_wires, input_names), (:output_wires, output_names)),
        n in declared_names
        is_identifier(n) ||
            push!(diags, IllegalName(path = path, site = :face, name = n, declaration = declaration))
    end
    names = vcat(input_names, output_names)
    allunique(names) ||
        push!(diags, FaceNameCollision(path = path, site = :assembly,
                                      faces = unique(n for n in names
                                                     if count(==(n), names) > 1)))
    nothing
end

# Design: §8.2, §8.6, D-210, D-437.
"""Collect into `diags` the keys a primitive root's `u_types` and `y_types` share."""
function _check_root_faces(@nospecialize(comp), diags::Vector{Diagnostic})
    output_names = keys(_contract(y_types, comp))
    duplicates = [String(n) for n in keys(_contract(u_types, comp)) if n in output_names]
    isempty(duplicates) ||
        push!(diags, FaceNameCollision(path = "", faces = duplicates, site = :root))
    nothing
end

# --- the grid arithmetic (§9.2, D-465) ------------------------------------------
# Shared by the trial binding and deployment.jl's `bind_schedule` and
# `_lattice`, so the two cannot drift apart.

"""`value` as an `Int` where it is whole and fits, else `nothing`."""
_as_int(value::Rational) =
    denominator(value) == 1 && typemin(Int) ≤ numerator(value) ≤ typemax(Int) ?
    Int(numerator(value)) : nothing

const PRIME_DIVISOR_CAP = 2^20
# The loop condition is the square's, written so it cannot wrap.
"""
The `(prime, power)` pairs of `integer` by trial division, a cofactor at or
above `PRIME_DIVISOR_CAP` squared left whole and maybe composite.
"""
function _prime_powers(integer::Int)
    powers = Tuple{Int,Int}[]
    cofactor, divisor = integer, 2
    while divisor ≤ PRIME_DIVISOR_CAP && divisor ≤ cofactor ÷ divisor
        if cofactor % divisor == 0
            power = 0
            while cofactor % divisor == 0; cofactor ÷= divisor; power += 1 end
            push!(powers, (divisor, power))
        end
        divisor += 1
    end
    cofactor > 1 && push!(powers, (cofactor, 1))
    powers
end

# Design: §9.2, D-459.
# An unfactored cofactor may be composite, its primes in different entries, so
# any shared factor supplies it. It divides the lcm of the pool's denominators,
# so some entry always does.
"""Whether a pool entry's denominator supplies the grid's factor `prime^power`."""
_supplies(pool_denominator::Int, prime::Int, power::Int) =
    _unfactored(prime) ? gcd(pool_denominator, prime) > 1 :
                                  pool_denominator % prime^power == 0

# Design: §9.2, D-187, D-465, D-466.
# Never throws on a built structure, since its trial binding fit the gcd and
# every anchor's count at it, and each factor is at most one of those counts.
"""
The grid attribution of `anchors`, their constraint pool with each entry's
refinement factor, and the prime attribution of the pool's gcd.
"""
function _grid_report(anchors::Vector{Anchor})
    entry_kinds, entry_values, anchor_indices = Symbol[], Rational{Int}[], Int[]
    for (k, anchor) in enumerate(anchors)
        push!(entry_kinds, :period); push!(entry_values, anchor.Δt); push!(anchor_indices, k)
    end
    for (k, anchor) in enumerate(anchors)
        anchor.τ == 0 && continue
        push!(entry_kinds, :offset); push!(entry_values, anchor.τ); push!(anchor_indices, k)
    end
    isempty(entry_values) &&
        return GridReport(GridEntry[], nothing,
                          Vector{@NamedTuple{prime::Int, power::Int, suppliers::Vector{Int}}}())
    admissible = reduce(gcd, entry_values)
    pool = GridEntry[]
    for i in eachindex(entry_values)
        # A singleton pool's factor is 1, as the empty reduction has no value.
        partial = length(entry_values) == 1 ? admissible :
            reduce(gcd, (entry_values[j] for j in eachindex(entry_values) if j != i))
        factor = _as_int(partial / admissible)
        factor === nothing && throw(InternalInvariant(
            "leave-one-out factor $(partial / admissible) is not an integer: " *
            "gcd(pool) divides every partial gcd"))
        alternatives = Rational{Int}[]
        if entry_kinds[i] === :offset && factor > 1
            # τ's neighbours on the grid the rest of the pool supports, below
            # the anchor's period and within `Int` (D-459). Each is a product,
            # since a sum could fail in an intermediate product.
            τ, Δt_anchor = entry_values[i], anchors[anchor_indices[i]].Δt
            lower_index = _exact_or_nothing(() -> floor(Int, τ / partial))
            if lower_index !== nothing
                lower = _exact_or_nothing(() -> lower_index * partial)
                upper = _exact_or_nothing(
                    () -> Base.Checked.checked_add(lower_index, 1) * partial)
                lower === nothing || push!(alternatives, lower)
                upper !== nothing && upper < Δt_anchor && push!(alternatives, upper)
            end
        end
        anchor = anchors[anchor_indices[i]]
        push!(pool, GridEntry(entry_kinds[i], entry_values[i], anchor.scope, anchor.key,
                              factor, alternatives))
    end
    primes = [(prime = prime, power = power,
               suppliers = [i for i in eachindex(entry_values)
                            if _supplies(denominator(entry_values[i]), prime, power)])
              for (prime, power) in _prime_powers(denominator(admissible))]
    GridReport(pool, admissible, primes)
end

# Design: §9.2.
# Each division runs in `Int128`, as `_lattice`'s do, so a count past `Int` is
# `nothing`, never an `OverflowError`.
"""The anchor's period and offset in base ticks, each `nothing` where not a whole `Int`."""
_anchor_counts(anchor::Anchor, Δt_base::Rational{Int}) =
    (_as_int(Rational{Int128}(anchor.Δt) / Δt_base),
     _as_int(Rational{Int128}(anchor.τ) / Δt_base))

# Design: §9.2.
# The anchors' counts start with anchor 0's `(1, 0)`.
"""One timing's `(D₀, Φ₀)` in base ticks, throwing `OverflowError` past `Int`."""
function _timing_counts(timing::Timing, D_anchors::Vector{Int}, Φ_anchors::Vector{Int})
    D_anchor, Φ_anchor = D_anchors[timing.anchor + 1], Φ_anchors[timing.anchor + 1]
    (Base.Checked.checked_mul(timing.D, D_anchor),
     Base.Checked.checked_add(Φ_anchor, Base.Checked.checked_mul(timing.Φ, D_anchor)))
end

# Design: §10.5, D-445.
"""
The last frame index whose positions fit an `Int`, below 1 where no frame fits,
from the frame and the base tick in `Δt_unit` and the components' divisors.
"""
_max_frame(frame::Int128, base::Int128, tick_divisors) =
    fld(Int128(typemax(Int)) - maximum(Int128, tick_divisors; init = Int128(0)) * base, frame)

# Design: §9.2, D-465.
# The count runs in `Int128`, each factor at most `typemax(Int)`.
"""
The link of `chain` that composed a count past `limit`, the anchor's own entry
or the first `Relative` link below the anchor.
"""
function _composing_link(chain::Vector{RateLink}, D_anchor::Int, limit::Int)
    anchor_index = something(findlast(link -> link.entry isa Absolute, chain), 0)
    running = Int128(D_anchor)
    anchor_index > 0 && running > limit && return chain[anchor_index]
    for link in chain[anchor_index+1:end]
        running *= link.entry.D
        running > limit && return link
    end
    throw(InternalInvariant("no link of the chain composes a count past $limit"))
end

# Design: §9.1, §9.2, D-465.
# Skipped after any `RatesViolation`, since a faulty `Absolute` still pushes an
# anchor, a zero period among them.
"""
Collect into `diags` a `:range` violation on each entry whose count leaves `Int`
when the structure binds at `Δt_frame = Δt_base = gcd(pool)`.
"""
function _check_trial_binding(draft::StructureDraft, diags::Vector{Diagnostic})
    any(d -> d isa RatesViolation, diags) && return nothing
    # One refusal per entry, as the fold refuses its own `:range` (D-459).
    refuse(link::RateLink) =
        any(d -> d isa RatesViolation && d.path == link.scope && d.key === link.key &&
                 d.reason === :range, diags) ||
        push!(diags, RatesViolation(path = link.scope, reason = :range, key = link.key,
                                    value = link.entry))
    # An anchor's entry is a link on the chain of everything below it.
    chains = [draft.rates; draft.scope_rates]
    anchor_link(anchor::Anchor) =
        first(link for chain in chains for link in chain
              if link.scope == anchor.scope && link.key === anchor.key)

    pool = [[anchor.Δt for anchor in draft.anchors];
            [anchor.τ for anchor in draft.anchors if anchor.τ != 0]]
    Δt_base = isempty(pool) ? 1//1 : _exact_or_nothing(() -> reduce(gcd, pool))
    if Δt_base === nothing
        foreach(anchor -> refuse(anchor_link(anchor)), draft.anchors)
        return nothing
    end
    # Anchor 0 is the base grid itself.
    D_anchors, Φ_anchors, counted = [1], [0], [true]
    for anchor in draft.anchors
        D, Φ = _anchor_counts(anchor, Δt_base)
        formed = D !== nothing && Φ !== nothing
        formed || refuse(anchor_link(anchor))
        push!(D_anchors, something(D, 1)); push!(Φ_anchors, something(Φ, 0)); push!(counted, formed)
    end
    # A row's divisor, or `nothing` where it leaves `Int` or its anchor did. The
    # count of a sound composition keeps `Φ₀ < D₀`, so only a divisor overflows.
    function tick_divisor(timing::Timing, chain::Vector{RateLink})
        counted[timing.anchor + 1] || return nothing
        counts = _exact_or_nothing(() -> _timing_counts(timing, D_anchors, Φ_anchors))
        counts === nothing && refuse(_composing_link(chain, D_anchors[timing.anchor + 1], typemax(Int)))
        counts === nothing ? nothing : first(counts)
    end
    discrete = [ci for ci in eachindex(draft.paths) if draft.tiers[ci] === DISCRETE]
    tick_divisors = [tick_divisor(draft.timings[ci], draft.rates[ci]) for ci in discrete]
    scope_divisors = [tick_divisor(scope.timing, chain)
                      for (scope, chain) in zip(draft.scopes, draft.scope_rates)]
    all(counted) && !any(isnothing, tick_divisors) && !any(isnothing, scope_divisors) ||
        return nothing
    # The frame margin at one unit each, over the components' divisors alone, as
    # `_lattice` reads it.
    _max_frame(Int128(1), Int128(1), tick_divisors) ≥ 1 && return nothing
    largest = maximum(tick_divisors)
    for (ci, D) in zip(discrete, tick_divisors)
        D == largest || continue
        refuse(_composing_link(draft.rates[ci], D_anchors[draft.timings[ci].anchor + 1], largest - 1))
    end
    nothing
end

# --- the wiring's resolution (§9.2, §13.7, D-289, D-315) ----------------------

# A linear search, since the rows are few and nothing here runs in the loop.
"""The index of the level row at `path`, `nothing` at a primitive's path but the root's."""
_level_index(structure::Structure, path::String) =
    findfirst(level -> level.path == path, structure.levels)

"""The index of the level row declaring the child at `path`, `nothing` at the root."""
_parent_index(structure::Structure, path::String) =
    findfirst(level -> any(child -> _join(level.path, child.segment) == path, level.children),
              structure.levels)

"""The producer of the wire `level` declares into `face`, or `nothing`."""
function _wire_into(level::LevelEntry, face::Tuple{String,Symbol})
    row = findfirst(wire -> last(wire) == face, level.wires)
    row === nothing ? nothing : first(level.wires[row])
end

_boundary_inputs(level::LevelEntry) =
    unique(Symbol[last(producer) for (producer, _) in level.wires if first(producer) == level.path])
_boundary_outputs(level::LevelEntry) =
    Symbol[last(consumer) for (_, consumer) in level.wires if first(consumer) == level.path]

# Design: §9.2, D-315.
"""
The producer `(path, port)` of `face` at any level, `("", face)` for a root
input, or `face` itself where no wire feeds it.
"""
function terminal_producer(structure::Structure, face::Tuple{String,Symbol})
    path = first(face)
    k = _level_index(structure, path)
    producer = k === nothing ? nothing : _wire_into(structure.levels[k], face)
    if producer === nothing
        k = _parent_index(structure, path)
        k === nothing && return face
        producer = _wire_into(structure.levels[k], face)
        producer === nothing && return face
    end
    while true
        producer_path = first(producer)
        if producer_path == structure.levels[k].path
            isempty(producer_path) && return producer       # a root input
            k = _parent_index(structure, producer_path)
        else
            k = _level_index(structure, producer_path)
            k === nothing && return producer                # a primitive's port
        end
        producer = _wire_into(structure.levels[k], producer)
    end
end

# Design: §13.7, D-315.
"""
The routes of `face` at any level, each its hops `(path, face)` in order, one to
an output face's producer or one per consumer of an input face.
"""
function face_routes(structure::Structure, face::Tuple{String,Symbol})
    k = _level_index(structure, first(face))
    # A row with no children is a primitive root's: an assembly with no
    # children declares no face.
    (k === nothing || isempty(structure.levels[k].children)) && return [[face]]
    level = structure.levels[k]
    producer = _wire_into(level, face)
    producer === nothing || return _routes_behind(structure, producer)
    routes = Vector{Tuple{String,Symbol}}[]
    for (wire_producer, consumer) in level.wires
        wire_producer == face && append!(routes, _routes_behind(structure, consumer))
    end
    routes
end

"""The routes through `hop`, a child's face, each led by the hop."""
_routes_behind(structure::Structure, hop::Tuple{String,Symbol}) =
    _level_index(structure, first(hop)) === nothing ? [[hop]] :
        [pushfirst!(route, hop) for route in face_routes(structure, hop)]

# --- the service walk (§13.3, D-414) --------------------------------------------

# Design: §13.3, D-414.
"""
The component `path` names from `level`, the component at `base`, or `nothing`
with the refusal collected in `diags` against `entry`.
"""
function resolve_authored(entry::String, base::String, @nospecialize(level), path::AbstractString,
                          structure::Structure, diags::Vector{Diagnostic})
    isempty(path) && return level
    segments = String.(split(path, '/'))
    here, here_path, i = level, base, 1
    while i ≤ length(segments)
        # A primitive has no level row below the root, and a component field of
        # one is inert (§8.5, `ClassUnreadable.holds_components`).
        row = _level_index(structure, here_path)
        if row === nothing
            push!(diags, PathResolution(entry = entry, spelling = String(path),
                                       reason = :unknown_child, owner = _at_path(here_path),
                                       segment = segments[i]))
            return nothing
        end
        kids = structure.levels[row].children
        child_index = findfirst(kid -> kid.segment == segments[i], kids)
        child_index === nothing && i < length(segments) &&
            (child_index =
                 findfirst(kid -> kid.segment == segments[i] * "/" * segments[i + 1], kids))
        if child_index === nothing
            push!(diags, PathResolution(entry = entry, spelling = String(path),
                                       reason = :unknown_child, owner = _at_path(here_path),
                                       segment = segments[i],
                                       candidates = String[kid.segment for kid in kids]))
            return nothing
        end
        child = kids[child_index]
        i += count(==('/'), child.segment) + 1      # a matched pair consumes two segments
        here, here_path = child.instance, _join(here_path, child.segment)
    end
    here
end
