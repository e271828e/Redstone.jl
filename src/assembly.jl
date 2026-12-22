# Hierarchy (§8.5, §8.6, §6.1): the assembly as a declaration. Class by
# declaration shape, children and containers, paths, §13.3's build primitives,
# §8.8's passthrough helpers, the tier and store checks a primitive's
# declarations meet (§8.2), the walk's memos those primitives read, and last
# `Group`, an assembly written in those declarations alone. The structure step
# that walks the tree into a `Structure` is `structure.jl`.

# --- class (§8.5) -------------------------------------------------------------

@enum Class PRIMITIVE ASSEMBLY

const ASSEMBLY_FAMILY = (:local_wires,)
const LEAF_FAMILY = (:x_init, :s_init, :m_init, :ws_init, :u_types,
                     :y_types, :state_events, :y_state, :y_feedthrough,
                     :x_deriv, :s_update, :x_projection)

"""The `DECLARATION_FAMILY` names outside `LEAF_FAMILY`, each with its function."""
const _OTHER_FAMILY = ((:local_wires, local_wires),
                       (:input_wires, input_wires),
                       (:output_wires, output_wires),
                       (:sample_times, sample_times),
                       (:transparent_container, transparent_container),
                       (:stop_reason, stop_reason))

# Design: §8.2, §8.5.
"""The leaf declarations `comp` defines, in inventory order."""
function leaf_declarations(@nospecialize(comp))
    found = Symbol[]
    for (name, fn) in ((:x_init, x_init), (:s_init, s_init), (:m_init, m_init))
        _declares(fn, comp) && push!(found, name)
    end
    _declares(ws_init, comp, Type{Float64}) && push!(found, :ws_init)
    for (name, fn) in ((:u_types, u_types), (:y_types, y_types))
        _declares(fn, comp) && push!(found, name)
    end
    _declares(state_events, comp) && push!(found, :state_events)
    for (name, fn) in ((:y_state, y_state), (:y_feedthrough, y_feedthrough),
                       (:x_deriv, x_deriv), (:s_update, s_update),
                       (:x_projection, x_projection))
        has_stage(fn, comp) && push!(found, name)
    end
    found
end

# Design: §8.1, §8.5.
"""The `DECLARATION_FAMILY` names `comp` defines, in family order."""
function declarations_found(@nospecialize(comp))
    found = leaf_declarations(comp)
    for (name, fn) in _OTHER_FAMILY
        _declares(fn, comp) && push!(found, name)
    end
    Symbol[n for n in DECLARATION_FAMILY if n in found]
end

"""The class of `comp` at `path`, or a `DiagnosticError` naming what makes it unreadable."""
function classify(path::String, @nospecialize(comp))
    leaves = leaf_declarations(comp)
    if _declares(local_wires, comp)
        isempty(leaves) ||
            throw(DiagnosticError(ClassMixed(path = path, declarations = leaves)))
        return ASSEMBLY
    end
    isempty(leaves) || return PRIMITIVE
    throw(DiagnosticError(ClassUnreadable(path = path, type = _typename(comp),
                                     found = declarations_found(comp),
                                     assembly_family = collect(ASSEMBLY_FAMILY),
                                     leaf_family = collect(LEAF_FAMILY),
                                     holds_components = _holds_components(comp))))
end

"""The producer `terminal` spelled for a payload string."""
_terminal(terminal::Tuple{String,Symbol}) =
    isempty(first(terminal)) ? "root input `$(last(terminal))`" : _at_port(terminal...)
_join(path::String, segment::String) = isempty(path) ? segment : path * "/" * segment

# A loop, because a `do` closure would capture `comp` (see `_walk!`).
function _holds_components(@nospecialize(comp))
    for name in fieldnames(typeof(comp))
        v = getfield(comp, name)
        (v isa AbstractComponent ||
         ((v isa NamedTuple || v isa Tuple) && any(e -> e isa AbstractComponent, v))) &&
            return true
    end
    false
end

# --- children (§8.5, D-211) ---------------------------------------------------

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

# Design: §6.1, §8.5, §8.7, §13.1.
"""
Every `Child` of `comp`, in field order, or a `DiagnosticError` of every naming
violation.
"""
function _children(path::String, @nospecialize(comp))
    transparent_field = invoke_declaration(transparent_container, comp)
    kids = Child[]
    contributors = String[]                    # per child, who contributed it
    diags = Diagnostic[]
    # Built first, since a shadowed field may follow the transparent one.
    # An empty field reserves no name, since its value is also inert data.
    # A loop, because a comprehension's closure would capture `comp` (see `_walk!`).
    shadowable = String[]
    for name in fieldnames(typeof(comp))
        value = getfield(comp, name)
        name !== transparent_field && _is_container(value) && nfields(value) > 0 &&
            push!(shadowable, String(name))
    end
    for name in fieldnames(typeof(comp))
        value = getfield(comp, name)
        if value isa AbstractComponent
            _named_child!(diags, path, name, name) || continue
            push!(kids, Child(string(name), name, value))
            push!(contributors, "field `$name`")
        elseif value isa NamedTuple || value isa Tuple
            # Elements and keys as vectors: a generic walk over the tuple itself
            # compiles once per container type.
            elements, element_keys = _elements(value), _element_keys(value)
            n_components = count(e -> e isa AbstractComponent, elements)
            if n_components == 0
                nested = [i for i in eachindex(elements) if _bears_component(elements[i])]
                isempty(nested) ||
                    push!(diags, ContainerNested(path = path, field = name, keys = element_keys[nested],
                                                types = [_typespell(typeof(elements[i])) for i in nested]))
                continue
            end
            if n_components != length(elements)
                mixed = [i for i in eachindex(elements) if !(elements[i] isa AbstractComponent)]
                push!(diags, ContainerMixed(path = path, field = name, keys = element_keys[mixed],
                                           types = unique([_typespell(typeof(elements[i])) for i in mixed])))
                continue
            end
            bare = name === transparent_field
            # A bare field's name is checked too, since the rate declaration's
            # sugar keys on it (§8.7).
            _named_child!(diags, path, name, name) || continue
            for (key, element) in zip(element_keys, elements)
                key isa Symbol && !_named_child!(diags, path, name, key) && continue
                contributor = "$(bare ? "name-transparent " : "")container field `$name`, element `$key`"
                # Neither collision is a duplicate child name, so
                # `_check_child_names` cannot see it (§8.5, D-211, D-212).
                hit = false
                if bare && string(key) == string(name)
                    push!(diags, ChildNameCollision(path = path, name = string(key),
                                                   reason = :sample_times_sugar,
                                                   declarations = [contributor], field = name))
                    hit = true
                end
                if bare && string(key) in shadowable
                    push!(diags, ChildNameCollision(path = path, name = string(key),
                                                   reason = :sibling_field,
                                                   declarations = [contributor]))
                    hit = true
                end
                hit && continue
                push!(kids, Child(bare ? string(key) : string(name, "/", key), name, element))
                push!(contributors, contributor)
            end
        end
    end
    _check_transparent(path, comp, transparent_field, diags)
    _check_child_names(path, kids, contributors, diags)
    isempty(diags) || throw(DiagnosticError(diags))
    kids
end

# Design: §8.5, §8.7.
"""Whether `name` is an identifier, with an `IllegalName` recorded in `diags` where not."""
function _named_child!(diags::Vector{Diagnostic}, path::String, field::Symbol, name::Symbol)
    is_identifier(name) && return true
    push!(diags, IllegalName(path = path, site = :child, name = String(name), declaration = field))
    false
end

# Design: §8.5.
_is_container(@nospecialize(v)) =
    (v isa NamedTuple || v isa Tuple) && all(e -> e isa AbstractComponent, _elements(v))

# A loop, because a comprehension's closure would capture `v` (see `_walk!`).
"""The elements of container `v`, as a `Vector{Any}`."""
function _elements(@nospecialize(v))
    elements = Vector{Any}(undef, nfields(v))
    for i in eachindex(elements)
        elements[i] = getfield(v, i)
    end
    elements
end
# The names are read once. `fieldname` per element dispatches at a cost that
# grows with the tuple's width, so the list would be quadratic.
"""The keys of container `v`, `Symbol`s or indices, as a `Vector{Any}`."""
function _element_keys(@nospecialize(v))
    names = fieldnames(typeof(v))
    element_keys = Vector{Any}(undef, nfields(v))
    for i in eachindex(element_keys)
        element_keys[i] = getfield(names, i)
    end
    element_keys
end

# Design: D-211.
# A loop, because a comprehension's closure would capture `comp` (see `_walk!`).
function _container_fields(@nospecialize(comp))
    container_fields = Symbol[]
    for name in fieldnames(typeof(comp))
        value = getfield(comp, name)
        value isa NamedTuple && _is_container(value) && push!(container_fields, name)
    end
    container_fields
end

_bears_component(@nospecialize(v)) = (v isa NamedTuple || v isa Tuple) &&
                      any(e -> e isa AbstractComponent || _bears_component(e), _elements(v))

# Design: §8.5, D-211.
# Runs after the walk, so a mixed container the declaration names reports
# `ContainerMixed` before `TransparentContainerUnknown`.
function _check_transparent(path::String, @nospecialize(comp), transparent_field, diags::Vector{Diagnostic})
    transparent_field === nothing && return nothing
    container = transparent_field in fieldnames(typeof(comp)) &&
                _is_container(getfield(comp, transparent_field))
    container && getfield(comp, transparent_field) isa NamedTuple && return nothing
    push!(diags, TransparentContainerUnknown(path = path, field = transparent_field,
                                            component = _typename(comp),
                                            candidates = _container_fields(comp),
                                            reason = container ? :tuple : :no_container))
    nothing
end

function _check_child_names(path::String, kids, contributors, diags::Vector{Diagnostic})
    for i in eachindex(kids), j in 1:(i - 1)
        kids[i].segment == kids[j].segment &&
            push!(diags, ChildNameCollision(path = path, name = kids[i].segment,
                                           reason = :two_children,
                                           declarations = [contributors[j], contributors[i]]))
    end
    nothing
end

# --- paths (§8.6, §6.1, D-207) ------------------------------------------------

# Design: §6.1, §13.1, §13.3, D-207, D-437.
"""
`(child, its absolute path, face name)` for terminal `path`, the name `nothing`
where `path` names the child alone, or `nothing` with the refusal in `diags`.
"""
function resolve_terminal(entry::String, base::String, @nospecialize(assembly), path::AbstractString,
                          diags::Vector{Diagnostic}; owner::String = _at_path(base))
    segments = String.(split(path, '/'))
    if isempty(last(segments))
        push!(diags, PathResolution(entry = entry, spelling = String(path),
                                   reason = :not_a_terminal, owner = owner))
        return nothing
    end
    # A container element's key segment is part of its child segment, so a
    # two-segment path naming the element is the child alone, not a face.
    alone = length(segments) == 1 ||
            any(kid -> kid.segment == path, _walked_children(base, assembly))
    resolved = _one_level(entry, base, assembly, path, segments, alone ? 0 : 1, diags; owner)
    resolved === nothing && return nothing
    kid, segment = resolved
    kid, _join(base, segment), alone ? nothing : Symbol(segments[end])
end

# Design: §13.3, D-211.
# The lookahead matches an element of a container that is not name-transparent,
# whose child segment spans two path segments and is not deeper.
"""
`(child, segment)` for the child `path` names when `tail` segments follow it, or
`nothing` with the refusal in `diags`.
"""
function _one_level(entry::String, base::String, @nospecialize(assembly), path::AbstractString,
                    segments::Vector{String}, tail::Int, diags::Vector{Diagnostic};
                    owner::String = _at_path(base))
    kids = _walked_children(base, assembly)
    child_index = findfirst(kid -> kid.segment == segments[1], kids)
    child_index === nothing && length(segments) > 1 + tail &&
        (child_index = findfirst(kid -> kid.segment == segments[1] * "/" * segments[2], kids))
    if child_index === nothing
        push!(diags, PathResolution(entry = entry, spelling = String(path),
                                   reason = :unknown_child, owner = owner,
                                   segment = segments[1],
                                   candidates = String[kid.segment for kid in kids]))
        return nothing
    end
    (; segment, instance) = kids[child_index]
    if count(==('/'), segment) + 1 + tail != length(segments)
        push!(diags, PathResolution(entry = entry, spelling = String(path),
                                   reason = :reaches_past, owner = owner,
                                   segment = segment, level = _join(base, segment), tail = tail))
        return nothing
    end
    instance, segment
end

# --- §13.3's build primitives -------------------------------------------------

# Design: §6.1, §13.1, D-207, D-211.
"""
    resolve(assembly, path::AbstractString) -> AbstractComponent

Return the immediate child of an [assembly](@ref g-assembly) that `path` names.

`resolve` walks the assembly's declared fields along the `/` segments of
`path`. The path names one child, by its field's name, plus a key segment where
the child is an element of a [container field](@ref g-container-children), as in
`"units/1"` or `"units/left"`. The elements of a container declared
name-transparent with [`transparent_container`](@ref) go by their bare keys, as
`"left"`.

Declaration bodies such as [`input_wires`](@ref) call it to compute
[entries](@ref g-entry) from a child's [contract](@ref g-contract).

Resolution goes one level only. A path that reaches past the child it names is
refused as `PathResolution`, naming that child. An empty path, and a segment
that names no child, are refused as `PathResolution` too.
"""
function resolve(@nospecialize(assembly), path::AbstractString)
    who = "`resolve` on `$(nameof(typeof(assembly)))`"
    isempty(path) &&
        throw(DiagnosticError(PathResolution(entry = who, spelling = "", reason = :empty_path,
                                        owner = "the component in hand")))
    diags = Diagnostic[]
    resolved = _one_level(who, "", assembly, path, String.(split(path, '/')), 0, diags;
                          owner = "the component in hand")
    resolved === nothing && throw(DiagnosticError(only(diags)))
    first(resolved)
end

# Design: §8.6, D-437.
"""
`(component, face name)` for terminal `path`, the name `""` where it names a
child alone, or a `DiagnosticError`.
"""
function resolve_terminal(@nospecialize(assembly), path::AbstractString)
    diags = Diagnostic[]
    resolved = resolve_terminal("`resolve_terminal` on `$(nameof(typeof(assembly)))`",
                                "", assembly, path, diags;
                                owner = "the component in hand")
    resolved === nothing && throw(DiagnosticError(only(diags)))
    comp, _, name = resolved
    comp, name === nothing ? "" : String(name)
end

# Design: D-263, D-437.
# Read at `CONTINUOUS` whatever the tier, since the keys do not depend on it.
"""The contract `fn` declares on `comp`, keyed, a bare one under its default face."""
_contract(fn, @nospecialize(comp)) = declared_at(fn, comp, CONTINUOUS)

# Design: §13.3, Appendix C.
"""
    input_faces(comp) -> Vector{String}

Return the [component](@ref g-component)'s input [face](@ref g-face) names, in
declaration order.

For a [primitive](@ref g-primitive) the input faces are the keys of its
[`u_types`](@ref), which do not depend on the scalar type, and a
[bare](@ref g-bare-contract) `u_types` lists as its face `u`. For an
[assembly](@ref g-assembly) they are the face names its [`input_wires`](@ref)
declares.

The vector returned is a fresh one, the caller's to change.

See [`output_faces`](@ref) for the output side, and
[`input_passthrough`](@ref) for the helper built on it.
"""
input_faces(@nospecialize(comp)) = classify("", comp) === PRIMITIVE ?
                 String[String(k) for k in keys(_contract(u_types, comp))] :
                 _walked_faces(comp, 1, input_wires, first)

# Design: §13.3, Appendix C.
"""
    output_faces(comp) -> Vector{String}

Return the [component](@ref g-component)'s output [face](@ref g-face) names, in
declaration order.

For a [primitive](@ref g-primitive) the output faces are the keys of its
[`y_types`](@ref), and a [bare](@ref g-bare-contract) `y_types` lists as its
face `y`. For an [assembly](@ref g-assembly) they are the face names its
[`output_wires`](@ref) declares.

The vector returned is a fresh one, the caller's to change.

See [`input_faces`](@ref), the mirror on the input side, and
[`output_passthrough`](@ref) for the helper built on it.
"""
output_faces(@nospecialize(comp)) = classify("", comp) === PRIMITIVE ?
                  String[String(k) for k in keys(_contract(y_types, comp))] :
                  _walked_faces(comp, 2, output_wires, last)

# A miss evaluates only `fn`, since the other side's body would raise its
# warnings for nothing. A hit is copied, since a caller that changes it would
# change the boundary the walk goes on to compute.
"""
The face names of `comp` on `side`, 1 for input and 2 for output, from the
walk's memo or else picked by `face_of` from the entries `fn` declares.
"""
function _walked_faces(@nospecialize(comp), side::Int, fn, face_of)
    memo = WALK_FACES[]
    memo !== nothing && haskey(memo, comp) && return copy(memo[comp][side])
    entries = invoke_declaration(fn, comp)
    # The walk's shape check, which a miss has not met (D-477).
    shape_diags = _check_wire_shape("", nameof(fn), entries, Diagnostic[])
    isempty(shape_diags) || throw(DiagnosticError(shape_diags))
    String[String(face_of(pair)) for pair in entries]
end

# --- §8.8's passthrough helpers (D-209) ---------------------------------------

# Design: §8.8, §9.1, D-251.
"""
    input_passthrough(assembly, child_path::AbstractString; sep::AbstractString = "_",
                      prefix::AbstractString = replace(child_path, "/" => sep),
                      except::Tuple = (), only::Tuple = (), select = nothing) -> Tuple

Return input wire [entries](@ref g-entry) that expose a child's input
[faces](@ref g-face) on the [assembly](@ref g-assembly)'s own boundary.

The helper serves an assembly that hands up the inputs of a child it does not
feed itself. Splat its entries into the assembly's [`input_wires`](@ref), where
they mix freely with hand-written ones, as in
`input_wires(w::World) = (input_passthrough(w, "aircraft"; except = ("atm",))...,)`.

Each face of the child, as [`input_faces`](@ref) lists it, becomes the pair
`prefix * sep * face => child_path * "/" * face`. A [bare](@ref g-bare-contract)
input is the face `u`, so the default labels an `integrator` child's bare input
`"integrator_u"`.

A [`Group`](@ref) has no declaration body, so its wire keyword takes a
function of the group that calls the helper, as in
`input_wires = g -> input_passthrough(g, "aircraft")`.

The default `prefix` folds the path's `/` into `sep`, so a
[container](@ref g-container-children) element `"units/1"` labels its faces
`"units_1_…"`, an identifier as every face name is. The helper uses an explicit
`prefix` and `sep` verbatim, and the build refuses a label that is no identifier
as `IllegalName`. `prefix = ""` drops the prefixing entirely, labelling a bare
input `u`.

`child_path` names an immediate child, a bare key where the container is
name-transparent. A deeper path is refused as `PathResolution`, as
[`resolve`](@ref) refuses it.

The three selection keywords are exclusive, one per call. More than one is
refused as `UnknownFaceSelection` with reason `:multiple_selectors`, and an
`except` or `only` name the child does not have as `UnknownFaceSelection` with
the child's faces listed. A selection keyword that keeps nothing warns
`EmptyFaceSelection` on the build, while a call with no selection keyword over a
child without faces is silent.

# Keywords

- `sep`: the separator between the prefix and the face name.
- `prefix`: the label in front of each face.
- `except`: the face names to leave out.
- `only`: the face names to keep.
- `select`: a predicate that receives each face name as a `String` and keeps
  the ones it accepts.

# Examples

```jldoctest
julia> import Redstone: Group, input_passthrough, output_passthrough

julia> import Redstone.Library: Integrator

julia> g = Group((; integrator = Integrator(; x0 = 0.0)));

julia> input_passthrough(g, "integrator")
("integrator_u" => "integrator/u",)

julia> output_passthrough(g, "integrator")
("integrator/y" => "integrator_y",)
```

See also [`output_passthrough`](@ref).
"""
function input_passthrough(@nospecialize(assembly), child_path::AbstractString;
                           sep::AbstractString = "_",
                           prefix::AbstractString = replace(child_path, "/" => sep),
                           except::Tuple = (), only::Tuple = (), select = nothing)
    names = input_faces(resolve(assembly, child_path))
    wanted = _passthrough_faces("input_passthrough", child_path, names, except, only, select)
    Tuple(_labelled(prefix, sep, n) => string(child_path, "/", n) for n in wanted)
end

# Design: §6.1, §8.8, D-209, D-251.
"""
    output_passthrough(assembly, child_path::AbstractString; sep::AbstractString = "_",
                       prefix::AbstractString = replace(child_path, "/" => sep),
                       except::Tuple = (), only::Tuple = (), select = nothing) -> Tuple

Return output wire [entries](@ref g-entry) that expose a child's output
[faces](@ref g-face) on the [assembly](@ref g-assembly)'s own boundary.

`output_passthrough` is [`input_passthrough`](@ref)'s sibling on the outward
boundary. Splat its entries into the assembly's [`output_wires`](@ref). A
[`Group`](@ref)'s wire keyword takes a function of the group that calls the
helper, as in `output_wires = g -> output_passthrough(g, "aircraft")`. The
helper takes the same keywords over the faces [`output_faces`](@ref) lists, with the same
folded default `prefix` and the same three exclusive selection keywords, one per
call, `select` receiving face names.

Its pairs read along the flow, `child_path * "/" * face => prefix * sep * face`,
internal source to face name, as every pair in that declaration does. A
[bare](@ref g-bare-contract) output is the face `y`, labelled `"integrator_y"`
by default.

Its refusals are `input_passthrough`'s. More than one selection keyword, or an
unknown name, is refused as `UnknownFaceSelection`, and a selection keyword that
keeps nothing warns `EmptyFaceSelection` on the build.

# Keywords

- `sep`: the separator between the prefix and the face name.
- `prefix`: the label in front of each face.
- `except`: the face names to leave out.
- `only`: the face names to keep.
- `select`: a predicate that receives each face name as a `String` and keeps
  the ones it accepts.

See also [`input_passthrough`](@ref).
"""
function output_passthrough(@nospecialize(assembly), child_path::AbstractString;
                            sep::AbstractString = "_",
                            prefix::AbstractString = replace(child_path, "/" => sep),
                            except::Tuple = (), only::Tuple = (), select = nothing)
    names = output_faces(resolve(assembly, child_path))
    wanted = _passthrough_faces("output_passthrough", child_path, names, except, only, select)
    Tuple(string(child_path, "/", n) => _labelled(prefix, sep, n) for n in wanted)
end

_labelled(prefix, sep, n) = isempty(prefix) ? String(n) : string(prefix, sep, n)

# Design: §8.8, D-251.
# The checks run in the spec's order, which decides the refusal a call meets.
"""The faces in `names` the selection keeps for helper `who`, or a `DiagnosticError`."""
function _passthrough_faces(who::String, child_path::AbstractString,
                            names::Vector{String}, except_faces::Tuple, only_faces::Tuple, select)
    # `COMPONENT_PATH` is the owner's path in a build, and empty outside one.
    at = _join(COMPONENT_PATH[], String(child_path))
    given = Symbol[]
    isempty(except_faces) || push!(given, :except)
    isempty(only_faces) || push!(given, :only)
    select === nothing || push!(given, :select)
    length(given) ≤ 1 ||
        throw(DiagnosticError(UnknownFaceSelection(who = who, path = at,
                                              reason = :multiple_selectors,
                                              names = String[String(g) for g in given])))
    unknown = [String(n) for n in (except_faces..., only_faces...) if !(String(n) in names)]
    isempty(unknown) ||
        throw(DiagnosticError(UnknownFaceSelection(who = who, path = at,
                                              reason = :unknown_names, names = unknown,
                                              candidates = names)))
    wanted = !isempty(only_faces) ? String[String(n) for n in only_faces] :
             select !== nothing ? filter(select, names) :
                                  setdiff(names, String[String(n) for n in except_faces])
    # A non-empty `only` of known names keeps them all, so only `except` has
    # names to carry.
    if length(given) == 1 && isempty(wanted)
        selector = given[1]
        _warn!(EmptyFaceSelection(who = who, path = at, selector = selector,
                                  names = selector === :except ?
                                          String[String(n) for n in except_faces] : String[],
                                  candidates = names))
    end
    wanted
end

# --- tier classification (§8.2, §8.5, D-195, D-220, D-263) --------------------

# Design: §8.2, D-438.
"""
The `name => value` pairs of store value `contents`, a bare value's one pair
under `letter`, none for `nothing`.
"""
store_fields(@nospecialize(contents), letter::Symbol) = pairs(_keyed(contents, letter))

# Design: §7.1, §8.2, D-094.
function check_state_leaves(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    for (name, value) in store_fields(invoke_declaration(x_init, comp), default_name(x_init))
        leaf_eltype = value isa SArray ? eltype(value) : typeof(value)
        leaf_eltype === Float64 && continue
        reason = value isa NamedTuple ? :nested :
                 leaf_eltype <: Union{Integer,Enum} ? :mode_value :
                 leaf_eltype <: Real ? :eltype : :wrapper
        push!(diags, IllegalStateLeaf(path = path, name = name, declared = typeof(value),
                                      reason = reason))
    end
end

# Design: §8.2.
# The presence tests read a `(;)` as a store, so they run only where this passes.
"""Whether `comp` can be read further, with each store spelled `(;)` recorded in `diags`."""
function check_store_form(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    readable = true
    for (name, fn) in ((:x_init, x_init), (:s_init, s_init), (:m_init, m_init))
        invoke_declaration(fn, comp) === (;) || continue
        push!(diags, EmptyStore(path = path, store = name))
        readable = false
    end
    readable
end

# Design: §8.2, §8.6, D-046, D-437.
function check_contract_names(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    for fn in (u_types, y_types)
        decl = invoke_declaration(fn, comp)
        decl isa NamedTuple || continue
        for name in keys(decl)
            is_identifier(name) ||
                push!(diags, IllegalName(path = path, site = :contract, name = String(name),
                                         declaration = nameof(fn)))
        end
    end
end

# Design: §8.2, §14.4.
# A continuous state opens no field, and a value `check_stores` refuses is not
# walked, by the same predicate (D-519).
function check_store_names(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    for (store, fn) in ((:x_init, x_init), (:s_init, s_init), (:m_init, m_init))
        for (name, value) in store_fields(invoke_declaration(fn, comp), default_name(fn))
            if !is_identifier(name)
                push!(diags, IllegalName(path = path, site = :store, name = String(name),
                                         declaration = store))
                continue
            end
            (store === :x_init || refused_position(typeof(value)) !== nothing) && continue
            misnamed = misnamed_position(typeof(value))
            misnamed === nothing && continue
            position, field_name = misnamed
            push!(diags, IllegalName(path = path, site = :field, name = field_name,
                                     declaration = store, entry = name, position = position,
                                     declared = typeof(value)))
        end
    end
end

# Design: §7.3, D-231, D-518, D-519.
function check_stores(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    for (store, fn) in ((:s_init, s_init), (:m_init, m_init))
        for (name, value) in store_fields(invoke_declaration(fn, comp), default_name(fn))
            refused = refused_position(typeof(value))
            refused === nothing && continue
            cause, position, _ = refused
            push!(diags, IllegalStoreField(path = path, store = store, name = name,
                                           declared = typeof(value), reason = cause,
                                           position = position))
        end
    end
end

# Design: §8.2, §13.1, D-263, D-265, D-506.
# `x_init` and `s_init` are asked for by method existence, never by value, since
# a declared `nothing` and the fallback are the same value.
"""
The tier the primitive at `path` announces, or `nothing` with what disagrees
recorded in `diags`.
"""
function classify_tier(path::String, @nospecialize(comp), diags::Vector{Diagnostic})
    votes = Tuple{Symbol,Tier}[]
    has_stage(x_deriv, comp) && push!(votes, (:x_deriv, CONTINUOUS))
    has_stage(s_update, comp) && push!(votes, (:s_update, DISCRETE))
    _declares(x_init, comp) && push!(votes, (:x_init, CONTINUOUS))
    _declares(s_init, comp) && push!(votes, (:s_init, DISCRETE))
    invoke_declaration(m_init, comp) !== nothing && push!(votes, (:m_init, CONTINUOUS))
    !isempty(invoke_declaration(state_events, comp)) && push!(votes, (:state_events, CONTINUOUS))
    has_stage(x_projection, comp) && push!(votes, (:x_projection, CONTINUOUS))

    # The store is mandatory, empty when stateless (§8.2, D-263).
    if !_declares(x_init, comp) && !_declares(s_init, comp)
        push!(diags, TierUnreadable(path = path, type = _typename(comp),
                                   declarations = leaf_declarations(comp)))
        return nothing
    end
    state_store = invoke_declaration(x_init, comp) !== nothing ? :x_init :
                  invoke_declaration(s_init, comp) !== nothing ? :s_init : nothing
    update_vote = findfirst(v -> first(v) === :x_deriv || first(v) === :s_update,
                            votes)
    if state_store !== nothing && update_vote === nothing
        push!(diags, StoreWithoutUpdate(path = path, store = state_store))
        return nothing
    end

    # The update law decides, the store otherwise. Of two stores `x_init`
    # decides, by its place in `votes`, and `s_init` is reported against it.
    decider = something(update_vote, findfirst(v -> first(v) === :x_init || first(v) === :s_init,
                                               votes))
    tier = last(votes[decider])
    recorded = length(diags)
    state_store === nothing && !_declares(y_types, comp) &&
        push!(diags, StatelessWithoutOutputs(path = path, type = _typename(comp),
                                            declarations = leaf_declarations(comp)))
    tier === CONTINUOUS && state_store === nothing && has_stage(x_projection, comp) &&
        push!(diags, DeclarationOnWrongTier(path = path, declaration = :x_projection,
                                           reason = :no_manifold))

    for (name, vote_tier) in votes
        vote_tier === tier && continue
        push!(diags, DeclarationOnWrongTier(path = path, declaration = name,
                                           reason = :tier_form,
                                           found = Symbol(tier_word(vote_tier)),
                                           announced = Symbol(tier_word(tier))))
    end
    for (name, fn) in ((:u_types, u_types), (:y_types, y_types))
        _declares(fn, comp) || continue
        site = name === :u_types ? :face : :port
        letter = default_name(fn)
        declared = invoke_declaration(fn, comp)
        # `_keyed` reads `nothing` as no entry, a store's spelling; on a contract
        # it is one bare value, refused below (§8.2).
        entries = declared === nothing ? NamedTuple{(letter,)}((nothing,)) : _keyed(declared, letter)
        for (entry_name, written) in pairs(entries)
            if fn === y_types && _withholds(written)
                push!(diags, IllegalPortType(path = path, site = site, name = entry_name,
                                             declared = written, reason = :mark_on_port))
                continue
            end
            P = _unmarked(written)
            if _marker_without_type(P)
                push!(diags, IllegalPortType(path = path, site = site, name = entry_name,
                                             declared = written, reason = :marker_without_type))
                continue
            end
            if !(P isa Type)
                push!(diags, IllegalPortType(path = path, site = site, name = entry_name,
                                             declared = P, reason = :not_a_type))
                continue
            end
            if _withholds(P) || _holds_marker(P)
                push!(diags, IllegalPortType(path = path, site = site, name = entry_name,
                                             declared = written, reason = :nested_marker))
            elseif tier === CONTINUOUS && !_is_marker(P) && _walked_type(Marker, P) === nothing
                refused = _entry_refusal(site, P)       # a cause outranks the bound (D-520)
                push!(diags, refused === nothing ?
                    IllegalPortType(path = path, site = site, name = entry_name,
                                    declared = written, reason = :scalar_bound) :
                    IllegalPortType(path = path, site = site, name = entry_name, declared = P,
                                    reason = refused[1], position = refused[2]))
            end
            tier === DISCRETE && _is_marker(P) &&
                push!(diags, DeclarationOnWrongTier(path = path, declaration = name,
                                                   reason = :pinned_entry, entry = entry_name,
                                                   announced = :discrete))
        end
    end
    length(diags) == recorded ? tier : nothing
end

# --- the walk's memos (§9.7, §13.3, Appendix C) -------------------------------

# Design: §8.8, §13.3, Appendix C.
"""
The face lists of each assembly the running walk evaluated, keyed by instance,
`nothing` outside a walk.
"""
const WALK_FACES = ScopedValue{Union{Nothing,IdDict{Any,Tuple{Vector{String},Vector{String}}}}}(nothing)

# Design: §9.7.
# The key omits the path, which only the derivation's diagnostics read.
"""
The child lists the running walk derived, keyed by instance, `nothing` outside a
walk.
"""
const WALK_CHILDREN = ScopedValue{Union{Nothing,IdDict{Any,Vector{Child}}}}(nothing)

# A hit is the cached vector itself, shared and uncopied, so a caller only
# searches it. Not `get!`, whose closure would capture `assembly` (see `_walk!`).
function _walked_children(base::String, @nospecialize(assembly))
    memo = WALK_CHILDREN[]
    memo === nothing && return _children(base, assembly)
    hit = get(memo, assembly, nothing)
    hit === nothing || return hit
    memo[assembly] = _children(base, assembly)
end

# --- the anonymous assembly (§8.5, §13.7, D-211, D-472) -----------------------

# Design: §8.7, D-184, D-211, D-472.
"""
    Group

An [assembly](@ref g-assembly) written as a value, the form an assembly takes
unless domain code needs its type.

A `Group` is an assembly that holds its children and its declarations as field
values. The elements of its `children` field, a `NamedTuple` of
[components](@ref g-component), are its children. Its [`local_wires`](@ref),
[`input_wires`](@ref), [`output_wires`](@ref) and [`sample_times`](@ref) are
ordinary functions of the instance, which read its fields. A wire field holds
the [entries](@ref g-entry) or a function that computes them, as the
constructor states.

The one declaration it adds is [`transparent_container`](@ref). `children` is
[name-transparent](@ref g-container-children), so its elements go by bare key
everywhere a child name appears. That is `"ctl/out" => "plant/u"` for a wire,
`(ctl = Relative(2),)` for a rate, `at("ctl", …)` for a
[condition](@ref g-condition) prefix and `"plant"` for a read path, as in
`signal(sim, "plant", :y)`. A `Group`'s declarations are then textually identical
to a named assembly's. The rate declaration's field-name sugar, keying on the
field rather than on a path segment, keeps working as
`(children = Relative(2),)` for the uniform case.
"""
struct Group{C <: NamedTuple, W, I, O, R <: NamedTuple} <: AbstractComponent
    children::C
    local_wires::W
    input_wires::I
    output_wires::O
    sample_times::R
end

# Design: §8.5, D-303, D-473.
"""
    Group(children; local_wires = (), input_wires = (), output_wires = (),
          sample_times = (;)) -> Group
    Group(g::Group; children = g.children, local_wires = g.local_wires,
          input_wires = g.input_wires, output_wires = g.output_wires,
          sample_times = g.sample_times) -> Group

Return a `Group` over `children`, or a copy of `g` with the given keywords
replaced.

The first form takes `children`, a `NamedTuple` of
[components](@ref g-component), and gives each [assembly](@ref g-assembly)
declaration by the keyword of its name. The second form takes every field from
`g` except those a keyword replaces, so `Group(g; local_wires = rewired)` keeps
the children, the boundary and the rates of `g`.

Each key of `children` is a child's name and a path segment. The build refuses a
key that is no Julia identifier as `IllegalName`.

A wire keyword takes its [entries](@ref g-entry) written out or computed.
Written out, they are a tuple of pairs, or a bare `Pair` for one entry.
Computed, they are a `Function` that receives the `Group` and returns the
entries in either shape.

The `Group` stores a function without calling it. [`local_wires`](@ref),
[`input_wires`](@ref) and [`output_wires`](@ref) call it with the `Group` each
time they are read, and return its result, a bare `Pair` as the one-entry
tuple. A build reads them, so the function runs inside the build. A warning a
helper of the framework raises there, such as `EmptyFaceSelection`, joins the
build's warnings.

A function serves a helper that needs the assembly in hand, which does not
exist while the constructor's arguments are written.
`input_wires = g -> input_passthrough(g, "inner")` exposes the input
[faces](@ref g-face) of the child `inner`, as [`input_passthrough`](@ref)
computes them. The result may mix computed and written entries, as in
`g -> (input_passthrough(g, "inner")..., "cmd" => "act/cmd")`.

A function travels with the second form. A copy with other children computes
its entries from those children.

A field that holds a function does not hold the entries. Read them through the
declaration, `input_wires(g)`, never through the field, `g.input_wires`.

# Keywords

- `children`: the children of the copy, in the second form.
- `local_wires`: the wires between children, as [`local_wires`](@ref) returns
  them, or a function of the `Group` that returns them.
- `input_wires`: the inward boundary, as [`input_wires`](@ref) returns it, or
  a function of the `Group` that returns it.
- `output_wires`: the outward boundary, as [`output_wires`](@ref) returns it,
  or a function of the `Group` that returns it.
- `sample_times`: the rates of the children, keyed by bare child name, as
  [`sample_times`](@ref) returns them. It takes no function, and one given is
  a `MethodError` at construction.

# Examples

```jldoctest
julia> import Redstone: Group, input_passthrough, input_wires

julia> import Redstone.Library: UnitDelay

julia> inner = Group((; hold = UnitDelay(0.0)); input_wires = "u" => "hold/u");

julia> outer = Group((; inner); input_wires = g -> input_passthrough(g, "inner"; prefix = ""));

julia> input_wires(outer)
("u" => "inner/u",)
```
"""
Group(children; local_wires = (), input_wires = (), output_wires = (),
      sample_times = (;)) =
    Group(children, _entries(local_wires), _entries(input_wires),
          _entries(output_wires), sample_times)

# Design: §8.5, D-473.
Group(g::Group; children = g.children, local_wires = g.local_wires,
      input_wires = g.input_wires, output_wires = g.output_wires,
      sample_times = g.sample_times) =
    Group(children; local_wires, input_wires, output_wires, sample_times)

_entries(wires::Pair) = (wires,)
_entries(wires) = wires

# Design: §8.5, §8.8, §9.7, D-289, D-473.
# `g` is unspecialized, here and in the three wire declarations, so each
# compiles once for every `Group`. `getfield` avoids a `getproperty` compiled
# per group type.
_declared(fn::Function, @nospecialize(g)) = _entries(fn(g))
_declared(wires, @nospecialize(g)) = wires

local_wires(@nospecialize(g::Group)) = _declared(getfield(g, :local_wires), g)
input_wires(@nospecialize(g::Group)) = _declared(getfield(g, :input_wires), g)
output_wires(@nospecialize(g::Group)) = _declared(getfield(g, :output_wires), g)
sample_times(g::Group) = g.sample_times
transparent_container(::Group) = :children  # COV_EXCL_LINE
