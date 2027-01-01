# The longitudinal aircraft: the physics and the control design

*A companion record. It gives the background of the first example,
`Longitudinal` in `examples/`, whose place and guidelines are
`examples_inventory.md`: the model and its parameters, the trim problem, the
linearization and its modes, the loops the tutorial builds and the approach it
flies. The framework mechanisms it leans on are `design.md` [§14.7][s14-7] and [§14.8][s14-8]
(trim), [§14.10][s14-10] (linearization), [§13.5][s13-5] (termination) and [§13.7][s13-7] (the library), and
the controllers' design is `pid_anti_windup.md` and `lqr_tracker.md`. Written on
2026-10-18 from the prototype that fixed the example's numbers, which the
testset pins. Sections 4 and 5 were revised on 2026-11-18 for the loops of the
tutorial's chapters 4 to 8, and on 2027-01-01 for the faster pitch-rate loop
and the pitch hold of two loops.*

## 1. The model

A rigid aircraft confined to its plane of symmetry, with three degrees of
freedom: translation along two axes and rotation in pitch. Flat earth,
constant gravity `g = 9.81 m/s²`, constant air density, still air. Thrust
acts along the body axis through the center of mass, so it produces no
moment. No landing gear, no ground effect, no atmosphere.

The states are written in wind axes for translation and body axes for
rotation:

| State | Meaning | Unit |
|---|---|---|
| `V` | airspeed | m/s |
| `γ` | flight path angle, the velocity's angle above the horizon | rad |
| `θ` | pitch angle, the body axis's angle above the horizon | rad |
| `q` | pitch rate | rad/s |
| `h` | altitude | m |

The angle of attack is `α = θ − γ`, the angle between the body axis and
the velocity, and it is what the aerodynamics read. The inputs are the
elevator deflection `δe`, in radians and positive trailing edge down, and
the throttle setting `δt`, from 0 to 1.

**Forces and moment.** With dynamic pressure `q̄ = ½ ρ V²`, wing area `S`
and mean chord `c̄`:

    L = q̄ S CL          CL = CL0 + CLα α
    D = q̄ S CD          CD = CD0 + k CL²
    M = q̄ S c̄ Cm        Cm = Cm0 + Cmα α + Cmq q c̄ / (2V) + Cmδe δe
    T = δt T_max

The lift is linear in `α`, which holds below the stall and is where the
example stays. The drag polar is parabolic, `k = 1 / (π e AR)` for aspect
ratio `AR` and Oswald factor `e`. The moment has a static part, the
stability derivative `Cmα < 0` that pitches the nose back toward trim, the
pitch damping `Cmq < 0` in the dimensionless rate `q c̄ / 2V`, and the
elevator effectiveness `Cmδe < 0`: a positive deflection pitches the nose
down. The thrust law is the crudest possible, a fraction of a fixed
maximum. A propeller delivers roughly constant power rather than constant
thrust, and the example does not care.

**Equations of motion.** Newton along and normal to the velocity, Euler in
pitch, and the kinematics of climb:

    V̇ = (T cos α − D) / m − g sin γ
    γ̇ = (L + T sin α) / (m V) − g cos γ / V
    θ̇ = q
    q̇ = M / Iyy
    ḣ = V sin γ

Every output is a function of the state alone, so the plant has no
feedthrough and all its outputs come from `y_state`; the inputs are read by
`x_deriv` only. That makes the plant the simplest kind of component the
framework has, one stage-1 output set and one derivative.

**The parameters.** A light single-engine aircraft, round numbers in the
class of a Cessna 172:

| Parameter | Value | Note |
|---|---|---|
| `m` | 1000 kg | |
| `S` | 16 m² | |
| `c̄` | 1.5 m | |
| `Iyy` | 1800 kg m² | |
| `T_max` | 2500 N | about a quarter of the weight |
| `ρ` | 1.225 kg/m³ | sea-level density, held constant |
| `CL0`, `CLα` | 0.3, 5.0 /rad | |
| `CD0`, `k` | 0.03, 0.05 | `AR ≈ 7.5`, `e ≈ 0.85` |
| `Cm0`, `Cmα` | 0.05, −1.0 /rad | static margin `−Cmα / CLα = 0.2` |
| `Cmq` | −12 | |
| `Cmδe` | −1.2 /rad | |

The nominal state is `V = 50 m/s`, level, at `h = 1000 m`.

## 2. Trim

Level flight at a given airspeed and altitude means `γ = 0`, `q = 0` and
three rates at zero, `V̇ = γ̇ = q̇ = 0`, with `θ̇ = q = 0` and `ḣ = 0`
following. Three unknowns balance them: the pitch angle `θ`, which in level
flight is the angle of attack, the elevator `δe` and the throttle `δt`. A
hand estimate ignoring the thrust's tilt gives

    CL = m g / (q̄ S) = 0.400        →   α = (CL − CL0) / CLα = 0.0201 rad
    Cm = 0                          →   δe = (Cm0 + Cmα α) / (−Cmδe) = 0.0249 rad
    T = D = q̄ S (CD0 + k CL²)       →   δt = D / T_max = 0.373

The trim service ([§14.7][s14-7], [§14.8][s14-8]) solves the exact problem. The decisions
are `(θ, δe, δt)`, the condition writes `θ` into the plant's state beside
the held `V`, `γ = 0`, `q = 0` and `h`, and `δe`, `δt` into the root
inputs, the reads are the three derivatives, and the residuals are the
reads themselves. It converges in three iterations to

    θ = 0.019930 rad    δe = 0.025058 rad    δt = 0.37234

within one percent of the estimate, the difference being the small component
of thrust along the lift.

The problem runs on `Longitudinal()` alone, the plant as the model's root
([D-208][d-208]), with its `u_types` as the root inputs and the empty path as
its address. The condition is one `set` of the state and the root inputs,
and the reads and the taps of the tutorial's first three chapters, and the
testset's runs of them, name the plant by `""`. The closed loops of
section 4 put the plant under a group beside its controllers, at `"plant"`,
and write their own conditions and taps there. `approach` moves it to
`"vehicle/plant"`.

## 3. Linearization and the modes

Linearizing at the trim ([§14.10][s14-10]) with the state order `(V, γ, θ, q, h)` and
the input order `(δe, δt)` gives

    A = ⎡ −0.0372  −4.896  −4.914   0      0 ⎤      B = ⎡  0      2.500 ⎤
        ⎢  0.0078  −2.469   2.469   0      0 ⎥          ⎢  0      0.001 ⎥
        ⎢  0        0       0       1      0 ⎥          ⎢  0      0     ⎥
        ⎢  0       20.42  −20.42  −3.675   0 ⎥          ⎢ −24.5   0     ⎥
        ⎣  0       50      0       0      0 ⎦          ⎣  0      0     ⎦

The last column of `A` is zero: with constant density nothing depends on
altitude, so `h` is a pure integrator and one eigenvalue is exactly zero.
The other four form two complex pairs.

**The short period.** On the time scale of a second the airspeed has no
time to change. The `γ` and `q` rows read the angles through `α = θ − γ`
alone, so their `γ` and `θ` entries are equal and opposite. Freezing `V`
and writing `α̇ = θ̇ − γ̇ = q − γ̇` gives the two-state system

    α̇ = q − 2.469 α
    q̇ = −20.42 α − 3.675 q

whose characteristic polynomial `s² + 6.14 s + 29.5` has `ωn = 5.43 rad/s`
and `ζ = 0.566`, the full matrix's fast pair to three figures. The
`20.42` is `−Mα`, the static stiffness `−q̄ S c̄ Cmα / Iyy`, the `3.675`
the pitch damping `−Mq` and the `2.469` the lift slope's `−Zα / V`, so the
short period is a mass on a spring whose stiffness is the static margin and
whose damping is `Cmq` plus the lift curve.

**The phugoid.** On the time scale of half a minute the aircraft exchanges
kinetic and potential energy. Lanchester's estimate holds the angle of
attack at its trim value and gives `ωn = √2 g / V = 0.277 rad/s` and
`ζ = 1 / (√2 L/D) = 0.067` with `L/D = CL / CD = 10.5`. The full matrix's
slow pair is at `ωn = 0.231 rad/s`, a period of 27.3 s, and `ζ = 0.067`.

The frequency estimate is 20% high because the angle of attack does not
hold. On this time scale the pitching moment stays balanced,
`Mα Δα + Mq q = 0`, and the aircraft pitches with its flight path,
`q = γ̇`. So the angle of attack gives way against the path's curvature,
`Δα = −(Mq / Mα) γ̇ = −0.180 γ̇`, and the lift it takes away slows the
path by the factor `1 + 2.469 × 0.180 = 1.444`. That is the short period's
stiffness over its static part, `29.5 / 20.42`. The frequency falls by its
square root, to `0.277 / 1.202 = 0.231 rad/s`. With `Cmq = 0` the factor is
one and the model's slow pair sits at `0.277 rad/s`, Lanchester's value.

The speed dependence of drag in the first row of `A` gives the mode its
damping and leaves its frequency alone, and the thrust of this model does
not vary with speed. The damping estimate agrees to two figures at these
parameters and not in general: with `Cmq = 0` the model's `ζ` is 0.050.
The figures of these two paragraphs come from
`increments/20261119_tutorial_pages/probe_phugoid.jl`.

The tutorial's open-loop run shows this mode directly: from
`55 m/s` at the trim controls the airspeed swings between 46 and 55 m/s and
crosses the trim airspeed every 13.6 s, half the period, while the altitude
rises 46 m above the start.

## 4. The closed loop

The tutorial closes the loop in three steps, each a function of the
example's file. `pitch_hold` is a pitch-rate loop inside a pitch-attitude loop,
the cascade's two inner loops on the bare plant. `autopilot` is
the cascade with its actuators and its sensing. `piloted` puts an engage
switch between the cascade and the actuators. All three are built from
library components ([§13.7][s13-7]) and one leaf of the example's own,
`Measurement`. From `autopilot` on the model is a `Group` of groups beside
the plant. Each group exports the signals
that cross its boundary as faces and keeps the rest inside, so the root level
reads as the loop's block diagram and each group as one of its boxes.

From `autopilot` on the model also states no seconds ([§8.7][s8-7]). One
constant, `sensor_multipliers`, holds each sensor's period in base ticks,
1 for the IMU, 4 for the INS and 20 for the air data system. `sensing`
gives each sensor its multiplier as a `Relative` entry, and `cascade` gives
the same multiplier to each controller that sensor feeds, so a controller
ticks with its sensor. The roots declare no rates, and the deployment's
base tick sets every one ([§6.3][s6-3], [§9.2][s9-2]). The testset deploys
these models at an `h_max` of 2.5 ms and a base tick of 5 ms. The plant then
steps at 2.5 ms, the IMU and the pitch-rate loop run at 200 Hz, the INS and
the attitude loop at 50 Hz, and the air data system with the altitude and
airspeed loops at 10 Hz. The rates this section quotes are those. The last
part of this section is `flight_modes`, the model of the tutorial's
optional last chapter, which flies an LQR tracker beside the cascade.

**The pitch hold**, `pitch_hold`. The inner PID reads the pitch rate `q` and
commands the elevator, with `Kp = 0.4` and `Ki = 1.2`. The outer PID reads the
pitch angle `θ` and commands the inner one's reference, with `Kp = 2.0` and
`Ki = 0.5`. The root inputs are `θ_ref` and `δt`. The inner PID commands nose
up. A positive elevator pitches the nose down, so the group negates that command
into `δe`. The controllers are continuous `PID`s, or with `discrete = true`
`DiscretePID`s, the same laws on the discrete tier. The group declares no rate,
so both discrete controllers tick at the deployment's base tick, 20 ms in the
tutorial. At trim both errors are zero, so the inner integral term alone carries
the elevator and starts at `-δe`. It is the state `x.u_int` of the `PID` and the
store `s.u_int` of the `DiscretePID`. The outer one commands a pitch rate, zero at
trim, and keeps its default.

The pitch-rate loop damps the short period. It moves the pair from
`ωn = 5.43 rad/s` and `ζ = 0.566` to 8.19 rad/s and 0.908, and the attitude loop
around it leaves the pair at 8.41 rad/s and 0.820. A single PID from the pitch
angle to the elevator, with `Kp = 2.0` and `Ki = 1.0`, has nothing that acts on the
rate and lowers the damping to 0.246. The pitch-rate loop alone holds no attitude.
Its controller integrates `q`, as the plant's `θ` does, so its closed `A` has a zero
eigenvalue, and a held rate reference settles nowhere. The pitch-rate loop crosses
over at 11.1 rad/s with a phase margin of 98°, and the attitude loop around it at
1.5 rad/s with 65°.

The continuous loop linearizes from `θ_ref` at the trim ([§14.10][s14-10]).
The taps are the two integral terms and the plant's `V`, `γ`, `θ` and `q`. The
altitude is left out, since its pure integrator would make `A` singular.
The eigenvalues are

    −6.898 ± 4.810i     −0.927 ± 0.982i     −0.279     −0.053

and the DC gain from `θ_ref` to `θ` is 1. The slowest one is a time constant of
19 s, at which the airspeed settles under the fixed throttle. The matrices equal those of the
two loops closed by hand on the plant's `A` and `B`, by equations (3.9-2) and
(3.9-7) of Stevens, Lewis and Johnson, *Aircraft Control and Simulation*. The
discrete loop refuses the same call. The discrete tier holds the two integral
terms and the reference the outer controller reads, so each of the three taps
comes back as a `TapResolution`. The loop is therefore designed in continuous
time and deployed in discrete time.

From the trim with the reference 0.05 rad above it, at 0.0699 rad, and with the
plant stepping at 5 ms, the pitch angle peaks at 0.0778 rad under the continuous
controllers, 2.24 s after the step and 16% over it. The discrete response departs
from it by at most 0.00047 rad at a base tick of 20 ms, 0.0012 rad at 50 ms and
0.0027 rad at 100 ms.

**The actuators**, `actuators`. Each control passes through a discrete
`RateLimiter` and a continuous `FirstOrderLag`: the elevator at 1 rad/s and
50 ms, the throttle at 0.5 /s and 0.5 s. Their initial values are the trim's.
The limiters declare no rate and tick at the base tick. The group takes
`δe_cmd` and `δt_cmd` and publishes `δe` and `δt`.

**The sensing**, `sensing`. The cascade reads measurements, each a variable
of the plant plus Gaussian white noise, so the plots show sensors and not
states. There are three sensors, each a group: the IMU measures the pitch
rate `q`, the INS the pitch angle `θ` and the flight path angle `γ`, and
the air data system the altitude `h` and the airspeed `V`. An INS gives
the velocity vector, which holds `γ`. The cascade does not read it, and
the last chapter's tracker does. A sensor is configured to the rate of the
loop it feeds. Its group takes its multiplier, and the children inside take the
group's rate. `Measurement`, a stateless discrete leaf ([§3.2][s3-2]), adds
a noise to the measured signal and holds the sum between its ticks, and the
group publishes it with the suffix `_meas`. Each `GaussianWhiteNoise` ticks
with its sensor, has its own seed, and takes its strength as a two-sided
density through the keyword `noise_psd`:

| Measurement | Density | Per sample |
|---|---|---|
| `q` | 2.0e-8 rad² s⁻¹ | 0.002 rad/s at 200 Hz |
| `θ` | 5.0e-9 rad² s | 0.0005 rad at 50 Hz |
| `γ` | 5.0e-9 rad² s | 0.0005 rad at 50 Hz |
| `h` | 1.8e-3 m² s | 0.134 m at 10 Hz |
| `V` | 4.0e-5 m² s⁻¹ | 0.02 m/s at 10 Hz |

The altitude's density is that of 0.3 m per sample at 50 Hz, so the
sensor's band ends at its loop's Nyquist frequency. An air data system at
50 Hz read by loops at 10 Hz is decimated with no anti-aliasing. The
altitude loop then holds one 0.3 m sample for five of the sensor's periods,
and the late altitude error grows by two thirds. On the 50 m step described
below, with the late errors read once the transient is over:

| Air data and its loops | Late altitude error (m) | Late airspeed error (m/s) | Peak (m) |
|---|---|---|---|
| air data at 50 Hz, its loops at 10 Hz | 0.1191 | 0.0422 | 1050.105 |
| air data and its loops at 50 Hz | 0.0545 | 0.0174 | 1050.055 |
| air data and its loops at 10 Hz | 0.0722 | 0.0212 | 1050.056 |

**The cascade**, `cascade`. Four `DiscretePID`s, each at the rate of the sensor
it reads. The two outer ones take the hold (`pid_anti_windup.md`, section 4), the
code of the PID inside them:

| Loop | Rate | Reads | Commands | `Kp`, `Ki` | Limits |
|---|---|---|---|---|---|
| pitch rate | 200 Hz | `q_meas` | elevator, negated | 0.4, 1.2 | ±0.5 rad |
| pitch attitude | 50 Hz | `θ_meas` | pitch rate | 2.0, 0.5 | ±0.5 rad/s |
| altitude | 10 Hz | `h_meas` | pitch attitude | 0.01, 0.001 | ±0.26 rad |
| airspeed | 10 Hz | `V_meas` | throttle | 0.2, 0.05 | 0 to 1 |

Every gain is positive, so a larger command raises what its loop measures.
The pitch-rate loop commands nose up. A positive elevator pitches down, since
`Cmδe < 0`, so the group negates that command into `δe`.

With the actuators' lags and the airspeed loop in place, the pitch-rate loop crosses
over at 10.1 rad/s, where `24.5 Kp ≈ 10 rad/s`, the attitude loop at 1.5 rad/s and
the altitude loop at 0.54 rad/s. Each loop is slower than the one inside it by a
factor of about three to seven, the usual spacing that lets each be designed as if
the loop inside it were ideal. The altitude loop closes through `ḣ ≈ V γ`, so one
metre of error asks for 0.01 rad of pitch. The cascade's slow oscillation has a
period of 6.5 s and a damping of 0.45.

The spacing is what the pitch-rate gains buy. At `Kp = 0.2` and `Ki = 0.4` that loop
crosses over at 1.1 rad/s, as the attitude loop around it does. The damping falls to 0.19, and
the 50 m step loses 2.4 m of altitude on its way up. The price of the faster
loop is twice the noise on the elevator command. In steady flight the command
changes by up to 0.0063 rad between two ticks, where the actuator's rate limit
passes 0.005, and the limiter clips 5 ticks in 9001.

Each outer PID's `saturation` is wired from the PID inside it. The attitude
loop reads the rate loop's `saturated` code and the altitude loop the
attitude loop's, so an outer integrator stops winding when the inner
command is on its limit. A code names a side of the inner command, and with
positive gains the outer command moves it to that same side. The two innermost PIDs leave `saturation` at its default,
since no path reports a code to them,
and back-calculate against their own limits. The chain stays inside the
group. What crosses its boundary is the references, the measurements, with standby
the flag `engaged`, and the two commands it publishes as `δe` and `δt`.

The chain works across the three rates. On the 50 m step the attitude loop
never reaches its limits. With those limits cut to ±0.05 rad/s it stays
limited for 0.84 s at the three rates, and for 0.94 s with every loop, the
IMU and the INS at 50 Hz and the air data still at 10 Hz, and nothing winds
or stalls. With no hold it stays limited for 1.00 s. The figure counts the
samples on the limit, and the sensors' noise knocks the command off the
limit and back. With every noise off the three read 1.30, 1.34 and 1.54 s.

`cascade(standby = true)` gives each PID the ports `engaged` and `v`, the tracking
reference of `pid_anti_windup.md` section 11, so that a cascade not in
command follows the command in force. The two innermost controllers track
the inputs `δe_track`, negated on its way in, and `δt_track`, which the group
then also takes.
Each outer controller tracks the measured variable of the loop inside it,
pitch attitude for the altitude loop and pitch rate for the attitude loop.
Every `Tt` is 0.02 s, a time constant in seconds whatever the controller's
period. `autopilot` builds the cascade without its standby, where `engaged` is at
its default, always true.

**The initial conditions.** `cruise(solution)` is `autopilot`'s. It writes
the plant's trim pitch angle beside its level state and the root inputs at
the trim references, 1000 m and 50 m/s, and seeds the stores of three of
the four PIDs through `at` and `set(s = …)`. A `DiscretePID`'s store
is `(u_int, yf)`, the integral term and the derivative filter's state, both
zero by default, and the seeds name `u_int` alone. With `Kd = 0` the filter never
reaches the output. At trim every loop's error is
zero: `h_ref = h`, the attitude reference is the altitude loop's output,
which equals `θ`, the rate reference is the attitude loop's output, which
equals `q = 0`, and `V_ref = V`. With `b = 1` and `Kd = 0` the law
`u = Kp (b r − y) + u_int − Kd d` reduces to `u = u_int`, so a PID sits still
only if its integral term already holds the trim value of what it commands. The
altitude loop's is seeded at `θ`, the pitch-rate loop's at `-δe` and the
airspeed loop's at `δt`; the attitude loop commands a pitch rate, zero at
trim, and keeps its default. Without the
seeds the rate loop would command zero elevator, the actuator would slew
away from the trim and the integrators would wind until they found it
again, a transient of many seconds. A store overlay merges onto `s_init`
([§14.3][s14-3]), so the field a seed does not name keeps its default. The loop then
starts at rest at the trim: with the noise off the altitude does not move in 60 s. `hand_flown(solution)`
is `piloted`'s, `cruise`'s with the pilot's commands at the trim and
`engage` false.

**The engage switch**, `selection`. A `Switch` per control selects the
cascade's command while the autopilot is engaged and the pilot's
otherwise. The pilot's commands `δe_pilot` and `δt_pilot` and the flag
`engage` are root inputs of `piloted`. The selected commands leave the
group as `δe` and `δt`, which the actuators read and the cascade's
`δe_track` and `δt_track` read too. The cascade runs all the time. While the
pilot flies it tracks the pilot's commands, so at the engage every
integrator holds nearly the value that reproduces the current command.
The tracking wires close no algebraic loop through the switches, since the
controllers' `v` is `NoFeedthrough` ([§8.2][s8-2], [D-500][d-500]).

The flag is latched. One staged `engage` would otherwise reach the
continuous switches in the next step, the pitch-rate loop at its next
200 Hz tick, the attitude loop at its next 50 Hz tick and the outer loops
at their next 10 Hz tick. Staged at 30 s, those are 30.0025, 30.005, 30.02
and 30.1 s. So `selection` holds `engage` in a `UnitDelay` at the air data
system's multiplier, the cascade's slowest rate. Each multiplier divides
that one, so a tick of the latch is a tick of every controller. The
switches read the
latch, and it leaves the group as the face `engaged` for the cascade, so
the switches and all four controllers act at the same tick. The cost is a
delay of up to two ticks of the slowest rate: an `engage` staged at 30 s
acts at 30.2 s.

**What the loops do.** The references, the pilot's commands and the flag
are root inputs, so the scenario belongs to the run, not to the model. The
testset stages each write while the simulation is stopped at the write's
nominal time. A staged batch applies at the start of the next step, and a
discrete component reads it at its next tick.

Under `autopilot`, a 50 m step in the altitude reference, written in the
initial condition, is within 1 m by 25.8 s and peaks at 1050.06 m, and the
altitude never falls on its way. The airspeed strays from 50 m/s by up to
3.44 m/s, at 3.2 s. After 75 s the altitude stays within 0.073 m of the reference
and the airspeed within 0.022 m/s.

Under `piloted` the pilot holds the trim, pulls the elevator 0.02 rad
over `[5, 7)` s and engages the autopilot at 30 s. By hand the altitude
runs between 988.0 and 1016.7 m. Meanwhile the standby cascade stays
within 0.0096 rad of the pilot's elevator over `[8, 30)` s, and within
0.0255 of the throttle over `[5, 30)` s, whose loop ticks at 10 Hz and
reads the airspeed's noise through its `Kp`. At
30.2 s, when the latch engages the cascade, the selected elevator command
jumps by 0.00126 rad and the throttle command by 0.0106, which its rate
limiter passes in five ticks of 0.0025. Behind its actuator the elevator
moves by 6.1e-5 rad in the 2.5 ms after the switch. For scale, the
elevator command's largest change between two of its ticks
over `[80, 90)` s is 0.0047 rad. The autopilot then
recaptures 1000 m and holds it within 0.050 m over `[80, 90)` s.

The testset pins the eigenvalues, the DC gain, the refusals, the margins and the
step of the pitch hold, its agreement with the loops closed by hand, and its
departure from the continuous loop at the three base ticks. Under `autopilot` it pins the rest at the trim, that no
model from there on holds an anchor, the schedule's multipliers in each
of them, the three rates as the log shows them, the hold after 75 s, the
peak, that the climb loses no altitude, the airspeed excursion, each sensor's grid and noise, and that the
five noises are pairwise uncorrelated. With the noise off, each model's
measurements equal the plant's outputs at their sensors' ticks. Under
`piloted` it pins that the tracking wires add no feedthrough edge into a
controller's `v`, the staged
writes, the standby gaps of the innermost and the outer loops, the instant
the latch moves the switches, the jumps and the recapture.

**The three-mode loop**, `flight_modes`. The tutorial's optional last
chapter flies an LQR tracker beside the cascade, and the root input `mode`
says who commands: the pilot, the cascade or the tracker. The model is
`piloted`'s with two changes. `tracker(linearization)` is a second
controller beside `cascade(standby = true)`, and `mode_selection` takes
the place of `selection`. `sensing`, `cascade` and `actuators` are the
functions above, and the root's shared wires are `feedback_wires()`. The
root inputs are `h_ref`, `V_ref`, `δe_pilot`, `δt_pilot` and `mode`, a
`FlightMode`, the enum of `MANUAL`, `CASCADE` and `TRACKER`.
`manual(solution)` is its initial condition, `cruise`'s with the pilot's
commands at the trim and the mode `MANUAL`. The tracker carries `x_trim`,
`u_trim` and `z_trim` as parameters, so its integral state is zero at
trim. With the noise off the altitude does not move in 60 s under any mode. The rest of this section is about this model.

**The LQR tracker**, `tracker`. A `DiscreteLQRTracker` over the full state
`x = (V, γ, θ, q, h)` commanding both controls, with the command vector
`z = (h, V)`, designed by `lqr_tracker.md`'s sections 2 and 3. It reads
the measured state, `γ_meas` included, from all three sensors, and runs at
the fastest one's rate, the IMU's 200 Hz. The group packs the state, the
measurement, the reference and the tracking vectors from the scalar faces
it takes, unpacks the command into `δe` and `δt`, and widens its flag
`engaged` into the tracker's vector of two, so the tracker's vector shape
never crosses a boundary. Each pack takes the labels of its vector as the
names of its inputs, the unpack the input labels as the names of its outputs,
and the limits are taken by label, so a linearization whose labels come in
another order gives the same controller. The trim triple is
the linearization's operating point, and no number is copied by hand. The
tracker's own limits are those of the cascade's innermost loops, ±0.5 rad
on the elevator and 0 to 1 on the throttle, its `saturation` stays at the default
zero, and its `Tt` is the cascade's 0.02 s.

**Its design**, `lqr_gains`. The state is augmented with the integrals of
both command errors, and the gain comes from `ControlSystemsBase`'s `lqr`
with diagonal weights by Bryson's rule, an acceptable excursion per state,
per integral and per input:

    V: 5 m/s     γ, θ: 0.1 rad     q: 0.5 rad/s     h: 20 m
    ∫h: 100 m s     ∫V: 25 m     δe: 0.2 rad     δt: 0.3

The weights are keywords, each a `NamedTuple` by label, and `lqr_gains`
orders them by the linearization's labels, so a tap set in another order
gives the same gains in that order. `K_fbk` is the state half of the
augmented gain, `K_int` the integral half, and
`K_fwd = M_22 + K_fbk M_12` with the two blocks read off the inverse of
the full `[A B; C D]`; the Schur-complement form of section 2 needs `A⁻¹`,
which the zero altitude eigenvalue denies. The design's closed-loop
eigenvalues are

    −6.71 ± 3.48i     −2.97     −0.203 ± 0.095i     −0.117 ± 0.088i

The continuous `LQRTracker` on the plant linearizes to them within 2e-14,
with a DC gain of identity from the references to `(h, V)`. The integrators
give that identity whatever the feedforward is. What checks `K_fwd` is the
steady-state gain from the references to the two integral terms, which is
zero on the linear model only if the feedforward is exact, and reads 3e-18.

The design model holds neither the actuators nor the sampling, so the
excursions on the two angles and on the pitch rate are chosen for the loop
to tolerate both. With the elevator's 50 ms lag in the loop, broken at the
actuator's input, the phase margin is 62.5° on the continuous law, 61.0°
with the tracker's hold at 200 Hz and 56.5° at 50 Hz. The gain margin is
infinite on the continuous law, 31.3 dB at 200 Hz and 19.6 dB at 50 Hz. The
crossover is at 10.5 rad/s, a factor of 1.9 below
the actuator's 20 rad/s. That is short of the factor of three that lets a
design leave the actuator out, and the margins above, which count the lag,
are what covers it. The measure that binds is another: the command delay
the loop takes before the elevator's rate limit turns a step into a limit
cycle, which the linear delay margin does not give. On the built model,
steps of 50, 100 and 200 m settle with up to 80 ms of added command delay,
and with the tracker at 50 Hz with 60 ms. Tighter excursions, 0.05 rad on
the angles and 0.2 rad/s on the pitch rate, put a pole at −23.5 rad/s,
past the actuator's bandwidth. That design read 35.3° at 50 Hz, took 5 ms
of added delay at 200 Hz and cycled at 50 Hz. The study is
`reports/20261201_limit_cycle_and_select_verdict/design_study.md`.

**The selection and the handovers**, `mode_selection`. A `Select` per
control picks the pilot's command, the cascade's or the tracker's by the
mode. A `Select` over an enum has one input per instance, named after it,
as in `"select_δe/TRACKER"`. Both controllers run all the time, and the
one not in command tracks the one that is (`pid_anti_windup.md`, section
11). The selected commands leave the group as `selection`'s do, as `δe`
and `δt`, which the actuators read and the cascade's innermost PIDs and
the tracker read as their tracking inputs. The tracking wires close no
algebraic loop, since every controller's `v` is `NoFeedthrough` ([D-500][d-500]).

The mode is latched as `engage` is, in a `UnitDelay` at the air data
system's multiplier that starts at `MANUAL`. The selects read the latch,
and two `Fn` components derive from it the flags `cascade_engaged` and
`tracker_engaged`, each controller's `engaged`. So the selects and all
five controllers act at one tick, and a mode staged at 30 s acts at
30.2 s.

A handover between the two controllers is bumpless in steady flight. On
the 50 m step with the cascade in command, the standby tracker peaks
0.527 rad off the elevator command right after the step, which moves its
own law in one tick, and is back under 0.1 rad 50 ms after the step. The cascade
answers the step at the altitude loop's next tick, 0.1 s after it. Its command then
leaves the tracker's by 0.18 rad, back under 0.1 rad 20 ms later. The tracker then
stays within 0.029 rad over `[5.5, 60)` s and 0.0083 rad over `[15, 60)` s, and
within 0.014 of the throttle. With the tracker in command, the standby
cascade's pitch-rate loop stays within 0.0082 rad of the elevator command
over `[15, 60)` s and its airspeed loop within 0.015 of the throttle. At a
handover to the tracker at 60 s, in steady flight, the elevator command
jumps by 0.0041 rad, and behind its actuator the elevator changes by at
most 2.4e-4 rad between two snapshots in the tenth of a second that
follows. Back to the cascade the command jumps by 0.0042 rad. For scale, in steady flight the tracker's own command moves by
up to 0.010 rad from one snapshot to the next, against the cascade's
0.0050, and the surface by 4.4e-4 against 2.7e-4. The tracker multiplies
each measurement by its entry of `K_fbk` 200 times a second, with no
filter and no estimator before the gains, so the sensors' noise reaches
the elevator command.

In the middle of the climb, at 10 s, the handover to the tracker jumps the
elevator command by 0.0063 rad and the throttle command by 0.016, and the
surface changes by at most 3.2e-4 rad between two snapshots. Back to the cascade there the elevator command
jumps by 0.0028 rad and the throttle by 0.018. During the pull-up itself,
at 7 s, the jumps are 0.021 rad into the tracker and 0.007 rad back to the
cascade. A standby controller matches the value of the command in force
and not its slope. After a handover in a climb the command therefore moves
on at the new law's pace, about 0.013 rad in the tenth of a second after
the tour's handover at 65.2 s, where the tick's jump is 0.0043 rad. A
hand-back to the pilot jumps by the gap between the controller's command
and the pilot's, which is the pilot's to close.

**What this loop does.** The references, the pilot's commands and the mode
are root inputs, so the scenario belongs to the run. The testset flies two
of them. In the first the mode goes in the initial condition, and the
altitude reference steps to 1050 m at 5 s. The cascade peaks at 1050.06 m
and is within 1 m from 25.4 s after the step. The tracker peaks at
1052.64 m and is within 1 m from 31.1 s after it. At the step both of the
tracker's commands meet their limits. The elevator command sits at −0.5 rad,
where the law asks for −0.88, and the throttle reaches 1, as the cascade's
does. The two climbs are therefore flown with the limits in play, and the
eigenvalues above describe the loop only inside them. During the climb the
airspeed strays from 50 m/s by up to 3.45 m/s under the cascade and by
1.32 m/s under the tracker, which commands both controls from both errors.
After 75 s the altitude stays within 0.073 m of the reference under the
cascade and 0.051 m under the tracker, and the airspeed within 0.022 and
0.008 m/s.

The second is a tour. The pilot pulls the elevator over `[5, 7)` s as
under `piloted`, the cascade takes command at 30 s, the reference steps to
1050 m at 60 s, the tracker takes command at 65 s in the middle of the
climb, the cascade at 120 s, the tracker at 150 s and the pilot at 180 s.
The latch moves at 30.2, 65.2, 120.2, 150.2 and 180.2 s. Between the two
controllers the elevator command jumps by 0.0043, 0.0050 and 0.0058 rad,
and the throttle command most at 65.2 s, by 0.019. Behind its actuator the
elevator changes by at most 2.5e-4 rad between two snapshots in the tenth
of a second after a handover.

The testset pins the gains, their independence of the taps' order and the
refusals; the eigenvalues, the DC gain and the idle integral terms of the
continuous loop; the rest
at the trim under each mode; that the tracking wires add no feedthrough
edge into a controller's `v`; both climbs' peaks, times
and airspeed excursions; the standby gaps; the latch's instants; the
tour's jumps; and the command's largest changes under each controller. It
also pins that the step settles with 20 ms of delay on both commands
before the actuators, and with the tracker at the INS's multiplier, which
the tighter excursions fail.

## 5. The approach and the touchdown

`approach` nests `piloted` whole as the child `vehicle` and adds the
ground and a stop request, under the same five root inputs. Its flight
begins as section 4's, by hand and then engaged, and is the same to the
bit over the first 60 s. From there the run lowers the altitude reference
by 0.15 m every 0.1 s, one write per tick of the altitude loop. That is a
sink rate of 1.5 m/s at 50 m/s, a glide angle of
`sin γ = −1.5 / 50 = −0.03`. The reference is a root input, so the run
stages the descent and the model carries no ramp. The cascade follows the
descending reference within 0.23 m from 160 s to the last second, and the
airspeed stays between 49.970 and 50.024 m/s over the same span. No loop
saturates. There is no flare: the aircraft meets the ground at
`γ = −0.0301`, after 726.6 s.

The ground is a `GroundContact` leaf wired from the vehicle's altitude,
which `piloted` exports as the face `h`. Its
one event is a localized state event ([§2.3][s2-3], [§10.4][s10-4]): the guard returns the
sign-form value `h_ground − h`, which the framework root-finds, so a boundary
falls at the crossing itself, inside a step, and the handler
sets the mode `contact`. The leaf publishes the mode as a `Bool`, a
`StopRequest` turns it into a stop request, and the run ends at that
boundary ([§13.5][s13-5]). The termination record names the requester's path and
port and the reason `"touchdown"`, and the final state has `h = 0` to
within the localization tolerance rather than one step below it, which is
the difference between this and a `Junction` computing `h ≤ 0`, whose
request would be read at the end of that step.

The same flight is the subject of the replay and of the checkpoint.
Replayed from its trace on a fresh simulation ([§12.7][s12-7]), the whole flight
comes back to the bit and stops at the same instant. A checkpoint taken at
60 s, the top of the descent, restores into a fresh simulation ([§12.6][s12-6]).
Flown from there at 2 m/s it touches down at 560.0 s, and flown at 1.5 m/s
again it gives the first touchdown to the bit. A checkpoint is checked
against its deployment, so one taken on `piloted` alone is refused here as
`CheckpointMismatch`. That is why the checkpoint is taken on this model.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-208]: ../log.md#d-208--root-inputs-are-the-root-components-input-faces-whatever-its-class
[d-500]: ../log.md#d-500--mark-an-input-that-no-output-stage-reads-with-nofeedthroughp
[s10-4]: ../design.md#104-localization-mechanics
[s12-6]: ../design.md#126-run-lifecycle-and-partial-advance
[s12-7]: ../design.md#127-replay-the-trace-re-drives-the-ordinary-loop
[s13-5]: ../design.md#135-termination-is-a-state-not-an-exception
[s13-7]: ../design.md#137-tooling-consequences-face-routes-and-the-component-library
[s14-10]: ../design.md#1410-linearization-tap-selectors-one-seeded-pass-a-pure-query
[s14-3]: ../design.md#143-resolution-flatten-validate-convert
[s14-7]: ../design.md#147-the-trim-problem-namedtuple-decisions-declared-reads-named-residuals
[s14-8]: ../design.md#148-the-trim-service-solver-seam-scratch-stores-commit-and-report
[s2-3]: ../design.md#23-events-two-detection-policies
[s3-2]: ../design.md#32-periodic-discrete-component
[s6-3]: ../design.md#63-rates-down-the-hierarchy
[s8-2]: ../design.md#82-the-declaration-inventory
[s8-7]: ../design.md#87-rate-scopes
[s9-2]: ../design.md#92-the-build-and-deployment-artifacts
