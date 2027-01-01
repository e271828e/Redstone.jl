# The PID component: anti-windup, the two axes and the variants weighed

*A companion record, not normative text. The ground truth is `design.md`
[§13.7][s13-7] (the library), [§5.3][s5-3] and [§5.4][s5-4] (feedthrough and artificial loops), [§2.3][s2-3]
and [§10.4][s10-4] (events and localization) and [§7.3][s7-3] (modes), with decisions [D-566][d-566],
[D-231][d-231] and [D-313][d-313]. If this document and the design document ever disagree, the
design document wins. It was written on 2026-10-07, when the PID was promoted
from an example-first row of the inventory to a component of the library, to
keep the reasoning that chose its anti-windup design and to record the variants
it does not carry.*

The inventory listed a PID with anti-windup as *example first*, because the
design space, the controller's form, the anti-windup scheme and the
derivative filter, is wide, and a library component fixes a form. Working the
example narrowed the space to two independent choices and one law, and the
result satisfies the three admission guidelines of `library_inventory.md`,
section 2, better than the didactic composition did: it is domain-agnostic
and generally useful, its implementation has corners that are easy to get
wrong, and building it met two framework mechanisms, stage-2 conservatism
and the declared boundary, in forms worth recording. Sections 1 and 2 state
the problem and the textbook schemes, section 3 what the framework adds to
them, section 4 the two axes and the law, section 5 a scenario per variant,
section 6 the variants not carried, section 7 the decision with the measured
numbers, and section 8 what the episode says about the framework. Section
9, added the same day, carries the law to the discrete tier as
`DiscretePID`. Section 10, added on 2026-10-08, widens both PIDs over
static vectors, makes any parameter a port and adds the setpoint weights.
Section 11, added on 2026-10-14 with the LQR tracker, adds the hold's
second input `engaged`, records the standby axis it replaced, and adds the
discrete PID's saturation output. On 2026-12-24 the two axes became three
ordinary parameters, `saturation`, `engaged` and `v` ([D-554][d-554]). The law is unchanged,
and the sections below spell it with them.*

## 1. Windup

A PID's integral term accumulates the error. When the path downstream
saturates, the plant stops responding to further effort, the error
persists, and the integrator grows past anything the path can deliver.
When the error finally reverses, the integrator must unwind through that
excess before the output leaves the limit, so the loop overshoots and
recovers slowly. Every anti-windup scheme answers one question: what stops
the integrator while the path cannot act?

## 2. The textbook schemes

**Integrator limiting.** Bound the integral state itself. It is the
`LimitedIntegrator` holding the integral, with no knowledge of the path. The
bound is a tuning constant unrelated to the real saturation, so it bounds
the damage rather than preventing it, and too tight it leaves a steady-state
error. Its proper role is not anti-windup but an authority limit (section
6).

**Conditional integration, called clamping in Simulink.** Integrate only
while the output is unsaturated, or while the error would drive it back into
range. Intuitive and free of parameters, but the integrator's input switches
discontinuously when the output crosses a limit, which is a jump in `u̇_int` on
a continuous quantity reaching a level. Simulink handles it because its
Saturation block carries zero-crossing detection.

**Back-calculation, the tracking form.** Compute the unsaturated output,
saturate it, and feed the difference back into the integrator with a gain
`1/Tt`:

```
u_raw = Kp e + u_int + Kd d
u     = clamp(u_raw, u_min, u_max)
u̇_int = Ki e + (u - u_raw) / Tt
```

Unsaturated, the correction is zero. Saturated, it drives `u_int` so that
`u_raw` settles at `u + Tt·Ki·e`, just past the limit, and the output comes off
the limit the moment the error reverses. Smooth everywhere, since `clamp`
is continuous and its kinks are second-order downstream, and one parameter
with a rule, `Tt = √(Ti Td)` or `Tt = Ti`. Simulink writes the gain as `Kb`.

**Tracking mode.** The same correction with an external value in place of
the PID's own clamp, `u̇_int = Ki e + (v - u_raw) / Tt`, where `v` is what the
path actually delivered. Simulink's `TR` port with gain `Kt`. It is how a
controller that is not in command, in manual mode or deselected in an
override scheme, follows the actuator so that the hand-back is bumpless.

**The velocity form.** Integrate `u̇ = Kp ė + Ki e` and make the output
itself a `LimitedIntegrator` at the actuator's limits. Windup disappears
structurally and gain changes are bumpless, at the price of needing `ë` for
a D term. It is the common industrial discrete form, and [§13.7][s13-7] names
`UnitDelay` as the shape of its previous-saturation port, so it belongs to
the discrete tier.

## 3. What the framework adds

Three things the textbook does not say decided the design.

**A tracking input is read by the integral law alone.** Written as one leaf
with inputs `r`, `y`, `v` and the output `u` from `y_feedthrough`, the
controller has a stage-2 output that never reads `v`. The build presumes a
stage-2 output to depend on every input its bundle carries ([§5.3][s5-3]). So the
PID declares `v` `NoFeedthrough` ([§8.2][s8-2], [D-500][d-500]). `y_feedthrough`'s bundle
then omits `v`, the update still reads it, and the build adds no
feedthrough edge for it. A wire into `v` from a memoryless function of the
leaf's own `u` closes no loop, which standby needs (section 11). Unmarked,
such a wire would close an `AlgebraicCycle` though `u` does not route `v`,
a dead hop by [§5.4][s5-4]'s test. A refactoring or a split, the other
remedies of [§5.4][s5-4], change the controller's code. A `UnitDelay` on the
wire adds a tick of lag for a loop that is not there. [D-500][d-500] prefers the
mark to all three, and `feedthrough_table.md` sets it beside `y_state`.
The limits live inside the PID all the same. The clamp of a controller's
own output is the controller's business, the variant without tracking
needs it, and the correction reads the PID's own fresh `u`, which a
derivative stage may do. An assembly of library components needs no mark,
because its integrator is a component of its own by construction, which is
[§5.4][s5-4]'s component split, for free.

**A saturation code flips on a declared boundary.** Conditional integration
is a mode made silently when its switch reads a continuous quantity. But
when the saturating element is a moded component, its mode changes only when
its events fire, localized or at a step boundary. The code `LimitedIntegrator`
publishes, `-1`, `0` or `+1` for the limit in force, is such a signal: a
gate `saturation == sign(i) ? 0 : i` on the integrator's input `i` switches on a
boundary and needs no events of its own. The signed code also carries which
limit, which the gate needs, and several codes consolidate through a small
fold or, reduced to `Bool`s, through the `Or` and `And` gates. Simulink has
no equivalent, since its clamping knows only the block's own limits.

**Tracking couples the loops, and `Tt` is squeezed from both sides.** With
`v` the inner measurement, the correction is nonzero during every inner
transient, saturated or not, and turns the outer integrator into a leaky
one partly slaved to the inner loop. Raising `Tt` weakens the coupling, but
during a saturation episode the excess the integrator accumulates is
`Tt·Ki·e`, and an episode shorter than `Tt` winds up almost freely. So `Tt`
must sit above the inner loop's time constant and below the typical episode,
a window that a cascade without a large timescale ratio does not have.
Gating the tracking term with the code removes the coupling and frees `Tt`
to be short.

## 4. The two axes and the law

Two independent choices remain. Each is spelled by ordinary parameters of the PID,
a value or a port by `AsPort()` as every other is ([D-554][d-554]), at the PID's output
shape, so a vector PID takes static vectors of its width.

- **The hold**, `saturation = AsPort()` or `engaged = AsPort()`: the loop tells the
  PID its condition through two independent parameters. `saturation::Int8` is the
  code of the path downstream, `0` by default, and `engaged::Bool` says whether the
  PID is in command, `true` by default. The code
  gates the integrator's input `i = Ki e` by sign, `gate(i) = saturation == sign(i) ? 0 : i`,
  so it blocks the same side under a gain of either sign ([D-601][d-601]). Not engaged,
  the input is gated to zero whatever the code. A PID takes either port
  without the other.
- **The tracking reference**, `v = AsPort()` or a value: the value
  `u_raw` converges to while the PID is not free, in place of the own
  clamped output `u`. It is `nothing` by default, for none.

The derivative is one line, `u̇_int = ε + (ref - u_raw) / Tt`, and the
variants are the table of its two slots over the channel's condition:

| condition | `ε` | `ref` without `v` | `ref` with `v` |
|---|---|---|---|
| neither `saturation` nor `engaged` a port | `Ki e` | `u` | `v` |
| free | `Ki e` | `u` | `u` |
| limited | `gate(Ki e)` | `u` | `v` |
| not engaged | `0` | `u` | `v` |

Free is a zero code while engaged, limited a nonzero code while engaged, and
not engaged takes precedence over the code. The three rows under it are one
rule: `v` is a value to converge to while the path cannot follow or another
PID flies the plant, meaningless while the PID is free, so the reference
falls back to `u` while the path is free. Without the hold there is no way
to know, so that variant tracks always and carries section 3's coupling;
with one, the coupling goes. The last row without `v` is the freeze: `u_int`
holds while the own clamp is free and back-calculates against it otherwise,
exact whatever `Tt`. With `v` it is standby (section 11): the integral term
absorbs the proportional and derivative terms and `u_raw` converges to `v`
at rate `1/Tt`, so engagement is bumpless. The naive composition, the gate
on `Ki e` plus ungated tracking, would keep the coupling the hold was meant to
remove, and an earlier form that stopped integrating whenever the code was
nonzero failed to resume when the error reversed while the path still
reported saturation, which the gate's sign test handles.

`Tt` serves the reference alone. With the own `u` and no own limits the
correction is identically zero, so the default `Tt = Inf` is its honest
spelling; with own limits it is plain windup against them, allowed because
the constructor cannot tell a fence never touched from a mistake. With `v`
the correction is the only path through which `v` reaches the integrator,
so a `v` with a fixed infinite `Tt` is refused at construction;
a scheduled `Tt` is the model's to keep finite ([D-554][d-554]).

**Why the hold does not win over everything.** It is tempting to conclude
that with the saturation input in hand no correction is needed at all. That holds for a
controller without own limits, where the correction is identically zero,
and fails at two edges. The code reports the path downstream of `u`, so it
cannot see the controller's own clamp: with limits tighter than the path's,
`u_raw` runs past them while the code stays at zero, and only the internal
term catches it. And a hold can stop the integrator but cannot move it,
which is the same thing only when the integrator held the right value when
the hold began. A controller not in command, a limit that moves while the
hold is on, or a saturation input that rises late through actuator dynamics all leave an
excess that history set and the gate cannot undo; a tracking term undoes
it at rate `1/Tt`.

**The grouping.** The integrator holds the integral term in output units,
`u̇_int = Ki e + …` with `u_raw = Kp (b r - y) + u_int + …`, rather than the
error integral with `Ki` outside. A change in `Ki` then alters only future
accumulation, which is what a gain-scheduled controller needs, and `1/Tt`
has the units of Simulink's `Kb`. The derivative acts on a weighted
measurement through a lag, `d = (w - yf) / τd` with `w = y - c r` and
`ẏf = (w - yf) / τd`. The setpoint weights `b` and `c`, Åström's
two-degree-of-freedom form, multiply `r` alone, with defaults `b = 1` and
`c = 0`, and the integral's error stays the unweighted `e = r - y`. The
default puts the derivative on the measurement because a setpoint step
through `Kd de/dt` is a spike of height `Kd Δr / τd`, an impulse at `τd = 0`
on the discrete tier, which drives `u` into saturation where the anti-windup
takes over. The gains set disturbance rejection and robustness, and `b` and
`c` shape the setpoint response apart from them; `c = 1` restores the
derivative on the error for a model that wants it, say with a smooth
generated reference.

## 5. A scenario per variant

- **Own limits, no hold.** A single loop commanding a black box: a PI on a
  valve, a throttle into an engine model that reports nothing back. The
  controller's limits are the actuator's travel and nothing downstream
  reports or has dynamics worth modelling.
- **Own limits with a hold.** A limit the path cannot see beside one it
  reports. An altitude hold commands vertical speed with a comfort limit
  while the pitch and elevator loops below report whether the servo is on
  its stops. The path follows the limited command without saturating, so
  only the internal term catches the comfort limit; only the hold catches
  the servo's.
- **Tracking, no hold.** External back-calculation against a value whose
  status the PID cannot know: a servo whose position is measured but
  which reports no limit. The PID follows the servo always and pays
  section 3's coupling for it, which is why section 7's table ranks it
  below own limits wherever the limit is known.
- **Not engaged, with tracking.** A controller not in command. An engine
  control's speed loop and its temperature and pressure limiters each
  compute a fuel flow and a minimum selector picks one; the deselected
  integrators follow the selected command so the switchover is bumpless.
  An autopilot in standby tracking the pilot's command, and the sibling
  loops of section 11, are the same shape.
- **Not engaged, without tracking.** The freeze, the manual mode without
  tracking: a loop switched out whose value at re-engagement does not
  matter, or whose integrator the mode logic resets from outside.
- **Tracking with a hold.** A cascade whose achievable value moves while
  the hold is on. The outer flight-path loop commands normal acceleration
  and the inner loop's limit varies with airspeed; holding freezes the
  outer integrator at the value it had when the hold began, while tracking
  the achieved acceleration keeps it on the moving limit, and the gate
  keeps that tracking from coupling to the inner loop's ordinary
  transients.

In one sentence: own limits are for the limit the path cannot see, the
hold for the limit the path reports and for the PID's command status,
tracking for a value the integrator must follow rather than a limit it must
respect, and the gate is what lets a tracking value be used without paying
for it during free transients.

## 6. The variants not carried

- **Integrator authority limits**, the integral term bounded to a fraction
  of the command range so a failed sensor cannot drive it to full
  authority. The limiting scheme of section 2 in its proper role. It is
  the `LimitedIntegrator`'s four events applied to `u_int`, the one addition
  that would give the PID a mode.
- **Feedforward accounted in the saturation.** A feedforward command added
  after the PID is invisible to the own clamp; the hold variants see it
  through the path. A `uff` input inside the PID, so the clamp sees the
  total, is the alternative wiring.
- **A general hold rule.** The `saturation` port is one hold rule with the sign
  built in. A `hold::Bool` port with the rule computed outside covers
  integral separation and mode logic.
- **The velocity form**, section 2. The positional law itself carries to
  the discrete tier as `DiscretePID` (section 9); the velocity form would
  be a different controller there, with the output a limited integrator,
  a D term on the second difference and new meanings for both axes.
- **Internal clamping**, Simulink's conditional integration against the
  PID's own limits. A third moded PID with the limited integrator's
  events applied to `u_raw`, including the strict gate against the
  exact-zero corner `limited_integrator_variants.md` records. The `saturation` port
  gives the external form of the same thing on a declared boundary.

## 7. The decision, and the numbers

The PID is `PID` in `Redstone.Library`. Its instance data are the gains, the
limits and the three anti-windup parameters, with `Ki = Kd
= 0`, `τd = 0.1`, `Tt = Inf`, infinite limits, `saturation = 0`, `engaged = true`
and `v = nothing` as defaults, so the plain
spelling is a P controller and every mechanism is opted into. Its inputs are `r` and
`y`, plus a port for each parameter given as `AsPort()`. Its outputs are `u`, clamped,
and `u_raw`, its states `u_int` and `yf`, and one `x_deriv` calls two one-line helpers
for the gate and the reference. A simplified assembly of library components,
the first cell as a `Group`, stays in the tests as the inspector's example
beside the PID; it is not a library row.

The shape was probed at commit 99438ec, at `h = 1//100`, on a reference
step to `5` at `t = 0.5`, with `Kp = 1, Ki = 0.5, Kd = 0.2, τd = 0.1` in
the single loops and `Kp = 0.5, Ki = 0.1` in the cascades. The single loop
is an integrator plant; the servo loop puts a first-order position servo
limited at `±1` between controller and plant and tracks its position; the
cascade sets the reference of a velocity servo whose controller is a
`LimitedIntegrator` at `±1.2` and integrates the velocity into the position
the controller reads. The peak is of the loop's output, the settling time is
the first instant after which the output stays within `0.05` of `5`.

| variant | loop | `Tt` | peak | settled |
|---|---|---|---|---|
| own limits `±1` | single | `Inf` | 8.18 | 18.7 s |
| own limits `±1` | single | 1 | 5.33 | 11.3 s |
| tracking the servo | servo | `Inf` | 8.71 | 29.4 s |
| tracking the servo | servo | 1 | 5.96 | 22.7 s |
| none | cascade | | 8.33 | 38.5 s |
| hold | cascade | | 6.10 | 32.5 s |
| tracking the velocity | cascade | 2 | 6.14 | 25.8 s |
| tracking the velocity | cascade | 0.5 | 7.27 | 55.2 s |
| hold and tracking | cascade | 2 | 5.20 | 26.9 s |
| hold and tracking | cascade | 0.5 | 5.09 | 22.0 s |

The last four rows are section 3's coupling argument measured. Shortening
`Tt` degrades ungated tracking, whose correction then slaves the outer
integrator to every inner transient, and improves gated tracking, which
pays nothing while the path is free. On peak, the hold alone beats ungated
tracking at its better `Tt`, and the two together beat both.

All four variants build under `(Float64, ServiceDual)`, the tracking one
also with `v` wired from a memoryless clamp of its own output, since `v` is
`NoFeedthrough` ([D-500][d-500]). At a free operating point the two hold variants
linearize as the plain PID, `A = [0 0; 0 -1/τd]`, `B = [Ki -Ki; 0 1/τd]`,
`C = [1 Kd/τd]`, `D = [Kp (-Kp - Kd/τd)]`, since the correction is
identically zero inside the limits and the gate passes the integrator's input; the
ungated tracking variant adds the tracking pole, `A₁₁ = -1/Tt`, with
`∂u̇_int/∂v = 1/Tt`. Its correction's `-u_raw/Tt` also sets
`A₁₂ = -Kd/(τd Tt)` and the first row of `B` to
`[(Ki - Kp/Tt) (-Ki + (Kp + Kd/τd)/Tt)]`.

## 8. What the episode says about the framework

Stage-2 conservatism ([§5.3][s5-3]) is a constraint on how a leaf is declared, not
only a diagnostic. A leaf with a stage-2 output can take as an input a
memoryless function of that output only if its output stage does not read
that input. The leaf says so by marking the input `NoFeedthrough` ([D-500][d-500]).
Owning the function is the other answer, and where the function is the
clamp of the leaf's own output, owning it is also the better controller.
The constraint's mirror is that an assembly of stateless folds and one
integrator never meets it, and that the integrator in it is precisely the
component split [§5.4][s5-4] describes.

The declared boundary is what makes an external saturation signal usable.
A gate on a continuous quantity is the silent mode the junction's docstring
warns against; a gate on a moded component's code switches where the framework
already stopped. The signed `Int8` code was chosen for the mode store's
isbits rule ([D-231][d-231]) so that a static vector of modes could exist; that it
reads as arithmetic in a consumer, `saturation == sign(i)`, is what made the
hold variant a one-liner.

## 9. The discrete tier

`DiscretePID` is the PID of section 7 with `s = (u_int, yf)` in
place of `x`. Same parameters, the same ports plus the output `saturated`,
section 11's addition, and the same law. A
user moves a controller onto the discrete tier by changing a name, and the
anti-windup reasoning of sections 3 and 4 carries over unchanged. The
velocity form stays uncarried (section 6).

**The stage split is the textbook's.** The discrete PID of the control
texts computes the output from the integral term as it stands, then updates
the integral with the current error and the back-calculation term. That is
`y_feedthrough` over `s` and `s_update` reading `y`, the PID's own fresh `u`
and `u_raw` the update may read. Both outputs come from stage 2, and the
code `saturated` with them, so the
PID is feedthrough as the continuous one is. It marks the same inputs
`NoFeedthrough` ([D-500][d-500]), so a tracking input wired from a memoryless clamp
of the own `u` closes no cycle on this tier either. The limits stay inside.

```julia
function y_feedthrough(c::DiscretePID, (; s, u, Δt))
    p = merge(c.fixed, u)                                   # each parameter, a field or a port
    d = (u.y - s.yf) / (p.τd + Δt)                          # backward Euler on the filter
    u_raw = p.Kp * (u.r - u.y) + s.u_int - p.Kd * d
    (u = clamp(u_raw, p.u_min, p.u_max), u_raw = u_raw, saturated = saturation_code(u_raw, p.u_min, p.u_max))
end
function s_update(c::DiscretePID, (; s, u, y, Δt))
    p = merge(c.fixed, u)
    β = -expm1(-Δt / p.Tt)                                  # 0 at Tt = Inf, 1 at Tt = 0
    (u_int = s.u_int + Δt * gated_input(p, p.Ki * (u.r - u.y)) + β * (correction_reference(p, u, y) - y.u_raw),
     yf    = s.yf + Δt * (u.y - s.yf) / (p.τd + Δt))
end
```

**The derivative filter is the trap.** Forward Euler on the continuous
filter, `yf⁺ = yf + Δt (y - yf)/τd`, is unstable for `Δt > 2τd`. With the
default `τd = 0.1` a 5 Hz tick sits on the margin, and nothing complains,
since the period is unknown at construction. Backward Euler on the filter
alone is stable for every period and every `τd ≥ 0`, and admits `τd = 0`,
where the D term is the plain backward difference `(y_k - y_{k-1})/Δt`,
the discrete tier's native derivative, which the continuous PID cannot
express. The integral keeps forward Euler, since a pure accumulator has no
stability question, and the default `τd` stays at `0.1` so the two PIDs
read alike.

**The correction's step is exact.** The back-calculation term relaxes `u_int`
at rate `1/Tt`, and its Euler step `Δt/Tt` is stable only for `Tt > Δt/2`
and free of ringing only for `Tt ≥ Δt`, a constraint on a tuning constant
against a period the PID cannot see. The exact step of that relaxation
over one period with the inputs held is `β = 1 - e^{-Δt/Tt}`, spelled
`-expm1(-Δt/Tt)` so that `Tt = Inf` gives exactly zero and small `Δt/Tt`
reduces to the Euler step to rounding. Every `Tt` is then stable, and
`Tt = 0` is legal and means instant back-calculation, `u_raw` brought to
the reference by the next tick, which is Simulink's clamping scheme as a
limit of the tracking one. The factor applies to the correction alone. The
fully exact step would also scale the integral's drive by `Tt β`, which is
`Inf · 0` at the default and needs a branch for nothing the plain `Δt`
does not already give.

**The law is shared, not the type.** The inputs, the gate and the
reference rule are identical in both PIDs, and the outputs differ by
`saturated` alone. So they earn a supertype in the `AbstractLinearSystem` style,
`AbstractPID{V, Fixed}`, which carries what they share or inherits it from
`AbstractAntiWindupController` (section 10). The
stores and the stages sit on each concrete type, and the field `fixed`
repeats in the discrete struct, since an abstract type carries none.

**Two smaller points.** The hold wires from either tier, a continuous
`LimitedIntegrator`'s code read at the tick or a `DiscreteLimitedIntegrator`
on the same tier, whose stage-1 `saturation` breaks the loop back into the
PID's stage-2 `u`. And `s_init` is `(u_int = zero(V), yf = zero(V))` with no
keywords, as the continuous PID's `x_init` is; both share the start-up
kick from `yf` starting at zero rather than at the first measurement, a
not-carried item common to the pair.

## 10. Vectors, scheduled parameters and the weights

Added on 2026-10-08, superseding the type parameters, the fields and the
scalar sketch of sections 7 and 9. The design document names neither the PID's
shape nor its parameters, so the design lives here and in the inventory ([§13.7][s13-7],
[D-313][d-313]).

**Widening, not forking.** The library's vector components are one struct each
over `V <: Union{Float64, SArray{<:Tuple, Float64}}`, with the law in
broadcast form. Only two things fork on
scalar against vector, `state_events` and the saturation code's port type.
The PID has no events, and the port type becomes one helper shared with the
two limited integrators, `saturation_type(V)`, `Int8` over a `Real` and
`similar_type(V, Int8)` over a static array. Over a vector every law is
componentwise. The gate and the reference rule become broadcast `ifelse`s,
which select without short-circuiting, so the gate's `.!= 0` still works
per channel: a free channel at zero error never consults `sign` of a
zero-valued `Dual`. Every product with a parameter and every division by one
is dotted, since `SVector * SVector` is a shape error.

**Every parameter a `V`.** The components are `PID{V, Fixed}` and
`DiscretePID{V, Fixed}` over `AbstractPID{V, Fixed}`,
`V` first as in `LimitedIntegrator{V, L, R}`. Each parameter of the roster
`saturation`, `engaged`, `v`, `Kp`, `Ki`, `Kd`, `τd`, `Tt`, `u_min`, `u_max`, `b`,
`c` is a `V`, but for `saturation` and `engaged`, an `Int8` and a `Bool` of `V`'s
shape, and the stores start at `zero(V)`. The keywords given as values
broadcast to one shape by `GaussianWhiteNoise`'s idiom. The shape is the sum
of their `zero`s, each value is `Float64.(value .+ shape)`, and `V` is the
shape's type. `promote` cannot serve, since `promote(1.0, SVector(1.0,
2.0))` throws. A scalar pairs with a vector and integer keywords qualify, so
a vector PID with uniform gains spells at least one keyword as a vector,
`Kp = @SVector fill(2.0, 3)`, as the integrators take their shape from `s0`.

**A parameter becomes a port by `AsPort()`.** Any parameter of the roster may be an
input port instead of a field, spelled `Kp = AsPort()` with the marker type
`AsPort`. It takes no part in the shape, and when every value-carrying
keyword is scheduled `V` is `Float64`. The struct stores the fixed
parameters alone, and a law reads every parameter off one merge:

```julia
struct PID{V, Fixed} <: AbstractPID{V, Fixed}
    fixed::Fixed      # the parameters that are not ports, in roster order
end
p = merge(c.fixed, u)     # the first line of each stage
```

`merge` resolves at compile time. Port and parameter names never
collide, so merging the whole input bundle is safe. `u_types` declares one port per
parameter that is not in `fixed`, typed as the field would be. The ports that only
the integral term reads, `saturation`, `engaged`, `v`, `Ki` and `Tt`, are wrapped as
`NoFeedthrough`, so `y_feedthrough`'s bundle lacks them.

**Nothing dispatches on the scheduled set.** Each set is one `Fixed` type,
and a scheduled gain and a fixed gain enter the same expression, so all the
sets share every method. The reference rule asks one thing of the set, whether
`saturation` or `engaged` is a port. With neither, nothing tells the PID when to
follow `v`, so it follows it always.

**A scheduled port is an ordinary input.** `u` is a stage-2 output, so
every input its bundle carries is a feedthrough edge (section 3, [§5.3][s5-3]).
`Ki` and `Tt` enter only the integral term, as `v` does, so the PID marks
their ports `NoFeedthrough` with it ([D-500][d-500]). A schedule computed
memorylessly from the PID's own output closes an `AlgebraicCycle` through
any other parameter, which the direct law reads, on either tier
([§13.8][s13-8]). Through `Ki` or `Tt` it closes none. One read from a
state is fine. Under a `Dual` activation a
scheduled gain carries partials, so a linearization sees the coupling
through the schedule. A model that wants the gain frozen at its
nominal value routes the port through `Freeze` ([§13.7][s13-7]).

**The setpoint weights.** `b` weights the reference in the proportional term
and `c` in the derivative term, with defaults `1` and `0`, which leave the
law of sections 7 and 9 unchanged; section 4 gives the reason. `yf` keeps its name and sign
and filters the weighted measurement `w = y - c r`, so at `c = 0` every
number of section 7 holds. The integral's error stays `e = r - y`. Over a
vector each channel weights its own reference. Continuous:

```
w     = y - c r
u_raw = Kp (b r - y) + u_int - Kd (w - yf) / τd
u̇_int = gate(Ki e) + (ref - u_raw) / Tt
ẏf    = (w - yf) / τd
```

Discrete, with `Δt` the component's own period ([§6.3][s6-3]):

```
deriv  = (w - yf) / (τd + Δt)
u_raw  = Kp (b r - y) + u_int - Kd deriv
u_int⁺ = u_int + Δt gate(Ki e) + β (ref - u_raw),    β = 1 - exp(-Δt / Tt)
yf⁺    = yf + Δt deriv
```

On both tiers `u = clamp(u_raw, u_min, u_max)`.

## 11. Standby and the discrete saturation output

Added on 2026-10-14, when the LQR tracker joined the library
(`lqr_tracker.md`) and its cascade architecture was laid against the two
axes. Both additions apply to `PID` and `DiscretePID` as to the two trackers.
Standby arrived as a third axis ([D-383][d-383]), was folded into the hold the
same day ([D-385][d-385]), and is a parameter of its own since [D-554][d-554]. This section records
the gap, the mechanism and the fold.

**The gap the two axes left.** A cascade of the C172's shape has several
PIDs commanding an inner tracker, one of them in command at a time by the
mode, and the tracker reporting its saturation to all of them. Each PID
needs two things at once: to hold on the inner code while in command, and
to follow the selected command while not, so that the switchover is
bumpless. The hold's rule read `v` only while the code was nonzero, so a
PID not in command but unsaturated ignored `v` and its integrator ran free
on its error. The variant that follows `v` unconditionally is tracking
without a hold, which cannot hold on the inner code. Nothing told the PID
whether it was in command, so no combination of the two expressed it.
FlightPhysics solved it by resetting the incoming PID's integrator on
every mode change, by hand, inside the control law's sequencing.

**Standby.** The missing piece is the textbook's manual mode with tracking,
Åström and Hägglund's third ingredient beside the correction and the
tracking signal, and the reset was its one-shot approximation. The hold's
second input `engaged::Bool` carries it, section 4's last row: not engaged,
the error is gated to zero whatever the code, and the reference is `v`
where the PID tracks and the own `u` where it does not. With `v` the
integral term absorbs the proportional and derivative terms and `u_raw`
converges to `v` at rate `1/Tt`, so at engagement the output equals the
selected command and the transfer is bumpless. The error is gated off on
purpose: with it left in, `u_raw` settles at `v + Tt Ki e`, a bias the
switchover then pays. The probe in `lqr_tracker.md` section 7 measured
both, a bump of `1.92` with the error left in against a few thousandths with
it gated off and `Tt = 0.1`. A standby PID also chases a moving target with lag
`Tt`, since `v` and its own proportional term both move while another PID
flies the plant, so the standby `Tt` is short. On the discrete tier `Tt = 0`
follows one tick behind, which is the FlightPhysics reset applied every tick.
`Tt = Inf` follows nothing, which is why a `v` with a fixed
infinite `Tt` is refused at construction.

**Why the hold, and not a third axis.** [D-383][d-383] added standby as a third type
parameter that brought `engaged` and `v` together. That put a condition of
the loop beside a reference: the tables gained a row under which the two
reference columns coincided, two of the eight combinations were near
duplicates, and the freeze, not engaged without a reference, had no
spelling. [D-385][d-385] reads the space as two kinds of thing. The loop's
conditions, limited and not engaged, arrive from independent sources, the
actuator path and the mode logic, so the hold carries both inputs and the
PID owns the precedence between them. The reference is one port, since
tracking's `v` and standby's `v` are one mechanism under two conditions. A
single per-channel status port merging the code and the flag was weighed
and rejected: it would encode a directional value and a flag in one
enumeration and push the precedence into a junction in every mode-switched
model. The flag reads true in command, so a selector among parallel paths
publishes one-hot flags that every PID wires directly, and a PID nobody
has selected sits in standby. It is at the output's shape like the code,
one flag per channel, so a multi-output tracker can hand one channel to the
pilot while the law keeps the others; a model whose mode is one flag
broadcasts it.

The fold changes the law only through the gate and the reference, so
`engaged` is a parameter like `saturation`. Only the integral law reads either,
so as ports both are `NoFeedthrough` and make no feedthrough edge ([D-500][d-500]). A `Bool`
that a mode publishes flips on a boundary. The
C172's outer PIDs then give all three as ports, holding on the
inner code while engaged and following the selected command while not. The
trackers give `engaged` and `v` alone, since no path reports a code to them, and
`saturation` keeps its default. Simulink's PID block
serves both needs from one `TR` port and one switch, and Foundation Fieldbus
from its `MAN`, `AUTO` and `CAS` modes; this design keeps the hold's two
inputs apart from the reference because they come from different sources.

**The discrete saturation output.** `DiscretePID` publishes `saturated`,
the `Int8` code of its own clamp, from stage 2: `y_feedthrough` returns
`saturation_code` of the tick's `u_raw` against `u_min` and `u_max`, beside
`u` and `u_raw` ([D-515][d-515]). The name is
apart from the parameter `saturation` because a root's input and output
faces share one name space ([§8.6][s8-6], [D-210][d-210]), so one name on both would
refuse the PID alone as a root ([D-384][d-384]). Section 3's objection to a code
from a clamp is that it flips inside a step. On the discrete tier a stage-2
output flips only on a tick boundary, which the gate's doctrine asks for. An
outer PID's hold marks `saturation`, so the wire closes no cycle through its
`u` ([D-500][d-500]). Its update at a tick the two share reads the code of that
tick's command, so the hold gates the integral step that follows a limited
command. A memoryless consumer that feeds the inner reference closes a real
loop. The build refuses it, and a `UnitDelay` on the code breaks it at one
tick of delay. [D-383][d-383] first published the code from the store, one tick
stale, which was that delay built into the PID for every consumer. In a
cascade whose outer loop ticks slower it cost one outer period whenever the
outer loop's own step drove the inner command onto its limit. The PID never
reads its own code;
own windup stays the correction's. `PID` publishes none, since a continuous
code would need a mode and events for a consumer that does not exist;
`lqr_tracker.md` section 6 gives the reasoning and the industrial and
flight-stack precedents for a signed limit status reported up a cascade.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-210]: ../log.md#d-210--tighten-the-input-boundary-class-uniform-face-uniqueness-and-no-empty-routing
[d-231]: ../log.md#d-231--require-isbits-store-values-checked-at-build
[d-313]: ../log.md#d-313--admit-a-library-block-by-judgement-against-three-guidelines
[d-383]: ../log.md#d-383--admit-the-lqr-tracker-with-a-standby-axis-and-a-discrete-saturation-code-on-the-controller-blocks
[d-384]: ../log.md#d-384--publish-the-discrete-controllers-saturation-code-as-saturated
[d-385]: ../log.md#d-385--two-controller-axes-the-hold-with-two-inputs-and-the-tracking-reference
[d-500]: ../log.md#d-500--mark-an-input-that-no-output-stage-reads-with-nofeedthroughp
[d-515]: ../log.md#d-515--publish-the-discrete-controllers-saturation-code-from-stage-2-off-the-ticks-own-command
[d-554]: ../log.md#d-554--take-a-controllers-saturation-engaged-and-v-as-ordinary-parameters
[d-566]: ../log.md#d-566--declare-an-events-detection-policy-and-hold-its-guard-to-it
[d-601]: ../log.md#d-601--gate-a-pids-integrator-input-not-its-error-on-the-saturation-code
[s10-4]: ../design.md#104-localization-mechanics
[s13-7]: ../design.md#137-tooling-consequences-face-routes-and-the-component-library
[s13-8]: ../design.md#138-cycle-diagnosis
[s2-3]: ../design.md#23-events-two-detection-policies
[s5-3]: ../design.md#53-structural-feedthrough-stage-roles-execution-order-and-step-boundaries
[s5-4]: ../design.md#54-artificial-loops-and-the-escape-hatch
[s6-3]: ../design.md#63-rates-down-the-hierarchy
[s7-3]: ../design.md#73-discrete-state-modes-and-workspace
[s8-2]: ../design.md#82-the-declaration-inventory
[s8-6]: ../design.md#86-paths-wiring-and-faces
