# How often one build classifies a component and asks the method table, on a
# copy of the source that counts the calls.
include(joinpath(@__DIR__, "topologies_shapes.jl"))
for (shape, n) in ((:wide, 1), (:wide, 10), (:wide, 20), (:deep, 8), (:deep, 16))
    root = SHAPES[shape](n)
    s = R.build(root).structure
    R.CLASSIFY_CALLS[] = 0; R.DECLARES_CALLS[] = 0
    R.build(root; activations = ACTS)
    instances = length(s.components) + length(s.levels)
    @printf("CALLS %-5s %3d instances %5d wires %6d classify %7d (%.1f an instance) _declares %8d (%.0f an instance)\n",
            shape, n, instances, sum(length(l.wires) for l in s.levels), R.CLASSIFY_CALLS[],
            R.CLASSIFY_CALLS[] / instances, R.DECLARES_CALLS[], R.DECLARES_CALLS[] / instances)
end
