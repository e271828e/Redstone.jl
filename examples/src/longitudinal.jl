# The longitudinal aircraft: a three-degree-of-freedom point mass with pitch,
# its trim problem, its tap set, the loops of the tutorial's chapters 4 to 7,
# and the gain design and the closed loop of its optional last chapter. The
# physics and the control design are `design/companions/longitudinal_aircraft.md`.

"""The gravitational acceleration, in m/s², constant over a flat earth."""
const g = 9.81

"""
    Longitudinal(; m = 1000.0, S = 16.0, c̄ = 1.5, Iyy = 1800.0, T_max = 2500.0, ρ = 1.225,
                   CL0 = 0.3, CLα = 5.0, CD0 = 0.03, k = 0.05,
                   Cm0 = 0.05, Cmα = -1.0, Cmq = -12.0, Cmδe = -1.2)

A rigid aircraft in its plane of symmetry, with three degrees of freedom:
airspeed `V`, flight path angle `γ`, pitch angle `θ`, pitch rate `q` and
altitude `h` as its states, elevator `δe` and throttle `δt` as its inputs, and
the states with the angle of attack `α = θ - γ` as its outputs, all from the
state, so the plant has no feedthrough. A continuous leaf. Lift and drag follow
a linear lift curve and a parabolic polar, the pitching moment a static, a
damping and an elevator term, and the thrust is `δt T_max` along the body
axis, with constant density and still air:

    V̇ = (T cos α - D) / m - g sin γ
    γ̇ = (L + T sin α) / (m V) - g cos γ / V
    θ̇ = q
    q̇ = M / Iyy
    ḣ = V sin γ

The defaults are a light single-engine aircraft. The parameters, the trim and
the modes are `longitudinal_aircraft.md`, sections 1 to 3.

The example is didactic, and it may change in a minor version.
"""
@kwdef struct Longitudinal <: AbstractComponent
    m::Float64 = 1000.0
    S::Float64 = 16.0
    c̄::Float64 = 1.5
    Iyy::Float64 = 1800.0
    T_max::Float64 = 2500.0
    ρ::Float64 = 1.225
    CL0::Float64 = 0.3
    CLα::Float64 = 5.0
    CD0::Float64 = 0.03
    k::Float64 = 0.05
    Cm0::Float64 = 0.05
    Cmα::Float64 = -1.0
    Cmq::Float64 = -12.0
    Cmδe::Float64 = -1.2
end

x_init(::Longitudinal) = (V = 50.0, γ = 0.0, θ = 0.0, q = 0.0, h = 1000.0)
u_types(::Longitudinal) = (δe = Float64, δt = Float64)
y_types(::Longitudinal) = (V = Float64, γ = Float64, θ = Float64, q = Float64, h = Float64, α = Float64)
y_state(::Longitudinal, (; x)) = (V = x.V, γ = x.γ, θ = x.θ, q = x.q, h = x.h, α = x.θ - x.γ)
function x_deriv(plant::Longitudinal, (; x, u))
    (; V, γ, θ, q) = x
    α = θ - γ
    q̄ = 0.5 * plant.ρ * V^2
    CL = plant.CL0 + plant.CLα * α
    Cm = plant.Cm0 + plant.Cmα * α + plant.Cmq * q * plant.c̄ / (2V) + plant.Cmδe * u.δe
    lift = q̄ * plant.S * CL
    drag = q̄ * plant.S * (plant.CD0 + plant.k * CL^2)
    moment = q̄ * plant.S * plant.c̄ * Cm
    thrust = u.δt * plant.T_max
    (V = (thrust * cos(α) - drag) / plant.m - g * sin(γ),
     γ = (lift + thrust * sin(α)) / (plant.m * V) - g * cos(γ) / V,
     θ = q,
     q = moment / plant.Iyy,
     h = V * sin(γ))
end

"""
    GroundContact(; h_ground = 0.0)

The ground under the aircraft: one input `h`, the altitude, and one mode,
`contact`, false until the aircraft reaches `h_ground`. A stateless continuous
leaf with one event, `touchdown`, a localized state event (§2.3, §10.4): the
guard returns the sign-form value `h_ground - h`, so the step in which the
crossing falls ends at the crossing itself, and the handler sets `contact`. The
`Bool` output `contact` publishes the mode from stage 1, so a `StopRequest` fed
from it ends the run at the touchdown's boundary (§13.5).
"""
struct GroundContact <: AbstractComponent
    h_ground::Float64
end
GroundContact(; h_ground = 0.0) = GroundContact(h_ground)

x_init(::GroundContact) = nothing
m_init(::GroundContact) = (contact = false,)
u_types(::GroundContact) = (h = Float64,)
y_types(::GroundContact) = (contact = Bool,)
y_state(::GroundContact, (; m)) = (contact = m.contact,)
contact_guard(gear::GroundContact, (; u)) = gear.h_ground - u.h     # sign form: localized
contact_handler(::GroundContact, _) = (m = (contact = true,),)
state_events(::GroundContact) = (touchdown = StateEvent(contact_guard, contact_handler),)

"""
    aircraft()

The plant alone, `Longitudinal()` as the child `plant`, under the root inputs
`δe` and `δt`. A leaf may be the root on its own (D-208); the `Group` is there
only to give the plant the path `"plant"` it has in `pitch_hold`, `autopilot`,
`piloted` and `closed_loop`, so the trim problem, the taps and every reader
address it the same way in each.
"""
aircraft() = Group((; plant = Longitudinal());
                   input_wires = ("δe" => "plant/δe", "δt" => "plant/δt"))

"""
    level_flight(; V = 50.0, h = 1000.0)

The trim problem of level flight at airspeed `V` and altitude `h` on
`aircraft()` (§14.7). The decisions are the pitch angle `θ`, the elevator `δe`
and the throttle `δt`. The condition writes `θ` into the plant's state beside
the held `V`, `γ = 0`, `q = 0` and `h`, and `δe`, `δt` into the root inputs.
The reads are the derivatives of `V`, `γ` and `q`, and the residuals are the
reads themselves, each to `1e-9`. `longitudinal_aircraft.md`, section 2.
"""
level_flight(; V = 50.0, h = 1000.0) = TrimProblem(
    guess = (θ = 0.0, δe = 0.0, δt = 0.5),
    lower = (θ = -0.3, δe = -0.5, δt = 0.0),
    upper = (θ = 0.3, δe = 0.5, δt = 1.0),
    condition = d -> combine(at("plant", set(x = (V = V, γ = 0.0, θ = d.θ, q = 0.0, h = h))),
                             set(u = (δe = d.δe, δt = d.δt))),
    reads = reads(V̇ = get_deriv("plant", :V), γ̇ = get_deriv("plant", :γ), q̇ = get_deriv("plant", :q)),
    residuals = (derivatives, d) -> (V̇ = derivatives.V̇, γ̇ = derivatives.γ̇, q̇ = derivatives.q̇),
    tolerances = (V̇ = 1e-9, γ̇ = 1e-9, q̇ = 1e-9))

"""
    longitudinal_taps()

The tap set of `aircraft()` (§14.10): the five states in the order
`(V, γ, θ, q, h)`, the two inputs `(δe, δt)`, and the outputs `(h, V)`, the
command variables of the tracker in `closed_loop`.
"""
longitudinal_taps() = taps(
    x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
         q = get_state("plant", :q), h = get_state("plant", :h)),
    u = (δe = get_input_face(:δe), δt = get_input_face(:δt)),
    y = (h = get_output("plant", :h), V = get_output("plant", :V)))

"""
    pitch_hold(; discrete = false)

Chapter 4's loop: the aircraft with one PID on its pitch angle commanding the
elevator, under the root inputs `θ_ref` and `δt`. The controller `θ_ctl` reads
`θ_ref` as its reference and the plant's `θ` as its measurement, with
`Kp = -2.0` and `Ki = -1.0`, negative since a positive elevator pitches down.
It is the continuous `PID`, or with `discrete = true` the `DiscretePID` at
50 Hz, the same law on the discrete tier. The integral term carries the
elevator, so at trim it holds the trim elevator: the state `x.q` of the `PID`,
the store `s.q` of the `DiscretePID`. `longitudinal_aircraft.md`, section 4.
"""
function pitch_hold(; discrete = false)
    gains = (Kp = -2.0, Ki = -1.0)
    Group((; plant = Longitudinal(), θ_ctl = discrete ? DiscretePID(; gains...) : PID(; gains...));
          input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
          local_wires = ("plant/θ" => "θ_ctl/y", "θ_ctl/u" => "plant/δe"),
          sample_times = discrete ? (θ_ctl = Absolute(1//50),) : (;))
end

"""
The sensors' multipliers, the period of each sensor in ticks of the scope that
holds `sensing` and `cascade`: the IMU, which measures the pitch rate, the
fastest; the INS, which measures the pitch angle, four times slower; and the air
data system, which measures the altitude and the airspeed, twenty times slower.
`sensing` gives each sensor its multiplier and `cascade` gives it to each
controller the sensor feeds, so a controller ticks with its sensor. Each
multiplier divides the air data system's, so that a tick of `selection`'s latch
is a tick of every controller. The model states no seconds: the deployment's
`Δt_base` sets the tick, and at `Δt_base = 1//200` the three run at 200 Hz,
50 Hz and 10 Hz.
"""
const sensor_multipliers = (imu = 1, ins = 4, air_data = 20)

"""
The two-sided density of each measurement's noise, the default of the
`noise_psd` keyword of `sensing` and of the chapters' loops: the pitch rate `q`
in rad² s⁻¹, the pitch angle `θ` in rad² s, the altitude `h` in m² s and the
airspeed `V` in m² s⁻¹. Each noise ticks at its sensor's rate, so the deviation
per sample is `sqrt(psd / Δt)` at the sensor's period `Δt`: at
`Δt_base = 1//200`, 0.002 rad/s, 0.0005 rad, 0.134 m and 0.02 m/s.
"""
const sensor_noise_psd = (q = 2.0e-8, θ = 5.0e-9, h = 1.8e-3, V = 4.0e-5)

"""
    Measurement()

A sensor's measurement: the measured `truth` plus the sensor's error `noise`,
published as the bare output `y`. A stateless discrete leaf, so it computes its
output only at its ticks and holds it in between (§3.2): beside a noise at the
sensor's rate, the whole measurement is sampled and held there, as a sensor
delivers it.
"""
struct Measurement <: AbstractComponent end

s_init(::Measurement) = nothing
u_types(::Measurement) = (truth = Float64, noise = Float64)
y_types(::Measurement) = Float64
y_direct(::Measurement, (; u)) = u.truth + u.noise

"""
    sensing(; noise_psd = sensor_noise_psd)

The three sensors, each a group of its noises and its measurements: the IMU
measures the pitch rate `q`, the INS the pitch angle `θ`, and the air data
system the altitude `h` and the airspeed `V`, each published with the suffix
`_meas`. Each sensor ticks at its multiplier of `sensor_multipliers`, and its
children take its rate. A measurement adds Gaussian white noise of the
two-sided density given in `noise_psd` for it, seeded at 3, 5, 7 and 11 in that
order, and holds the sum between its sensor's ticks, so each measurement is
already band-limited to its sensor's rate.
"""
function sensing(; noise_psd = sensor_noise_psd)
    imu = Group((; q_noise = GaussianWhiteNoise(seed = 3, psd = noise_psd.q), q_meas = Measurement());
                input_wires = ("q" => "q_meas/truth",),
                local_wires = ("q_noise/y" => "q_meas/noise",),
                output_wires = ("q_meas/y" => "q_meas",))
    ins = Group((; θ_noise = GaussianWhiteNoise(seed = 5, psd = noise_psd.θ), θ_meas = Measurement());
                input_wires = ("θ" => "θ_meas/truth",),
                local_wires = ("θ_noise/y" => "θ_meas/noise",),
                output_wires = ("θ_meas/y" => "θ_meas",))
    air_data = Group((; h_noise = GaussianWhiteNoise(seed = 7, psd = noise_psd.h), h_meas = Measurement(),
                        V_noise = GaussianWhiteNoise(seed = 11, psd = noise_psd.V), V_meas = Measurement());
                     input_wires = ("h" => "h_meas/truth", "V" => "V_meas/truth"),
                     local_wires = ("h_noise/y" => "h_meas/noise", "V_noise/y" => "V_meas/noise"),
                     output_wires = ("h_meas/y" => "h_meas", "V_meas/y" => "V_meas"))
    Group((; imu, ins, air_data);
          input_wires = ("q" => "imu/q", "θ" => "ins/θ", "h" => "air_data/h", "V" => "air_data/V"),
          output_wires = ("imu/q_meas" => "q_meas", "ins/θ_meas" => "θ_meas",
                          "air_data/h_meas" => "h_meas", "air_data/V_meas" => "V_meas"),
          sample_times = (imu = Relative(sensor_multipliers.imu), ins = Relative(sensor_multipliers.ins),
                          air_data = Relative(sensor_multipliers.air_data)))
end

"""
    cascade(; standby = false)

The autopilot: four `DiscretePID` controllers that fly pitch rate through the
elevator, pitch attitude through pitch rate, altitude through pitch attitude
and airspeed through the throttle, each at the rate of the sensor that feeds
it: the pitch-rate loop at the IMU's, the attitude loop at the INS's, and the
altitude and airspeed loops at the air data system's, by
`sensor_multipliers`. It takes the references `h_ref` and `V_ref`, the
measurements `h_meas`, `θ_meas`, `q_meas` and `V_meas` and the flag `engaged`,
and publishes `δe` and `δt`.

Each controller holds on the `saturated` code of the controller inside it, and
the two innermost read a constant zero code. While `engaged` holds and its
path is free, a controller back-calculates against its own limits.

`standby = true` adds the tracking reference of `pid_anti_windup.md` section
11, so that the cascade not in command follows the command in force: each
outer controller tracks the measured variable of the loop inside it, and the
two innermost track the inputs `δe_track` and `δt_track`, which the cascade
then also takes. Every `Tt` is 0.02 s. The gains and the limits are
`longitudinal_aircraft.md` section 4.
"""
function cascade(; standby = false)
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02, hold = true, tracking = standby)
    # with standby, the outer controllers also read the inner measurements, and two faces join
    θ_readers, q_readers = standby ? (("θ_ctl/y", "h_ctl/v"), ("q_ctl/y", "θ_ctl/v")) : ("θ_ctl/y", "q_ctl/y")
    tracking_wires = standby ? ("δe_track" => "q_ctl/v", "δt_track" => "V_ctl/v") : ()
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
             q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
             free = Constant(Int8(0)));
          # outermost first, each controller's hold on the one inside it
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => θ_readers, "q_meas" => q_readers,
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y",
                         "engaged" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged"),
                         tracking_wires...),
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r",
                         "θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation",
                         "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
          output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
          sample_times = (h_ctl = Relative(sensor_multipliers.air_data), θ_ctl = Relative(sensor_multipliers.ins),
                          q_ctl = Relative(sensor_multipliers.imu), V_ctl = Relative(sensor_multipliers.air_data)))
end

"""
    actuators(solution)

The elevator and throttle actuators, each a `RateLimiter` at the base tick
then a `FirstOrderLag`: the elevator at 1 rad/s and 50 ms, the throttle at
0.5 /s and 0.5 s, both starting at the trim triple `solution`. It takes
`δe_cmd` and `δt_cmd` and publishes `δe` and `δt`.
"""
actuators(solution) =
    Group((; δe_limiter = RateLimiter(rising = 1.0, s0 = solution.δe), δe_lag = FirstOrderLag(τ = 0.05, x0 = solution.δe),
             δt_limiter = RateLimiter(rising = 0.5, s0 = solution.δt), δt_lag = FirstOrderLag(τ = 0.5, x0 = solution.δt));
          input_wires = ("δe_cmd" => "δe_limiter/u", "δt_cmd" => "δt_limiter/u"),
          local_wires = ("δe_limiter/y" => "δe_lag/u", "δt_limiter/y" => "δt_lag/u"),
          output_wires = ("δe_lag/y" => "δe", "δt_lag/y" => "δt"))

"""
    feedback_wires()

The wires every loop of chapters 5 to 7 shares at its root: the plant's pitch
rate, pitch angle, altitude and airspeed to the sensing, the four measurements
to the cascade, and the actuators to the plant.
"""
feedback_wires() = ("plant/q" => "sensing/q", "plant/θ" => "sensing/θ",
                    "plant/h" => "sensing/h", "plant/V" => "sensing/V",
                    "sensing/q_meas" => "cascade/q_meas", "sensing/θ_meas" => "cascade/θ_meas",
                    "sensing/h_meas" => "cascade/h_meas", "sensing/V_meas" => "cascade/V_meas",
                    "actuators/δe" => "plant/δe", "actuators/δt" => "plant/δt")

"""
    autopilot(solution; noise_psd = sensor_noise_psd)

Chapter 5's loop: the aircraft under the cascade, with the actuators and the
sensing, a `Group` of groups (§8.5) under the root inputs `h_ref` and
`V_ref`. `solution` is the trim triple `(θ, δe, δt)` of `level_flight()`. The
cascade is always engaged here, through a `Constant`, and has no standby. The
root declares no rates: `sensing` and `cascade` tick on its grid, whose tick is
the deployment's `Δt_base`. `cruise(solution)` is its initial condition.
"""
autopilot(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(),
             actuators = actuators(solution), engaged = Constant(true));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref"),
          local_wires = (feedback_wires()..., "engaged/y" => "cascade/engaged",
                         "cascade/δe" => "actuators/δe_cmd", "cascade/δt" => "actuators/δt_cmd"))

"""
    cruise(solution)

The initial condition of `autopilot` at the trim triple `solution`: the
references at 1000 m and 50 m/s, the plant's trim pitch angle beside its
default level state, and the integral terms of the three controllers that
command a nonzero trim value, the altitude loop's pitch angle, the pitch-rate
loop's elevator and the airspeed loop's throttle. `yf` sits at its fixed point,
the measurement. `longitudinal_aircraft.md`, section 4.
"""
cruise(solution) = combine(set(u = (h_ref = 1000.0, V_ref = 50.0)),
                           at("plant", set(x = (θ = solution.θ,))),
                           at("cascade/h_ctl", set(s = (q = solution.θ, yf = 1000.0))),
                           at("cascade/q_ctl", set(s = (q = solution.δe, yf = 0.0))),
                           at("cascade/V_ctl", set(s = (q = solution.δt, yf = 50.0))))

"""
    selection(solution)

The engage switch: a `Switch` per control, which selects the cascade's command
`δe_auto` or `δt_auto` while the latched `engage` holds and the pilot's
`δe_pilot` or `δt_pilot` otherwise, and a `UnitDelay` per control at the base
tick that holds the selected command one tick old, starting at the trim triple
`solution`. The `UnitDelay` `latch` holds `engage` at the air data system's
multiplier, the cascade's slowest rate, so that one staged `engage` reaches the
switches and every controller at the same tick, one tick of the latch after it
is read. It publishes the selected commands as `δe` and `δt`, the delayed ones
as `δe_prev` and `δt_prev`, and the latched flag as `engaged`.
"""
selection(solution) =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}(),
             command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt));
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select",
                         "select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))

"""
    piloted(solution; noise_psd = sensor_noise_psd)

Chapter 6's loop: `autopilot`'s with the engage switch between the cascade and
the actuators, under the root inputs `h_ref`, `V_ref`, `δe_pilot`, `δt_pilot`
and `engage`. `selection` latches `engage` and drives its switches and the
cascade's `engaged` input from the latch. The cascade has its standby, and its
tracking inputs read the selected commands one tick old, so the cascade not in
command follows the pilot and its engagement is bumpless (`pid_anti_windup.md`,
section 11). Without the delays the tracking wires close an algebraic loop
through the switches. `hand_flown(solution)` is its initial condition.
"""
piloted(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),
             selection = selection(solution), actuators = actuators(solution));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",
                         "δe_pilot" => "selection/δe_pilot", "δt_pilot" => "selection/δt_pilot",
                         "engage" => "selection/engage"),
          local_wires = (feedback_wires()...,
                         "cascade/δe" => "selection/δe_auto", "cascade/δt" => "selection/δt_auto",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "selection/δe_prev" => "cascade/δe_track", "selection/δt_prev" => "cascade/δt_track",
                         "selection/engaged" => "cascade/engaged"),
          output_wires = ("plant/h" => "h",))

"""
    hand_flown(solution)

The initial condition of `piloted` at the trim triple `solution`: `cruise`'s,
with the pilot's commands at the trim and the autopilot disengaged.
"""
hand_flown(solution) = combine(cruise(solution),
                               set(u = (δe_pilot = solution.δe, δt_pilot = solution.δt, engage = false)))

"""
    approach(solution; noise_psd = sensor_noise_psd)

Chapter 7's model: `piloted`'s as the child `vehicle`, with the ground and a
stop request, under the same five root inputs. A `GroundContact` reads the
vehicle's altitude, and a `StopRequest(reason = "touchdown")` reads its
`contact`, so the run ends at the touchdown's boundary with that reason in the
termination record (§13.5). The run flies the approach by staging a descending
`h_ref`, about 1.5 m/s at 50 m/s, the glide angle of
`longitudinal_aircraft.md` section 5, and there is no flare.
`at("vehicle", hand_flown(solution))` is its initial condition.
"""
approach(solution; noise_psd = sensor_noise_psd) =
    Group((; vehicle = piloted(solution; noise_psd), gear = GroundContact(), stop = StopRequest(reason = "touchdown"));
          input_wires = g -> input_passthrough(g, "vehicle"; prefix = ""),
          local_wires = ("vehicle/h" => "gear/h", "gear/contact" => "stop/u"))

"""
    lqr_gains(linearization; qx = 1 ./ [5.0, 0.05, 0.05, 0.2, 20.0] .^ 2,
              qξ = 1 ./ [100.0, 25.0] .^ 2, r = 1 ./ [0.2, 0.3] .^ 2)

The three gains of a `DiscreteLQRTracker` with integral action on every
command, `(K_fbk, K_fwd, K_int)` as `SMatrix`es, from a linearization's `A`,
`B`, `C` and `D`, by `lqr_tracker.md` sections 2 and 3. The state is augmented
with the integrals of the command errors, and `lqr` solves the continuous
Riccati equation for the augmented pair under the diagonal weights `qx` on the
states, `qξ` on the integrals and `r` on the inputs. `K_fbk` is the state half
of the augmented gain and `K_int` its integral half. `K_fwd = M_22 + K_fbk M_12`
takes its two blocks from the inverse of the full `[A B; C D]`, since the
Schur-complement form needs `A⁻¹`, which a pure integrator in `A` denies.

The default weights are Bryson's rule over `longitudinal_taps()`, an acceptable
excursion per state, per integral and per input, from
`longitudinal_aircraft.md` section 4.
"""
function lqr_gains(linearization; qx = 1 ./ [5.0, 0.05, 0.05, 0.2, 20.0] .^ 2,
                   qξ = 1 ./ [100.0, 25.0] .^ 2, r = 1 ./ [0.2, 0.3] .^ 2)
    (; A, B, C, D) = linearization
    n_x, n_z = size(A, 1), size(C, 1)
    A_aug = [A zeros(n_x, n_z); C zeros(n_z, n_z)]
    B_aug = [B; D]
    K = lqr(Continuous, A_aug, B_aug, Matrix(Diagonal(vcat(qx, qξ))), Matrix(Diagonal(r)))
    K_x, K_ξ = K[:, 1:n_x], K[:, n_x+1:end]
    M = inv([A B; C D])
    M_12, M_22 = M[1:n_x, n_x+1:end], M[n_x+1:end, n_x+1:end]
    (K_fbk = SMatrix{size(K_x)...}(K_x), K_fwd = SMatrix{size(M_22)...}(M_22 + K_x * M_12),
     K_int = SMatrix{size(K_ξ)...}(K_ξ))
end

"""
    closed_loop(solution, gains; noise_σ = 0.3)

The aircraft under two controllers and a switch between them, library components
alone in a `Group` of `Group`s (§13.7), under the root inputs `h_ref`, `V_ref`
and `mode`. `solution` is the trim triple `(θ, δe, δt)` of `level_flight()` and
`gains` the triple of `lqr_gains`. The root holds the plant beside five groups:
`sensing`, `pid_controller`, `lqr_controller`, `selection` and `actuators`.

`actuators` passes each control through a `RateLimiter` and a `FirstOrderLag`,
the elevator at 1 rad/s and 50 ms, the throttle at 0.5 /s and 0.5 s, starting
at the trim. `pid_controller` is a cascade of four `DiscretePID` controllers
that flies pitch rate through the elevator, pitch attitude through pitch rate,
altitude through pitch attitude and airspeed through the throttle; each outer
controller holds on the `saturated` code of the controller inside it, and the
two innermost read a constant zero code. `lqr_controller` is a
`DiscreteLQRTracker` over the full state `(V, γ, θ, q, h)`, packed by a
`Pack{Float64, 5}`, with the command vector `(h, V)`. `sensing` adds Gaussian
white noise of `noise_σ` per sample to the altitude both controllers read,
published as `h_meas`.

`selection` holds a `Switch` per control, which selects the cascade's command
while `mode` holds and the tracker's otherwise, and a `UnitDelay` per control
that holds the selected command one tick old. `mode` is also the cascade's
`engaged` input and, negated inside `lqr_controller`, the tracker's. Both
controllers run all the time, and the one not in command tracks the one that
is: each innermost controller of the cascade and the tracker read the delayed
command as their tracking input, and each outer controller of the cascade reads
the measured variable of the loop inside it (`pid_anti_windup.md`, section 11).
Every `Tt` is one period, 0.02 s. A controller not in command lags the selected
command by an amount that grows with `Tt` and with the rate at which its own
law moves, and a controller in command closes about two thirds of a limited
integrator's excess each tick. The switch is therefore bumpless in steady flight. During a maneuver the
standby lags the command by a few hundredths of a radian, and the switch jumps
by that lag. Every discrete component runs at 50 Hz.

The references and the mode are root inputs, so the run drives them:
`trimmed(solution)` holds the trim references with the cascade in command, and
`stage!(sim, "h_ref" => 1050.0)` or `stage!(sim, "mode" => false)` between
steps moves a reference or hands command over. The gains, the limits and the
wiring are `longitudinal_aircraft.md` section 4.
"""
function closed_loop(solution, gains; noise_σ = 0.3)
    (; θ, δe, δt) = solution
    rate = Absolute(1//50)
    pid(; kwargs...) = DiscretePID(; kwargs..., Tt = 0.02, hold = true, tracking = true)
    sensing = Group((; noise = GaussianWhiteNoise(seed = 7, σ = noise_σ), altimeter = SumJunction{Float64, 2}());
                    input_wires = ("h" => "altimeter/in1",),
                    local_wires = ("noise/y" => "altimeter/in2",),
                    output_wires = ("altimeter/y" => "h_meas",),
                    sample_times = (noise = rate,))
    pid_controller = Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
                              θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
                              q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
                              V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
                              free = Constant(Int8(0)));
                           # outermost first, each controller's hold on the one inside it
                           input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y",
                                          "θ" => ("h_ctl/v", "θ_ctl/y"), "q" => ("θ_ctl/v", "q_ctl/y"),
                                          "δe_prev" => "q_ctl/v",
                                          "V_ref" => "V_ctl/r", "V" => "V_ctl/y", "δt_prev" => "V_ctl/v",
                                          "mode" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged")),
                           local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r",
                                          "θ_ctl/saturated" => "h_ctl/saturation",
                                          "q_ctl/saturated" => "θ_ctl/saturation",
                                          "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
                           output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
                           sample_times = (h_ctl = rate, θ_ctl = rate, q_ctl = rate, V_ctl = rate))
    lqr_controller = Group((; tracker = DiscreteLQRTracker(; gains..., x_trim = SVector(50.0, 0.0, θ, 0.0, 1000.0),
                                                           u_trim = SVector(δe, δt), z_trim = SVector(1000.0, 50.0),
                                                           Tt = 0.02, u_min = SVector(-0.5, 0.0),
                                                           u_max = SVector(0.5, 1.0), hold = true, tracking = true),
                              state_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
                              z_ref_pack = Pack{Float64, 2}(), command_pack = Pack{Float64, 2}(),
                              u_unpack = Unpack{Float64, 2}(), free_pair = Constant(SVector{2, Int8}(0, 0)),
                              engaged = Junction{Bool, SVector{2, Bool}, 1}(mode -> SVector(!mode, !mode)));
                           input_wires = ("V" => ("state_pack/in1", "z_pack/in2"), "γ" => "state_pack/in2",
                                          "θ" => "state_pack/in3", "q" => "state_pack/in4", "h" => "state_pack/in5",
                                          "h_meas" => "z_pack/in1",
                                          "h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2",
                                          "δe_prev" => "command_pack/in1", "δt_prev" => "command_pack/in2",
                                          "mode" => "engaged/in1"),
                           local_wires = ("state_pack/y" => "tracker/x", "z_pack/y" => "tracker/z",
                                          "z_ref_pack/y" => "tracker/z_ref", "command_pack/y" => "tracker/v",
                                          "free_pair/y" => "tracker/saturation", "engaged/y" => "tracker/engaged",
                                          "tracker/u" => "u_unpack/u"),
                           output_wires = ("u_unpack/out1" => "δe", "u_unpack/out2" => "δt"),
                           sample_times = (tracker = rate,))
    selection = Group((; select_δe = Switch{Float64}(), select_δt = Switch{Float64}(),
                         command_δe = UnitDelay(δe), command_δt = UnitDelay(δt));
                      input_wires = ("δe_pid" => "select_δe/in1", "δe_lqr" => "select_δe/in2",
                                     "δt_pid" => "select_δt/in1", "δt_lqr" => "select_δt/in2",
                                     "mode" => ("select_δe/select", "select_δt/select")),
                      local_wires = ("select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
                      output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                                      "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev"),
                      sample_times = (command_δe = rate, command_δt = rate))
    actuators = Group((; δe_limiter = RateLimiter(rising = 1.0, s0 = δe), δe_lag = FirstOrderLag(τ = 0.05, x0 = δe),
                         δt_limiter = RateLimiter(rising = 0.5, s0 = δt), δt_lag = FirstOrderLag(τ = 0.5, x0 = δt));
                      input_wires = ("δe_cmd" => "δe_limiter/u", "δt_cmd" => "δt_limiter/u"),
                      local_wires = ("δe_limiter/y" => "δe_lag/u", "δt_limiter/y" => "δt_lag/u"),
                      output_wires = ("δe_lag/y" => "δe", "δt_lag/y" => "δt"),
                      sample_times = (δe_limiter = rate, δt_limiter = rate))
    Group((; plant = Longitudinal(), sensing, pid_controller, lqr_controller, selection, actuators);
          input_wires = ("h_ref" => ("pid_controller/h_ref", "lqr_controller/h_ref"),
                         "V_ref" => ("pid_controller/V_ref", "lqr_controller/V_ref"),
                         "mode" => ("pid_controller/mode", "lqr_controller/mode", "selection/mode")),
          local_wires = ("plant/h" => "sensing/h",
                         "sensing/h_meas" => "pid_controller/h_meas", "sensing/h_meas" => "lqr_controller/h_meas",
                         "plant/θ" => "pid_controller/θ", "plant/q" => "pid_controller/q", "plant/V" => "pid_controller/V",
                         "plant/V" => "lqr_controller/V", "plant/γ" => "lqr_controller/γ", "plant/θ" => "lqr_controller/θ",
                         "plant/q" => "lqr_controller/q", "plant/h" => "lqr_controller/h",
                         "pid_controller/δe" => "selection/δe_pid", "pid_controller/δt" => "selection/δt_pid",
                         "lqr_controller/δe" => "selection/δe_lqr", "lqr_controller/δt" => "selection/δt_lqr",
                         "selection/δe_prev" => "pid_controller/δe_prev", "selection/δt_prev" => "pid_controller/δt_prev",
                         "selection/δe_prev" => "lqr_controller/δe_prev", "selection/δt_prev" => "lqr_controller/δt_prev",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "actuators/δe" => "plant/δe", "actuators/δt" => "plant/δt"))
end

"""
    trimmed(solution)

The initial condition of `closed_loop` at the trim triple `solution`: the
plant's pitch angle beside its default level state, the root inputs at the trim
references with the cascade in command, and the stores of the three
`DiscretePID` controllers whose integral terms are not zero at trim. Every loop
has zero error at trim and `Kd = 0`, so a controller's output is its integral
term alone, and the term must hold the trim value of what the controller
commands: the altitude loop's the trim pitch angle, the pitch-rate loop's the
trim elevator and the airspeed loop's the trim throttle. The attitude loop
commands a pitch rate, zero at trim, and the tracker carries the trim as
parameters, so neither needs a seed. `yf`, the derivative filter's state, is set
to its fixed point, the measurement, which with `Kd = 0` changes nothing. A
store overlay merges onto `s_init`, so `set(s = (q = solution.θ,))` alone would
do; the full stores are written for clarity. `longitudinal_aircraft.md`,
section 4.
"""
trimmed(solution) = combine(set(u = (h_ref = 1000.0, V_ref = 50.0, mode = true)),
                            at("plant", set(x = (θ = solution.θ,))),
                            at("pid_controller/h_ctl", set(s = (q = solution.θ, yf = 1000.0, saturated = Int8(0)))),
                            at("pid_controller/q_ctl", set(s = (q = solution.δe, yf = 0.0, saturated = Int8(0)))),
                            at("pid_controller/V_ctl", set(s = (q = solution.δt, yf = 50.0, saturated = Int8(0)))))
