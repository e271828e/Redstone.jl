# The warm build's time against the fleet's size, whole and step by step.
include(joinpath(@__DIR__, "common.jl"))

sizes = parse.(Int, split(get(ENV, "SIZES", "1,2,5,10,20,40"), ","))
passthrough = get(ENV, "PASSTHROUGH", "1") == "1"
table = Dict{Int,Vector{Pair{String,Float64}}}()
whole = Dict{Int,Float64}()
count = Dict{Int,Int}()
for n in sizes
    root = fleet_root(n; passthrough)
    b = R.build(root; activations = ACTS)
    count[n] = length(b.structure.components)
    whole[n] = best(() -> R.build(root; activations = ACTS))
    table[n] = best_steps(root)
    @printf("FLEET %3d components %5d build %10.2f ms  steps' sum %10.2f ms\n", n, count[n], whole[n],
            sum(last, table[n]))
end
println()
@printf("%-28s", "step")
foreach(n -> @printf("%10d", n), sizes)
@printf("%8s\n", "order")
for i in eachindex(table[sizes[1]])
    @printf("%-28s", first(table[sizes[1]][i]))
    foreach(n -> @printf("%10.3f", last(table[n][i])), sizes)
    a, b = sizes[end-1], sizes[end]
    @printf("%8.2f\n", log(last(table[b][i]) / last(table[a][i])) / log(count[b] / count[a]))
end
