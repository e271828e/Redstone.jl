# Which Redstone methods hold a specialization on a typed plane, holder or
# handle after one first run? julia --project=<tree> probes/plane_specs.jl <tree>
tree = ARGS[1]
using Redstone
using Redstone: Group
const L = Redstone.Library
include(joinpath(@__DIR__, "firstuse_multi_models.jl"))
sim = Redstone.Simulation(model_a(); Δt_frame = 1//100)
Redstone.init!(sim, Redstone.set(u = (disturbance = 0.0,)))
Redstone.run!(sim; t_end = 0.5)
ST = typeof(sim.model.exec.table)
hits = String[]
for name in names(Redstone; all = true)
    f = getglobal(Redstone, name)
    f isa Function || continue
    ms = try methods(f) catch; continue end
    for m in ms
        m.module === Redstone || continue
        specs = try collect(Base.specializations(m)) catch; continue end
        for mi in specs
            mi === nothing && continue
            s = try string(mi.specTypes) catch; continue end
            occursin(string(ST), s) || continue
            occursin(r"DataPlane|Published|DeviceHandle|Snapshot", s) || continue
            push!(hits, string(m.name))
        end
    end
end
println(basename(tree), ": ", length(hits), " specializations on ", ST, "'s holders: ", join(sort(unique(hits)), ", "))
