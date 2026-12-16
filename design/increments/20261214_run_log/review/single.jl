# One simulation opened again and again at the default bound, 10 240 cells.
include(joinpath(@__DIR__, "common.jl"))
const DOORS = parse(Int, get(ENV, "DOORS", "8")); const FRAMES = parse(Int, get(ENV, "FRAMES", "4000"))
sim = Simulation(wide_model(); Δt_frame = 1 // 1000)
init!(sim); run!(sim; t_end = 0.01)   # compile
GC.gc()
println("start foot $(round(Int, foot_mb())) MB mapped $(mapped_mb()) MiB"); flush(stdout)
ms = Float64[]; f0 = fulls()
for k in 1:DOORS
    f = fulls()
    t = @elapsed init!(sim)
    push!(ms, 1000t)
    after_door = foot_mb()
    run!(sim; t_end = FRAMES / 1000)
    println("door $k: $(round(1000t; digits = 1)) ms, collected $(fulls() - f), foot after door $(round(Int, after_door)) MB, after run $(round(Int, foot_mb())) MB, mapped $(mapped_mb()) MiB"); flush(stdout)
end
println("SUMMARY single: door median $(round(median(ms); digits = 1)) ms max $(round(maximum(ms); digits = 1)) ms, full collections $(fulls() - f0) in $DOORS doors, end foot $(round(Int, foot_mb())) MB")
