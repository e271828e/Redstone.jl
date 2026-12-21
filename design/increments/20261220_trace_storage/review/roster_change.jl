# The decode after a roster change at a stopped run, and after restore!.
include(joinpath(@__DIR__, "prelude.jl"))
rng = Xoshiro(3)
sim = Simulation(fuzz_model(); Δt_frame = 1//10)
d1 = Pad("d1"); h1 = attach!(sim, d1, Enumerated("w", "p"))
h2 = attach!(sim, Pad("d2"), Enumerated("e", "t"))
init!(sim, fuzz_zero())
for k in 1:50
    stage!(h1, "w" => randval(rng, SVector{20,Float64}), "p" => randval(rng, Pad7))
    stage!(h2, "t" => randval(rng, NTuple{3,UInt8}))
    stage!(sim, "m" => randval(rng, Mix3), "f" => randval(rng, Float64))
    step!(sim)
end
cp = checkpoint(sim)
stop!(sim); step!(sim)
before = trace(sim)
detach!(sim, d1)
h3 = attach!(sim, Pad("d3"), Enumerated("m", "f", "w"))
after = trace(sim)
println("after detach!/attach!: equal ", same_batches(after.batches, before.batches),
        " schemas ", after.schemas == before.schemas)
restore!(sim, cp)
for k in 1:5
    stage!(h3, "w" => randval(rng, SVector{20,Float64}), "m" => randval(rng, Mix3)); step!(sim)
end
r = trace(sim)
println("after restore!: schemas ", r.schemas, " records ", length(r.batches),
        " types ", [typeof(last(e)) for e in r.batches[end].entries], " frames ", r.frames, " header ", r.header.frame)
twin = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(twin, fuzz_zero())
replay!(twin, before)
println("replay of the pre-change trace on a twin: ", same_batches(trace(twin).batches, before.batches))
