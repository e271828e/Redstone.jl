# The warm build's steps on four shapes of the same fleet, to separate a level's
# width, the nesting depth, the root inputs' count and the components' count.
include(joinpath(@__DIR__, "topologies_shapes.jl"))

function depth(structure)
    maximum(count(==('/'), entry.path) for entry in structure.components) + 1
end

sizes = parse.(Int, split(get(ENV, "SIZES", "4,8,16"), ","))
shapes = Symbol.(split(get(ENV, "SHAPES", "wide,shared,deep,tree"), ","))
rounds = parse(Int, get(ENV, "ROUNDS", "3"))
watched = ("flatten_tree!", "_check_wires", "N _outputs", "N cell_layout", "N probe_stage2",
           "D cell_layout", "D probe_stage2")
@printf("%-7s %4s %6s %6s %6s %6s %6s %10s", "shape", "n", "comps", "levels", "roots", "width", "depth", "build")
foreach(name -> @printf("%16s", name), watched)
@printf("%12s %10s\n", "tp us/call", "Model")
for shape in shapes, n in sizes
    root = SHAPES[shape](n)
    b = R.build(root; activations = ACTS)
    s = b.structure
    whole = best(() -> R.build(root; activations = ACTS), rounds)
    table = Dict(best_steps(root, rounds))
    decls = R.activation(b, Float64).decls
    faces = [(e.path, f) for (e, d) in zip(s.components, decls) for f in keys(R.keyed_ins(d))]
    tp = 1e3 * best(() -> foreach(f -> R.terminal_producer(s, f), faces), rounds) / length(faces)
    # The model's construction past the build, the deployment and `compile`.
    model = best(() -> R.Model(b; Δt_frame = 1//400, Δt_base = 1//200), rounds)
    @printf("%-7s %4d %6d %6d %6d %6d %6d %10.2f", shape, n, length(s.components), length(s.levels),
            length(s.root_inputs), maximum(length(l.children) for l in s.levels), depth(s), whole)
    foreach(name -> @printf("%16.3f", table[name]), watched)
    @printf("%12.2f %10.2f\n", tp, model)
end
