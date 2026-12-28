include("common.jl")
for (alg) in (BS3(), BS3(reltol=1e-6, abstol=1e-9), DP5(reltol=1e-6, abstol=1e-9), DP5(reltol=1e-9, abstol=1e-11))
    compare("osc ω=5, tick 0.1", rig(Osc(5.0); tick = 1//10), alg; h_max = 1, t_end = 30.0)
    compare("vdp μ=5, tick 0.1", rig(VdP(5.0); tick = 1//10), alg; h_max = 1, t_end = 30.0)
end
