# R5 estimate: what a walk over every u_types entry would add to a build.
# The pre-D-518 predicate `unstorable_position` stands in for the new walk.
using RedstoneExamples, Redstone
const R = Redstone

entry_type(P) = P isa Type && P <: R.Pinned ? P.parameters[1] :
                P isa Type && P <: R.NoFeedthrough ? P.parameters[1] : P

function entries(b)
    types = Any[]
    for e in b.structure.components
        decl = R.u_types(e.instance)
        decl === nothing && continue
        vals = decl isa NamedTuple ? values(decl) : (decl,)
        append!(types, map(entry_type, collect(vals)))
    end
    types
end

for (label, mk) in (("cascade", () -> RedstoneExamples.cascade()),
                    ("sensing", () -> RedstoneExamples.sensing()))
    model = mk()
    t_build_first = @elapsed (b = R.build(model))
    t_build_again = @elapsed R.build(mk())
    types = entries(b)
    concrete = filter(T -> T isa DataType && isconcretetype(T), types)
    # Cold: the first call per type pays its compile. Fresh process, so no type was walked
    # by this predicate yet except through the build's own output ports.
    t_cold = @elapsed foreach(R.unstorable_position, concrete)
    t_warm = @elapsed for _ in 1:1000; foreach(R.unstorable_position, concrete); end
    println(label, ": components ", length(b.structure.components),
            ", u_types entries ", length(types), " (concrete ", length(concrete),
            ", distinct ", length(unique(concrete)), ")")
    println("  build first ", round(t_build_first; digits = 2), " s, build again ",
            round(t_build_again * 1e3; digits = 1), " ms")
    println("  walk over concrete entries: first call ", round(t_cold * 1e3; digits = 2),
            " ms, warm ", round(t_warm / 1000 * 1e6; digits = 2), " µs")
end

# Cold cost of the walk on types the process has never walked.
struct Fresh1; a::Float64; b::NTuple{3,Float64}; end
struct Fresh2{T}; p::Fresh1; q::T; end
for T in (Fresh1, Fresh2{Float64}, Fresh2{Fresh1}, NTuple{6,Float64})
    t = @elapsed R.unstorable_position(T)
    println("fresh ", T, ": first call ", round(t * 1e3; digits = 2), " ms")
end
