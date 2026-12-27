# The longest step at which each method keeps the aircraft's short period from growing: |R(hλ)| ≤ 1.
using Redstone, RedstoneExamples, LinearAlgebra
import Redstone: Simulation, trim!, linearize, set, _tableau, RK4, BS3, DP5
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps
s = Simulation(Longitudinal(); h_max = 1//100); trim!(s, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
λ = argmax(imag, eigvals(linearize(s, longitudinal_taps()).A)); println("short period λ = ", λ, "  period ", 2π / imag(λ), "  ζ ", -real(λ) / abs(λ))
function R(A, z)
    (; a, b, scale) = _tableau(A); k = ComplexF64[]
    for r in a; push!(k, 1 + z * sum((r[j] * k[j] for j in eachindex(r)); init = 0.0im)); end
    1 + z * sum(b[j] * k[j] for j in eachindex(b)) / scale
end
for A in (RK4, BS3, DP5)
    h = 0.05; while abs(R(A, h * λ)) ≤ 1; h += 1e-4; end
    println(A, "  longest stable step ", round(h; digits = 3), " s;  growth of the mode over a step of 1 s: ", round(abs(R(A, λ)); sigdigits = 3), " (the true factor is ", round(exp(real(λ)); sigdigits = 2), ")")
end
