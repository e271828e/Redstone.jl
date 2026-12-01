# The Bode figure of hunk_ch4_bode_figure.md, rendered to p05_bode.png.
import Redstone: Simulation, trim!, set, linearize, labeled
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps
import ComponentArrays
using LinearAlgebra: I
using CairoMakie
set_theme!(size = (720, 420), fontsize = 13, linewidth = 1.5,
           Axis = (xgridcolor = (:black, 0.08), ygridcolor = (:black, 0.08)))
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
trim!(sim, level_flight(); baseline = set())
open_loop = labeled(linearize(sim, longitudinal_taps()))
states = [:V, :γ, :θ, :q]
A = open_loop.A[states, states]; b = open_loop.B[states, :δe]; c = [0 0 1 0]
Kp, Ki = -2.0, -1.0
G(s) = (c * ((s * I - A) \ b))[1]; K(s) = Kp + Ki / s; L(s) = K(s) * G(s)
ω = exp10.(range(-1, 2; length = 30001))
ω_c = ω[findfirst(w -> abs(L(im * w)) < 1, ω)]
fig = Figure()
ax_gain = Axis(fig[1, 1]; ylabel = "|L| (dB)", xscale = log10)
ax_phase = Axis(fig[2, 1]; ylabel = "∠L (°)", xlabel = "ω (rad/s)", xscale = log10)
lines!(ax_gain, ω, 20log10.(abs.(L.(im .* ω))); color = :black)
lines!(ax_phase, ω, rad2deg.(angle.(L.(im .* ω))); color = :black)
hlines!(ax_gain, 0.0; color = :gray, linestyle = :dash)
hlines!(ax_phase, -180.0; color = :gray, linestyle = :dash)
vlines!(ax_gain, ω_c; color = :gray, linestyle = :dot)
vlines!(ax_phase, ω_c; color = :gray, linestyle = :dot)
linkxaxes!(ax_gain, ax_phase)
hidexdecorations!(ax_gain; grid = false)
save(joinpath(@__DIR__, "p05_bode.png"), fig)
