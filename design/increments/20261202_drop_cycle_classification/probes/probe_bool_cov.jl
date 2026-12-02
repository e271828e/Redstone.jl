# Recording override of probe_value(::Type{Bool}): which surviving testsets reach it.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test, Redstone
const WHERE = String[]
@eval Redstone probe_value(::Type{Bool}) = (push!(Main.WHERE, string(Main.Test.get_testset().description)); false)
RedstoneTests.runonly(ARGS...)
println("HITS ", length(WHERE))
for (name, n) in sort(collect(Dict(w => count(==(w), WHERE) for w in unique(WHERE))); by = last, rev = true)[1:min(end, 8)]
    println("  ", n, "  ", name)
end
