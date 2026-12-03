# Do B4 and B5 change behaviour on a reachable type? Evaluated into Redstone in this process only.
struct Both; a::Float64; end
Both(xs::Real...) = Both(Float64(sum(xs; init = 0)))
Both() = Both(7.0)
struct OwnVa{T}; a::T; end
OwnVa{T}(xs::Integer...) where {T} = OwnVa{T}(T(sum(xs; init = 0)))
OwnVa() = OwnVa(2.0)
println("landed: Both -> ", probe_value(Both), "; OwnVa{Float64} -> ", probe_value(OwnVa{Float64}))
Core.eval(Redstone, :(_states_default(callee) = hasmethod(callee, Tuple{}) && !any(m -> m.isva, methods(callee))))
println("B4: Both -> ", probe_value(Both), "; OwnVa{Float64} -> ", probe_value(OwnVa{Float64}))
Core.eval(Redstone, :(_states_default(callee) = hasmethod(callee, Tuple{}) && !which(callee, Tuple{}).isva))
Core.eval(Redstone, quote
    function probe_value(::Type{P}) where {P}
        _states_default(P) && return _call_default(P, P)
        hasmethod(P, Tuple{}) && return _construct(P, Any[synthesize_probe_value(F) for F in fieldtypes(P)])
        unparameterized = P.name.wrapper
        if unparameterized !== P && _states_default(unparameterized)
            value = _call_default(unparameterized, P)
            value isa P && return value
        end
        _construct(P, Any[synthesize_probe_value(F) for F in fieldtypes(P)])
    end
end)
println("B5: Both -> ", probe_value(Both), "; OwnVa{Float64} -> ", probe_value(OwnVa{Float64}))
