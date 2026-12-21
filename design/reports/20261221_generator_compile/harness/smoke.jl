# Checks that the ported models build and step: julia --project=test --startup-file=no smoke.jl
include(joinpath(@__DIR__, "models.jl"))
for sc in (:small, :repeated, :distinct)
    t = @elapsed begin
        sim = Simulation(build(model(sc)); Δt_frame = 1//1000)
        init!(sim, condition(sc)); step!(sim)
    end
    println(sc, " ", round(t; digits = 2), " components=", length(0))
end
