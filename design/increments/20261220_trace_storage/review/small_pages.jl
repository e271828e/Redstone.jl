# The page floor at the largest record, which a 1 MiB page hides: a RunTrace
# whose page is exactly one full record of the twelve mixed faces, written by
# `_record!` with random masks and decoded against an oracle.
include(joinpath(@__DIR__, "prelude.jl"))
using Redstone: Batch
rng = Xoshiro(11)
sim = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(sim, fuzz_zero())
layout = sim.model.exec.act.layout
schemas = trace(sim).schemas
faces = last(only(schemas))
types = _face_types(layout, faces)
largest = _largest_record(types)
blank = sim.data_plane.harness.blank
full = Batch(blank.staged, map(_ -> true, blank.mask))
println("largest record ", largest, " == _record_size(full) ", first(_record_size(full)))
trc = RunTrace(nothing, schemas, [Redstone._reserved(Vector{UInt8}, (largest,))], largest, 0, 0)
oracle = TraceBatch[]
for k in 1:3000
    mask = rand(rng) < 0.3 ? ntuple(_ -> true, length(faces)) : ntuple(_ -> rand(rng, Bool), length(faces))
    values = ntuple(i -> randval(rng, types[i]), length(faces))
    batch = Batch(convert(typeof(blank.staged), values), mask)
    trc.frames = k
    _record!(trc, 1, batch)
    push!(oracle, TraceBatch(k, 1, Pair{Int,Any}[i => values[i] for i in 1:length(faces) if mask[i]]))
end
decoded = _decoded_batches(trc, layout)
println("pages ", length(trc.pages), " records ", length(decoded), " equal to oracle: ", same_batches(decoded, oracle))
