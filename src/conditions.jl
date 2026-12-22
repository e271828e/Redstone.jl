# The condition algebra and its resolution (§14.1–§14.3, §14.6). This file
# holds the node types the condition methods build, the collecting pass that
# checks a tree against a `Build`, and the plan `apply!` writes (§14.4).
# Resolution finishes before anything is written.

# --- the four node kinds (§14.2, §14.6) ---------------------------------------

# Design: §14.2, §14.6, Appendix B.
"""
    ConditionNode

The abstract type of the four [condition](@ref g-condition) nodes, the type
every combinator takes.

A condition is a tree of nodes. [`set`](@ref) returns its leaf, a
[`Fragment`](@ref). [`at`](@ref) returns a [`Scoped`](@ref), [`combine`](@ref) a
[`Combined`](@ref) and [`override`](@ref) an [`Override`](@ref). `at`, `combine`
and `override` take any `ConditionNode`. A service such as [`init!`](@ref) takes
the root node and resolves the tree against its build.
"""
abstract type ConditionNode end

# Design: §14.2, Appendix B.
"""
    Fragment

The [condition](@ref g-condition) node that sets values at one authoring level,
in that level's own vocabulary.

[`set`](@ref) returns it as the leaf of a condition, and [`at`](@ref),
[`combine`](@ref) and [`override`](@ref) take it. It holds the four
payloads `set` was given. The `x`, `s` and `m` payloads name
the declared state and modes of the [component](@ref g-component) at the
authoring level, and the `u` payload names that level's own input
[faces](@ref g-face). It holds no path, since addressing a child is `at`'s job
alone.

See also [`ConditionNode`](@ref).
"""
struct Fragment <: ConditionNode
    x::Any
    s::Any
    m::Any
    u::Any
end

# Design: §14.2, §14.3, Appendix B.
"""
    Scoped

The [condition](@ref g-condition) node that holds another node under a path
prefix, stored and not yet applied.

[`at`](@ref) returns it from a node of a condition, and `at`, [`combine`](@ref)
and [`override`](@ref) take it. It holds the prefix and the node `at` was given.
The paths join when a service resolves the condition against its build.

See also [`ConditionNode`](@ref).
"""
struct Scoped <: ConditionNode
    prefix::String
    node::ConditionNode
end

# Design: §14.2, Appendix B.
"""
    Combined

The [condition](@ref g-condition) node that collects sibling nodes
symmetrically, each leaf set by at most one.

[`combine`](@ref) returns it, and [`at`](@ref), `combine` and
[`override`](@ref) take it as a node of a condition. It holds the nodes in the
order given, an order that matters only to diagnostics.

See also [`ConditionNode`](@ref).
"""
struct Combined <: ConditionNode
    nodes::Vector{ConditionNode}
end

# Design: §14.6, Appendix B.
"""
    Override

The [condition](@ref g-condition) node that layers nodes in order, the last
layer winning on a shared leaf.

[`override`](@ref) returns it, and [`at`](@ref), [`combine`](@ref) and
`override` take it as a node of a condition. It holds the layers, the base first
and each patch after it.

See also [`ConditionNode`](@ref).
"""
struct Override <: ConditionNode
    layers::Vector{ConditionNode}
end

# Design: §8.1, §14.2, Appendix B, D-246.
"""
    condition(c; kw...) -> ConditionNode

Return the [component](@ref g-component)'s own [condition](@ref g-condition),
built from keywords in its own vocabulary.

A component type ships its condition as a method of this function,
`condition(c::C; kw...) = set(…)`. A parent component calls its children's
`condition` methods under [`at`](@ref) and collects them with
[`combine`](@ref), as in
`combine(at("engine", condition(sys.engine; n_eng)), …)`.

A model package extends `condition` through `import Redstone: condition`, as it
extends the declaration functions. There is no fallback method, so a child type
without one fails at its parent's call as a `MethodError` naming it. A parent in
another package calling a method written to a package-local `condition` fails
the same way, and no earlier check catches it. Within one package the local
function works.
"""
function condition end

# Design: §14.1, §14.2, Appendix B.
"""
    set(; x = (;), s = (;), m = (;), u = (;)) -> Fragment

Return the leaf of a [condition](@ref g-condition), setting values on the
[component](@ref g-component) it is authored for.

Each payload is a `NamedTuple` in the vocabulary of the component at the
authoring level, and names none of its children. A
[bare store](@ref g-bare-store) has the field `x`, `s` or `m`. A bare payload
names it, as in `set(x = 1.0)` for `set(x = (x = 1.0,))`. [`at`](@ref) scopes a
leaf to a child, and [`combine`](@ref) and [`override`](@ref) compose leaves.

A condition sets state, modes and [root inputs](@ref g-root-input) only. It
never sets outputs, and never [workspace](@ref g-workspace). Only a
[continuous component](@ref g-continuous-component) has modes.

A payload of `nothing` is refused as `ConditionNodeMisuse` when `set` is called.
A field the component does not declare, and a bare payload where the store or
the input is named, are refused as `ConditionResolution` when a service resolves
the condition against its build.

# Keywords

- `x`: continuous state fields, by name, or a bare state's value.
- `s`: discrete state fields, by name, or a bare state's value.
- `m`: modes, by name, or a bare mode store's value.
- `u`: root input values, named by the authoring level's own input
  [faces](@ref g-face), or a bare input's value, the face `u`, at a
  [primitive](@ref g-primitive) level whose `u_types` is
  [bare](@ref g-bare-contract).

# Examples

```jldoctest
julia> import Redstone: Simulation, init!, set, signal, state

julia> import Redstone.Library: Integrator

julia> sim = Simulation(Integrator(; x0 = 0.0); Δt_frame = 1//10);

julia> init!(sim, set(x = 1.0, u = 0.5));

julia> state(sim, "")
1.0

julia> signal(sim, "", :u)
0.5
```
"""
function set(; x = (;), s = (;), m = (;), u = (;))
    _payload(:x, x); _payload(:s, s); _payload(:m, m); _payload(:u, u)
    Fragment(x, s, m, u)
end

# Design: §14.3, D-437, D-438.
"""Throw `ConditionNodeMisuse` where the payload `p` is `nothing`."""
_payload(name, p) = p !== nothing ||
    refuse(ConditionNodeMisuse(observed = typeof(p), reason = :set_payload, payload = name, text =
        "`set`'s `$name` payload is `nothing`, which sets nothing — omit the keyword, or " *
        "give the value it sets (§14.2)"))

# Design: §14.2, §14.3, §14.9, D-277, D-278.
"""
    at(prefix::AbstractString, node::ConditionNode) -> Scoped
    at(prefix::AbstractString, read_set::Reads) -> Reads

Scope a [condition](@ref g-condition) or a [read set](@ref g-read-set) under
`prefix`, so that its paths resolve below that path.

`prefix` is a slash path relative to the level where the result is placed, such
as `"pwp/engine"`. On a node of a condition, built by [`set`](@ref) or a
combinator, `at` stores the prefix beside the node and applies nothing. The
paths join when a service resolves the condition against its build. A path the
build does not have is refused there as `PathResolution`.

On a read set, `at` adds `prefix` to the front of the set's
[mount chain](@ref g-mounting). Other methods of `at` scope a
[`TrimProblem`](@ref) and a tap set from [`taps`](@ref) the same way.

An empty prefix names no child, and is refused when `at` is called. The refusal
is `ConditionNodeMisuse` on a condition node, and `ReadSetMisuse` on a read set.
A second argument of any other type is refused as `ConditionNodeMisuse`.
"""
at(prefix::AbstractString, node::ConditionNode) =
    !isempty(prefix) ? Scoped(String(prefix), node) :
    refuse(ConditionNodeMisuse(observed = typeof(prefix), reason = :empty_prefix, text =
        "`at` was given an empty prefix, which names no child — a node meant for the level " *
        "where it is authored stays unwrapped (§14.2)"))
at(prefix::AbstractString, read_set::Reads) =
    !isempty(prefix) ?
    Reads(String[prefix; read_set.prefixes], read_set.labels, read_set.selectors) :
    refuse(ReadSetMisuse(observed = typeof(prefix), reason = :empty_prefix, text =
        "`at` was given an empty prefix for a read set, which names no child — a read set " *
        "meant for the level where it is authored stays unwrapped (§14.9)"))
at(::AbstractString, other) = _node_misuse(other, ())

# Design: §14.2, D-065, D-204.
# `combine` does not extend `Base.merge`, which is last-writer-wins.
"""
    combine(nodes::ConditionNode...) -> Combined

Return one [condition](@ref g-condition) collecting the sibling nodes, each leaf
set by at most one of them.

Each node is part of a condition, built by [`set`](@ref), [`at`](@ref) or a
combinator. Their order matters only to diagnostics. Two nodes that set one leaf
are refused as `DuplicateConditionLeaf` when a service resolves the condition.
The diagnostic names where each was authored. To layer one node over another,
use [`override`](@ref).

A bare `NamedTuple` beside a node is refused as `ConditionNodeMisuse` when
`combine` is called. Wrap it in `set(…)` first. Any other argument that is not a
condition node is refused the same way.
"""
combine(nodes::ConditionNode...) = Combined(ConditionNode[nodes...])

combine(left::ConditionNode, right::NamedTuple) =
    _node_misuse(right, (nameof(typeof(left)),))
combine(left::NamedTuple, right::ConditionNode) =
    _node_misuse(left, (nameof(typeof(right)),))
combine(nodes...) = _misuse_in(nodes)

# Design: §14.6.
"""
    override(base::ConditionNode, patches::ConditionNode...) -> Override

Return one [condition](@ref g-condition) layering each patch over the layers
before it, the last layer winning on a shared leaf.

`override` layers conditions in order, where [`combine`](@ref) collects them
symmetrically. It serves a [baseline](@ref g-baseline) with patches over it.
[`trim!`](@ref) commits `override(baseline, problem.condition(solution))`. A
leaf set in several layers takes the last layer's value. Its diagnostics name
both layers.

A `u` entry's leaf is the [root input](@ref g-root-input) it resolves to, not
the [face](@ref g-face) it was written with. A baseline authored at the root
therefore layers cleanly under a patch that a [component](@ref g-component)'s
own [`condition`](@ref) method writes against its local face.

An argument that is not a condition node is refused as `ConditionNodeMisuse`
when `override` is called. Two entries on one leaf within one layer are still
refused as `DuplicateConditionLeaf` when a service resolves the condition.
"""
override(base::ConditionNode, patches::ConditionNode...) =
    Override(ConditionNode[base, patches...])
override(layers...) = _misuse_in(layers)

_misuse_in(args::Tuple) = _node_misuse(args[findfirst(n -> !(n isa ConditionNode), args)],
                                       Tuple(nameof(typeof(n)) for n in args if n isa ConditionNode))

_node_misuse(@nospecialize(v), in_hand) =
    refuse(ConditionNodeMisuse(observed = typeof(v), in_hand = Symbol[in_hand...], text =
        "$(typeof(v)) is not a condition node$(_in_hand("node kind(s)", in_hand)) — wrap the " *
        "NamedTuple in `set(…)`, or in `at(prefix, set(…))`, and combine nodes with nodes (§14.2)"))

# --- flattening (§14.3) --------------------------------------------------------
# The only place path strings are ever concatenated.

"""One leaf of a flattened condition, with its origin."""
struct CEntry
    path::String
    store::Symbol        # :x | :s | :m | :input
    field::Union{Nothing,Symbol}   # `nothing`: a bare payload at a declaration not bare
    value::Any
    origin::String
    face::Union{Nothing,Symbol}   # input entries: the root input the chain lands on
end

_key(entry::CEntry) = entry.face === nothing ? (entry.path, entry.store, entry.field) :
                                               ("", :input, entry.face)
_step(origin::String, label::String) = isempty(origin) ? label : origin * " → " * label

# A payload is walked by index, since iterating its `pairs` compiles once per
# set of names.
function _flat(node::Fragment, path::String, @nospecialize(level), origin::String, structure::Structure,
               decls::Vector{Decls}, diags::Vector{Diagnostic})
    out = CEntry[]
    for (store, name) in ((:x, :x), (:s, :s), (:m, :m), (:input, :u))
        payload = getfield(node, name)
        # A bare payload takes field `nothing` where `path`'s declaration is not
        # bare, for resolution to refuse with the names in hand (D-437, D-438).
        bare = !(payload isa NamedTuple)
        for i in 1:(bare ? 1 : nfields(payload))
            field = bare ? _bare_field(structure, decls, path, store) : fieldname(typeof(payload), i)
            entry = CEntry(path, store, field, bare ? payload : getfield(payload, i),
                           _step(origin, bare ? "set($name)" : _named("set($name)", field)), nothing)
            if store === :input && field === nothing
                at_assembly = !any(comp_entry -> comp_entry.path == path, structure.components)
                push!(diags, _condition_violation(entry, :port_shape;
                                                  candidates = _input_faces_at(structure, decls,
                                                                               path),
                                                  role = at_assembly ? :assembly_face : nothing))
                continue
            end
            store === :input &&
                (entry = CEntry(entry.path, entry.store, entry.field, entry.value, entry.origin,
                                _root_input(structure, decls, entry, diags)))
            push!(out, entry)
        end
    end
    out
end

function _flat(node::Scoped, path::String, @nospecialize(level), origin::String, structure::Structure,
               decls::Vector{Decls}, diags::Vector{Diagnostic})
    scoped_origin = _step(origin, "at(\"$(node.prefix)\")")
    child = resolve_authored(scoped_origin, path, level, node.prefix, structure, diags)
    child === nothing && return CEntry[]      # the path is the offender, reported once
    _flat(node.node, _join(path, node.prefix), child, scoped_origin, structure, decls, diags)
end

_flat(node::Combined, path::String, @nospecialize(level), origin::String, structure::Structure,
      decls::Vector{Decls}, diags::Vector{Diagnostic}) =
    reduce(vcat, (_flat(child, path, level, _step(origin, "combine[$i]"), structure, decls, diags)
                  for (i, child) in enumerate(node.nodes)); init = CEntry[])

# Design: §14.6.
function _flat(node::Override, path::String, @nospecialize(level), origin::String, structure::Structure,
               decls::Vector{Decls}, diags::Vector{Diagnostic})
    layered = CEntry[]
    for (i, layer) in enumerate(node.layers)
        label = i == 1 ? "override[base]" : "override[patch $(i - 1)]"
        layer_entries = _flat(layer, path, level, _step(origin, label), structure, decls, diags)
        _check_duplicates!(layer_entries, diags)
        for entry in layer_entries
            overridden = findfirst(a -> _key(a) == _key(entry), layered)
            overridden === nothing ? push!(layered, entry) :
                (layered[overridden] =
                     CEntry(entry.path, entry.store, entry.field, entry.value,
                            "$(entry.origin) (overrode $(layered[overridden].origin))",
                            entry.face))
        end
    end
    layered
end

# Design: §13.1.
"""Collect into `diags` a `DuplicateConditionLeaf` for each leaf `entries` set twice."""
function _check_duplicates!(entries::Vector{CEntry}, diags::Vector{Diagnostic})
    seen = Dict{Tuple{String,Symbol,Symbol},CEntry}()
    for entry in entries
        entry.field === nothing && continue      # a bare payload resolution refuses
        key = _key(entry)
        if haskey(seen, key)
            push!(diags, DuplicateConditionLeaf(path = entry.path, store = entry.store,
                                               field = entry.field, face = entry.face,
                                               origins = [seen[key].origin, entry.origin]))
        else
            seen[key] = entry
        end
    end
    nothing
end

# --- resolution (§14.3) ---------------------------------------------------------

# Design: §14.1, §14.3, §14.4, §14.6.
"""The writes of a resolved condition at activation `T`, each value already converted."""
struct ConditionPlan{T}
    xs::Vector{Tuple{Int,Any}}             # (xbuf offset, value)
    stores::Vector{Tuple{Symbol,Int,Any}}  # (:s | :m, component index, whole store value)
    inputs::Vector{Tuple{Any,Any}}         # (cell address, value)
    faces::Vector{Symbol}                  # the covered root inputs, in order
end

# Design: §13.1, §14.3, D-063, D-429.
"""
Resolve `node` into a `ConditionPlan`, merging each partial store onto
`base(store, ci)`, by default the declared one; or throw one `DiagnosticError`.
"""
function resolve_condition(node::ConditionNode, build::Build, ::Type{T} = Float64;
                           base = _declared_stores(build, activation(build, T))) where {T}
    structure = build.structure
    act = activation(build, T)
    nominal = activation(build, Float64)   # the declared types, which a constant converts to
    decls, layout = act.decls, act.layout
    diags = Diagnostic[]
    entries = _flat(node, "", first(structure.levels).instance, "", structure, decls, diags)
    _check_duplicates!(entries, diags)

    xs = Tuple{Int,Any}[]
    inputs = Tuple{Any,Any}[]
    faces = Symbol[]
    overlays = Dict{Tuple{Symbol,Int},Vector{Pair{Symbol,Any}}}()
    for entry in entries
        if entry.store === :input
            entry.face === nothing && continue     # the chain was reported at flattening
            addr = layout.addr[("", entry.face)]
            target = _conversion_target(_port_type(addr),
                                        _port_type(nominal.layout.addr[("", entry.face)]),
                                        typeof(entry.value), T)
            (ok, v) = _converted(target, entry, T)
            ok || (push!(diags, _unconvertible(entry, entry.value, target, T)); continue)
            push!(inputs, (addr, v))
            push!(faces, entry.face)
            continue
        end
        ci = _component(structure, entry, diags)
        ci === nothing && continue
        comp_entry = structure.components[ci]
        decl = decls[ci]
        declared = entry.store === :x ? decl.x : entry.store === :s ? decl.s : comp_entry.declared.m
        if declared === nothing
            push!(diags, _no_store(entry, comp_entry.tier))
            continue
        end
        # A bare payload found no bare store at flattening (D-438).
        entry.field === nothing &&
            (push!(diags, _condition_violation(entry, :store_shape;
                                               candidates = collect(keys(declared))));
             continue)
        fields = _keyed(declared, _store_letter(entry.store))
        haskey(fields, entry.field) ||
            (push!(diags, _undeclared(entry, comp_entry, fields, T)); continue)
        # The `s` and `m` stores hold one type at every activation (§9.4).
        leaf_type = typeof(fields[entry.field])
        declared_type = entry.store === :x ?
            typeof(_keyed(nominal.decls[ci].x, _store_letter(:x))[entry.field]) : leaf_type
        target = _conversion_target(leaf_type, declared_type, typeof(entry.value), T)
        (ok, v) = _converted(target, entry, T)
        ok || (push!(diags, _unconvertible(entry, entry.value, target, T)); continue)
        entry.store === :x ?
            push!(xs, (last(_state_location(decl, layout, ci, (entry.field,))), v)) :
            push!(get!(() -> Pair{Symbol,Any}[], overlays, (entry.store, ci)), entry.field => v)
    end
    _report_violations(diags)

    # each partial store merged onto its base now (§14.1, §14.3, D-429)
    stores = Tuple{Symbol,Int,Any}[]
    for ((store, ci), overlay) in overlays
        stored = base(store, ci)
        push!(stores, (store, ci, convert(typeof(stored), _store_overlay(stored, (; overlay...)))))
    end
    ConditionPlan{T}(xs, stores, inputs, faces)
end

# Design: §14.3, D-238.
"""
The step for a `V` at activation `T`, `nothing` where the write lifts it as
written, the leaf's type `P` if it carries a `Dual`, else its declared `D`.
"""
Base.@nospecializeinfer _conversion_target(@nospecialize(P::Type), @nospecialize(D::Type),
                                           @nospecialize(V::Type), @nospecialize(T::Type)) =
    _accepts(P, V, T) ? nothing : _carries(V, ForwardDiff.Dual) ? P : D

# Design: D-509.
# `leaf_types` throws on abstract fields and hides a `Vector`'s elements, so it
# runs on bits types alone. Unspecialized, it compiles once for every type.
"""Whether `V` holds an `S`, as itself, a parameter at any depth or a bits type's leaf."""
Base.@nospecializeinfer _carries(@nospecialize(V::Type), @nospecialize(S::Type)) =
    V <: S || any(p -> _parameter_carries(p, S), V.parameters) ||
    isbitstype(V) && any(L -> L <: S, leaf_types(V))
Base.@nospecializeinfer _parameter_carries(p::DataType, @nospecialize(S::Type)) = _carries(p, S)
Base.@nospecializeinfer _parameter_carries(p::Union, @nospecialize(S::Type)) =
    any(member -> _parameter_carries(member, S), Base.uniontypes(p))
Base.@nospecializeinfer _parameter_carries(p::UnionAll, @nospecialize(S::Type)) = p <: S
Base.@nospecializeinfer _parameter_carries(@nospecialize(p), @nospecialize(S::Type)) = false

# Design: D-437, D-438.
"""
The field a bare payload at `path` names, the declaration's letter where it is
bare and `nothing` where it is named or absent or `path` is an assembly.
"""
function _bare_field(structure::Structure, decls::Vector{Decls}, path::String, store::Symbol)
    ci = _component_index(structure, path)
    ci === nothing && return nothing
    declared = store === :x ? decls[ci].x : store === :s ? decls[ci].s :
               store === :m ? structure.components[ci].declared.m : decls[ci].ins
    _supplied_head(declared, _store_letter(store))
end

# Design: D-437, D-438.
_store_letter(store::Symbol) = default_name(store === :x ? x_init : store === :s ? s_init :
                                            store === :m ? m_init : u_types)

# Design: §14.3.
"""The declared value of component `ci`'s store `:s` or `:m`, as a merge base."""
_declared_stores(build::Build, act::Activation) =
    (store, ci) -> store === :s ? act.decls[ci].s : build.structure.components[ci].declared.m

# Design: §14.2.
resolve_condition(other, ::Build, ::Type = Float64; kw...) = _node_misuse(other, ())

# Design: §14.1, §14.3.
_store_overlay(defaults::NamedTuple, overlay::NamedTuple) = merge(defaults, overlay)
_store_overlay(defaults, overlay::NamedTuple) = only(overlay)

# Design: §13.2, D-507, D-509.
# `convert`'s result is asserted, since Base does not hold `convert` to its type
# and the write reads fields by position.
"""
`(true, v)` with the entry's converted value, or `(false, nothing)` if
unconvertible, and a throw from inside `convert` rethrown framed.
"""
_converted(::Nothing, entry::CEntry, ::Type) = (true, entry.value)
function _converted(::Type{L}, entry::CEntry, ::Type{T}) where {L,T}
    _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)
    try
        (true, convert(L, entry.value)::L)
    catch err
        # Only a missing `convert` for the entry's own arguments is unconvertible.
        # A throw from inside a method is its owner's code, framed below.
        err isa MethodError && err.f === convert && err.args === (L, entry.value) &&
            return (false, nothing)
        _passes_frame(err) && rethrow()
        throw(_conversion_framing(err, L, entry.path, entry.store, entry.field, entry.face))
    end
end

"""The `DiagnosticError` that frames a throw inside the conversion of a leaf to `L`."""
@noinline _conversion_framing(err, ::Type{L}, path::String, store::Symbol,
                              field::Union{Nothing,Symbol}, face::Union{Nothing,Symbol}) where {L} =
    DiagnosticError(UserCodeFraming(path = path, fn = "convert", store = store, field = field,
                                    face = face, inner = L, cause = err))

_condition_violation(entry::CEntry, reason::Symbol; kw...) =
    ConditionResolution(; path = entry.path, store = entry.store, field = entry.field,
                        face = entry.face, reason = reason, origin = entry.origin, kw...)

# Design: §6.3, §13.3.
# Every `at` prefix was walked at its own level, so a path no component holds
# names an assembly.
"""
The index of the component `entry` addresses, or `nothing` with a violation
collected into `diags`.
"""
function _component(structure::Structure, entry::CEntry, diags::Vector{Diagnostic})
    ci = _component_index(structure, entry.path)
    ci === nothing || return ci
    push!(diags, _condition_violation(entry, :assembly_path))
    nothing
end

# Design: §9.2, §14.2, D-207.
"""
The root input `entry`'s face resolves to, or `nothing` with a violation
collected into `diags`.
"""
function _root_input(structure::Structure, decls::Vector{Decls}, entry::CEntry,
                     diags::Vector{Diagnostic})
    producer = _face_producer(structure, decls, entry.path, entry.field)
    if producer === nothing
        push!(diags, isempty(entry.path) ?
                     _condition_violation(entry, :unexported_face; candidates = structure.root_inputs) :
                     _condition_violation(entry, :no_input_face;
                                          candidates = _input_faces_at(structure, decls,
                                                                       entry.path)))
        return nothing
    end
    isempty(first(producer)) && return last(producer)
    push!(diags, _condition_violation(entry, :internally_wired; producer = producer))
    nothing
end

# Design: §3.2, D-195.
_no_store(entry::CEntry, tier::Tier) =
    _condition_violation(entry, :no_store; tier = Symbol(tier_word(tier)))

# Design: §14.1.
function _undeclared(entry::CEntry, comp_entry::ComponentEntry, fields::NamedTuple,
                     ::Type{T}) where {T}
    (; instance, declared, tier) = comp_entry
    role = haskey(_keyed(declared.outs, default_name(y_types)), entry.field) ? :output_port :
           haskey(_keyed(declared.ins, default_name(u_types)), entry.field) ? :input_port :
           declares(declared, ws_init) &&
           haskey(invoke_declaration(ws_init, instance, tier === CONTINUOUS ? T : Float64), entry.field) ?
               :workspace :
           nothing
    _condition_violation(entry, :undeclared_field; candidates = collect(keys(fields)), role = role)
end

# Design: §9.4, §14.3, D-263.
function _unconvertible(entry::CEntry, v, ::Type{P}, ::Type{T}) where {P,T}
    _condition_violation(entry, :unconvertible; declared = P, observed = typeof(v), value = v,
                         activation = _seeded_into_pinned(typeof(v), P, T) ? T : nothing)
end

_seeded_into_pinned(::Type{V}, ::Type{P}, ::Type{T}) where {V,P,T} =
    T !== Float64 && _carries(V, T) && !(T in leaf_types(P))

# Design: §13.1.
function _report_violations(diags::Vector{Diagnostic})
    isempty(diags) && return nothing
    refuse(diags)
end

# --- root-input totality (§14.6) ------------------------------------------------

# Design: §14.6, D-068.
# Never fill an uncovered input with `probe_value`. A fabricated zero is a fine
# probe input and a terrible flight condition.
"""Throw one `UninitializedInputs` naming every root input `plan` leaves uncovered."""
function assert_total(plan::ConditionPlan, structure::Structure, op::Symbol)
    covered = Set(plan.faces)
    uncovered = [f for f in structure.root_inputs if !(f in covered)]
    isempty(uncovered) && return nothing
    refuse(UninitializedInputs(op = op, faces = uncovered))
end

# --- the write (§14.4) ----------------------------------------------------

# Design: §9.8, §14.4.
"""Write `plan` into the executor, the model or the simulation, dispatching per write."""
function apply!(exec::Executor{T}, plan::ConditionPlan{T}) where {T}
    for (offset, v) in plan.xs
        flatten!(exec.xbuf, offset, v)
    end
    for (store, ci, v) in plan.stores
        (store === :s ? exec.sstores : exec.mstores)[ci][] = v
    end
    for (addr, v) in plan.inputs
        scatter_cell!(exec.table, addr, v)
    end
    nothing
end

apply!(::Executor{S}, ::ConditionPlan{T}) where {S,T} =
    _activation_mismatch("plan", T, S)

# Design: §14.4, §14.6.
"""
Resolve `condition` and write it over the declared defaults into a service's
scratch `exec`, or throw before any write, `op` the service a refusal names.
"""
function _establish_condition!(exec::Executor{T}, condition, build::Build, op::Symbol) where {T}
    plan = resolve_condition(condition, build, T)
    assert_total(plan, build.structure, op)
    establish_defaults!(exec.xbuf, exec.sstores, exec.mstores, build.structure.components,
                        exec.act.decls)
    apply!(exec, plan)
end
