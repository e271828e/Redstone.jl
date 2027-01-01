using Redstone, RedstoneExamples, LinearAlgebra
import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, get_state, get_input, at, combine, linearize, taps, diagnostics, state
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, pitch_hold
sim = Simulation(Longitudinal(); h_max = 1//100)
sol = trim!(sim, level_flight()).solution
lin = linearize(sim, longitudinal_taps())
pair(λs) = [(ωn = abs(s), ζ = -real(s) / abs(s)) for s in λs if imag(s) > 0]
function at_trim(; discrete = false, θ_step = 0.0, kw...)
    s = Simulation(pitch_hold(; discrete); h_max = 1//200, kw...)
    init!(s, combine(set(u = (θ_ref = sol.θ + θ_step, δt = sol.δt)), at("plant", set(x = (θ = sol.θ,))),
                     at("q_ctl", discrete ? set(s = (u_int = -sol.δe,)) : set(x = (u_int = -sol.δe,)))))
    s
end
ts = taps(x = (; θ_int = get_state("θ_ctl", :u_int), q_int = get_state("q_ctl", :u_int), get_state("plant", (:V, :γ, :θ, :q))...),
          u = (θ_ref = get_input("", :θ_ref),), y = (θ = get_output("plant", :θ),))
c = linearize(at_trim(), ts)
println("ẋ₀ max ", maximum(abs, c.ẋ₀)); println("A "); display(c.A); println("\nB "); display(c.B)
println("\nλ ", eigvals(c.A)); println(pair(eigvals(c.A))); println("dc ", (c.D - c.C * (c.A \ c.B))[1])
pi_controller(Kp, Ki) = (A = [0.0;;], B = [Ki;;], C = [1.0;;], D = [Kp;;])
chain(first, second) = (A = [first.A zeros(size(first.A, 1), size(second.A, 1)); second.B * first.C second.A],
                        B = [first.B; second.B * first.D], C = [zeros(1, size(first.A, 1)) second.C])
close_loop(l) = (A = l.A - l.B * l.C, B = l.B)
plant = (A = lin.A[1:4, 1:4], B = -lin.B[1:4, 1:1])
rate_cut = chain(pi_controller(0.4, 1.2), (; plant..., C = [0 0 0 1]))
rate = close_loop(rate_cut)
att_cut = chain(pi_controller(2.0, 0.5), (; rate..., C = [0 0 0 1 0]))
att = close_loop(att_cut)
println("hand vs framework ", maximum(abs, att.A - c.A), " ", maximum(abs, att.B - c.B))
println("bare ", pair(eigvals(plant.A)), " rate ", pair(eigvals(rate.A)), " both ", pair(eigvals(att.A)))
println("λ rate ", eigvals(rate.A))
ω = exp10.(range(-2, 2; length = 40001))
for (n, l) in (("rate", rate_cut), ("attitude", att_cut))
    L(s) = (l.C * ((s * I - l.A) \ l.B))[1]
    i = findfirst(w -> abs(L(im * w)) < 1, ω); k = [j for j in 2:length(ω) if (abs(L(im * ω[j-1])) < 1) != (abs(L(im * ω[j])) < 1)]
    pm = 180 + rad2deg(angle(L(im * ω[k[end]])))
    println(n, " crossings ", ω[k], " |L| at 0.01 ", abs(L(im * ω[1])), " pm ", pm, " delay margin ", deg2rad(pm) / ω[k[end]], " phase range ", extrema(w -> rad2deg(angle(L(im * w))), ω))
end
fly(s) = (run!(s; t_end = 9.0); series(s, reads(θ = get_output("plant", :θ), V = get_output("plant", :V), δe = get_output("to_elevator"))))
f = fly(at_trim(θ_step = 0.05)); ref = sol.θ + 0.05
println("cont: peak ", maximum(f.θ), " at ", f.t[argmax(f.θ)], " overshoot ", (maximum(f.θ) - sol.θ) / 0.05 - 1, " end err/step ", (f.θ[end] - ref) / 0.05, " V ", f.V[end], " min after peak ", minimum(f.θ[f.t .> 2]) - ref)
println("first crossing of ref ", f.t[findfirst(>=(ref), f.θ)])
for T in (1//50, 1//20, 1//10)
    d = fly(at_trim(; discrete = true, θ_step = 0.05, Δt_base = T)); ch = d.t[2:end][diff(d.δe) .!= 0]
    println(T, " peak ", maximum(d.θ), " gap ", maximum(abs, d.θ - f.θ), " at ", f.t[argmax(abs.(d.θ - f.θ))], " changes ", length(ch), " first ", ch[1:3])
end
for (n, g) in (("no Δt_base", () -> Simulation(pitch_hold(discrete = true); h_max = 1//200)),
               ("linearize", () -> linearize(at_trim(discrete = true, Δt_base = 1//50), ts)),
               ("misplaced", () -> init!(Simulation(pitch_hold(discrete = true); h_max = 1//200, Δt_base = 1//50), combine(set(u = (θ_ref = sol.θ, δt = sol.δt)), at("plant", set(x = (θ = sol.θ,))), at("q_ctl", set(x = (u_int = -sol.δe,)))))))
    try g() catch e; println("== ", n); showerror(stdout, e); println(); println([(typeof(d), (hasproperty(d, :reason) ? d.reason : nothing), (hasproperty(d, :tap) ? d.tap : nothing)) for d in diagnostics(e)]) end
end
# the long step, where the airspeed leaves the trim under the fixed throttle
s = at_trim(θ_step = 0.05); run!(s; t_end = 120.0); g = series(s, reads(θ = get_output("plant", :θ), V = get_output("plant", :V), h = get_output("plant", :h)))
for t in (1, 2, 3, 5, 7, 9, 15, 20, 30, 60, 120); println(t, " θ err ", g(Float64(t)).θ - ref, " V ", g(Float64(t)).V, " h ", g(Float64(t)).h); end
