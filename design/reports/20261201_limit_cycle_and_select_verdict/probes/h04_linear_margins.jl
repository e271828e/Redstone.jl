# The design study: the elevator loop's classical margins, broken at the actuator's input, the
# 50 ms lag and the closed throttle channel in the loop. Continuous law, then with the tracker's
# sample-and-hold as exp(-iωT/2) sin(ωT/2)/(ωT/2) at 200 Hz and at 50 Hz. No limiter.
include(joinpath(@__DIR__, "h_common.jl")); include(joinpath(@__DIR__, "h_candidates.jl"))
hold(ω, T) = T == 0 ? 1.0 + 0im : exp(-im * ω * T / 2) * sin(ω * T / 2) / (ω * T / 2)
function margins(g, T)
    L = elevator_loop(g); ωs = 10 .^ range(-2, 3; length = 40_001); ls = [L(ω) * hold(ω, T) for ω in ωs]
    ωc, pm, up, down = NaN, NaN, Inf, 0.0
    for i in 2:length(ωs)
        (abs(ls[i - 1]) - 1) * (abs(ls[i]) - 1) < 0 && (ωc = ωs[i]; pm = 180 + rad2deg(angle(ls[i])))
        if imag(ls[i - 1]) * imag(ls[i]) < 0 && real(ls[i]) < 0
            abs(ls[i]) < 1 ? (up = min(up, 1 / abs(ls[i]))) : (down = max(down, 1 / abs(ls[i])))
        end
    end
    (; ωc, pm, up_dB = 20log10(up), down_dB = down == 0 ? -Inf : 20log10(down), delay = 1000 * deg2rad(pm) / ωc)
end
println("design                          | hold    | ωc rad/s  actuator/ωc | PM °  | GM up dB  GM down dB | delay margin ms")
for (label, e) in candidates, (name, T) in (("none", 0.0), ("200 Hz", 1 / 200), ("50 Hz", 1 / 50))
    m = margins(gains_of(e), T)
    @printf("%-31s | %-7s | %6.1f    %5.1f       | %5.1f | %7.1f   %8.1f   | %6.0f\n", label, name, m.ωc, 20 / m.ωc, m.pm, m.up_dB, m.down_dB, m.delay)
end
