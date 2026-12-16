# A page refused mid-run under `log_max = Inf`, injected in wt_mut: the third
# page's mapping throws `SystemError` (LOG_PAGE_BYTES = 4096 there).
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const R = Redstone
include(joinpath(ARGS[1], "test", "imports.jl")); include(joinpath(ARGS[1], "test", "fixtures.jl"))
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
R.REFUSE_PAGE[] = 3
init!(sim, set(u = (in = 1.0,)); log_max = Inf)
println("per page ", sim.run.log.per_page, " slots")
err = try run!(sim; t_end = 100.0); nothing catch e; e end
println("run! threw: ", err === nothing ? "nothing" : typeof(err))
err === nothing || println(first(sprint(showerror, err), 900))
println("lifecycle: ", lifecycle(sim), ", frame ", sim.run.frame, ", termination ", termination(sim))
for f in (() -> series(sim, reads(y = get_output("c", :y))), () -> status_series(sim))
    try
        s = f(); println("read: ", length(s.t), " boundaries, last t ", isempty(s.t) ? nothing : s.t[end])
    catch e
        println("read threw ", typeof(e), ": ", first(sprint(showerror, e), 300))
    end
end
try
    init!(sim, set(u = (in = 1.0,))); println("init! after: ", lifecycle(sim))
catch e
    println("init! after threw ", typeof(e), ": ", first(sprint(showerror, e), 300))
end
