import Redstone: Simulation, trim!, set, linearize
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps
using ControlSystemsBase, LinearAlgebra
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set()).solution
lin = linearize(sim, longitudinal_taps())
A_p = lin.A[1:4, 1:4]; b = lin.B[1:4, 1:1]; c = [0 0 1 0]
L = tf([-2.0, -1.0], [1.0, 0.0]) * ss(A_p, b, c, 0)
m = margin(L)
@show m
@show delaymargin(L)
@time margin(L)
# discrete: c2d of plant with zoh, discrete PI with forward Euler
Ts = 0.02
Gd = c2d(ss(A_p, b, c, 0), Ts, :zoh)
Kd = tf([-2.0, -2.0 + (-1.0)*Ts], [1.0, -1.0], Ts)  # Kp + Ki Ts/(z-1) = (Kp z - Kp + Ki Ts)/(z-1)
Ld = Kd * Gd
@show margin(Ld)
