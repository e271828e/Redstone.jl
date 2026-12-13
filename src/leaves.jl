# Leaf walk over the closed value vocabulary (spec §7.1): real scalars and
# isbits structs whose fields are drawn from the same vocabulary. A static array
# is such a struct to the walk, one tuple field, so its leaves are its elements'
# in index order (D-507). A port value admits two more leaf kinds. An enum
# (§4.1, §8.2) is a primitive isbits type with no fields, one leaf of its own
# eltype, pinned. A concrete immutable type that is not isbits is one *opaque*
# leaf (§4.3, §4.4, D-237), stored whole with its references — the field
# handle. The walk never looks inside either. A struct is rebuilt with `new`,
# so the walk calls no constructor of a type it does not own (§7.1, D-507).
#
# The continuous state buffer is flat by decision (§7.1), and the signal
# table's per-eltype blocks (D-162) reuse the same flatten/reconstruct machinery for cells.

# D-237's opaque leaf: a concrete immutable type that is not isbits — a
# handle, a struct holding a `Ref` — stored whole. A `Symbol` is one by ruling
# (D-243): Julia classifies it mutable, but it is interned and never freed.
# A function type is one too, whatever it captures (§13.9, D-433, D-507): its
# captures are no value the walk opens. An immutable `Real` that is not isbits,
# as `BigFloat` or `Rational{BigInt}`, is one as well, and no real leaf (D-513).
# Abstract types are not leaves and fall through to the struct walk as before;
# `String` is a mutable type to Julia and is refused as such.
_opaque(::Type{P}) where {P} =
    P === Symbol ||
    (isconcretetype(P) && !ismutabletype(P) && (P <: Function || !isbitstype(P)))

# A type the walk stores whole, as one leaf of its own eltype: a real, an enum,
# an opaque leaf. Everything else is a struct it descends, a static array included.
_atom(::Type{P}) where {P} = P <: Real || P <: Enum || _opaque(P)

"""
    nleaves(P)

Number of leaves a value of type `P` occupies in a flat buffer, one per real,
enum or opaque leaf, whatever its eltype. Layout-time only — never on an
evaluation path.
"""
nleaves(::Type{<:Real}) = 1  # COV_EXCL_LINE
nleaves(::Type{<:Enum}) = 1  # COV_EXCL_LINE
nleaves(::Type{P}) where {P} = _opaque(P) ? 1 : sum(nleaves, fieldtypes(P); init = 0)

"""
    leaf_types(P)

The element type of each leaf a value of type `P` occupies, in flat order.
Layout-time only — the shape counterpart of `nleaves`, used to check a declared
cell against the blocks it has to live in. An opaque leaf is its own eltype: the
handle type itself, one entry (D-237).
"""
leaf_types(::Type{P}) where {P<:Real} = Type[P]
leaf_types(::Type{P}) where {P<:Enum} = Type[P]
leaf_types(::Type{P}) where {P} =
    _opaque(P) ? Type[P] :
    reduce(vcat, (leaf_types(FT) for FT in fieldtypes(P)); init = Type[])

"""
    leaf_eltypes(P)

The distinct leaf eltypes of `P`, in first-appearance order over the flat
walk — the one canonical order, shared by layout (which allocates one cursor
per entry) and by the signal table's generated gather/scatter (which bind one
block per entry). `K = length(leaf_eltypes(P))` is a pure function of `P`.
"""
leaf_eltypes(::Type{P}) where {P} = unique(leaf_types(P))

"""
    leaf_names(P)

The dotted spelling of each leaf a value of type `P` occupies, in flat order:
`"q"`, `"v[2]"`, `"m[1,2]"`, `"pose.x"`, `"t[2]"`. The naming counterpart of
`leaf_types`, walking the same leaves; an `SArray`'s elements and a tuple's are
spelled by index, as a selector's index step spells them, so every name resolves
as a leaf address, the build having refused a field name that is no identifier
(§14.4, D-276, D-510, D-511). Cold path only — §13.4's nonfinite
sweep calls it once, at throw time, to name the offending state leaf.
"""
leaf_names(::Type{P}) where {P} = _leaf_names!(String[], P, "")

function _leaf_names!(out, ::Type{P}, prefix) where {P}
    _atom(P) && return (push!(out, prefix); out)
    for (step, field_type) in _named_parts(P)
        _leaf_names!(out, field_type, _joined(prefix, step))
    end
    out
end

# The parts the walk descends into, each with its step: an `SArray`'s elements
# and a tuple's positions by index, any other struct's fields by name (§14.4,
# D-507). The walk's leaves are the same either way, since an `SArray` stores its
# elements as one tuple in index order.
_named_parts(::Type{P}) where {P} =
    P <: SArray ?
        ((string("[", join(Tuple(i), ","), "]"), eltype(P)) for i in CartesianIndices(size(P))) :
    P <: Tuple ?
        ((string("[", i, "]"), field_type) for (i, field_type) in enumerate(fieldtypes(P))) :
        ((string(name), field_type) for (name, field_type) in zip(fieldnames(P), fieldtypes(P)))

_joined(prefix, step) = isempty(prefix) || startswith(step, "[") ? string(prefix, step) :
                        string(prefix, ".", step)

# A primitive type the walk has no leaf kind for: neither a real nor an enum, as
# `Char`, a `Ptr` or a user's `primitive type`. It has no fields, so the walk
# would count no leaf for it and `new` would fill it with stray bits (§4.3, D-507).
_unstored_primitive(::Type{P}) where {P} = isprimitivetype(P) && !(P <: Real) && !(P <: Enum)

"""
    unstorable_position(P)

The dotted name and type of the first type the leaf walk over `P` meets and
cannot store, or `nothing`: a mutable type, or a primitive type that is
neither a real nor an enum. Layout-time only — `place!`'s refusal (D-237, D-507).
"""
unstorable_position(::Type{P}) where {P} = _unstorable_position(P, "")

function _unstorable_position(::Type{P}, prefix) where {P}
    P === Symbol && return nothing               # an opaque leaf by ruling (D-243)
    ismutabletype(P) && return (prefix, P)       # a mutable `Real` too, such as `BigInt`
    _unstored_primitive(P) && return (prefix, P)
    _atom(P) && return nothing                   # the walk never looks inside a leaf or a handle
    for (step, field_type) in _named_parts(P)
        position = _unstorable_position(field_type, _joined(prefix, step))
        position === nothing || return position
    end
    nothing
end

"""
    opaque_position(P)

The dotted name and type of the first opaque leaf the leaf walk over `P` meets,
or `nothing`, read off a `P` the walk can store. Layout-time only — the root
input's refusal (D-237, D-507). Only a function type can sit below the top,
since a struct holding any other opaque leaf is not isbits and so is opaque
itself.
"""
function opaque_position(::Type{P}) where {P}
    leaves = leaf_types(P)
    k = findfirst(_opaque, leaves)
    k === nothing ? nothing : (leaf_names(P)[k], leaves[k])
end

# The one test of a declared name, a child, a face, a contract or store key, a
# field the walk opens, and of each name a leaf address spells: a Julia
# identifier, `Base.isidentifier` as it stands, so every name the build admits
# parses (§14.4, D-511).
is_identifier(name) = Base.isidentifier(name)

"""
    misnamed_position(P)

The dotted position and the name of the first field the leaf walk over `P` opens
whose name is no identifier, or `nothing`. A leaf address could not spell it.
The walk never looks inside a leaf or a handle, and an `SArray`'s elements and a
tuple's are steps by index, which name nothing. Layout-time only — `place!`'s
refusal, and the store check's for an `s` or `m` value.
"""
misnamed_position(::Type{P}) where {P} = _misnamed_position(P, "")

function _misnamed_position(::Type{P}, prefix) where {P}
    _atom(P) && return nothing
    by_name = !(P <: SArray || P <: Tuple)
    for (step, field_type) in _named_parts(P)
        position = _joined(prefix, step)
        by_name && !is_identifier(step) && return (position, step)
        found = _misnamed_position(field_type, position)
        found === nothing || return found
    end
    nothing
end

# --- expression builders (compile time) --------------------------------------

# Returns (expr, next_base): `expr` reconstructs a `P` from `buffer` starting at
# `offset + base + 1`, with all indices static relative to `offset`.
function _reconstruct_expr(::Type{P}, base::Int) where {P}
    _atom(P) && return :(@inbounds buffer[offset + $(base + 1)]), base + 1
    args = Expr[]
    next_base = base
    for field_type in fieldtypes(P)
        child_expr, next_base = _reconstruct_expr(field_type, next_base)
        push!(args, child_expr)
    end
    _rebuild_expr(P, args), next_base
end

# A value of `P` from its parts' expressions: a tuple is its own literal and a
# NamedTuple takes its fields as one tuple, Base's own forms; any other struct is
# rebuilt with `new`, which calls none of its constructors, so a gather returns
# the value its producer stored (§7.1, D-507).
_rebuild_expr(::Type{P}, args) where {P} =
    P <: Tuple ? Expr(:tuple, args...) :
    P <: NamedTuple ? Expr(:call, P, Expr(:tuple, args...)) :
    Expr(:new, P, args...)

# Returns (block, next_base): statements storing the leaves of the value
# denoted by expression `value_expr` into `buffer` starting at `offset + base + 1`.
function _flatten_expr(::Type{P}, value_expr, base::Int) where {P}
    statements = Expr[]
    if _atom(P)
        push!(statements, :(@inbounds buffer[offset + $(base + 1)] = $value_expr))
        return Expr(:block, statements...), base + 1
    else
        next_base = base
        for (i, field_type) in enumerate(fieldtypes(P))
            block, next_base = _flatten_expr(field_type, :(getfield($value_expr, $i)), next_base)
            push!(statements, block)
        end
        return Expr(:block, statements...), next_base
    end
end

# --- mixed-cell expression builders (compile time) ----------------------------
# The per-eltype generalization of the two builders above: a cell whose leaves
# span several eltypes lives split across the per-eltype blocks, so leaf i is
# drawn from the block bound as `block<k>` for its own eltype, at
# `offsets[k] + <static index>` — one running base per eltype, all indices static
# relative to the offsets. The homogeneous cell is the `K = 1` case, where
# these emit exactly the single-base expressions above.

function _mreconstruct_expr(::Type{P}, eltypes::Vector, bases::Vector{Int}) where {P}
    if _atom(P)
        eltype_index = findfirst(==(P), eltypes)
        bases[eltype_index] += 1
        return :(@inbounds $(Symbol(:block, eltype_index))[offsets[$eltype_index] +
                                                           $(bases[eltype_index])])
    end
    _rebuild_expr(P, [_mreconstruct_expr(field_type, eltypes, bases) for field_type in fieldtypes(P)])
end

function _mflatten_expr(::Type{P}, value_expr, eltypes::Vector, bases::Vector{Int}) where {P}
    statements = Expr[]
    if _atom(P)
        eltype_index = findfirst(==(P), eltypes)
        bases[eltype_index] += 1
        push!(statements, :(@inbounds $(Symbol(:block, eltype_index))[offsets[$eltype_index] +
                                                                      $(bases[eltype_index])] =
                                                                      $value_expr))
    else
        for (i, field_type) in enumerate(fieldtypes(P))
            push!(statements,
                  _mflatten_expr(field_type, :(getfield($value_expr, $i)), eltypes, bases))
        end
    end
    Expr(:block, statements...)
end

# --- evaluation-path entry points --------------------------------------------

"""
    reconstruct(P, buffer, offset)

Materialize a `P` from `nleaves(P)` consecutive entries of `buffer` starting at
`offset + 1`. Fully unrolled; register-level for isbits `P`.
"""
@generated function reconstruct(::Type{P}, buffer::AbstractVector, offset::Int) where {P}
    expr, _ = _reconstruct_expr(P, 0)
    quote
        $(Expr(:meta, :inline))
        $expr
    end
end

# --- the activation walk (§7.2) ----------------------------------------------
# Declarations are written at concrete `Float64`; cell and view types per
# activation come from this walk over them, never from inference through user
# code. `Float64` leaves and `Float64` type parameters follow the activation
# scalar; everything else (`Int`, `Bool`, sizes) is pinned and passes through,
# and so is a mutable type's parameters (D-263) and a whole entry wrapped in
# `Pinned`, which `retype_entry` strips at the top alone (D-265).

# The contract markers, documented with the declarations (`declare.jl`); defined
# here because the entry walk dispatches on them. `NoFeedthrough` marks an input
# no output stage reads, outermost over `Pinned` (§8.2).
struct Pinned{P} end
struct NoFeedthrough{P} end

_is_marker(::Type{P}) where {P} = P isa DataType && P.name === Base.typename(Pinned)
_withholds(@nospecialize(P)) = P isa DataType && P.name === Base.typename(NoFeedthrough)

# An entry with its top `NoFeedthrough` stripped, any other entry as written.
_unmarked(@nospecialize(P)) = _withholds(P) ? P.parameters[1] : P

# Either marker with no one type under it, as `Pinned` alone or
# `NoFeedthrough{<:Real}`. Unrefused, it would read as an abstract entry.
function _marker_without_type(@nospecialize(P))
    P isa UnionAll || return false
    body = Base.unwrap_unionall(P)
    body isa DataType && (body.name === Base.typename(Pinned) ||
                          body.name === Base.typename(NoFeedthrough))
end

# Either marker below the top of an entry, in a type parameter at any depth: the
# parameter-position pin D-263 rejected, refused as `IllegalPortType` (D-265).
# Read on the declaration as written, so a top `Pinned{Q}` is checked on `Q`.
_holds_marker(::Type{P}) where {P} =
    P isa DataType && any(p isa Type && (_is_marker(p) || _withholds(p) || _holds_marker(p))
                          for p in P.parameters)

# Design: §13.5, D-316.
"""
    StopFlag

The [stop-request](@ref g-stop-request) vocabulary, an enum with the values
`NO_STOP` and `STOP_REQUESTED`.

An output [port](@ref g-port) declared exactly `StopFlag` is a stop request,
whoever publishes it. The build enters each such port in the
[requester roster](@ref g-requester-roster). The loop reads every request at
each published [boundary](@ref g-boundary), unless the advance ignores it
through its `ignore_stop_requests` keyword. A run that a request ends carries a
[`ModelRequestedStop`](@ref) source with the [component](@ref g-component)'s
[`stop_reason`](@ref).

A `StopFlag` nested in a port of another type, and a
[root input](@ref g-root-input) carrying one, are refused as `IllegalPortType`.
An input port of this type is an ordinary input.
"""
@enum StopFlag NO_STOP STOP_REQUESTED

"""
    retype(T, P)

`P` with every `Float64` position replaced by `T`; a position already at `T`
stays, so the walk is idempotent. A mutable type's parameters pin by rule
(D-263). A bound among `P`'s parameters that refuses `T` throws a `TypeError`,
which `_walked_type` reads as no walked type. The marker is not this walk's
business: `retype_entry` strips it at the top of an entry, and one below the
top never reaches a walk (D-265). Build time only.
"""
retype(::Type{T}, ::Type{Float64}) where {T} = T
function retype(::Type{T}, ::Type{P}) where {T,P}
    P === T && return P
    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P
    P.name.wrapper{(_retype_parameter(T, p) for p in P.parameters)...}
end

# `retype(T, P)`, or `nothing` where a bound among `P`'s parameters refuses the
# scalar, as `Table{T, A<:AbstractVector{T}}` with its storage pinned does: no
# type walks to `T`. The structure walk refuses a walked entry so (§8.2), and a
# root input whose consumers all pin keeps its declared type.
function _walked_type(::Type{T}, ::Type{P}) where {T,P}
    try
        retype(T, P)
    catch err
        err isa TypeError || rethrow()
        nothing
    end
end

_retype_parameter(::Type{T}, p::Type) where {T} = retype(T, p)
# A variadic tuple's tail, `Vararg{Float64}` or `Vararg{Float64, N}`, is no
# type but carries one, which follows the scalar like any parameter.
_retype_parameter(::Type{T}, p::Core.TypeofVararg) where {T} =
    isdefined(p, :N) ? Vararg{retype(T, p.T), p.N} : Vararg{retype(T, p.T)}
_retype_parameter(::Type{T}, p) where {T} = p

"""
    retype_entry(T, P)

A contract entry at `T`: a `NoFeedthrough{P}` at its top is `P`'s entry, a
`Pinned{P}` at its top yields `P`, which is also how the markers are stripped at
nominal, and any other entry is `retype` (D-263, D-265).
"""
retype_entry(::Type{T}, ::Type{NoFeedthrough{P}}) where {T,P} = retype_entry(T, P)
retype_entry(::Type{T}, ::Type{Pinned{P}}) where {T,P} = P
retype_entry(::Type{T}, ::Type{P}) where {T,P} = retype(T, P)
# A value where a type goes, a tuple of types or a number, is left as written:
# the walk refuses it as `IllegalPortType` `:not_a_type` (§8.2), and the
# structure barrier throws before anything reads the entry as a type.
retype_entry(::Type, @nospecialize(entry)) = entry

"""
Value counterpart: the same value with its `Float64` leaves converted to `T`.
Every other leaf — a `Bool`, an `Int`, an enum, an opaque handle — is pinned
by the type walk above and passes through untouched.
"""
function retype_value(::Type{T}, value) where {T}
    retyped = retype(T, typeof(value))
    reconstruct(retyped, Any[l isa Float64 ? T(l) : l for l in _leaf_values(value)], 0)
end

_leaf_values(value::Real) = (value,)
_leaf_values(value::Enum) = (value,)
# An opaque leaf is one value, not a field walk (D-237); the tuple arms agree.
# The walk stops where `_opaque` holds, so an isbits function type is one value
# too, as the type walks count it (D-507).
_leaf_values(value::NamedTuple) = isbits(value) ? Iterators.flatten(map(_leaf_values,
    values(value))) : (value,)
_leaf_values(value::Tuple) = isbits(value) ? Iterators.flatten(map(_leaf_values, value)) : (value,)
_leaf_values(value) = isbits(value) && !_opaque(typeof(value)) ? Iterators.flatten(map(_leaf_values,
    ntuple(i -> getfield(value, i), fieldcount(typeof(value))))) : (value,)

# --- embed-accept (D-238) ----------------------
# The relation is decided on the type, not leaf by leaf: `V` is accepted at `P`
# when lifting `V`'s `Float64` positions to `T` exactly where `P` has `T` yields
# `P` itself, compared by identity. Deciding it walks the two parameter lists in
# parallel and constructs no type, so a field name, a non-numeric parameter and
# an array's mutability are refused like any other mismatch; a parameterless
# type compares by identity. A `Float64` lifts to `T` where `P` has `T` and
# nowhere else — **embedded as a zero-partial**, which is what keeps the
# constant-branch idiom (`flow > 0 ? f(x) : 0.0`) legal as written at a `Dual`
# activation. A deliberately pinned `Float64`, an `Int`, a `Bool` lift nowhere,
# so an observed `Dual` at a pinned leaf is an error with a hint rather than a
# silent narrowing. An opaque leaf (D-237) is accepted by identity alone at a
# store: the cell holds it whole, so the lift never enters it, and a handle
# built from literals at a `Dual` activation is refused rather than converted.
# At a wire the entry is a bound and nothing is stored, so a frozen opaque
# arrival is admitted as the producer's cell (D-264).

"""
Is a value of type `V` a lawful arrival at a cell declared `P`, at activation
`T` (D-238)? Lift `V`'s `Float64` positions to `T` wherever `P` has `T`, and
ask whether the result is `P` itself. At a store an opaque leaf is identity
alone; `at_wire` lets the lift enter it (D-237, D-264).
"""
function _accepts(::Type{P}, ::Type{V}, ::Type{T}, at_wire::Bool = false) where {P,V,T}
    P === V && return true
    V === Float64 && P === T && return true          # the one embedding
    _opaque(P) && !at_wire && return false           # a store holds an opaque leaf whole (D-237)
    (P isa DataType && V isa DataType && P.name === V.name &&
     length(P.parameters) == length(V.parameters)) || return false
    all(declared isa Type && observed isa Type ? _accepts(declared, observed, T, at_wire) :
                                                 declared === observed
        for (declared, observed) in zip(P.parameters, V.parameters))
end

# The one honest cause of a `Dual` at a pinned leaf (§8.2, D-263). An arrival
# the lift would admit were it to enter opaque leaves is an opaque leaf the entry
# walks, built at `Float64`, and takes §8.2's two cures for a handle (D-237,
# D-507). A state field is never opaque, so that arm meets a port alone.
_pin_hint(::Type{P}, ::Type{V}, ::Type{T}) where {P,V,T} =
    T === Float64 || P === T ? "" :
    _accepts(P, V, T, true) ?
    " — an opaque leaf the entry walks is stored whole and never lifted from " *
    "`Float64`, so build it at the activation's scalar, or declare the port `Pinned` " *
    "if it holds build-time data alone" :
    " — if this leaf participates in differentiation, remove its `Pinned`"

"""
    _accepts_wire(P, V, T)

Is a producer declaring `V` a lawful feed for an entry declaring `P`, both
retyped at activation `T` (§8.2, D-236, D-263, D-506)? A concrete entry is `_accepts`,
decided on the type, with a frozen opaque arrival admitted as the producer's
cell (D-264). An abstract entry has no leaves to walk, so it is decided on
the whole declaration: `V` as declared, or `V` with every pinned leaf lifted
to `T`, where that type exists, must be `<:` `P`. The two candidates are exact
whenever `P`'s parameters are uniformly `T` or uniformly pinned; the mixed case
is D-236's recorded limit.
"""
function _accepts_wire(::Type{P}, ::Type{V}, ::Type{T}) where {P,V,T}
    isconcretetype(P) && return _accepts(P, V, T, true)
    V <: P && return true
    walked_type = _walked_type(T, V)
    walked_type !== nothing && walked_type <: P
end

"""
    flatten!(buffer, offset, value)

Store the leaves of `value` into `buffer` starting at `offset + 1`. Returns `nothing`.
"""
@generated function flatten!(buffer::AbstractVector, offset::Int, value::P) where {P}
    block, _ = _flatten_expr(P, :value, 0)
    quote
        $(Expr(:meta, :inline))
        $block
        nothing
    end
end

"""
    flatten_state!(buffer, offset, value, XT, T, path, what, shape, event)

The wholesale state write with §9.5's always-on check decided at generation
(D-235): `value`'s key set must equal the state's, and each field must be a lawful
arrival at the state's field type under embed-accept. Fields pair by name,
never by position. A bare state, an `XT` that is no `NamedTuple`, takes the
whole return as one arrival at `XT`, whatever the return's type. `shape` is the
diagnostic's shape: `:x_init` for a derivative, `:state` for a projection or a
handler's `x` key. `event` names the event on a handler's write and is
`nothing` everywhere else (D-249).
"""
@generated function flatten_state!(buffer::AbstractVector, offset::Int, value::NamedTuple{Vs},
                                   ::Type{XT}, ::Type{T}, path::String, what::Symbol,
                                   shape::Symbol,
                                   event::Union{Nothing,Symbol}) where {Vs,XT<:NamedTuple,T}
    state_fields = fieldnames(XT)
    Set(Vs) == Set(state_fields) ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), event = event, reason = :field_set, shape = shape,
            observed_fields = $(collect(Vs)),
            declared_fields = $(collect(state_fields))))))
    statements, base = Expr[], 0
    for field in state_fields
        declared, observed = fieldtype(XT, field), fieldtype(value, field)
        _accepts(declared, observed, T) ||
            return :(throw(DiagnosticError(ConformanceFailure(
                path = path, what = String(what), event = event, reason = :field_type,
                shape = shape,
                field = $(QuoteNode(field)), observed = $observed, declared = $declared,
                activation = $T))))
        block, base = _flatten_expr(declared, :(getfield(value, $(QuoteNode(field)))), base)
        push!(statements, block)
    end
    quote
        $(Expr(:meta, :inline))
        $(statements...)
        nothing
    end
end

# The declared shape picks the law. Against a named state a return that is no
# NamedTuple is the law's first clause failing; a bare state is one arrival,
# decided at generation like the named fields (D-438).
@generated function flatten_state!(buffer::AbstractVector, offset::Int, value::V,
                                   ::Type{XT}, ::Type{T}, path::String, what::Symbol,
                                   shape::Symbol,
                                   event::Union{Nothing,Symbol}) where {V,XT,T}
    XT <: NamedTuple &&
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), event = event, reason = :return_type,
            shape = shape, observed = $V))))
    # `default_name` is declare.jl's, defined after this generator, so the
    # throw calls it rather than the generator.
    _accepts(XT, V, T) ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), event = event, reason = :field_type,
            shape = shape, field = default_name(x_init), observed = $V, declared = $XT,
            activation = $T))))
    block, _ = _flatten_expr(XT, :value, 0)
    quote
        $(Expr(:meta, :inline))
        $block
        nothing
    end
end
