# The leaf walk over a signal's type: it counts, names, flattens and rebuilds a
# value, and its builders serve the continuous state and the table's per-eltype
# blocks. Placement's refusals, the activation walk and the wire relation
# follow.
# Design: §4.1, §4.3, §7.1, §7.2, D-162, D-238, D-507, D-518.

# Design: §4.3, D-518.
# Every walk below assumes placement has refused a type that is not isbits.
_atom(@nospecialize(P::Type)) = P <: Real || P <: Enum

"""
    nleaves(P)

The number of leaves a value of type `P` occupies, one per real or enum, at layout only.
"""
nleaves(::Type{<:Real}) = 1  # COV_EXCL_LINE
nleaves(::Type{<:Enum}) = 1  # COV_EXCL_LINE
nleaves(::Type{P}) where {P} = sum(nleaves, fieldtypes(P); init = 0)

leaf_types(::Type{P}) where {P<:Real} = Type[P]
leaf_types(::Type{P}) where {P<:Enum} = Type[P]
leaf_types(::Type{P}) where {P} =
    reduce(vcat, (leaf_types(FT) for FT in fieldtypes(P)); init = Type[])

# Layout's cursors and the signal table's generated blocks both index by this
# order, one per entry.
leaf_eltypes(::Type{P}) where {P} = unique(leaf_types(P))

# Design: §13.4, §14.4, D-276, D-510, D-511.
# Cold path: it allocates a string per leaf, so the nonfinite sweep calls it
# once, at throw time.
"""The dotted name of each leaf of `P` in flat order, as `"pose.x"` or `"m[1,2]"`."""
leaf_names(::Type{P}) where {P} = _leaf_names!(String[], P, "")

function _leaf_names!(out, ::Type{P}, prefix) where {P}
    _atom(P) && return (push!(out, prefix); out)
    for (step, field_type) in _named_parts(P)
        _leaf_names!(out, field_type, _joined(prefix, step))
    end
    out
end

# Design: §14.4, D-507.
# The walk opens an `SArray` by index here and by its one tuple field in the
# builders. The leaves agree, since the tuple holds the elements in index order.
"""Each part the walk descends into, as a pair of its step's spelling and its type."""
_named_parts(::Type{P}) where {P} =
    P <: SArray ?
        ((string("[", join(Tuple(i), ","), "]"), eltype(P)) for i in CartesianIndices(size(P))) :
    P <: Tuple ?
        ((string("[", i, "]"), field_type) for (i, field_type) in enumerate(fieldtypes(P))) :
        ((string(name), field_type) for (name, field_type) in zip(fieldnames(P), fieldtypes(P)))

_joined(prefix, step) = isempty(prefix) || startswith(step, "[") ? string(prefix, step) :
                        string(prefix, ".", step)

# Design: §4.3, D-507.
_unstored_primitive(::Type{P}) where {P} = isprimitivetype(P) && !(P <: Real) && !(P <: Enum)

# Design: Appendix C, D-518.
# The tests run in Appendix C's order. `:recursive` needs the walk's path, so
# `_refused_position` tests it last.
function _refusal_cause(::Type{P}) where {P}
    P <: Function && return :function
    P === Symbol && return :symbol
    P <: Real && isconcretetype(P) && !isbitstype(P) && return :big_real
    ismutabletype(P) && return :mutable
    _unstored_primitive(P) && return :primitive
    isconcretetype(P) || return :not_concrete
    nothing
end

# Design: §4.3, §7.3, D-507, D-518, D-519, D-521.
"""
The cause, dotted position and type of the first type in `P` no port admits, or
`nothing`.
"""
refused_position(::Type{P}) where {P} = _refused_position(P, "", Any[])

# Design: D-078, D-519.
_entry_refusal(site::Symbol, ::Type{P}) where {P} =
    site === :face && !isconcretetype(P) ? (P <: Function ? (:function, "", P) : nothing) :
    refused_position(P)

# Design: §4.3, D-521.
"""The most times one name occurs on the walk's path."""
const MAX_NAME_OCCURRENCES = 32

# Design: D-519, D-521.
# Specialized on the type or the path, a type that grows as it recurs hangs
# inference. `enclosing` holds the walk's ancestors alone, so a type that
# repeats or a name past the cap is refused where it recurs.
Base.@nospecializeinfer function _refused_position(@nospecialize(P), prefix, enclosing::Vector{Any})
    cause = _refusal_cause(P)
    cause === nothing || return (cause, prefix, P)
    (any(T -> T === P, enclosing) ||
     count(T -> Base.typename(T) === Base.typename(P), enclosing) >= MAX_NAME_OCCURRENCES) &&
        return (:recursive, prefix, P)
    _atom(P) && return nothing
    push!(enclosing, P)
    for (step, field_type) in _named_parts(P)
        found = _refused_position(field_type, _joined(prefix, step), enclosing)
        found === nothing || (pop!(enclosing); return found)
    end
    pop!(enclosing)
    nothing
end

# Design: §14.4, D-511.
# The one test of every name the build admits and of each name a leaf address
# spells.
is_identifier(name) = Base.isidentifier(name)

"""
The dotted position and the name of the first field the walk over `P` opens
whose name is no identifier, or `nothing`.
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
# The generators call these at every new type, so they and `_atom` take the type
# with `@nospecialize` and walk its fields by index. `where {P}` would compile
# each again per type (code_rules.md, "Source").

"""
The expression rebuilding a `P` from `buffer` at `offset + base + 1`, and the
next base.
"""
function _reconstruct_expr(@nospecialize(P::Type), base::Int)
    _atom(P) && return :(@inbounds buffer[offset + $(base + 1)]), base + 1
    args = Expr[]
    next_base = base
    for i in 1:fieldcount(P)
        child_expr, next_base = _reconstruct_expr(fieldtype(P, i), next_base)
        push!(args, child_expr)
    end
    _rebuild_expr(P, args), next_base
end

# Design: §7.1, D-507.
# `new` calls none of `P`'s constructors, so a gather returns the value its
# producer stored.
_rebuild_expr(@nospecialize(P::Type), args) =
    P <: Tuple ? Expr(:tuple, args...) :
    P <: NamedTuple ? Expr(:call, P, Expr(:tuple, args...)) :
    Expr(:new, P, args...)

"""
The block storing the leaves of the expression `value_expr` into `buffer` at
`offset + base + 1`, and the next base.
"""
function _flatten_expr(@nospecialize(P::Type), value_expr, base::Int)
    statements = Expr[]
    if _atom(P)
        push!(statements, :(@inbounds buffer[offset + $(base + 1)] = $value_expr))
        return Expr(:block, statements...), base + 1
    else
        next_base = base
        for i in 1:fieldcount(P)
            block, next_base = _flatten_expr(fieldtype(P, i), :(getfield($value_expr, $i)),
                                             next_base)
            push!(statements, block)
        end
        return Expr(:block, statements...), next_base
    end
end

# --- mixed-cell expression builders (compile time) ----------------------------

"""
The expression rebuilding a `P` from the blocks `block<k>` at `offsets[k]`,
advancing `bases`, one per eltype.
"""
function _mreconstruct_expr(@nospecialize(P::Type), eltypes::Vector, bases::Vector{Int})
    if _atom(P)
        eltype_index = findfirst(==(P), eltypes)
        bases[eltype_index] += 1
        return :(@inbounds $(Symbol(:block, eltype_index))[offsets[$eltype_index] +
                                                           $(bases[eltype_index])])
    end
    args = Expr[]
    for i in 1:fieldcount(P)
        push!(args, _mreconstruct_expr(fieldtype(P, i), eltypes, bases))
    end
    _rebuild_expr(P, args)
end

"""
The block storing the leaves of `value_expr` into the blocks `block<k>` at
`offsets[k]`, advancing `bases`, one per eltype.
"""
function _mflatten_expr(@nospecialize(P::Type), value_expr, eltypes::Vector, bases::Vector{Int})
    statements = Expr[]
    if _atom(P)
        eltype_index = findfirst(==(P), eltypes)
        bases[eltype_index] += 1
        push!(statements, :(@inbounds $(Symbol(:block, eltype_index))[offsets[$eltype_index] +
                                                                      $(bases[eltype_index])] =
                                                                      $value_expr))
    else
        for i in 1:fieldcount(P)
            push!(statements,
                  _mflatten_expr(fieldtype(P, i), :(getfield($value_expr, $i)), eltypes, bases))
        end
    end
    Expr(:block, statements...)
end

# --- evaluation-path entry points --------------------------------------------

"""Rebuild a `P` from the `nleaves(P)` entries of `buffer` from `offset + 1` on."""
@generated function reconstruct(::Type{P}, buffer::AbstractVector, offset::Int) where {P}
    expr, _ = _reconstruct_expr(P, 0)
    quote
        $(Expr(:meta, :inline))
        $expr
    end
end

# --- the activation walk (§7.2, D-263, D-265) ---------------------------------

# Design: §8.2.
# Documented in `declare.jl` and defined here, since the entry walk dispatches
# on them.
struct Pinned{P} end
struct NoFeedthrough{P} end

_is_marker(::Type{P}) where {P} = P isa DataType && P.name === Base.typename(Pinned)
_withholds(@nospecialize(P)) = P isa DataType && P.name === Base.typename(NoFeedthrough)

_unmarked(@nospecialize(P)) = _withholds(P) ? P.parameters[1] : P

function _marker_without_type(@nospecialize(P))
    P isa UnionAll || return false
    body = Base.unwrap_unionall(P)
    body isa DataType && (body.name === Base.typename(Pinned) ||
                          body.name === Base.typename(NoFeedthrough))
end

# Design: D-263, D-265.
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

# Design: D-263, D-265.
# A contract entry goes through `retype_entry`, which strips a top marker:
# `retype` walks into one, turning `Pinned{Float64}` into `Pinned{T}`.
"""
`P` with every `Float64` position replaced by `T`, throwing a `TypeError` where a
bound among `P`'s parameters refuses `T`.
"""
retype(::Type{T}, ::Type{Float64}) where {T} = T
function retype(::Type{T}, ::Type{P}) where {T,P}
    P === T && return P
    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P
    P.name.wrapper{(_retype_parameter(T, p) for p in P.parameters)...}
end

# Design: §8.2.
"""`retype(T, P)`, or `nothing` where a bound among `P`'s parameters refuses `T`."""
function _walked_type(::Type{T}, ::Type{P}) where {T,P}
    try
        retype(T, P)
    catch err
        err isa TypeError || rethrow()
        nothing
    end
end

_retype_parameter(::Type{T}, p::Type) where {T} = retype(T, p)
_retype_parameter(::Type{T}, p::Core.TypeofVararg) where {T} =
    isdefined(p, :N) ? Vararg{retype(T, p.T), p.N} : Vararg{retype(T, p.T)}
_retype_parameter(::Type{T}, p) where {T} = p

# Design: §8.2, D-263, D-265.
retype_entry(::Type{T}, ::Type{NoFeedthrough{P}}) where {T,P} = retype_entry(T, P)
retype_entry(::Type{T}, ::Type{Pinned{P}}) where {T,P} = P
retype_entry(::Type{T}, ::Type{P}) where {T,P} = retype(T, P)
# A value where a type goes passes as written: the structure walk refuses it
# as `:not_a_type`, and the barrier throws before anything reads it as a type.
retype_entry(::Type, @nospecialize(entry)) = entry

function retype_value(::Type{T}, value) where {T}
    retyped = retype(T, typeof(value))
    reconstruct(retyped, Any[l isa Float64 ? T(l) : l for l in _leaf_values(value)], 0)
end

_leaf_values(value::Real) = (value,)
_leaf_values(value::Enum) = (value,)
_leaf_values(value::NamedTuple) = Iterators.flatten(map(_leaf_values, values(value)))
_leaf_values(value::Tuple) = Iterators.flatten(map(_leaf_values, value))
_leaf_values(value) = Iterators.flatten(map(_leaf_values,
    ntuple(i -> getfield(value, i), fieldcount(typeof(value)))))

# --- embed-accept (D-238, D-518) ----------------------------------------------

# Unspecialized, it compiles once for every type.
"""
Is `V` a lawful arrival at a cell declared `P` at activation `T`, that is, does lifting
`V`'s `Float64` positions to `T` wherever `P` has `T` give `P` itself?
"""
Base.@nospecializeinfer function _accepts(@nospecialize(P::Type), @nospecialize(V::Type),
                                          @nospecialize(T::Type))
    P === V && return true
    V === Float64 && P === T && return true          # the one embedding
    (P isa DataType && V isa DataType && P.name === V.name &&
     length(P.parameters) == length(V.parameters)) || return false
    for i in 1:length(P.parameters)
        declared, observed = P.parameters[i], V.parameters[i]
        (declared isa Type && observed isa Type ? _accepts(declared, observed, T) :
                                                  declared === observed) || return false
    end
    true
end

# Design: §9.3, §9.5, D-151, D-235, D-249, D-437, D-438.
# The probe calls it on the types of its values and the generated writers on
# their own, so both refuse alike. The activation never lifts a discrete state
# or a mode, so `T` is `Float64` there, where `_accepts` is equality.
"""
Every `ConformanceFailure` of a value of type `observed` where `declared` is due
at activation `T`, by the law `shape` names.
"""
Base.@nospecializeinfer function _mismatches(path::String, what::String,
                                             event::Union{Nothing,Symbol}, shape::Symbol,
                                             @nospecialize(declared::Type),
                                             @nospecialize(observed::Type), @nospecialize(T::Type))
    diags = Diagnostic[]
    refuse(reason; payload...) =
        push!(diags, ConformanceFailure(; path, what, event, shape, reason, payload...))
    activation = shape === :s_init || shape === :mode ? nothing : T
    if !(declared <: NamedTuple)
        declared === observed || _accepts(declared, observed, T) ||
            refuse(:field_type; field = getfield(BARE_FIELD, shape), observed, declared, activation)
        return diags
    end
    observed <: NamedTuple || (refuse(:return_type; observed); return diags)
    declared_fields, observed_fields = _field_names(declared), _field_names(observed)
    if shape !== :mode && !issetequal(declared_fields, observed_fields)
        refuse(:field_set; observed_fields, declared_fields)
        return diags
    end
    for field in (shape === :mode ? observed_fields : declared_fields)
        field in declared_fields || (refuse(:field_set; field, declared_fields); continue)
        P, V = fieldtype(declared, field), fieldtype(observed, field)
        P === V || _accepts(P, V, T) ||
            refuse(:field_type; field, observed = V, declared = P, activation)
    end
    diags
end

"""The field a failure names for a bare declaration, by the failure's `shape`."""
const BARE_FIELD = (ports = :y, state = :x, x_init = :x, s_init = :s, mode = :m)

# By index, since a loop over `fieldnames` compiles per length.
function _field_names(@nospecialize(P::Type))
    names = Symbol[]
    for i in 1:fieldcount(P)
        push!(names, fieldname(P, i))
    end
    names
end

"""Throw the first of the `_mismatches` a generated writer found in its types."""
@noinline _refuse_write(path::String, what::Symbol, event::Union{Nothing,Symbol}, shape::Symbol,
                        @nospecialize(declared::Type), @nospecialize(observed::Type),
                        @nospecialize(T::Type)) =
    throw(DiagnosticError(first(_mismatches(path, String(what), event, shape, declared, observed, T))))

# Design: §8.2, D-263.
_pin_hint(::Type{P}, ::Type{V}, ::Type{T}) where {P,V,T} =
    T === Float64 || P === T ? "" :
    " — if this leaf participates in differentiation, remove its `Pinned`"

# Design: §8.2, D-236, D-263, D-506.
"""
Is a producer declaring `V` a lawful feed for an entry `P`, both retyped at
activation `T`?
"""
function _accepts_wire(::Type{P}, ::Type{V}, ::Type{T}) where {P,V,T}
    isconcretetype(P) && return _accepts(P, V, T)
    # The two candidates below are exact where `P`'s parameters are all `T` or
    # all pinned. The mixed case is D-236's limit.
    V <: P && return true
    walked_type = _walked_type(T, V)
    walked_type !== nothing && walked_type <: P
end

"""Store the leaves of `value` into `buffer` from `offset + 1` on."""
@generated function flatten!(buffer::AbstractVector, offset::Int, value::P) where {P}
    block, _ = _flatten_expr(P, :value, 0)
    quote
        $(Expr(:meta, :inline))
        $block
        nothing
    end
end

# Design: §9.5, D-235, D-249, D-438.
# Fields pair by name, never by position, since the key sets match only as sets.
"""
Write the state `value` into `buffer` from `offset + 1` on, or throw a
`ConformanceFailure` of `shape`, `:x_init` for a derivative, `:state` otherwise.
"""
@generated function flatten_state!(buffer::AbstractVector, offset::Int, value, ::Type{XT},
                                   ::Type{T}, path::String, what::Symbol, shape::Symbol,
                                   event::Union{Nothing,Symbol}) where {XT,T}
    # `:state` and `:x_init` are one law.
    isempty(_mismatches("", "", nothing, :state, XT, value, T)) ||
        return :(_refuse_write(path, what, event, shape, XT, typeof(value), T))
    statements, base = Expr[], 0
    if XT <: NamedTuple
        for field in fieldnames(XT)
            block, base = _flatten_expr(fieldtype(XT, field),
                                        :(getfield(value, $(QuoteNode(field)))), base)
            push!(statements, block)
        end
    else
        push!(statements, first(_flatten_expr(XT, :value, 0)))
    end
    quote
        $(Expr(:meta, :inline))
        $(statements...)
        nothing
    end
end
