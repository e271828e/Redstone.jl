# The leaf walk over a signal's type: it counts, names, flattens and rebuilds a
# value, and its builders serve the continuous state and the table's per-eltype
# blocks. Placement's refusals, the activation walk and the wire relation
# follow.
# Design: §4.1, §4.3, §7.1, §7.2, D-162, D-238, D-507, D-518.

# Every walk over a type or a value takes it with `@nospecialize` and goes by
# index, so one compiled body serves all types. `where {P}` or a closure over `P`
# compiles per type (code_rules.md, "Source").

# Design: §4.3, D-518.
# Every walk below assumes placement has refused a type that is not isbits.
_atom(@nospecialize(P::Type)) = P <: Real || P <: Enum

"""
    nleaves(P)

The number of leaves a value of type `P` occupies, one per real or enum, at layout only.
"""
nleaves(@nospecialize(P::Type)) = length(leaf_types(P))

leaf_types(@nospecialize(P::Type)) = _leaf_types!(Type[], P)

function _leaf_types!(out::Vector{Type}, @nospecialize(P::Type))
    _atom(P) && return push!(out, P)
    for i in 1:fieldcount(P)
        _leaf_types!(out, fieldtype(P, i))
    end
    out
end

# Layout's cursors and the signal table's generated blocks both index by this
# order, one per entry.
leaf_eltypes(@nospecialize(P::Type)) = unique(cell_types(P))

# Design: §9.7, D-162.
# A user's enum would give the table a block, and so a type, of its own. A
# `StopFlag` keeps its block, whose cells are the stop requests (§13.5).
"""The type each leaf of `P` is stored under in the table, in walk order, an enum as its integer."""
cell_types(@nospecialize(P::Type)) = Type[_cell_type(L) for L in leaf_types(P)]
_cell_type(::Type{L}) where {L} = L
_cell_type(::Type{<:Enum{I}}) where {I} = I

# Design: §13.4, §14.4, D-276, D-510, D-511.
# Cold path: it allocates a string per leaf, so the nonfinite sweep calls it
# once, at throw time.
"""The dotted name of each leaf of `P` in flat order, as `"pose.x"` or `"m[1,2]"`."""
leaf_names(@nospecialize(P::Type)) = _leaf_names!(String[], P, "")

function _leaf_names!(out::Vector{String}, @nospecialize(P::Type), prefix::String)
    _atom(P) && return push!(out, prefix)
    for i in 1:_n_parts(P)
        _leaf_names!(out, _part_type(P, i), _joined(prefix, _part_step(P, i)))
    end
    out
end

# Design: §14.4, D-507.
# The walks that spell an address open an `SArray` by index, the builders by its
# one tuple field. The leaves agree, since the tuple holds the elements in index
# order.
_n_parts(@nospecialize(P::Type)) = P <: SArray ? invokelatest(length, P)::Int : fieldcount(P)    # (see `_as_type`)
_part_type(@nospecialize(P::Type), i::Int) = P <: SArray ? eltype(P) : fieldtype(P, i)
_part_step(@nospecialize(P::Type), i::Int) =
    P <: SArray ? string("[", join(Tuple(CartesianIndices(_array_dims(P))[i]), ","), "]") :
    P <: Tuple ? "[$i]" : string(fieldname(P, i))

# `P` is untyped here (see `_as_type`).
_array_dims(@nospecialize(P::Type)) = invokelatest(size, P)::Dims

_joined(prefix::String, step::String) =
    isempty(prefix) || isempty(step) || startswith(step, "[") ? prefix * step : string(prefix, ".", step)

# Design: §4.3, D-507.
_unstored_primitive(@nospecialize(P::Type)) = isprimitivetype(P) && !(P <: Real) && !(P <: Enum)

# Design: Appendix C, D-518.
# The tests run in Appendix C's order. `:recursive` needs the walk's path, so
# `_refused_position` tests it last.
function _refusal_cause(@nospecialize(P::Type))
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
refused_position(@nospecialize(P::Type)) = _refused_position(P, Any[])

# Design: D-078, D-519.
_entry_refusal(site::Symbol, @nospecialize(P::Type)) =
    site === :face && !isconcretetype(P) ? (P <: Function ? (:function, "", P) : nothing) :
    refused_position(P)

# Design: §4.3, D-521.
"""The most times one name occurs on the walk's path."""
const MAX_NAME_OCCURRENCES = 32

# Design: D-519, D-521.
# Specialized on the type or the path, a type that grows as it recurs hangs
# inference. `enclosing` holds the walk's ancestors alone, so a type that
# repeats or a name past the cap is refused where it recurs.
Base.@nospecializeinfer function _refused_position(@nospecialize(P), enclosing::Vector{Any})
    cause = _refusal_cause(P)
    cause === nothing || return (cause, "", P)
    (any(T -> T === P, enclosing) ||
     count(T -> Base.typename(T) === Base.typename(P), enclosing) >= MAX_NAME_OCCURRENCES) &&
        return (:recursive, "", P)
    _atom(P) && return nothing
    push!(enclosing, P)
    found = nothing
    for i in 1:_n_parts(P)
        found = _refused_position(_part_type(P, i), enclosing)
        if found !== nothing
            cause, position, refused = found
            found = (cause, _joined(_part_step(P, i), position), refused)
            break
        end
        P <: SArray && break                     # its elements share one type
    end
    pop!(enclosing)
    found
end

# Design: §14.4, D-511.
# The one test of every name the build admits and of each name a leaf address
# spells.
is_identifier(name) = Base.isidentifier(name)

"""
The dotted position and the name of the first field the walk over `P` opens
whose name is no identifier, or `nothing`.
"""
function misnamed_position(@nospecialize(P::Type))
    _atom(P) && return nothing
    for i in 1:_n_parts(P)
        if !(P <: SArray || P <: Tuple) && !is_identifier(fieldname(P, i))
            step = _part_step(P, i)
            return (step, step)
        end
        found = misnamed_position(_part_type(P, i))
        found === nothing || return (_joined(_part_step(P, i), first(found)), last(found))
        P <: SArray && break                     # (see `_refused_position`)
    end
    nothing
end

# --- expression builders (compile time) --------------------------------------
# A walk calls `leaf` on the type each leaf is stored under, in order, once, so
# `leaf` counts them.
"""The expression rebuilding a `P` from the places `leaf` names."""
function _reconstruct_expr(leaf, @nospecialize(P::Type))
    if _atom(P)
        stored = _cell_type(P)
        place = :(@inbounds $(leaf(stored)))
        return stored === P ? place : :(reinterpret($P, $place))
    end
    args = Expr[]
    for i in 1:fieldcount(P)
        push!(args, _reconstruct_expr(leaf, fieldtype(P, i)))
    end
    _rebuild_expr(P, args)
end

# Design: §7.1, D-507.
# `new` calls none of `P`'s constructors, so a gather returns the value its
# producer stored.
_rebuild_expr(@nospecialize(P::Type), args) =
    P <: Tuple ? Expr(:tuple, args...) :
    P <: NamedTuple ? Expr(:call, P, Expr(:tuple, args...)) :
    Expr(:new, P, args...)

"""The block storing the leaves of `value_expr`, a `P`, into the places `leaf` names."""
function _flatten_expr(leaf, @nospecialize(P::Type), value_expr)
    if _atom(P)
        stored = _cell_type(P)
        stored === P || (value_expr = :(reinterpret($stored, $value_expr)))
        return Expr(:block, :(@inbounds $(leaf(stored)) = $value_expr))
    end
    statements = Expr[]
    for i in 1:fieldcount(P)
        push!(statements, _flatten_expr(leaf, fieldtype(P, i), :(getfield($value_expr, $i))))
    end
    Expr(:block, statements...)
end

"""The leaf function of one `buffer`, read from `offset + 1` on."""
function _buffer_leaves()
    taken = Ref(0)
    leaf(@nospecialize(P)) = :(buffer[offset + $(taken[] += 1)])
end

"""The leaf function of the blocks `block<k>`, one per eltype, read from `offsets[k] + 1` on."""
function _block_leaves(eltypes::Vector{Type})
    taken = zeros(Int, length(eltypes))
    function leaf(@nospecialize(P))
        k = 1
        while eltypes[k] !== P; k += 1 end    # `findfirst`'s closure would capture `P`
        :($(Symbol(:block, k))[offsets[$k] + $(taken[k] += 1)])
    end
end

# --- evaluation-path entry points --------------------------------------------

"""Rebuild a `P` from the `nleaves(P)` entries of `buffer` from `offset + 1` on."""
@generated function reconstruct(::Type{P}, buffer::AbstractVector, offset::Int) where {P}
    quote
        $(Expr(:meta, :inline))
        $(_reconstruct_expr(_buffer_leaves(), P))
    end
end

# --- the activation walk (§7.2, D-263, D-265) ---------------------------------

# Design: §8.2.
# Documented in `declare.jl` and defined here, since the entry walk dispatches
# on them.
struct Pinned{P} end
struct NoFeedthrough{P} end

_is_marker(@nospecialize(P)) = P isa DataType && P.name === Base.typename(Pinned)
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
_holds_marker(@nospecialize(P::Type)) =
    P isa DataType && any(p isa Type && (_is_marker(p) || _withholds(p) || _holds_marker(p))
                          for p in P.parameters)

# Design: §13.5, D-316.
"""
    StopFlag

The type of a [stop-request](@ref g-stop-request) port, an enum with the values
`NO_STOP` and `STOP_REQUESTED`.

An output [port](@ref g-port) declared exactly `StopFlag` is a stop request, whichever
[component](@ref g-component) publishes it. The library's
[`StopRequest`](@ref Redstone.Library.StopRequest) makes one from a `Bool`. The run ends at
the first published [boundary](@ref g-boundary) where a request reads `STOP_REQUESTED`,
unless [`run!`](@ref) or [`step!`](@ref) ignores it through its `ignore_stop_requests`
keyword. [`termination`](@ref) then gives a [`ModelRequestedStop`](@ref) source with the
component's [`stop_reason`](@ref).

A `StopFlag` nested in a port of another type, and a
[root input](@ref g-root-input) carrying one, are refused as `IllegalPortType`.
An input port of this type is an ordinary input.
"""
@enum StopFlag NO_STOP STOP_REQUESTED
_cell_type(::Type{StopFlag}) = StopFlag

# Design: D-263, D-265.
# A contract entry goes through `retype_entry`, which strips a top marker:
# `retype` walks into one, turning `Pinned{Float64}` into `Pinned{T}`.
"""
`P` with every `Float64` position replaced by `T`, throwing a `TypeError` where a
bound among `P`'s parameters refuses `T`.
"""
function retype(@nospecialize(T::Type), @nospecialize(P::Type))
    P === Float64 && return T
    P === T && return P
    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P
    parameters = Any[]
    for p in P.parameters
        push!(parameters, _retype_parameter(T, p))
    end
    P.name.wrapper{parameters...}
end

# Design: §8.2.
"""`retype(T, P)`, or `nothing` where a bound among `P`'s parameters refuses `T`."""
function _walked_type(@nospecialize(T::Type), @nospecialize(P::Type))
    try
        retype(T, P)
    catch err
        err isa TypeError || rethrow()
        nothing
    end
end

_retype_parameter(@nospecialize(T::Type), @nospecialize(p)) =
    p isa Type ? retype(T, p) :
    !(p isa Core.TypeofVararg) ? p :
    isdefined(p, :N) ? Vararg{retype(T, p.T), p.N} : Vararg{retype(T, p.T)}

# Design: §8.2, D-263, D-265.
# A value where a type goes passes as written: the structure walk refuses it
# as `:not_a_type`, and the barrier throws before anything reads it as a type.
function retype_entry(@nospecialize(T::Type), @nospecialize(entry))
    entry = _unmarked(entry)
    entry isa Type ? _is_marker(entry) ? entry.parameters[1] : retype(T, entry) : entry
end

retype_value(@nospecialize(T::Type), @nospecialize(value)) = _embed(retype(T, typeof(value)), value, T)

"""The leaves of `value`, in walk order."""
_leaf_values(@nospecialize(value)) = _leaf_values!(Any[], value)

function _leaf_values!(out::Vector{Any}, @nospecialize(value))
    value isa Union{Real,Enum} && return push!(out, value)
    for i in 1:nfields(value)
        _leaf_values!(out, getfield(value, i))
    end
    out
end

# Design: §7.1, D-507.
# The `P` whose fields are `parts`, by the expression an inner constructor's
# `new(parts...)` lowers to. One compiled body serves every `P`, and it calls
# none of `P`'s constructors, so it runs no user code.
@eval _new(@nospecialize(P::Type), parts::Vector{Any}) =
    $(Expr(:splatnew, :P, :(tuple(parts...))))

# Design: §7.1, §9.3, D-507.
# The probe hands downstream this value, not the stage's literal, or its product
# types diverge from the runtime gather's.
"""
The value a cell of type `P` holds for an accepted `v`, each leaf of another type
than its position's passed through `lift`, the activation scalar as a rule.
"""
function _embed(@nospecialize(P::Type), @nospecialize(v), @nospecialize(lift))
    typeof(v) === P && return v
    _atom(P) && return lift(v)
    parts = Any[]
    for i in 1:nfields(v)
        push!(parts, _embed(fieldtype(P, i), getfield(v, i), lift))
    end
    _new(P, parts)
end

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
    P isa DataType && V isa DataType && P.name === V.name || return false
    # Asserted, since inference forgets the test above, and `length` and the range
    # below are open on an untyped value (see `_as_type`).
    declared_parameters, observed_parameters = (P::DataType).parameters, (V::DataType).parameters
    length(declared_parameters) == length(observed_parameters) || return false
    for i in 1:length(declared_parameters)
        declared, observed = declared_parameters[i], observed_parameters[i]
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
at activation `T`, by the law `shape` names, a bare store's under its letter.
"""
Base.@nospecializeinfer function _mismatches(path::String, what::String,
                                             event::Union{Nothing,Symbol}, shape::Symbol,
                                             @nospecialize(declared::Type),
                                             @nospecialize(observed::Type), @nospecialize(T::Type))
    diags = Diagnostic[]
    flag(reason; payload...) =
        push!(diags, ConformanceFailure(; path, what, event, shape, reason, payload...))
    activation = shape === :s_init || shape === :mode ? nothing : T
    if !(declared <: NamedTuple)
        letter = shape === :mode ? :m : shape === :s_init ? :s : :x
        declared, observed = _keyed_type(declared, letter), _keyed_type(observed, letter)
    end
    observed <: NamedTuple || (flag(:return_type; observed); return diags)
    declared_fields, observed_fields = _field_names(declared), _field_names(observed)
    if shape !== :mode && !issetequal(declared_fields, observed_fields)
        flag(:field_set; observed_fields, declared_fields)
        return diags
    end
    for field in (shape === :mode ? observed_fields : declared_fields)
        field in declared_fields || (flag(:field_set; field, declared_fields); continue)
        P, V = fieldtype(declared, field), fieldtype(observed, field)
        P === V || _accepts(P, V, T) ||
            flag(:field_type; field, observed = V, declared = P, activation)
    end
    diags
end

"""The type of a bare `P` by name, a `NamedTuple` of one field under `letter`."""
_keyed_type(@nospecialize(P::Type), letter::Symbol) = NamedTuple{(letter,),Tuple{P}}

# By index, since a loop over `fieldnames` compiles per length. `fieldname` costs
# six times the read off the tuple.
function _field_names(@nospecialize(P::Type))
    field_names = fieldnames(P)
    names = Symbol[]
    for i in 1:nfields(field_names)
        push!(names, getfield(field_names, i))
    end
    names
end

"""Throw the first of the `_mismatches` a generated writer found in its types."""
@noinline _refuse_write(path::String, what::Symbol, event::Union{Nothing,Symbol}, shape::Symbol,
                        @nospecialize(declared::Type), @nospecialize(observed::Type),
                        @nospecialize(T::Type)) =
    refuse(first(_mismatches(path, String(what), event, shape, declared, observed, T)))

# Design: §8.2, D-263.
_pin_hint(@nospecialize(P::Type), @nospecialize(V::Type), @nospecialize(T::Type)) =
    T === Float64 || P === T ? "" :
    " — if this leaf participates in differentiation, remove its `Pinned`"

# Design: §8.2, D-236, D-263, D-506.
"""
Is a producer declaring `V` a lawful feed for an entry `P`, both retyped at
activation `T`?
"""
function _accepts_wire(@nospecialize(P::Type), @nospecialize(V::Type), @nospecialize(T::Type))
    isconcretetype(P) && return _accepts(P, V, T)
    # The two candidates below are exact where `P`'s parameters are all `T` or
    # all pinned. The mixed case is D-236's limit.
    V <: P && return true
    walked_type = _walked_type(T, V)
    walked_type !== nothing && walked_type <: P
end

"""Store the leaves of `value` into `buffer` from `offset + 1` on."""
@generated function flatten!(buffer::AbstractVector, offset::Int, value::P) where {P}
    quote
        $(Expr(:meta, :inline))
        $(_flatten_expr(_buffer_leaves(), P, :value))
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
    leaf, statements = _buffer_leaves(), Expr[]
    if XT <: NamedTuple
        for field in fieldnames(XT)
            push!(statements, _flatten_expr(leaf, fieldtype(XT, field),
                                            :(getfield(value, $(QuoteNode(field))))))
        end
    else
        push!(statements, _flatten_expr(leaf, XT, :value))
    end
    quote
        $(Expr(:meta, :inline))
        $(statements...)
        nothing
    end
end
