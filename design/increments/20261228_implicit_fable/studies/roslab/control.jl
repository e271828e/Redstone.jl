# Questions 7 and 8: controllers, the rejection floor, what a tick does to the proposal, the first step.
include("common.jl")
ms = ["ode23s", "ROS2S", "Rodas23W", "Rodas3", "Rodas3P", "ROS34PW2", "ROS34PRw", "ROS3PRL2", "Rodas4", "Rodas4P", "Rodas4P2", "Rodas5P"]
V = ["PI" => (;), "I" => (; ctrl=:I), "G" => (; ctrl=:G), "PKG" => (; ctrl=:PKG), "PI0802" => (; ctrl=(0.8, 0.2)), "PI1004" => (; ctrl=(1.0, 0.4)), "PI0503" => (; ctrl=(0.5, 0.3)),
     "PI_nogrow" => (; nogrow=true), "G_nogrow" => (; ctrl=:G, nogrow=true),
     "floor.05" => (; rfloor=0.05), "floor.01" => (; rfloor=0.01), "hairer" => (; tickstart=:hairer), "kick" => (; tickstart=:kick), "onreject" => (; tickstart=:onreject),
     "onreject.01" => (; tickstart=:onreject, rfloor=0.01), "I_onreject.01" => (; ctrl=:I, tickstart=:onreject, rfloor=0.01),
     "h0_1e-6" => (; h0=1e-6), "h0_big" => (; h0=1e30)]
probs = [p.name for p in allprobs if !(p.name in ("prothero", "H4_n50", "H4_n100"))]
refs = Dict(n => loadref(n) for n in probs)
jobs = [(n, T, rt, at, v, kw) for n in probs for T in ms for (rt, at) in TOLS for (v, kw) in V]
out = Vector{String}(undef, length(jobs))
@time Threads.@threads :greedy for i in eachindex(jobs)
    n, m, rt, at, v, kw = jobs[i]; P, ref = refs[n]; T = M.tab(m)
    s, e = runone(P, ref, T, rt, at; kw...); out[i] = row(P, T, rt, v, s, e)
end
open("control.csv", "w") do io; println(io, HEAD); foreach(l -> println(io, l), out); end
