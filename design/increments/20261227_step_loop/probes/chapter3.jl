using Redstone, RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight
import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, BS3
const OLD = ENV["OLD"] == "1"
s0 = OLD ? Simulation(Longitudinal(); Δt_frame=1//100) : Simulation(Longitudinal(); h_max=1//100)
sol = trim!(s0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function fly(; init=(;), kw...)
    sim = Simulation(Longitudinal(); kw...)
    init!(sim, set(x=(V=55.0, θ=sol.θ), u=(δe=sol.δe, δt=sol.δt)); init...)
    run!(sim; t_end=120.0)
    series(sim, reads(V=get_output("", :V)))
end
ref = OLD ? fly(Δt_frame=1//100) : fly(h_max=1//100)
gap(f) = maximum(abs(f(t).V-ref(t).V) for t in 0:120)
function rep(name, f)
    d = diff(f.t); s = f.t[1:end-1]
    println(name, ": steps ", length(f.t)-1, " gap ", gap(f), " hash ", hash((f.t, f.V)))
    println("   max len before .25: ", maximum(d[s .< .25]), "  over [3,10): ", extrema(d[(s .>= 3).&(s .< 10)]), " all: ", extrema(d), " n<10s ", count(s .< 10))
end
rep("ref", ref)
if OLD
    rep("1/10", fly(Δt_frame=1, h_max=1//10)); rep("1/3", fly(Δt_frame=1, h_max=1//3))
    f = fly(Δt_frame=1, algorithm=BS3(), h_min=1//1000); rep("bs3", f); println(diff(f.t)[f.t[1:end-1].<10])
    try fly(Δt_frame=1) catch e; showerror(stdout, e) end
else
    L = (; land_at=0:120)
    rep("1/10", fly(h_max=1//10)); rep("1/3", fly(h_max=1//3)); rep("1/10 land", fly(init=L, h_max=1//10)); rep("1/3 land", fly(init=L, h_max=1//3))
    f = fly(h_max=1, algorithm=BS3(), h_min=1//1000); rep("bs3 no land", f); println(diff(f.t)[f.t[1:end-1].<10])
    f = fly(init=L, h_max=1, algorithm=BS3(), h_min=1//1000); rep("bs3 land", f); println(diff(f.t)[f.t[1:end-1].<10])
    try fly(h_max=1) catch e; showerror(stdout, e) end
end
