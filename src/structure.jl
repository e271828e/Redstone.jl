# The structure step (§9.1, D-261): the walk that turns the component tree into
# a `Structure`, and the reads over one. The row types and `Structure`, endpoint
# resolution over the rows walked so far, the flatten pass with its sample-time
# fold, the grid arithmetic with the trial binding (D-465), the wiring's
# resolution (D-315) and the service walk (D-414).
# The declarations it reads are `assembly.jl`'s.

# --- the rows (§9.1, D-315) ---------------------------------------------------

"""One end of a wire, a path and the face or port it names there."""
const Hop = Tuple{String,Symbol}

# Design: §9.1, D-253.
"""One `sample_times` link, the declaring scope's path, the key and the value under it."""
const RateLink = @NamedTuple{scope::String, key::Symbol, entry::Union{Relative,Absolute}}

# Design: §9.1.
"""
The sample-time fold's value for a scope or a component, its anchor, 0 for the
base grid, and its divisor and phase in that anchor's ticks.
"""
const Timing = @NamedTuple{anchor::Int, D::Int, Φ::Int}

"""
One keyed scope, the assembly a `sample_times` key names, the links to it, its
own last, and its timing.
"""
const RateScope = @NamedTuple{path::String, key::Symbol, rates::Vector{RateLink}, timing::Timing}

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
"""One primitive, its declarations, its tier, its `sample_times` links and its timing."""
struct ComponentEntry
    path::String
    instance::AbstractComponent
    declared::Declared
    tier::Tier
    rates::Vector{RateLink}
    timing::Timing
end

# Design: §9.1, D-315.
# `wires` holds the `local_wires` pairs, then the `input_wires` ones, then the
# `output_wires` ones, and an input entry fanning out is one pair per target.
"""One assembly of the structure, its children and the one-level wires it declares."""
struct LevelEntry
    path::String                # "" for the root
    instance::AbstractComponent
    children::Vector{Child}
    wires::Vector{Pair{Hop,Hop}}   # producer => consumer
end

# Design: §9.1, §11.3, §13.3, D-210, D-253, D-261, D-315.
# The walk fills one, `build` adds the `root_types` its wire check fixes, and
# nothing changes it after.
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
  names, with its path, the key, the `sample_times` entries met on the way down
  to it and the timing the build derived for it.
- `root_inputs`: the [root inputs](@ref g-root-input), in order.
- `root_types`: the types the wire check fixed for the root inputs, in order.
- `levels`: one entry per assembly, in pre-order with the root first, holding
  its children and the wires it declares.

A primitive root's `levels` entry has no children and no wires.

Its other fields index these rows, the components and the assemblies by path and
the wires by the [face](@ref g-face) each one feeds.
"""
struct Structure
    components::Vector{ComponentEntry}     # in walk order; the index is `ci` everywhere
    anchors::Vector{Anchor}                # anchors 1…K
    scopes::Vector{RateScope}              # one row per keyed assembly, in walk order
    root_inputs::Vector{Symbol}            # root input faces, in order
    root_types::Vector{Type}               # per root input: the type the wire pass fixed (D-236, D-261)
    levels::Vector{LevelEntry}             # one per assembly, in walk pre-order, the root first (D-315)
    component_index::Dict{String,Int}      # path => its place in `components`
    level_index::Dict{String,Int}          # path => its place in `levels`
    feeds::Dict{Hop,Hop}                   # consumer => producer, every level's wires: one level alone wires a hop (D-207)
end

Structure() = Structure(ComponentEntry[], Anchor[], RateScope[], Symbol[], Type[], LevelEntry[],
                        Dict{String,Int}(), Dict{String,Int}(), Dict{Hop,Hop}())

"""The index of the primitive at `path`, `nothing` where no primitive stands there."""
_component_index(structure::Structure, path::AbstractString) =
    get(structure.component_index, path, nothing)

function index_of(structure::Structure, path::String)
    ci = _component_index(structure, path)
    ci === nothing && throw(InternalInvariant("no component at path `$path`"))
    ci
end

# --- endpoint resolution (§8.6, D-172) ----------------------------------------

# Design: §13.1, D-229, D-437.
"""
The hop the endpoint `path` spells on its `wanted` side, `:producer` or
`:consumer`, or `nothing` with the refusal collected in `diags`.
"""
function resolve_endpoint(structure::Structure, entry::String, base::String,
                          @nospecialize(assembly), path::AbstractString, wanted::Symbol,
                          diags::Vector{Diagnostic})
    resolved = resolve_terminal(entry, base, assembly, path, diags)
    resolved === nothing && return nothing
    comp, comp_path, name = resolved
    faces, other_faces = wanted === :producer ? (output_faces, input_faces) :
                                                (input_faces, output_faces)
    if name !== nothing && String(name) in faces(comp)
        # Children are walked before wires, so an output face of theirs that
        # nothing feeds was refused there, once.
        refused = wanted === :producer && haskey(structure.level_index, comp_path) &&
                  !haskey(structure.feeds, (comp_path, name))
        return refused ? nothing : (comp_path, name)
    end
    if name !== nothing && String(name) in other_faces(comp)
        push!(diags, FaceDirectionConflict(entry = entry, path = comp_path,
                                          spelling = String(path),
                                          found = wanted === :producer ? :input : :output,
                                          wanted = wanted))
        return nothing
    end
    push!(diags, UnknownPort(entry = entry,
                            endpoint = wanted === :producer ? :source : :destination,
                            path = comp_path, spelling = String(path), port = name,
                            candidates = Symbol.(name === nothing ? faces(comp) :
                                                 vcat(input_faces(comp), output_faces(comp)))))
    nothing
end

_endpoints(inner::AbstractString) = (inner,)
_endpoints(inner::Tuple) = inner

# --- the sample-time fold (§6.3, §8.7, §9.1, D-478) ---------------------------

# Design: §6.3, §8.7, §9.1, §13.1.
"""Collect into `diags` every constraint a scope's `sample_times` breaks."""
function _check_sample_times(path::String, rate_decl, kids::Vector{Child},
                             diags::Vector{Diagnostic})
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
        any(kid -> kid.segment == String(key) || kid.field === key, kids) ||
            record_violation(:unknown_child; key = key,
                             candidates = String[kid.segment for kid in kids])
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
function _child_scope(structure::Structure, path::String, rate_decl, kid::Child, scope::Timing,
                      diags::Vector{Diagnostic})
    hit = _rate_entry(rate_decl, kid.segment, kid.field)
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
                                 structure.anchors)
        if anchor_index === nothing
            push!(structure.anchors, Anchor(rate.Δt, rate.τ, path, key))
            anchor_index = length(structure.anchors)
        end
        Timing((anchor_index, 1, 0)), link
    end
end

# --- the walk (§6.1, §9.1) ------------------------------------------------------

# Design: §6.1, §9.1, D-208.
"""
The `Structure` of the tree at `root`, its `root_types` still empty, collecting
violations into `diags` and throwing only the fail-fast ones.
"""
Base.@nospecializeinfer function flatten_tree(@nospecialize(root), diags::Vector{Diagnostic})
    structure = Structure()
    # The root scope is anchor 0, with no link above it and none of its own. The
    # memos are bound around the walk alone, since the loop below reads none.
    with(WALK_FACES => IdDict{Any,Tuple{Vector{String},Vector{String}}}(),
         WALK_CHILDREN => IdDict{Any,Vector{Child}}()) do
        _walk!(structure, "", root, Timing((0, 1, 0)), RateLink[], nothing, diags)
    end

    for entry in structure.components
        # A primitive root's inputs are the root inputs, which no wire feeds.
        isempty(entry.path) && continue
        for (face, declared) in pairs(declared_at(u_types, entry.declared, CONTINUOUS))
            handed = _unfed_chain(structure.feeds, (entry.path, face))
            handed === nothing ||
                push!(diags, UnconnectedInput(path = entry.path, face = face,
                                             declared = declared, handed = handed))
        end
    end
    structure
end

# Design: §6.1, §9.1.
"""
The faces `input_wires` entries handed `consumer` up through, innermost first,
where nothing feeds the last, or `nothing` where `consumer` is fed.
"""
function _unfed_chain(feeds::Dict{Hop,Hop}, consumer::Hop)
    handed = Hop[]
    while haskey(feeds, consumer)
        producer = feeds[consumer]
        # A producer that is not the consumer's own assembly is a sibling, whose
        # wire is recorded only where it is fed (see `resolve_endpoint`).
        (isempty(first(producer)) || !startswith(first(consumer), first(producer) * "/")) &&
            return nothing
        push!(handed, producer)
        consumer = producer
    end
    handed
end

# Design: §9.7, D-289.
# A closure created per component never captures a local holding the instance,
# since a closure is a type per type of what it captures. It captures the
# `@nospecialize` argument, or reads the instance off an entry.
"""
Walk `comp` at `path` into `structure`, `chain` the links above it, outermost first,
and `link` its own or `nothing`, returning a primitive's tier or `nothing`.
"""
Base.@nospecializeinfer function _walk!(structure::Structure, path::String,
                                        @nospecialize(comp), scope::Timing,
                                        chain::Vector{RateLink}, link::Union{Nothing,RateLink},
                                        diags::Vector{Diagnostic})
    # The forgotten import first, since `classify` would throw a misleading
    # `ClassUnreadable` off the empty declaration set (§8.1, D-246).
    foreign = foreign_declarations(comp)
    isempty(foreign) || throw(DiagnosticError(DeclarationShadowed(
        path = path, names = foreign,
        parent_module = string(parentmodule(typeof(comp))))))
    leaves = defined_names(LEAF_FAMILY, comp)
    if classify(path, comp, leaves) === PRIMITIVE
        # Under the component frame, where the path is known (§13.2, D-248).
        return at_component(path) do
            declared = Declared(leaves, comp)
            # The store-form check gates the rest, since the tier classifier
            # reads `(;)` as a store (§8.2).
            tier = nothing
            if check_store_form(path, declared, diags)
                tier = classify_tier(path, comp, declared, diags)
                check_stores(path, declared, diags)
                check_contract_names(path, declared, diags)
            end
            # A refused primitive's `CONTINUOUS` is read by nothing: the walk's
            # diagnostics throw first.
            push!(structure.components,
                  ComponentEntry(path, comp, declared, something(tier, CONTINUOUS),
                                 _extend(chain, link), scope))
            structure.component_index[path] = length(structure.components)
            WALK_FACES[][comp] = (_contract_faces(declared.ins, :u), _contract_faces(declared.outs, :y))
            # A root's `u_types` keys are its root inputs (§8.6, §11.3, D-208).
            if isempty(path)
                _check_root_faces(declared, diags)
                # A bare `u_types` is the root input `u` (D-437).
                append!(structure.root_inputs, keys(_keyed(declared.ins, :u)))
                _enter_level!(structure, path, comp, Child[])   # it has a row, though no level
            end
            tier
        end
    end
    at_component(path) do
        below = _extend(chain, link)
        link === nothing ||
            push!(structure.scopes,
                  RateScope((path = path, key = link.key, rates = below, timing = scope)))
        rate_decl = invoke_declaration(sample_times, comp)
        kids = _children(path, comp)
        # The one place a level is entered, ahead of its children: pre-order.
        level_wires = _enter_level!(structure, path, comp, kids)
        _check_sample_times(path, rate_decl, kids, diags)
        for kid in kids
            kid_scope, kid_link = _child_scope(structure, path, rate_decl, kid, scope, diags)
            tier = _walk!(structure, _join(path, kid.segment), kid.instance, kid_scope, below,
                          kid_link, diags)
            # A key on a continuous child is refused (§8.7).
            kid_link !== nothing && tier === CONTINUOUS &&
                push!(diags, RatesViolation(path = path, reason = :continuous_child,
                                           key = Symbol(kid.segment)))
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
        WALK_FACES[][comp] = (String[String(f) for (f, _) in input_entries],
                              String[String(f) for (_, f) in output_entries])
        _check_face_names(path, input_entries, output_entries, diags)

        # A refused endpoint is recorded, and its wire leaves the consumer unfed.
        wired = Dict{Hop,Tuple{String,Hop}}()    # consumer => its entry and producer
        for (source, destination) in local_entries
            entry = _entry("local_wires", path, source => destination)
            producer = resolve_endpoint(structure, entry, path, comp, source, :producer, diags)
            producer === nothing && continue
            consumer = resolve_endpoint(structure, entry, path, comp, destination, :consumer,
                                        diags)
            consumer === nothing ||
                _wire!(structure, level_wires, wired, producer, consumer, entry, diags)
        end
        for (face, inner) in input_entries
            entry = _entry("input_wires", path, face => inner)
            endpoints = _endpoints(inner)
            isempty(endpoints) &&                 # an entry declared empty (D-210)
                push!(diags, UnknownPort(entry = entry, endpoint = :connection,
                                        path = path, port = Symbol(face)))
            isempty(path) && push!(structure.root_inputs, Symbol(face))
            for endpoint in endpoints
                consumer = resolve_endpoint(structure, entry, path, comp, endpoint, :consumer,
                                            diags)
                consumer === nothing ||
                    _wire!(structure, level_wires, wired, (path, Symbol(face)), consumer, entry,
                           diags)
            end
        end
        for (source, face) in output_entries
            entry = _entry("output_wires", path, source => face)
            producer = resolve_endpoint(structure, entry, path, comp, source, :producer, diags)
            producer === nothing && continue
            # A face declared twice is refused by its name alone, above.
            push!(level_wires, producer => (path, Symbol(face)))
            structure.feeds[(path, Symbol(face))] = producer
        end
    end
    nothing
end

"""Enter the level row of `comp` at `path`, and return its wires, yet to be declared."""
function _enter_level!(structure::Structure, path::String, @nospecialize(comp),
                       kids::Vector{Child})
    push!(structure.levels, LevelEntry(path, comp, kids, Pair{Hop,Hop}[]))
    structure.level_index[path] = length(structure.levels)
    last(structure.levels).wires
end

_entry(method::String, path::String, pair::Pair) =
    "$method at $(_at_path(path)), entry `$(repr(first(pair))) => $(repr(last(pair)))`"

# Design: §6.1, D-207.
# `wired` holds this level's wires alone: endpoints reach one level, so no other
# level wires the same hop.
"""
Record the wire `producer => consumer` that `entry` declares, or collect a
`TwoProducers` if the level feeds `consumer` already.
"""
function _wire!(structure::Structure, level_wires::Vector{Pair{Hop,Hop}},
                wired::Dict{Hop,Tuple{String,Hop}}, producer::Hop, consumer::Hop,
                entry::String, diags::Vector{Diagnostic})
    if haskey(wired, consumer)
        incumbent, incumbent_producer = wired[consumer]
        push!(diags, TwoProducers(path = consumer[1], port = consumer[2],
                                 incumbent = incumbent, entry = entry,
                                 incumbent_producer = _terminal(incumbent_producer),
                                 producer = _terminal(producer)))
        return nothing                     # the incumbent keeps the consumer
    end
    wired[consumer] = (entry, producer)
    structure.feeds[consumer] = producer
    push!(level_wires, producer => consumer)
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
function _check_root_faces(declared::Declared, diags::Vector{Diagnostic})
    duplicates = intersect(_contract_faces(declared.ins, :u), _contract_faces(declared.outs, :y))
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
function _check_trial_binding(structure::Structure, diags::Vector{Diagnostic})
    any(d -> d isa RatesViolation, diags) && return nothing
    # One refusal per entry, as the fold refuses its own `:range` (D-459).
    refuse(link::RateLink) =
        any(d -> d isa RatesViolation && d.path == link.scope && d.key === link.key &&
                 d.reason === :range, diags) ||
        push!(diags, RatesViolation(path = link.scope, reason = :range, key = link.key,
                                    value = link.entry))
    # An anchor's entry is a link on the chain of everything below it.
    chains = [[entry.rates for entry in structure.components];
              [scope.rates for scope in structure.scopes]]
    anchor_link(anchor::Anchor) =
        first(link for chain in chains for link in chain
              if link.scope == anchor.scope && link.key === anchor.key)

    pool = [[anchor.Δt for anchor in structure.anchors];
            [anchor.τ for anchor in structure.anchors if anchor.τ != 0]]
    Δt_base = isempty(pool) ? 1//1 : _exact_or_nothing(() -> reduce(gcd, pool))
    if Δt_base === nothing
        foreach(anchor -> refuse(anchor_link(anchor)), structure.anchors)
        return nothing
    end
    # Anchor 0 is the base grid itself.
    D_anchors, Φ_anchors, counted = [1], [0], [true]
    for anchor in structure.anchors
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
    discrete = filter(entry -> entry.tier === DISCRETE, structure.components)
    tick_divisors = [tick_divisor(entry.timing, entry.rates) for entry in discrete]
    scope_divisors = [tick_divisor(scope.timing, scope.rates) for scope in structure.scopes]
    all(counted) && !any(isnothing, tick_divisors) && !any(isnothing, scope_divisors) ||
        return nothing
    # The frame margin at one unit each, over the components' divisors alone, as
    # `_lattice` reads it.
    _max_frame(Int128(1), Int128(1), tick_divisors) ≥ 1 && return nothing
    largest = maximum(tick_divisors)
    for (entry, D) in zip(discrete, tick_divisors)
        D == largest || continue
        refuse(_composing_link(entry.rates, D_anchors[entry.timing.anchor + 1], largest - 1))
    end
    nothing
end

# --- the wiring's resolution (§9.2, §13.7, D-289, D-315) ----------------------

"""The index of the level row at `path`, `nothing` at a primitive's path but the root's."""
_level_index(structure::Structure, path::String) = get(structure.level_index, path, nothing)

_boundary_inputs(level::LevelEntry) =
    unique(Symbol[last(producer) for (producer, _) in level.wires if first(producer) == level.path])
_boundary_outputs(level::LevelEntry) =
    Symbol[last(consumer) for (_, consumer) in level.wires if first(consumer) == level.path]

# Design: §9.2, D-315.
"""
The producer `(path, port)` of `face` at any level, `("", face)` for a root
input, or `face` itself where no wire feeds it.
"""
function terminal_producer(structure::Structure, face::Hop)
    while haskey(structure.feeds, face)
        face = structure.feeds[face]
        haskey(structure.level_index, first(face)) || return face     # a primitive's port
    end
    face
end

# Design: §13.7, D-315.
"""
The routes of `face` at any level, each its hops `(path, face)` in order, one to
an output face's producer or one per consumer of an input face.
"""
function face_routes(structure::Structure, face::Hop)
    k = _level_index(structure, first(face))
    # A row with no children is a primitive root's: an assembly with no
    # children declares no face.
    (k === nothing || isempty(structure.levels[k].children)) && return [[face]]
    # The level's own wires, since `feeds` also holds the enclosing level's wire
    # into an input face.
    routes = Vector{Hop}[]
    for (producer, consumer) in structure.levels[k].wires
        face == producer || face == consumer || continue
        hop = face == producer ? consumer : producer
        for route in face_routes(structure, hop)
            push!(routes, first(route) == hop ? route : pushfirst!(route, hop))
        end
    end
    routes
end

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
