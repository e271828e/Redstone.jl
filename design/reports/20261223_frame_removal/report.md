# Removing the frame, 2026-12-23

The frame dates from the time when the step was fixed and was the frame.
Today it stands beside the step bounds and the base tick, and it looks
redundant. This report asks what the frame still does, where each duty could
go, and what would be left without a home. It records a discussion of
2026-12-22 and 2026-12-23.

Nothing here is ruled, and nothing in `src/`, the spec or the log changes.
The report is open. Section 11 says where the discussion resumes.

The tree was read at `4d330e95`. At `f098380d` everything cited here stands
as it stood there, and `src/` and `test/` did not move, so the line numbers
hold. A ruling on the first step of an adaptive run came and went in
between. Section 7 says what it showed.

Each point carries one of five states.

| State | Meaning |
|---|---|
| agreed for now | the user took it as the working shape |
| standing proposal | the latest shape on the table, not yet taken |
| noted for later | liked, and set apart from this question |
| set aside | weighed and dropped, with the reason |
| open | not discussed, or discussed with no outcome |

## 1. Summary

- **The frame does four jobs.** It places and bounds steps. It is where the
  run meets the outside. It is the wall clock's quantum. It is the scale and
  the window of event localization.
- **The first job is redundant.** `h_max` caps a step and due instants end
  it.
- **The second and third can move to the step end.** Each move needs a
  ruling or a measurement, and most were not discussed yet (section 8).
- **The fourth has no home at a step end.** It was the hard part. The
  standing proposal reads the tolerance and the budget against one window,
  the step in which a crossing is first detected (section 5).
- **Nothing moves to the base tick** (section 3).
- **Two new pieces carry what the frame's lattice gave.** A `t_end` that cuts
  the step crossing it, and an optional keyword for mandatory instants
  (section 4).
- **`h_max` becomes the one required time quantity under a fixed-step
  method.** Under an adaptive method it is optional, subject to section 7.

## 2. What the frame does today

### Job 1. Placing and bounding steps

| Element | Where | Without the frame |
|---|---|---|
| Frame tops are mandatory instants | §2.1, `_frame_steps!` | Redundant. `h_max` caps a step and due instants end it. |
| The default fixed step, `min(h_max, Δt_frame)` | §9.2, `bind_schedule` | `h_max` becomes required under a fixed-step method. With nothing due, the steps are `t₀ + i·h_max` by index. |
| Exact instants fixed by the deployment in a continuous-only adaptive run | §2.1 | Section 4. |
| `Δt_unit = gcd(Δt_frame, Δt_base)`, `max_frame`, the last frame, the refusal of D-450 | §10.5, `_lattice`, `_last_frame` | Simpler under one lattice. Two remain where the keyword of section 4 is set. |
| The buildability trial at `Δt_frame = Δt_base = gcd(pool)` | D-465 | Simpler. |
| `t_end` at the first frame top at or after it | §12.4, D-133 | Section 4. |

### Job 2. Meeting the outside

| Element | Where | Without the frame |
|---|---|---|
| The drain, and root inputs that change only at frame tops | §2.2, §11.1, §11.4, D-022 | Step end. Open. |
| Coalescing, the newest write per face before a frame top | D-104 | Step end. |
| The trace's ordinal, `TraceBatch.frame`, `Trace.frames` | §11.5, D-101, D-260 | A step ordinal. |
| Input epochs and the θ = 0 validation | §10.4, D-182 | Step end. The code runs the probe at every trigger already. |
| Table freshness and the discontinuity notice | §10.3, D-447, D-452 | Step end. |
| Rest points: `checkpoint`, `restore!`, `overlay!`, `linearize`, `CheckpointMidFrame` | §12.6, §14, D-274 | Step end. Open. |
| `step!(sim; frames, t_plus)` | §12.6 | A count of steps. Open. |
| Replay's halts and the `StepError` pointer | §12.7, §13.4, D-128 | A step-entry index, which is finer. |
| The GUI's echo at the end of the frame whose drain took the edit | §11.7 | The next step end. |

### Job 3. The wall clock

| Element | Where | Without the frame |
|---|---|---|
| The control read of pause, stop and pace | §12.1 | Step end, with shorter latency. |
| The interrupt mask and the hosted `try` per frame | §12.4, §13.4, D-059 | Step end. To be measured. |
| A yield at every frame with devices | §12.2, D-027 | A wall-clock interval, as the path without devices has. |
| Pacer deadlines, the budget `Δt_frame/p`, forgiveness at `5·Δt_frame/p`, overruns | §10.7, D-021 | No home at a step end. Open. |
| The diagnostic fold, a ring of 16 per frame | §11.8 | Each drain, or the pacer's period. |

### Job 4. Events

| Element | Where | Without the frame |
|---|---|---|
| The tolerance `localization_tol·Δt_frame` | §10.4, D-446, `src/frame.jl:273` | Section 5. |
| `localization_budget` per frame | §10.4, D-446 | Section 5. |
| One `ChatteringBudget` per event per frame | `src/frame.jl:180` | Section 5. |
| One `StepFloor` per frame | `src/model.jl`, D-460 | Section 6. |

### Names and counters

`Δt_frame` is a keyword of `Deployment`, `Model` and `Simulation`. It enters
deployment equality, the trace header and the descriptor's `dt_frame`. The
model's side has `frame!`, `FrameHooks`, `frame_top!`, `settled!` and
`NoHooks`. The counters are `run.frame`, `Snapshot.frame`, `LogStamp.frame`
and `Checkpoint.frame`. `show(::Deployment)` states the steps per frame and
draws its chart against the frame tops.

## 3. Why the base tick takes nothing

A due instant already ends a step, so "at a due instant" is a case of "at a
step end". The base tick proper is a poor home for three reasons.

- A model with no discrete component has none (§9.2).
- Under anchors it is derived as `gcd(pool)`, bookkeeping no period depends on
  (D-484). An anchor edit would move whatever hung from it.
- A base tick at which nothing is due is no boundary (D-445).

## 4. Instants: the end time and the mandatory keyword

### What the frame's lattice gave

Three uses were listed for exact instants in a continuous-only adaptive run.
Two fell away.

- A source that switches at a typed time needs none. `Step` is localized by
  default (`src/library/sources.jl:121`).
- Regular output is a convenience.
- A common instant between two runs is a real need. The convergence test
  reads the state at exactly `t = 2.0` (`test/test_adaptive.jl:144`), and
  the tutorial compares an adaptive run against a reference. Two adaptive
  runs at different tolerances share no instant after `t₀` unless something
  fixes one. In practice that instant is the end time.

### The rule on what shaping may see (agreed for now)

An instant may shape the steps before it only if the deployment fixes it. An
instant a call sets may cut one step, and only if the run ends there. A call
the run continues after may stop only at a step end.

| Instant | Set by | Steps before it | After it |
|---|---|---|---|
| A due instant, or one from the keyword below | The deployment | Shaped toward it | The run continues |
| `t_end` | The advance | Untouched. The crossing step is cut. | Nothing. The stop is terminal. |
| `t_plus`, `to_time`, a count of steps | The advance | Untouched | The run continues, so it stops at a step end |

D-449 and D-460 stand. D-255 stands in substance, since a run to 10 is still
the prefix of a run to 20. `t_plus` is exact wherever the deployment has an
instant. `to_time` keeps its rounding to the step end at or before.

The third row cannot cut. A cut step and its remainder give another state
than the whole step, so `step!` then `run!` would differ from one `run!`.

### The mandatory-instants keyword (agreed for now)

An optional deployment keyword names instants at which a step must end. It
has that one duty. An instant it names is an ordinary step end whose time is
known in advance. The event window is not hung on it.

Open on the keyword:

- **Its form.** A period from `t₀` reuses today's lattice arithmetic whole. A
  list of instants needs new exact comparisons. The period was preferred.
- **The fixed step.** With the keyword set and no `h_max`, a span is one
  period and one step, which is today's spelling with `Δt_frame` alone. The
  alternative is that a fixed-step method always requires `h_max`.
- **Its name.** It should say its duty, and avoid "frame" and "sample".

### Open on the cut at `t_end`

- **A cut end is off the step sequence.** `checkpoint`, `overlay!` and
  `linearize` are legal in `stopped`. Refusing them there would block "run to
  T, then linearize at T", so the rest should be legal. A fixed-step
  continuation then takes a remainder to the next scheduled step end, the
  mechanism that follows a `t*` (`src/frame.jl:249`). An adaptive one needs
  nothing. D-274 deferred the same for a rest at a `t*`.
- **Replay needs the end.** A trace's length is a count, and the last step is
  shorter than its ordinal says. The trace would record its end as a time.
- **Coincidence.** A `t_end` equal to a step end's clock cuts nothing, and
  the boundary there runs as scheduled. A slack like `_frame_slack`
  (`src/model.jl:542`) would snap a `t_end` an ulp off.

## 5. Events: the standing proposal

The user's, of 2026-12-23. It is the simpler of two shapes, and the second
can follow it with no further change to its keywords.

- **The detection interval is the integration step.** Guards are read at
  step ends, as today. No interpolation is added and the trigger keeps its
  shape. A fixed-step method bounds the interval in advance. Under an
  adaptive method it grows with the step, and an optional `h_max` bounds it.
- **Both event quantities read one window.** The window is the step in which
  a crossing is first detected, as defined below. It takes the frame's place
  in D-446.
- **The tolerance is a fraction of the window's length.** The default stays
  `1e-6`.
- **The budget is a total count per window.** `localization_budget` keeps
  its name, its default of 8 and its meaning, with "frame" read as "window".
  Past it a crossing fires at its step's end, as today.

### The window

A count per step as taken is empty under a proposing method. A `t*` ends its
step there (D-460), so a step holds one localization at most, and the count
resets as often as the thing it counts. A chattering model then localizes
without bound. Under a fixed-step method the step survives the `t*`. Its
remainder runs to the scheduled end and is checked again, so the count means
something there.

The window is therefore the step as integrated, before a `t*` cut it. In
`_localized_step!` the model integrates and accepts a whole step from
`t_seg`, of length `h′`. It reads the guards at the arrival. Only then does
it find the `t*` inside. The window is that interval, and it outlives the
`t*`.

```
t_seg            t*                 t_seg + h′
  |--------------•···················|      the window, the step as integrated
                 |------------->            adaptive: a new step from t*, of any length
                 |-------------------|      fixed-step: the remainder to the same end
```

Each `t*` before the window's end is counted into it and located to a
fraction of its length, whichever step it falls in. The counter exists
today. Its reset moves from the frame's start to this test, and the
tolerance reads the window where it read the frame (`src/frame.jl:273`):

```julia
# at a trigger in a step from t_seg, accepted at length h′
if t_seg ≥ window_end                    # no window is open
    window_end = t_seg + h′; window_length = h′; localizations = 0
    fill!(events.loc_warned, false)
end
localizations ≥ localization_budget && return degrade()
tol = localization_tol * window_length / h_bracket    # was Δt_frame
```

### What it gives

- It is D-446 with one word changed. That entry holds that the tolerance and
  the budget "stay frame quantities". Both become window quantities, and the
  budget is amended and not replaced.
- It keeps the virtue D-446 names, that "a crossing is located to the same
  resolution in every step of the frame". It holds for every step of the
  window.
- The two methods behave alike. A fixed-step remainder is scaled and counted
  by the step it completes. An adaptive step taken after a `t*` is scaled
  and counted by the window it falls in.
- Chattering stays cheap. Under it an adaptive method shrinks its steps, and
  a step shorter than the tolerance's width pays no trial. The DP5 notes
  kept the frame partly for that.
- It keeps the burst. Three wheels that touch down within a microsecond are
  all localized. So is a healthy second crossing 30 s into a 600 s step.
- A deployment whose step is its frame keeps its counter's resets, and its
  tolerance given the second definition below.
- `h_max` and `h_min` carry no event duty. A fixed-step method never needs
  `h_min`.
- Localization still multiplies a run's cost by a constant.
- The state is a clock, a length and a count. A fixed-step checkpoint needs
  none of them, since a rest there falls on a scheduled step end, where a
  new window opens.

### The behaviour to accept

A crossing can be located more coarsely than its own step allows. Take a
600 s step that opens a window, then a `t*`, then steps of 1 s. A crossing in
one of those is located to 0.6 ms, where its own step would give 1 µs. It is
the virtue of one resolution per window, seen from the other side.

### What it leaves as today

A chattering event starves the others. The count is a total, so one event
that chatters without pause exhausts every window, and a healthy event
elsewhere then fires at its step's end. Today's budget behaves the same.

### Definitions to pin down

- **One window for both.** The tolerance and the count read the open window.
  A window is always open when a crossing is localized, since the first
  trigger opens it. A split was weighed, with the tolerance on the step in
  hand, and set aside. It saved no state, since the window is kept for the
  count, and it made chattering pay its trials on every short step.
- **The window's length.** The accepted step that opened it, after any
  rejection shortened it. A remainder or a later step inside the window
  never changes it.
- **Exact where known.** A fixed-step method knows the step as `l / N`. The
  float distance between two clocks differs from it by ulps, which can move
  where the root-finding stops.
- **Which step opens a window.** The step of the first trigger while no
  window is open. It opens before the root-finding, so that the scale is
  known. A trigger that proves epoch-caused or degenerate leaves it open
  with a count of zero. That is harmless, since no `t*` cut the step, and
  the next trigger past its end opens a new one.
- **A crossing past the window's end.** Under an adaptive method a step can
  start inside the window and reach beyond it. The test above decides by the
  step's start, so such a crossing is counted and scaled by the old window.
  Deciding by the crossing's time is fairer. It costs one trial at the
  window's end, and a crossing past it opens a window on the step in hand.
- **What counts.** Each settled `t*` boundary, as today. A crossing that
  degenerates to its step's end counts nothing, and neither does an
  epoch-caused edge.
- **The report limit.** It resets with the window, as it resets with the
  frame today. Under chattering at the floor that is one report per event
  per short window, which the ring absorbs. The limit could instead follow
  the condition, as section 6 has it for `StepFloor`.
- **The checkpoint.** Under an adaptive method a rest can fall inside a
  window, so it carries the window's end, its length and the count. Under a
  fixed-step method it carries none of them while a `t*` stays refused as a
  rest.

### Left for later: a count per event

A counter per event cures the starvation. It has four drawbacks.

- **The work bound stops being a constant.** A localization costs about
  twenty trial sweeps of the whole model, a full boundary and a remainder
  step. A total allows 8 an interval. A count per event allows 8 times the
  number of localized events, so the worst case grows with the model twice.
  This matters most to a paced run.
- **A shared `t*` needs an owner.** The code takes the earliest crossing
  among the triggered events (`src/frame.jl:222`), and others can fire at
  that boundary. The rule must say whose counters move.
- **The trigger set becomes mixed.** Today exhaustion is all or nothing
  (`src/frame.jl:178`). Per event, an exhausted event leaves the
  root-finding set and a healthy one is localized alone. The exhausted event
  may have crossed first, and it then fires late.
- **The default and the keyword change meaning.** §10.4 justifies 8 as a
  total, and per event that figure is generous.

The state is no drawback, since the events hold a vector per quantity
already. The diagnostic improves, since its count then belongs to the event
it names. The change can follow on its own.

### Left for later: a sampling interval

A keyword in seconds would have the guards sampled inside a step through
dense output, in equal pieces of the step. The detection interval then
shrinks from the step to a piece. The window becomes the piece in which a
crossing is first detected, and both quantities follow with no change. It
answers a smooth model with rare, thin events, such as a ground-station pass
on a quiet orbit. Its costs were listed and not measured: one interior sweep
a sample, the derivative at the arrival at every sampled step, and a trigger
that compares consecutive samples. Non-localized events gain nothing from
it.

### The unit of each event quantity

A quantity that states a fact about the model is absolute and has no
default. A quantity that tunes or guards the numerics is relative and has
one. The sampling interval is of the first kind. The tolerance is of the
second, a fraction of the window, and the budget is a count against the
same window. In seconds the tolerance has no default that
suits both a converter and an orbit, and `Step` would put a required keyword
on most deployments.

## 6. The `StepFloor` limit (noted for later)

The limit can follow the condition. One report when a run reaches the floor,
and the next only after a step is accepted above it. `floor_reported` then
resets on that acceptance and never at a frame top.

It stands apart from this question and works with the frame in place. The
bullet "Diagnostic records allocate" of `pending.md` names a run held at the
floor as one that allocates a record a frame, and this removes that half of
its cost. Nothing was written to `pending.md`.

## 7. `h_max` and `h_min` after the proposal

| Method | `h_max` | `h_min` |
|---|---|---|
| Fixed-step | Required | Unused |
| Adaptive | Optional, with the caveat below | Required, as today |

Under an adaptive method the guide advises an `h_max` for a model with
events of either policy. Detection is at step ends, and a thin event can
fall whole inside a long step.

**The caveat.** An optional `h_max` under an adaptive method depends on the
floor start, the first bullet of `pending.md`. Today the first attempt after
`init!` takes all that `h_max` and the span allow (`src/deployment.jl:321`),
and a frame top always ends that span. Under the floor start a run begins at
`h_min` and grows, and "the first attempt then needs no `h_max`".

**An estimated first step would need a limit.** On 2026-12-23 another
session ruled that the first step be estimated from two evaluations, at
`67464f3a`, and withdrew the ruling at `f098380d`, ahead of this change. Its
estimate read a limit, the lesser of `h_max` and the distance to the next
mandatory instant, and a model at rest took that limit whole. Without the
frame, an adaptive deployment with no `h_max`, nothing due and no instant
from the keyword has no finite limit. If the estimate returns, it must find
one. The distance to `t_end` would let a policy move the first step, against
the rule of section 4.

## 8. Open points not yet discussed

These come from the second table of the discussion. None was taken up.

- **The drain at every step end.** D-445 rejected it, since "input timing
  would follow the schedule's arithmetic rather than the frame". Exact replay
  survives by induction. Under an adaptive method a what-if replay shifts
  later batches, since an edited input moves later step ends. Under a
  fixed-step method the scheduled step ends do not depend on the state.
- **The drain at a `t*`.** Under a proposing method a `t*` ends its step
  (D-460), and D-081 forbids a drain at a `t*`. One rule gives, or the drain
  skips that step end.
- **The pacer's period.** Pacing each step spins a core where the step is
  below the margin. Pacing is outside the semantics (D-021), so the period
  can sit on the simulation beside `pace`. It is the last duty of the first
  table with no answer.
- **`step!`'s count.** A count of steps has no fixed duration under an
  adaptive method.
- **Rest points inside a span.** The fixed-step clock comes from an index.
  A checkpoint inside a span carries the span's start and the step count, or
  finds them again from the clock by one exact comparison.
- **The loop's overhead per step.** The yield with devices costs about 12 µs,
  three times a small model's frame, so it moves to a wall-clock interval.
  The hosted `try` and the interrupt mask run per step, to be measured
  against D-059.

## 9. Set aside

| Alternative | Why |
|---|---|
| A sampler component for exact instants | It changes the model and its fingerprint, and its tick raises the discontinuity notice. The user rejected it for the keyword. |
| `h_max` as a lattice under an adaptive method | It is the frame renamed. In a model with ticks it either changes meaning or ends D-449's equal division. |
| `t_end` as a mandatory instant under shaping | In a continuous-only model the last span is the whole run, so a policy shapes every step. Chunking and replay follow. |
| Giving up the shaping rule everywhere | It removes the coupling with `t_end`. It also puts a short step before every due instant, and D-460, D-450 and D-463 lean on the rule. |
| The event window tiled on `h_max` | Workable, and it keeps today's numbers where the step is the frame. It makes `h_max` required with localized events and loads it with three duties. |
| A budget per step as taken | Empty under a proposing method, where a `t*` ends its step (D-460). The window of section 5 repairs it. |
| A spacing per event, a fraction of the detection interval | The standing proposal for a while. It isolates a chattering event and needs no count. It allows no burst. At a 600 s step and an eighth, a healthy second crossing 30 s after the first fires up to 600 s late. It needs a clock per event, and `localization_budget` retires. |
| Spacing against `h_min` | A fixed-step method has no `h_min`. |
| A token bucket | It keeps the burst and the budget keyword, and needs a ring of clocks. |
| The tolerance in seconds | No default suits every model, and a wrong one drops localization with no warning. |
| The tolerance relative to `h_max` | Preferred for a while. The standing proposal takes the step, which frees `h_max`. |
| `h_max` required under an adaptive method with events | The user's argument holds, since the method's steps know nothing of the guards. It becomes advice once events read the step. |

## 10. What a ruling would touch

- **The log.** D-443 and D-445 on the frame's place and the drain. D-446,
  whose two frame quantities become window quantities. Of its rejections,
  the tolerance that follows the controller is accepted, and the one that
  vanishes on a short remainder still holds. The budget's count and keyword
  stand.
  D-133 on the whole final frame. D-274 and D-128 on rests and pointers.
- **The DP5 notes.** R8 and R9 of
  `design/increments/20261222_dp5/notes_dp5.md` rest on the frame as the
  period of supervision.
- **The spec.** The frame appears on about a thousand of its lines.
- **The package.** Every test and tutorial that builds a `Simulation` spells
  `Δt_frame`. The exported names of section 2 change.
- **The inspector.** The descriptor's change is a major bump, which obliges a
  pin bump there.
- **Existing runs.** A deployment that sets only `Δt_frame`, with every due
  instant on a frame top, keeps its steps, its tolerance and its budget. One
  whose due instants split frames, or that sets `h_max` below the frame,
  moves.

## 11. Where to resume

1. Rule on section 5, starting with its definitions.
2. Settle the first step of an adaptive run without the frame, by the floor
   start or by an estimate with a limit of its own (section 7).
3. Take the points of section 8 in order. The drain comes first, since the
   trace, replay and the rests follow from it.
4. Settle the keyword's form, name and fixed-step spelling (section 4).
5. Decide whether the `StepFloor` limit lands ahead of the rest (section 6).
