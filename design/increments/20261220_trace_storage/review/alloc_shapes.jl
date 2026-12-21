# A drain that records allocates nothing for shapes the suite's three checks
# do not hold: twelve mixed types with wide values, 40 faces touched, a device
# writer, and a replayed record of mixed types.
include(joinpath(@__DIR__, "prelude.jl"))
rng = Xoshiro(7)
stage_all!(target, faces) = stage!(target, (String(f) => randval(rng, FUZZ_TYPES[f]) for f in faces)...)

sim = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(sim, fuzz_zero())
stage_all!(sim, FUZZ_FACES); drain!(sim, sim.data_plane.roster)
stage_all!(sim, FUZZ_FACES)
println("mixed, all 12 touched: ",
        allocated_bytes(drain!, sim, sim.data_plane.roster))
stage_all!(sim, [:w, :p])
println("mixed, w and p: ", allocated_bytes(drain!, sim, sim.data_plane.roster))

dev = Simulation(fuzz_model(); Δt_frame = 1//10)
h = attach!(dev, Pad("d"), Enumerated("w", "m", "e", "b"))
init!(dev, fuzz_zero())
stage_all!(h, [:w, :m, :e, :b]); drain!(dev, dev.data_plane.roster)
stage_all!(h, [:w, :m, :e, :b]); stage_all!(dev, [:t, :u])
println("device and harness, mixed: ", allocated_bytes(drain!, dev, dev.data_plane.roster))

wide = Simulation(wide_root_inputs(20); Δt_frame = 1//10)
init!(wide, wide_zero(20))
all40() = stage!(wide, ("a$i" => rand(rng) for i in 1:20)..., ("b$i" => rand(rng) for i in 1:20)...)
all40(); drain!(wide, wide.data_plane.roster)
all40()
println("40 faces touched: ", allocated_bytes(drain!, wide, wide.data_plane.roster))

# a drain that maps a page: fill to within one record of the end
trc = wide.run.trace
bytes = 16 + 40 * 12          # every face touched
while trc.used + bytes ≤ trc.page_bytes
    all40(); drain!(wide, wide.data_plane.roster)
end
all40()
m0 = LOG_MAPPED[]
a = allocated_bytes(drain!, wide, wide.data_plane.roster)
println("drain that maps a page: ", a, " B allocated, pages ", length(trc.pages), ", mapped +", LOG_MAPPED[] - m0)

# replayed mixed records
src = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(src, fuzz_zero())
for k in 1:6; stage_all!(src, FUZZ_FACES); step!(src); end
rec = trace(src)
tgt = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(tgt, fuzz_zero())
replay!(tgt, rec; to_boundary = 2)
hooks = LoopHooks(tgt, tgt.data_plane.roster, nothing, Bool[])
frame_top!(hooks)
println("replayed mixed record: ", allocated_bytes(frame_top!, hooks), " B; read-back equal: ",
        same_batches(trace(tgt).batches, rec.batches[1:4]))
