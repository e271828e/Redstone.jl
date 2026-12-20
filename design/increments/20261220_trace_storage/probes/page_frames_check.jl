# Offline check of rt2.jl's `page_frames` rule, unpaced: the Hil device's four
# inputs (a, b, d Float64, c SVector{3}) recorded through drain!, the pages the
# rule computes against the run's own count.
include(joinpath(pwd(), "test", "repl.jl"))
struct Sink4 <: AbstractComponent end
x_init(::Sink4) = nothing
u_types(::Sink4) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink4) = (y = Float64,)
y_feedthrough(::Sink4, (; u)) = (y = u.a,)
sim = Simulation(Group((; sink = Sink4()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"));
                 Δt_frame = 1//1000)
init!(sim, set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0)))
for k in 1:60_000
    t = k / 1000
    stage!(sim, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
    drain!(sim, sim.data_plane.roster)
end
trc = trace(sim)
page, used, mapping = 2^20, 0, Int[]
let; global used
for b in trc.batches
    bytes = 16 + sum(4 + sizeof(typeof(v)) for (_, v) in b.entries; init = 0)
    used + bytes > page && (push!(mapping, b.frame); used = 0)
    used += bytes
end
end
println("computed pages ", 1 + length(mapping), ", run pages ", length(sim.run.trace.pages),
        ", mapping frames ", mapping, ", used ", used, " = run's ", sim.run.trace.used)
