# Applies the rewrites to the tree copies: tree_bundle (R1), tree_builders (R1+R2), tree_walkers (R1+R2+R3).
import pathlib
def sub(tree, file, pairs):
    p = pathlib.Path(tree)/"src"/file; s = p.read_text()
    for a, b in pairs:
        assert s.count(a) == 1, (tree, file, a[:60], s.count(a)); s = s.replace(a, b)
    p.write_text(s)
R1 = [("""    args = map(BN) do field
        field === :x   ? :(reconstruct($XT, xbuf, entry.x_off)) :
        field === :s   ? :(entry.sstore[]) :
        field === :m   ? :(entry.mstore[]) :
        field === :u   ? :($gather(entry.inputs, table)) :
        field === :y_x ? :($gather(entry.y1, table)) :
        field === :y_s ? :($gather(entry.y1, table)) :
        field === :y   ? :($gather(entry.y, table)) :
        field === :ws  ? :(entry.ws) :
        field === :t   ? :(entry.clock.t) :
        field === :Δt  ? :(entry.Δt) :
        throw(InternalInvariant("no source for bundle field $field"))
    end
""", """    args = Expr[]
    for field in BN    # a loop, not a closure over `XT` (code_rules.md, "Source")
        push!(args,
              field === :x   ? :(reconstruct($XT, xbuf, entry.x_off)) :
              field === :s   ? :(entry.sstore[]) :
              field === :m   ? :(entry.mstore[]) :
              field === :u   ? :($gather(entry.inputs, table)) :
              field === :y_x ? :($gather(entry.y1, table)) :
              field === :y_s ? :($gather(entry.y1, table)) :
              field === :y   ? :($gather(entry.y, table)) :
              field === :ws  ? :(entry.ws) :
              field === :t   ? :(entry.clock.t) :
              field === :Δt  ? :(entry.Δt) :
              throw(InternalInvariant("no source for bundle field $field")))
    end
""")]
R2 = [("_atom(::Type{P}) where {P} = P <: Real || P <: Enum", "_atom(@nospecialize(P::Type)) = P <: Real || P <: Enum"),
("function _reconstruct_expr(::Type{P}, base::Int) where {P}", "function _reconstruct_expr(@nospecialize(P::Type), base::Int)"),
("""    for field_type in fieldtypes(P)
        child_expr, next_base = _reconstruct_expr(field_type, next_base)
""", """    for i in 1:fieldcount(P)
        child_expr, next_base = _reconstruct_expr(fieldtype(P, i), next_base)
"""),
("_rebuild_expr(::Type{P}, args) where {P} =", "_rebuild_expr(@nospecialize(P::Type), args::Vector{Expr}) ="),
("function _flatten_expr(::Type{P}, value_expr, base::Int) where {P}", "function _flatten_expr(@nospecialize(P::Type), @nospecialize(value_expr), base::Int)"),
("""        for (i, field_type) in enumerate(fieldtypes(P))
            block, next_base = _flatten_expr(field_type, :(getfield($value_expr, $i)), next_base)
""", """        for i in 1:fieldcount(P)
            block, next_base = _flatten_expr(fieldtype(P, i), :(getfield($value_expr, $i)), next_base)
"""),
("function _mreconstruct_expr(::Type{P}, eltypes::Vector, bases::Vector{Int}) where {P}", "function _mreconstruct_expr(@nospecialize(P::Type), eltypes::Vector, bases::Vector{Int})"),
("""    _rebuild_expr(P, [_mreconstruct_expr(field_type, eltypes, bases) for field_type in fieldtypes(P)])
""", """    args = Expr[]
    for i in 1:fieldcount(P)
        push!(args, _mreconstruct_expr(fieldtype(P, i), eltypes, bases))
    end
    _rebuild_expr(P, args)
"""),
("function _mflatten_expr(::Type{P}, value_expr, eltypes::Vector, bases::Vector{Int}) where {P}", "function _mflatten_expr(@nospecialize(P::Type), @nospecialize(value_expr), eltypes::Vector,\n                        bases::Vector{Int})"),
("""        for (i, field_type) in enumerate(fieldtypes(P))
            push!(statements,
                  _mflatten_expr(field_type, :(getfield($value_expr, $i)), eltypes, bases))
""", """        for i in 1:fieldcount(P)
            push!(statements,
                  _mflatten_expr(fieldtype(P, i), :(getfield($value_expr, $i)), eltypes, bases))
""")]
R3 = [("""leaf_types(::Type{P}) where {P<:Real} = Type[P]
leaf_types(::Type{P}) where {P<:Enum} = Type[P]
leaf_types(::Type{P}) where {P} =
    reduce(vcat, (leaf_types(FT) for FT in fieldtypes(P)); init = Type[])
""", """leaf_types(@nospecialize(P::Type)) = _leaf_types!(Type[], P)
function _leaf_types!(leaves::Vector{Type}, @nospecialize(P::Type))
    _atom(P) && return push!(leaves, P)
    for i in 1:fieldcount(P)
        _leaf_types!(leaves, fieldtype(P, i))
    end
    leaves
end
"""),
("leaf_eltypes(::Type{P}) where {P} = unique(leaf_types(P))", "leaf_eltypes(@nospecialize(P::Type)) = unique(leaf_types(P))"),
("""function _accepts(::Type{P}, ::Type{V}, ::Type{T}) where {P,V,T}
""", """function _accepts(@nospecialize(P::Type), @nospecialize(V::Type), @nospecialize(T::Type))
"""),
("""    all(declared isa Type && observed isa Type ? _accepts(declared, observed, T) :
                                                 declared === observed
        for (declared, observed) in zip(P.parameters, V.parameters))
""", """    for i in 1:length(P.parameters)
        declared, observed = P.parameters[i], V.parameters[i]
        (declared isa Type && observed isa Type ? _accepts(declared, observed, T) :
                                                  declared === observed) || return false
    end
    true
""")]
R3b = [("""@generated map_input(datum::NamedTuple{K}, b::TableBinding) where {K} =
    _unrolled_tuple(i -> :(_map_channel(datum, b, $(QuoteNode(K[i])))), length(K))
""", """@generated function map_input(datum::NamedTuple{K}, b::TableBinding) where {K}
    args = Expr[]
    for i in 1:length(K)
        push!(args, :(_map_channel(datum, b, $(QuoteNode(K[i])))))
    end
    Expr(:block, Expr(:meta, :inline), Expr(:tuple, args...))
end
""")]
sub("tree_bundle", "executor.jl", R1)
sub("tree_builders", "executor.jl", R1); sub("tree_builders", "leaves.jl", R2)
sub("tree_walkers", "executor.jl", R1); sub("tree_walkers", "leaves.jl", R2 + R3); sub("tree_walkers", "bindings.jl", R3b)
