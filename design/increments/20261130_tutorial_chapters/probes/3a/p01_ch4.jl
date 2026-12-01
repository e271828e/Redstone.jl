# Chapter 4 probe: the pitch hold by hand, its linearization, margins, tiers.
import Redstone: Simulation, trim!, set, at, combine, init!, run!, series, reads, get_output, get_state,
    get_input_face, taps, linearize, Group, Absolute, state
import Redstone.Library: PID, DiscretePID
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps
using LinearAlgebra

sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set()).solution
plant_lin = linearize(sim, longitudinal_taps())
@show solution

pitch_hold() = Group((; plant = Longitudinal(), θ_ctl = PID(Kp = -2.0, Ki = -1.0));
                     input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
                     local_wires = ("plant/θ" => "θ_ctl/y", "θ_ctl/u" => "plant/δe"))
model = pitch_hold()
display(model)
at_rest = combine(set(u = (θ_ref = solution.θ, δt = solution.δt)),
                  at("plant", set(x = (θ = solution.θ,))),
                  at("θ_ctl", set(x = (q = solution.δe,))))
display(at_rest)
loop = Simulation(model; Δt_frame = 1//200)
display(loop)
init!(loop, at_rest)
display(state(loop, "θ_ctl"))
loop_taps = taps(x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
                      q = get_state("plant", :q), ξ = get_state("θ_ctl", :q)),
                 u = (θ_ref = get_input_face(:θ_ref),), y = (θ = get_output("plant", :θ),))
closed = linearize(loop, loop_taps)
display(closed)
λ = eigvals(closed.A); display(λ)
dc = closed.D - closed.C * (closed.A \ closed.B); @show dc

# by hand
A, B = plant_lin.A, plant_lin.B
Kp, Ki = -2.0, -1.0
iθ = 3
Ap = A[1:4, 1:4]; bδe = B[1:4, 1]; cθ = [0 0 1 0]
A_hand = [Ap - Kp * bδe * cθ  bδe; -Ki * cθ  0]
@show maximum(abs, A_hand - closed.A)
B_hand = [Kp * bδe; Ki]
@show maximum(abs, B_hand - closed.B)

# margins
G(s) = (cθ * ((s * I - Ap) \ bδe))[1]
K(s) = Kp + Ki / s
L(s) = K(s) * G(s)
function bisect(f, a, b)
    for _ in 1:100
        m = (a + b) / 2
        sign(f(m)) == sign(f(a)) ? (a = m) : (b = m)
    end
    (a + b) / 2
end
for ω in (0.01, 0.1, 0.5, 1, 2, 3, 5, 8, 10, 20, 50)
    println(ω, "  |L| = ", abs(L(im*ω)), "  ∠L = ", rad2deg(angle(L(im*ω))))
end
ω_c = bisect(ω -> abs(L(im * ω)) - 1, 0.1, 100.0)
PM = 180 + rad2deg(angle(L(im * ω_c)))
@show ω_c PM
@show delay_margin = deg2rad(PM) / ω_c
# phase crossover
ωgrid = exp10.(range(-2, 3; length = 20001))
phs = [angle(L(im*ω)) for ω in ωgrid]
idx = findall(i -> sign(imag(L(im*ωgrid[i]))) != sign(imag(L(im*ωgrid[i+1]))) , 1:length(ωgrid)-1)
for i in idx
    ω180 = bisect(ω -> imag(L(im*ω)), ωgrid[i], ωgrid[i+1])
    println("phase crossing at ", ω180, " L = ", L(im*ω180), " GM = ", 1/abs(L(im*ω180)))
end
T = 0.02
@show zoh_phase = rad2deg(ω_c * T / 2)

# step on both tiers
function fly(model; Δt_frame = 1//200, kw...)
    sim = Simulation(model; Δt_frame, kw...)
    init!(sim, model.children.θ_ctl isa DiscretePID ?
          combine(set(u = (θ_ref = solution.θ + 0.05, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                  at("θ_ctl", set(s = (q = solution.δe,)))) :
          combine(set(u = (θ_ref = solution.θ + 0.05, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                  at("θ_ctl", set(x = (q = solution.δe,)))))
    run!(sim; t_end = 9.0)
    sim
end
c = fly(pitch_hold())
fc = series(c, reads(θ = get_output("plant", :θ), δe = get_output("θ_ctl", :u)))
dmodel = Group((; plant = Longitudinal(), θ_ctl = DiscretePID(Kp = -2.0, Ki = -1.0));
               input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
               local_wires = ("plant/θ" => "θ_ctl/y", "θ_ctl/u" => "plant/δe"),
               sample_times = (θ_ctl = Absolute(1//50),))
d = fly(dmodel)
display(d)
fd = series(d, reads(θ = get_output("plant", :θ), δe = get_output("θ_ctl", :u)))
@show maximum(fc.θ) maximum(fd.θ) maximum(abs, fc.θ .- fd.θ)
@show fc.t[argmax(fc.θ)] fd.t[argmax(fd.θ)]
@show (maximum(fc.θ) - solution.θ - 0.05)/0.05 (maximum(fd.θ) - solution.θ - 0.05)/0.05
# discrete output changes
ch = fd.t[2:end][diff(fd.δe) .!= 0]
@show ch[1:6] length(ch)
# continuous loop with a delay of T/2: Pade(1) of delay, closed-loop step via matrix exp
for τ in (0.01, 0.02)
    # Pade 1st order: e^{-sτ} ≈ (1 - sτ/2)/(1 + sτ/2); state z: ż = (2/τ)(v - z) ... u_delayed = -v + 2 z
    # build closed loop: plant x (4), ξ, z. v = δe_cmd = Kp(r-θ)+ξ; δe = 2z - v
    n = 6
    Acl = zeros(n, n); Bcl = zeros(n)
    # v = -Kp θ + ξ + Kp r
    vθ = zeros(n); vθ[3] = -Kp; vθ[5] = 1.0; vr = Kp
    δe_row = -vθ; δe_row[6] += 2.0; δe_r = -vr
    Acl[1:4, :] .= [Ap zeros(4,2)] .+ bδe * δe_row'
    Bcl[1:4] .= bδe * δe_r
    Acl[5, 3] = -Ki; Bcl[5] = Ki
    Acl[6, :] .= (2/τ) .* (vθ .- [0,0,0,0,0,1.0]); Bcl[6] = (2/τ) * vr
    ts = 0:0.001:9
    M = [Acl Bcl; zeros(1, n+1)]
    y = [ (exp(M*t)*[zeros(n); 0.05])[3] for t in ts]
    println("Pade delay ", τ, ": peak Δθ = ", maximum(y), " -> θ peak ", solution.θ + maximum(y))
end
