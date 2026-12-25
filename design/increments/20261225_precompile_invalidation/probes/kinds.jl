# kinds.jl: builds every diagnostic from loosened and from wrong values, positionally and by keyword, one line each
using Redstone, InteractiveUtils
const R = Redstone
kinds(T) = isabstracttype(T) ? reduce(vcat, (kinds(S) for S in subtypes(T)); init = Any[]) : Any[T]
strict(F) = F === String ? "ab" : F === Symbol ? :s : F === Bool ? true : F === Int ? 3 : F === Float64 ? 1.5 :
    F === Any ? 1 : F === Exception ? ErrorException("e") : F isa Union ? strict(first(sort(filter(!=(Nothing), Base.uniontypes(F)); by = string))) :
    F <: Vector ? F() : F <: Tuple ? Tuple(strict(P) for P in F.parameters) : F <: Dict ? F() : missing
loose(F) = F === String ? SubString("xaby", 2, 3) : F === Int ? Int32(3) : F === Float64 ? 1 : F === Bool ? 1 :
    F isa Union && String <: F ? SubString("xaby", 2, 3) :
    F <: Vector{Symbol} ? Any[:a, :b] : F <: Vector{String} ? Any["a", SubString("bc", 1, 1)] : F <: Vector ? Any[] : strict(F)
wrong(F) = F === String ? :sym : F === Symbol ? "str" : F <: Vector ? 3 : F === Int ? 1.5 : "wrong"
show_result(f) = try d = f(); string([(typeof(getfield(d, n)), getfield(d, n)) for n in fieldnames(typeof(d))]) catch e; string("THROWS ", typeof(e)) end
for K in sort(kinds(R.Diagnostic); by = string)
    names, types = fieldnames(K), fieldtypes(K)
    for (label, value) in (("strict", strict), ("loose", loose), ("wrong", wrong))
        println(nameof(K), " ", label, " ", show_result(() -> K(map(value, types)...)))
        K <: R.Warning && continue
        println(nameof(K), " kw ", label, " ", show_result(() -> K(; NamedTuple{names}(map(value, types))...)))
    end
    println(nameof(K), " none ", show_result(() -> K()), "  arity ", show_result(() -> K(1)))
end
