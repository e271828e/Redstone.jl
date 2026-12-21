# Fuzzes write and decode over mixed bits types and three writers against an
# oracle of what was staged, then replays the trace on a twin and compares.
include(joinpath(@__DIR__, "prelude.jl"))
seed = parse(Int, get(ARGS, 1, "1")); nframes = parse(Int, get(ARGS, 2, "40000"))
rng = Xoshiro(seed)
sim = Simulation(fuzz_model(); Δt_frame = 1//10)
h1 = attach!(sim, Pad("d1"), Enumerated("p", "g"))
h2 = attach!(sim, Pad("d2"), Enumerated("e", "w", "i8"))
init!(sim, fuzz_zero())
schemas = trace(sim).schemas
println("schemas = ", schemas)
targets = [h1, h2, sim]          # drain order: devices in attachment order, then the harness
oracle = TraceBatch[]
for k in 1:nframes
    frame = sim.run.frame + 1
    for (w, target) in enumerate(targets)
        faces = last(schemas[w])
        rand(rng) < 0.6 || continue
        merged = Dict{Int,Any}()
        for _ in 1:rand(rng, 1:2)                  # a second stage coalesces, newest wins
            chosen = unique(rand(rng, 1:length(faces), rand(rng, 1:length(faces))))
            vals = [i => randval(rng, FUZZ_TYPES[faces[i]]) for i in chosen]
            # an Int on a Float64 face converts at staging
            vals = [faces[i] === :f && rand(rng) < 0.05 ? (i => rand(rng, -9:9)) : (i => v) for (i, v) in vals]
            stage!(target, (String(faces[i]) => v for (i, v) in vals)...)
            for (i, v) in vals
                merged[i] = convert(FUZZ_TYPES[faces[i]], v)
            end
        end
        push!(oracle, TraceBatch(frame, w, Pair{Int,Any}[i => merged[i] for i in sort!(collect(keys(merged)))]))
    end
    step!(sim)
end
trc = trace(sim)
println("records = ", length(trc.batches), " pages = ", length(sim.run.trace.pages),
        " used = ", sim.run.trace.used, " frames = ", trc.frames)
ok = same_batches(trc.batches, oracle)
println("round trip vs oracle: ", ok)
if !ok
    bad = findfirst(i -> !same_record(trc.batches[i], oracle[i]), 1:min(length(trc.batches), length(oracle)))
    println("first mismatch at ", bad, ": ", bad === nothing ? "length" : (trc.batches[bad], oracle[bad]))
end
println("second call equal: ", same_batches(trace(sim).batches, trc.batches))

# replay on a twin, whole and halted
twin = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(twin, fuzz_zero())
replay!(twin, trc)
rt = trace(twin)
println("replayed trace equal: ", same_batches(rt.batches, trc.batches), " schemas ", rt.schemas == trc.schemas,
        " frames ", rt.frames == trc.frames)
println("final inputs equal: ", all(f -> signal(twin, "", f) === signal(sim, "", f), FUZZ_FACES))
half = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(half, fuzz_zero())
upto = nframes ÷ 2 + 3
replay!(half, trc; to_boundary = upto)
ht = trace(half)
println("halted prefix equal: ", same_batches(ht.batches, filter(r -> r.frame ≤ upto, trc.batches)))
# continuation behind inherited schemas, with this run's own writers
stage!(half, "u" => UInt16(7))
# replay mode: what does a live stage do at a halted replay? just record what happens
try
    step!(half)
    println("continuation step ok, frames ", trace(half).frames)
catch err
    println("continuation step threw ", typeof(err))
end
