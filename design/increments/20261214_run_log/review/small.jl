# Some hundreds of small models: MODE=dropped (a new simulation each, dropped), kept (each kept
# alive), doors (one simulation, a door each). Default bound.
include(joinpath(@__DIR__, "common.jl"))
const N = parse(Int, get(ENV, "N", "300")); const FRAMES = parse(Int, get(ENV, "FRAMES", "200"))
const MODE = get(ENV, "MODE", "dropped")
const KEPT = Any[]
ms = Float64[]
shared = Simulation(small_model(); Δt_frame = 1 // 1000)
@noinline function one(frames, ms)
    sim = MODE == "doors" ? shared : Simulation(small_model(); Δt_frame = 1 // 1000)
    t = @elapsed init!(sim)
    push!(ms, 1000t)
    run!(sim; t_end = frames / 1000)
    MODE == "kept" && push!(KEPT, sim)
    nothing
end
one(10, Float64[]); empty!(KEPT); GC.gc()
println("start foot $(round(Int, foot_mb())) MB mapped $(mapped_mb()) MiB"); flush(stdout)
f0 = fulls(); t0 = time()
for k in 1:N
    one(FRAMES, ms)
end
total = time() - t0
println("SUMMARY small MODE=$MODE N=$N: door median $(round(median(ms); digits = 2)) ms p99 $(round(quantile(ms, 0.99); digits = 1)) ms max $(round(maximum(ms); digits = 1)) ms, sum of doors $(round(sum(ms); digits = 0)) ms, total $(round(total; digits = 1)) s, full collections $(fulls() - f0), mapped $(mapped_mb()) MiB, end foot $(round(Int, foot_mb())) MB")
