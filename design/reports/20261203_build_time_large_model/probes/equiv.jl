# A digest of everything the build produces, to compare the prototype's builds
# with the snapshot's on every shape.
include(joinpath(@__DIR__, "topologies_shapes.jl"))
using SHA
function digest(b)
    io = IOBuffer()
    s = b.structure
    println(io, s.root_inputs, s.root_types, b.outputs.order)
    foreach(c -> println(io, c.path, c.stage1, c.stage2), b.outputs.components)
    foreach(c -> println(io, c.path, c.policies, c.bundle), b.events.components)
    for T in ACTS
        a = R.activation(b, T)
        println(io, T, a.layout.sizes, a.layout.xblocks, a.layout.root_inputs, a.layout.component_paths)
        foreach(k -> println(io, k, a.layout.addr[k]), sort!(collect(keys(a.layout.addr))))
        foreach(p -> println(io, p), a.products)
        foreach(r -> println(io, r), R.pinning_consumers(s, T))
    end
    bytes2hex(sha256(take!(io)))[1:16]
end
for shape in keys(SHAPES), n in (1, 3, 6)
    println("DIGEST ", shape, " ", n, " ", digest(R.build(SHAPES[shape](n); activations = ACTS)))
end
