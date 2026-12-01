# Chapter 9's tracker loop on the true state as plain difference equations, outside the framework.
# It takes from the package the plant's physics (`x_deriv(::Longitudinal, …)`, a pure function), the
# trim and the gains, and nothing of the scheduler, the holds or the integrator.
#
# The order the spec prescribes (§5.3, §10.5): at each step end, the sweep runs the output stages
# of the discrete components due there in topological order, tracker before limiter, each against
# its unchanged store; then the due updates; then one RK4 step of `h` runs with every discrete
# output held (§3.2). The tracker reads the plant's state of that boundary, and the limiter reads
# the tracker's output of that same sweep when both are due, the held one otherwise.
import Redstone
import RedstoneExamples: SVector, SMatrix

Base.@kwdef struct PlainLoop
    h::Float64 = 1 / 400            # the integration step, s
    tracker_every::Int = 8          # steps per tracker tick
    limiter_every::Int = 2          # steps per limiter tick
    limiter_phase::Int = 0          # the limiter's first tick, in steps
    command_delay::Int = 0          # the limiter reads the tracker's command this many steps old
    Tt::Float64 = 0.02
    h_step::Float64 = 50.0
    t_step::Float64 = 5.0025        # a write staged at 5 s reaches the boundary one frame later
    t_end::Float64 = 120.0
    rates::SVector{2, Float64} = SVector(1.0, 0.5)     # the limiters' rates, elevator and throttle
    τ::SVector{2, Float64} = SVector(0.05, 0.5)        # the lags' time constants
    u_min::SVector{2, Float64} = SVector(-0.5, 0.0)
    u_max::SVector{2, Float64} = SVector(0.5, 1.0)
    limited::Bool = true            # false removes the rate limiters
    elevator_only::Bool = false     # true holds the throttle at its trim
    measured::Bool = false          # true samples and holds the state as `sensing` does: q at 200 Hz, γ and θ at 50, V and h at 10
    switch_t::Float64 = Inf         # from this time on the rates are `late`
    late::NTuple{2, Int} = (8, 2)   # steps per tracker tick and per limiter tick after `switch_t`
end

# The right-hand side: the plant under the lags' states, each lag under its limiter's held output.
function plain_rhs(plant, x, lag, held, τ)
    d = Redstone.x_deriv(plant, (; x = (V = x[1], γ = x[2], θ = x[3], q = x[4], h = x[5]), u = (δe = lag[1], δt = lag[2])))
    (SVector(d.V, d.γ, d.θ, d.q, d.h), (held - lag) ./ τ)
end
# The same over a linearized plant, `(A, B, x_trim, u_trim)`.
plain_rhs(plant::NamedTuple, x, lag, held, τ) = (plant.A * (x - plant.x) + plant.B * (lag - plant.u), (held - lag) ./ τ)

function plain_rk4(plant, x, lag, held, τ, h)
    k1x, k1l = plain_rhs(plant, x, lag, held, τ)
    k2x, k2l = plain_rhs(plant, x + h / 2 * k1x, lag + h / 2 * k1l, held, τ)
    k3x, k3l = plain_rhs(plant, x + h / 2 * k2x, lag + h / 2 * k2l, held, τ)
    k4x, k4l = plain_rhs(plant, x + h * k3x, lag + h * k3l, held, τ)
    (x + h / 6 * (k1x + 2k2x + 2k3x + k4x), lag + h / 6 * (k1l + 2k2l + 2k3l + k4l))
end

# Fly the loop. `gains` are `(K_fbk, K_fwd, K_int)`, `trim` is `(x, u, z)` as static vectors.
function plain_flight(p::PlainLoop, plant, gains, trim)
    (; K_fbk, K_fwd, K_int) = gains
    x, lag = trim.x, trim.u
    q = zero(SVector{2, Float64})               # the tracker's store
    limiter = trim.u                            # the limiters' stores, the previous outputs
    command, raw = trim.u, trim.u               # the tracker's held outputs
    held = trim.u                               # the limiters' held outputs
    n = round(Int, p.t_end / p.h)
    commands = fill(trim.u, n + 1)
    log = (t = zeros(n + 1), h = zeros(n + 1), V = zeros(n + 1), q = zeros(n + 1), θ = zeros(n + 1), raw = zeros(n + 1),
           cmd = zeros(n + 1), lim = zeros(n + 1), act = zeros(n + 1), raw_t = zeros(n + 1), lim_t = zeros(n + 1))
    seen = x                                    # the state as the tracker reads it
    imu, ins, air = round(Int, 1 / (200 * p.h)), round(Int, 1 / (50 * p.h)), round(Int, 1 / (10 * p.h))
    for k in 0:n
        t = k * p.h
        if p.measured
            k % imu == 0 && (seen = SVector(seen[1], seen[2], seen[3], x[4], seen[5]))
            k % ins == 0 && (seen = SVector(seen[1], x[2], x[3], seen[4], seen[5]))
            k % air == 0 && (seen = SVector(x[1], seen[2], seen[3], seen[4], x[5]))
        else
            seen = x
        end
        z_ref = SVector(t >= p.t_step - 1e-9 ? trim.z[1] + p.h_step : trim.z[1], trim.z[2])
        tracker_every, limiter_every = t >= p.switch_t - 1e-9 ? p.late : (p.tracker_every, p.limiter_every)
        Δt_tracker, Δt_limiter = tracker_every * p.h, limiter_every * p.h
        β = -expm1(-Δt_tracker / p.Tt)
        if k % tracker_every == 0
            z = SVector(seen[5], seen[1])
            raw = trim.u + K_fwd * (z_ref - trim.z) - K_fbk * (seen - trim.x) + q     # the output stage
            command = clamp.(raw, p.u_min, p.u_max)
            q = q + Δt_tracker * (K_int * (z_ref - z)) + β * (command - raw)          # the update
        end
        p.elevator_only && (command = SVector(command[1], trim.u[2]))
        commands[k + 1] = command
        if !p.limited
            held = command
        elseif k >= p.limiter_phase && (k - p.limiter_phase) % limiter_every == 0
            read = commands[max(k - p.command_delay, 0) + 1]
            held = limiter + clamp.(read - limiter, -p.rates * Δt_limiter, p.rates * Δt_limiter)
            limiter = held
        end
        i = k + 1
        log.t[i], log.h[i], log.V[i], log.q[i], log.θ[i] = t, x[5], x[1], x[4], x[3]
        log.raw[i], log.cmd[i], log.lim[i], log.act[i], log.raw_t[i], log.lim_t[i] = raw[1], command[1], held[1], lag[1], raw[2], held[2]
        x, lag = plain_rk4(plant, x, lag, held, p.τ, p.h)
    end
    log
end

# The late figures of a flight's log: the peak, the limiter's half peak-to-peak and period over the
# last quarter, the late altitude error.
function plain_figures(log, h_ref)
    late = log.t .>= 0.75 * log.t[end]
    ts, xs = log.t[late], log.lim[late]
    mid = (maximum(xs) + minimum(xs)) / 2
    ups = [ts[i] for i in 2:length(xs) if xs[i - 1] < mid <= xs[i]]
    (peak = maximum(log.h), late_h = maximum(abs, log.h[late] .- h_ref), swing = (maximum(xs) - minimum(xs)) / 2,
     period = length(ups) > 1 ? (ups[end] - ups[1]) / (length(ups) - 1) : NaN)
end
