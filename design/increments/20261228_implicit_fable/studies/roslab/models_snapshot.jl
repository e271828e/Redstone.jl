# Stiff model set for the implicit-method survey. Self-contained (only LinearAlgebra).
#
# Every constructor returns `(f!, x0, p, tspan, ticks)`.
#   f!(dx, x, p, t)   in place, generic in the element type of x, dx and t.
#   p                 a NamedTuple; p.held is a Vector{Float64} of zero-order-held values,
#                     p.disc a Vector{Float64} of controller memory. f! reads p.held only.
#   ticks             `nothing`, or `(period = Ts, tick! = tick!)`. `tick!(p, x, t)` recomputes
#                     p.held (and p.disc) in place. It fires at t = 0, Ts, 2Ts, ... up to but
#                     excluding tspan[2]. x is continuous across a tick; only f! jumps.
# Call the constructor again for every run: tick! mutates p.
#
# `SCENARIOS` lists name => zero-argument constructor.

module StiffModels

using LinearAlgebra

export SCENARIOS, KICKPROBE, H1, H2, H3, H4, H5, vanderpol, robertson, hires, H3_guard

# ------------------------------------------------------------------------- helpers

"Linear interpolation on uniform knots `lo + (i-1)h`, clamped at the ends."
@inline function interp(tab::Vector{Float64}, lo::Float64, h::Float64, x)
    n = length(tab)
    s = (x - lo) / h
    s <= 0 && return tab[1] + zero(s)
    s >= n - 1 && return tab[n] + zero(s)
    i = floor(Int, s)
    @inbounds tab[i+1] + (tab[i+2] - tab[i+1]) * (s - i)
end

"One-minus-cosine pulse of height `a` on [t0, t0+T]."
@inline function pulse(t, t0, T, a)
    (t <= t0 || t >= t0 + T) && return zero(t)
    a * (1 - cos(2pi * (t - t0) / T)) / 2
end

const DEG = pi / 180

# ------------------------------------------------ electro-hydraulic actuator (H1, H4)
# States: xv valve opening, pr load pressure, v ram rate [rad/s], d position [rad]
#   xv' = wv (sat(Ka (dcmd - d), ±1) - xv)
#   pr' = wf (xv sqrt(max(1 - sign(xv) pr, 0.01)) - pr - v / vref)
#   v'  = am pr - b v - load
#   d'  = v
# The valve saturation limits the rate, the saturation of dcmd the position.
const ACT = (Ka = 30.0, vref = 1.0, am = 100.0, b = 20.0, dmax = 25DEG)

@inline function actuator!(dx, x, o, dcmd, load, wf, wv)
    @inbounds begin
        xv, pr, v, d = x[o+1], x[o+2], x[o+3], x[o+4]
        cmd = clamp(dcmd, -ACT.dmax, ACT.dmax)
        dx[o+1] = wv * (clamp(ACT.Ka * (cmd - d), -1, 1) - xv)
        drop = xv >= 0 ? 1 - pr : 1 + pr
        dx[o+2] = wf * (xv * sqrt(max(drop, 0.01)) - pr - v / ACT.vref)
        dx[o+3] = ACT.am * pr - ACT.b * v - load
        dx[o+4] = v
    end
    return nothing
end

# --------------------------------------------------------------- H1 short period
# x = [alpha, q, theta, xv, pr, v, d], plus [xI, xD] with the continuous controller
const AF = (Za = -1.2, Zd = -0.15, Ma = -12.0, Ma3 = -60.0, Mq = -1.8, Md = -18.0,
            hd = 100.0, ha = 40.0)
const PID = (Kp = 1.0, Ki = 0.8, Kd = 0.35, N = 50.0)

@inline function airframe!(dx, x, dcmd, p, t)
    @inbounds begin
        a, q, d = x[1], x[2], x[7]
        ag = a + pulse(t, 2.5, 0.6, 3DEG)              # gust seen as incidence
        dx[1] = AF.Za * ag + q + AF.Zd * d
        dx[2] = AF.Ma * ag + AF.Ma3 * ag^3 + AF.Mq * q + AF.Md * d
        dx[3] = q
        actuator!(dx, x, 3, dcmd, AF.hd * d + AF.ha * ag, p.wf, p.wv)
    end
    return nothing
end

h1_digital!(dx, x, p, t) = airframe!(dx, x, p.held[1], p, t)

function h1_continuous!(dx, x, p, t)
    @inbounds begin
        e = p.ref - x[3]
        D = PID.Kd * PID.N * (x[3] - x[9])
        airframe!(dx, x, -(PID.Kp * e + x[8] - D), p, t)
        dx[8] = PID.Ki * e
        dx[9] = PID.N * (x[3] - x[9])
    end
    return nothing
end

"PID, backward-Euler filtered derivative on the measurement, clamped integrator."
function h1_tick!(p, x, t)
    c, Ts, th = p.disc, p.Ts, x[3]                     # disc = [I, D, theta_prev]
    e = p.ref - th
    c[1] = clamp(c[1] + PID.Ki * Ts * e, -0.3, 0.3)
    c[2] = (c[2] + PID.Kd * PID.N * (th - c[3])) / (1 + PID.N * Ts)
    c[3] = th
    p.held[1] = clamp(-(PID.Kp * e + c[1] - c[2]), -ACT.dmax, ACT.dmax)
    return nothing
end

"`wf`: fluid-column pole [rad/s]. `rate`: controller rate [Hz], or 0 for a continuous one."
function H1(; wf = 1e4, rate = 50, tend = 8.0)
    p = (; wf, wv = min(150.0, wf), ref = 5DEG, Ts = rate == 0 ? Inf : 1 / rate,
         held = zeros(1), disc = zeros(3))
    rate == 0 && return (h1_continuous!, zeros(9), p, (0.0, tend), nothing)
    (h1_digital!, zeros(7), p, (0.0, tend), (period = 1 / rate, tick! = h1_tick!))
end

# --------------------------------------------- H2 DC motor, flexible shaft, 1 kHz cascade
# x = [i, wm, thm, wl, thl]; held = [V, Tload]; disc = [integrator volts]
const MOT = (R = 0.5, K = 0.05, Jm = 2e-4, Jl = 4e-4, bm = 1e-4, bl = 2e-4, ks = 12.0,
             ds = 1.6e-3, Vmax = 24.0, imax = 10.0, Kpos = 3.0, Kv = 0.27, gi = 0.4)

function h2!(dx, x, p, t)
    @inbounds begin
        i, wm, thm, wl, thl = x[1], x[2], x[3], x[4], x[5]
        tw = MOT.ks * (thm - thl) + MOT.ds * (wm - wl)
        dx[1] = p.we * ((p.held[1] - MOT.K * wm) / MOT.R - i)
        dx[2] = (MOT.K * i - MOT.bm * wm - tw) / MOT.Jm
        dx[3] = wm
        dx[4] = (tw - MOT.bl * wl - p.held[2]) / MOT.Jl
        dx[5] = wl
    end
    return nothing
end

"Position loop (P + motor-rate damping) commands the current; an integral loop the voltage."
function h2_tick!(p, x, t)
    ref = t >= 0.02 - 1e-9 ? 1.0 : 0.0
    p.held[2] = t >= 0.3 - 1e-9 ? 0.05 : 0.0           # load torque step
    iref = clamp(MOT.Kpos * (ref - x[5]) - MOT.Kv * x[2], -MOT.imax, MOT.imax)
    p.disc[1] = clamp(p.disc[1] + MOT.gi * MOT.R * (iref - x[1]), -MOT.Vmax, MOT.Vmax)
    p.held[1] = p.disc[1]
    return nothing
end

"`we` = R/L [rad/s], the electrical pole."
function H2(; we = 1e4, tend = 0.5)
    p = (; we, held = zeros(2), disc = zeros(1))
    (h2!, zeros(5), p, (0.0, tend), (period = 1e-3, tick! = h2_tick!))
end

# --------------------------------------------------------------- H3 landing gear drop
# x = [zs, vs, zu, vu, ww, V]; heights are zero when the extended gear touches the ground
const LG = (ms = 600.0, mu = 25.0, g = 9.81, lift = 0.7, F0 = 2000.0, L = 0.35, gam = 1.3,
            kstop = 1e6, cstop = 5e3, corf = 6000.0, creb = 3.0, Fc = 500.0,
            kt = 4e5, ct = 0.15, mu_t = 0.6, r = 0.25, Iw = 0.5, vs = 0.5)

function h3!(dx, x, p, t)
    @inbounds begin
        zs, vs, zu, vu, ww, V = x[1], x[2], x[3], x[4], x[5], x[6]
        s, sd = zu - zs, vu - vs                        # stroke, positive in compression
        gas = LG.F0 * (1 / (1 - clamp(s, 0.0, 0.33) / LG.L))^LG.gam
        orf = (sd >= 0 ? LG.corf : LG.creb * LG.corf) * sd * abs(sd)
        stop = s < 0 ? min(LG.kstop * s + LG.cstop * sd, zero(s)) :
               s > 0.33 ? LG.kstop * (s - 0.33) : zero(s)
        fric = LG.Fc * clamp(sd / p.vb, -1, 1)          # seal friction blend
        Fs = gas + orf + stop + fric
        pen = max(-zu, zero(zu))                        # tyre, in contact only
        N = LG.kt * pen * max(1 - LG.ct * vu, 0)
        Fx = LG.mu_t * N * clamp((V - LG.r * ww) / LG.vs, -1, 1)
        dx[1] = vs
        dx[2] = Fs / LG.ms - LG.g * (1 - LG.lift)
        dx[3] = vu
        dx[4] = (N - Fs) / LG.mu - LG.g * (1 - LG.lift)
        dx[5] = LG.r * Fx / LG.Iw
        dx[6] = -Fx / LG.ms
    end
    return nothing
end

"Contact guard: height of the unsprung mass. Use it with an event localizer, or not at all."
H3_guard(x) = x[3]

"`wf` = Fc/(vb mu) [1/s], the rate of the seal friction blend on the unsprung mass."
function H3(; wf = 1e4, tend = 2.0)
    p = (; vb = LG.Fc / (LG.mu * wf), held = Float64[], disc = Float64[])
    h0, s0 = 0.1, -LG.F0 / LG.kstop
    (h3!, [h0 - s0, -2.0, h0, -2.0, 0.0, 40.0], p, (0.0, tend), nothing)
end

# --------------------------------- H4 rigid body, N actuators, M lightly damped modes
# x = [w(3), ang(3), actuators 4N, modes (eta, etad) 2M]; held = [dcmd(N), store]
const RB = (I = (1.0, 2.0, 2.5), damp = (3.0, 1.5, 1.0), stiff = (0.0, 10.0, 6.0), zeta = 0.02)

function h4!(dx, x, p, t)
    N, M = p.N, p.M
    oa, om = 6, 6 + 4N
    @inbounds begin
        w1, w2, w3, a1, a2, a3 = x[1], x[2], x[3], x[4], x[5], x[6]
        I1, I2, I3 = RB.I
        g = pulse(t, 2.0, 0.3, 0.05)
        m1 = (I2 - I3) * w2 * w3 / I1 - RB.damp[1] * w1
        m2 = (I3 - I1) * w3 * w1 / I2 - RB.damp[2] * w2 - RB.stiff[2] * (a2 + g)
        m3 = (I1 - I2) * w1 * w2 / I3 - RB.damp[3] * w3 - RB.stiff[3] * a3
        for j in 1:N
            d = x[oa+4j]
            m1 += p.B[1, j] * d; m2 += p.B[2, j] * d; m3 += p.B[3, j] * d
            actuator!(dx, x, oa + 4(j - 1), p.held[j], AF.hd * d + AF.ha * (a2 + g), p.wf, p.wv)
        end
        for m in 1:M
            eta, etad = x[om+2m-1], x[om+2m]
            m1 += p.G[1, m] * eta; m2 += p.G[2, m] * eta; m3 += p.G[3, m] * eta
            q = p.held[N+1] * p.S[m] + 0.2 * g
            for j in 1:N
                q += p.Phi[j, m] * x[oa+4j]
            end
            dx[om+2m-1] = etad
            dx[om+2m] = p.wm[m]^2 * (q - eta) - 2 * RB.zeta * p.wm[m] * etad
        end
        dx[1], dx[2], dx[3] = m1, m2, m3
        s1, c1 = sincos(a1)
        s2, c2 = sincos(a2)
        dx[4] = w1 + (w2 * s1 + w3 * c1) * s2 / c2
        dx[5] = w2 * c1 - w3 * s1
        dx[6] = (w2 * s1 + w3 * c1) / c2
    end
    return nothing
end

"Attitude PID per axis with a slight modal pickup in the rates, allocated over the actuators."
function h4_tick!(p, x, t)
    N, M, om, Ts = p.N, p.M, 6 + 4p.N, p.Ts
    ref = (10DEG, 4DEG, 2DEG)
    tau = zeros(3)
    for a in 1:3
        rate = x[a]
        for m in 1:M
            rate += 0.02 * p.G[a, m] / 10 * x[om+2m]
        end
        e = ref[a] - x[3+a]
        p.disc[a] = clamp(p.disc[a] + 4.0 * Ts * e, -2.0, 2.0)
        tau[a] = 9.0 * e + p.disc[a] - 3.0 * rate
    end
    for j in 1:N
        p.held[j] = clamp(sum(p.Bi[j, a] * tau[a] for a in 1:3), -ACT.dmax, ACT.dmax)
    end
    p.held[N+1] = t >= 1.0 - 1e-9 ? 0.02 : 0.0          # store release, a step modal load
    return nothing
end

"State count 6 + 4N + 2M. (2,3) gives 20, (6,10) gives 50, (11,25) gives 100."
function H4(; N = 2, M = 3, wf = 1e4, tend = 4.0)
    B = [15 / sqrt(N) * cos(2pi * (j - 1) / max(N, 3) + 2pi * (a - 1) / 3 + 0.3) for a in 1:3, j in 1:N]
    G = [2.0 * sin(1.7a + 2.3m) for a in 1:3, m in 1:M]
    Phi = [0.1 / sqrt(N) * sin(1.1j + 0.9m) for j in 1:N, m in 1:M]
    S = [cos(0.8m) for m in 1:M]
    wm = [30.0 * (350 / 30)^((m - 1) / max(M - 1, 1)) for m in 1:M]
    p = (; N, M, wf, wv = min(150.0, wf), B, Bi = pinv(B), G, Phi, S, wm, Ts = 0.02,
         held = zeros(N + 1), disc = zeros(3))
    (h4!, zeros(6 + 4N + 2M), p, (0.0, tend), (period = 0.02, tick! = h4_tick!))
end

# ------------------------------------------------ H5 engine with a fast fuel actuator
# x = [Nr, T, w, y, vy, i]; held = [u]; disc = [integrator]
# tables on uniform knots, linearly interpolated
const TB = (
    R = [z + 0.08z^2 for z in 0:0.1:1.4],               # coil voltage against current
    A = [0.05 + 0.95 * z^1.5 for z in 0:0.08:1.2],      # fuel flow against valve position
    Q = [1.15 * z - 0.25 * z^2 for z in 0:0.07:1.4],    # torque against fuel flow
    L = [0.08 + 0.8 * z^2.2 for z in 0:0.06:1.2],       # load torque against speed
    H = [0.3 + 0.75 * z^0.8 for z in 0:0.1:2.0])        # gas temperature against w/(0.2+Nr)
const EN = (tN = 1.5, tT = 0.6, ww = 25.0, wy = 80.0, zy = 0.7, Kp = 1.5, Ki = 1.2,
            Tmax = 0.95, Kt = 2.0, rate = 4.0)

@inline tabR(z) = interp(TB.R, 0.0, 0.1, z)
@inline tabA(z) = interp(TB.A, 0.0, 0.08, z)
@inline tabQ(z) = interp(TB.Q, 0.0, 0.07, z)
@inline tabL(z) = interp(TB.L, 0.0, 0.06, z)
@inline tabH(z) = interp(TB.H, 0.0, 0.1, z)

function h5!(dx, x, p, t)
    @inbounds begin
        Nr, T, w, y, vy, i = x[1], x[2], x[3], x[4], x[5], x[6]
        dx[1] = (tabQ(w) * (0.8 + 0.2T) - tabL(Nr)) / EN.tN
        dx[2] = (tabH(w / (0.2 + Nr)) - T) / EN.tT
        dx[3] = EN.ww * (tabA(y) - w)
        dx[4] = vy
        dx[5] = EN.wy^2 * (i - y) - 2 * EN.zy * EN.wy * vy
        dx[6] = p.wf * (p.held[1] - tabR(i))
    end
    return nothing
end

"PI on speed with a temperature limiter, output clamped and rate limited."
function h5_tick!(p, x, t)
    ref = t < 0.5 - 1e-9 ? 0.4 : t < 5.0 - 1e-9 ? 0.85 : 0.5
    e = ref - x[1]
    I = p.disc[1] + EN.Ki * p.Ts * e
    u = I + EN.Kp * e - EN.Kt * max(0.0, x[2] - EN.Tmax)
    lim = EN.rate * p.Ts
    un = clamp(clamp(u, p.held[1] - lim, p.held[1] + lim), 0.05, 1.2)
    un == u && (p.disc[1] = I)                          # integrate only when unsaturated
    p.held[1] = un
    return nothing
end

function bisect(g, a, b)
    ga = g(a)
    for _ in 1:80
        m = (a + b) / 2
        (g(m) > 0) == (ga > 0) ? (a = m) : (b = m)
    end
    (a + b) / 2
end

"`wf`: coil pole [rad/s]. Starts in equilibrium at idle."
function H5(; wf = 1e4, tend = 8.0)
    N0 = 0.4
    w0 = bisect(w -> tabQ(w) * (0.8 + 0.2tabH(w / (0.2 + N0))) - tabL(N0), 0.0, 1.0)
    y0 = bisect(y -> tabA(y) - w0, 0.0, 1.0)
    u0 = tabR(y0)
    p = (; wf, Ts = 0.01, held = [u0], disc = [u0])
    x0 = [N0, tabH(w0 / (0.2 + N0)), w0, y0, 0.0, y0]
    (h5!, x0, p, (0.0, tend), (period = 0.01, tick! = h5_tick!))
end

# ------------------------------------------------------------------ classic references
function vdp!(dx, x, p, t)
    dx[1] = x[2]
    dx[2] = p.mu * (1 - x[1]^2) * x[2] - x[1]
    return nothing
end
"Van der Pol in unscaled time; the period is near 1.61 mu."
vanderpol(; mu = 1e3, tend = 2e3) =
    (vdp!, [2.0, 0.0], (; mu, held = Float64[], disc = Float64[]), (0.0, tend), nothing)

function rober!(dx, x, p, t)
    a, b, c = 0.04x[1], 1e4 * x[2] * x[3], 3e7 * x[2]^2
    dx[1] = -a + b
    dx[2] = a - b - c
    dx[3] = c
    return nothing
end
robertson(; tend = 1e4) =
    (rober!, [1.0, 0.0, 0.0], (; held = Float64[], disc = Float64[]), (0.0, tend), nothing)

function hires!(dx, y, p, t)
    dx[1] = -1.71y[1] + 0.43y[2] + 8.32y[3] + 0.0007
    dx[2] = 1.71y[1] - 8.75y[2]
    dx[3] = -10.03y[3] + 0.43y[4] + 0.035y[5]
    dx[4] = 8.32y[2] + 1.71y[3] - 1.12y[4]
    dx[5] = -1.745y[5] + 0.43y[6] + 0.43y[7]
    dx[6] = -280.0y[6] * y[8] + 0.69y[4] + 1.71y[5] - 0.43y[6] + 0.69y[7]
    dx[7] = 280.0y[6] * y[8] - 1.81y[7]
    dx[8] = -280.0y[6] * y[8] + 1.81y[7]
    return nothing
end
hires() = (hires!, [1.0, 0, 0, 0, 0, 0, 0, 0.0057], (; held = Float64[], disc = Float64[]),
           (0.0, 321.8122), nothing)

# --------------------------------------------------- kick probe: the tick in isolation
# x = [y, z]; z' = -wf (z + 0.1 z^3 - 1.1 - u), y' = -(y - z); u alternates ±K/2 at each tick
function kick!(dx, x, p, t)
    y, z = x[1], x[2]
    dx[1] = z - y
    dx[2] = -p.wf * (z + 0.1z^3 - 1.1 - p.held[1])
    return nothing
end
kick_tick!(p, x, t) = (p.held[1] = p.held[1] > 0 ? -p.K / 2 : p.K / 2; nothing)
"A slow state behind a fast one that every tick kicks by `K`."
KICKPROBE(; wf = 1e4, Ts = 0.01, K = 0.1, nticks = 50) =
    (kick!, [1.0, 1.0], (; wf, K, held = zeros(1), disc = Float64[]), (0.0, nticks * Ts),
     (period = Ts, tick! = kick_tick!))

# ------------------------------------------------------------------------- registry
const SCENARIOS = Pair{String,Function}[
    "H1_30_50Hz"    => () -> H1(wf = 30.0),
    "H1_1e2_50Hz"   => () -> H1(wf = 1e2),
    "H1_1e3_50Hz"   => () -> H1(wf = 1e3),
    "H1_1e4_50Hz"   => () -> H1(wf = 1e4),
    "H1_1e5_50Hz"   => () -> H1(wf = 1e5),
    "H1_1e2_400Hz"  => () -> H1(wf = 1e2, rate = 400),
    "H1_1e3_400Hz"  => () -> H1(wf = 1e3, rate = 400),
    "H1_1e4_400Hz"  => () -> H1(wf = 1e4, rate = 400),
    "H1_1e5_400Hz"  => () -> H1(wf = 1e5, rate = 400),
    "H1_1e2_cont"   => () -> H1(wf = 1e2, rate = 0),
    "H1_1e3_cont"   => () -> H1(wf = 1e3, rate = 0),
    "H1_1e4_cont"   => () -> H1(wf = 1e4, rate = 0),
    "H1_1e5_cont"   => () -> H1(wf = 1e5, rate = 0),
    "H2_1e3"        => () -> H2(we = 1e3),
    "H2_1e4"        => () -> H2(we = 1e4),
    "H2_1e5"        => () -> H2(we = 1e5),
    "H3_1e3"        => () -> H3(wf = 1e3),
    "H3_1e4"        => () -> H3(wf = 1e4),
    "H3_1e5"        => () -> H3(wf = 1e5),
    "H4_n20"        => () -> H4(N = 2, M = 3),
    "H4_n50"        => () -> H4(N = 6, M = 10),
    "H4_n100"       => () -> H4(N = 11, M = 25),
    "H4_n20_1e3"    => () -> H4(N = 2, M = 3, wf = 1e3),
    "H4_n50_1e3"    => () -> H4(N = 6, M = 10, wf = 1e3),
    "H4_n100_1e3"   => () -> H4(N = 11, M = 25, wf = 1e3),
    "H5_1e2"        => () -> H5(wf = 1e2),
    "H5_1e3"        => () -> H5(wf = 1e3),
    "H5_1e4"        => () -> H5(wf = 1e4),
    "H5_1e5"        => () -> H5(wf = 1e5),
    "VDP_1000"      => () -> vanderpol(),
    "ROBER"         => () -> robertson(),
    "HIRES"         => () -> hires(),
]

end # module
