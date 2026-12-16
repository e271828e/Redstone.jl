# A sweep of simulations, each opened once and dropped: LOGMAX and FRAMES set the log's size.
include(joinpath(@__DIR__, "common.jl"))
const N = parse(Int, get(ENV, "N", "10")); const FRAMES = parse(Int, get(ENV, "FRAMES", "6000"))
const LOGMAX = parse(Int, get(ENV, "LOGMAX", "6000"))
@noinline function one(frames, ms)
    sim = Simulation(wide_model(); Δt_frame = 1 // 1000)
    t = @elapsed init!(sim; log_max = LOGMAX)
    push!(ms, 1000t)
    run!(sim; t_end = frames / 1000)
    nothing
end
one(10, Float64[]); GC.gc()
println("start foot $(round(Int, foot_mb())) MB mapped $(mapped_mb()) MiB half $(Sys.total_memory() ÷ 2 ÷ 2^20) MiB"); flush(stdout)
ms = Float64[]; f0 = fulls(); peak = 0.0
for k in 1:N
    f = fulls()
    one(FRAMES, ms)
    fm = foot_mb(); global peak = max(peak, fm)
    println("sim $k: door $(round(ms[end]; digits = 1)) ms, collected $(fulls() - f), foot $(round(Int, fm)) MB, mapped $(mapped_mb()) MiB"); flush(stdout)
end
println("SUMMARY sweep LOGMAX=$LOGMAX FRAMES=$FRAMES: door median $(round(median(ms); digits = 1)) ms max $(round(maximum(ms); digits = 1)) ms, full collections $(fulls() - f0) in $N doors, peak foot $(round(Int, peak)) MB, end foot $(round(Int, foot_mb())) MB")
