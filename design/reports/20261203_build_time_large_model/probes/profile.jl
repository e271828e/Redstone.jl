# Where the build's time goes on one fleet: the model's counts, the calls of
# the lookups, and a flat profile of the whole build.
include(joinpath(@__DIR__, "common.jl"))
using Profile

n = parse(Int, get(ENV, "FLEET", "10"))
root = fleet_root(n)
acts = (Float64, ProbeDual)
b = R.build(root; activations = acts)
s = b.structure
decls = R.activation(b, Float64).decls
faces = sum(length(keys(R.keyed_ins(d))) for d in decls)
ports = sum(length(keys(R.keyed_outs(d))) for d in decls)
@printf("COUNTS fleet %d components %d levels %d root_inputs %d input_faces %d ports %d wires %d widest_level %d children\n",
        n, length(s.components), length(s.levels), length(s.root_inputs), faces, ports,
        sum(length(l.wires) for l in s.levels), maximum(length(l.children) for l in s.levels))

# One `terminal_producer` call's cost, averaged over every primitive input face.
all_faces = [(e.path, f) for (e, d) in zip(s.components, decls) for f in keys(R.keyed_ins(d))]
tp = best(() -> foreach(f -> R.terminal_producer(s, f), all_faces))
io = best(() -> foreach(e -> R.index_of(s, e.path), s.components))
@printf("LOOKUPS terminal_producer %.2f us a call over %d faces, index_of %.2f us a call\n",
        1e3 * tp / length(all_faces), length(all_faces), 1e3 * io / length(s.components))
allocs = @allocated foreach(f -> R.terminal_producer(s, f), all_faces)
@printf("LOOKUPS terminal_producer allocates %.0f bytes a call\n", allocs / length(all_faces))

Profile.init(n = 10^7, delay = 0.0005)
Profile.clear()
@profile for _ in 1:3
    R.build(root; activations = acts)
end
Profile.print(IOContext(stdout, :displaysize => (200, 220)); format = :flat, sortedby = :count, mincount = 60, noisefloor = 0)
