# One model, one process: the wall time of `build` through the first `step!`.
#   julia --project=test --startup-file=no one_frame.jl <small|repeated|distinct> <variant>
# <variant> is `stock` or a file of probes/ that swaps generators through `@eval Redstone`.
include(joinpath(@__DIR__, "models.jl"))
scenario = Symbol(ARGS[1])
ARGS[2] == "stock" || include(joinpath(@__DIR__, ARGS[2]))
root = model(scenario); cond = condition(scenario)
t_build = @elapsed bld = build(root)
t_sim = @elapsed sim = Simulation(bld; Δt_frame = 1//1000)
t_init = @elapsed init!(sim, cond)
t_step = @elapsed step!(sim)
ms(t) = round(1e3t; digits = 1)
println("RESULT ", scenario, " ", ARGS[2], " build ", ms(t_build), " sim ", ms(t_sim), " init ", ms(t_init),
        " step ", ms(t_step), " total ", ms(t_build + t_sim + t_init + t_step), " x ",
        hash(sim.model.exec.xbuf))
