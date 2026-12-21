include(joinpath(@__DIR__, "prelude.jl"))
sim = Simulation(fuzz_model(); Δt_frame = 1//10)
init!(sim, fuzz_zero())
stage!(sim, "w" => randval(Random.default_rng(), SVector{20,Float64}), "p" => Pad7(true, 2.0))
step!(sim)
t = trace(sim)
@show t.schemas t.batches t.frames sim.run.trace.page_bytes
