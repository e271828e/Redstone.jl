using Redstone, RedstoneExamples
import Redstone: Simulation, trim!, init!, run!, series, reads, set, get_output, BS3, x_deriv
import RedstoneExamples: Longitudinal, level_flight
sim0 = Simulation(Longitudinal(); h_max = 1//100)
trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
report = trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
sol = report.solution
u = (δe = sol.δe, δt = sol.δt)
function fly(; land_at = (), kw...)
    s = Simulation(Longitudinal(); kw...)
    init!(s, set(x = (V = 55.0, θ = sol.θ), u = u); land_at)
    run!(s; t_end = 120.0)
    series(s, reads(V = get_output("", :V), γ = get_output("", :γ), θ = get_output("", :θ), q = get_output("", :q), h = get_output("", :h)))
end
plain = fly(h_max = 1//100)
wide = 0:120
println("plain reference steps ", length(plain.t) - 1)
steps(f) = length(f.t) - 1
V̇(f, i) = x_deriv(Longitudinal(), (; x = (V = f.V[i], γ = f.γ[i], θ = f.θ[i], q = f.q[i], h = f.h[i]), u)).V
function hermite(f, t)
    i = clamp(searchsortedlast(f.t, t), 1, length(f.t) - 1)
    h = f.t[i+1] - f.t[i]; s = (t - f.t[i]) / h
    (2s^3 - 3s^2 + 1) * f.V[i] + (s^3 - 2s^2 + s) * h * V̇(f, i) + (3s^2 - 2s^3) * f.V[i+1] + (s^3 - s^2) * h * V̇(f, i+1)
end
linear(f, t) = (i = clamp(searchsortedlast(f.t, t), 1, length(f.t) - 1); f.V[i] + (t - f.t[i]) / (f.t[i+1] - f.t[i]) * (f.V[i+1] - f.V[i]))
for (tol, a) in ((1e-3, 1e-6), (1e-4, 1e-7), (1e-5, 1e-8))
    kw = (h_max = 1, algorithm = BS3(reltol = tol, abstol = a), h_min = 1//10_000)
    free = fly(; kw...)
    ruler = fly(h_max = 1//100, land_at = free.t)
    on = maximum(i -> abs(free.V[i] - ruler(free.t[i]).V), eachindex(free.t))
    miss = count(t -> !(t in ruler.t), free.t)
    moved = maximum(t -> abs(ruler(t).V - plain(t).V), wide)
    cut = fly(; kw..., land_at = wide)
    dense = [plain.t[k] for k in eachindex(plain.t)]
    println("reltol $tol: free ", steps(free), " steps, gap at its own boundaries ", on, " (", miss, " of them not landed); ruler ", steps(ruler), " steps, moved by ", moved,
        "\n   cut flight ", steps(cut), " steps, gap ", maximum(t -> abs(cut(t).V - plain(t).V), wide),
        "\n   free, read at whole seconds: held ", maximum(t -> abs(free(t).V - plain(t).V), wide), ", linear ", maximum(t -> abs(linear(free, t) - plain(t).V), wide), ", hermite ", maximum(t -> abs(hermite(free, t) - plain(t).V), wide),
        "\n   hermite over all 12001 instants of the reference ", maximum(k -> abs(hermite(free, plain.t[k]) - plain.V[k]), eachindex(plain.t)))
end
b = fly(h_max = 1//10); r = fly(h_max = 1//100, land_at = b.t)
println("h 1/10: ", steps(b), " steps, gap at own boundaries ", maximum(i -> abs(b.V[i] - r(b.t[i]).V), eachindex(b.t)), " ruler steps ", steps(r))
