# A 50 Hz limit cycle and a cycle's verdict through `Select`, 2026-12-01

The tutorial's increment 4 met two findings it could not explain while it
built chapter 9's model, K10 of
`../../increments/20261201_tutorial_tracker/notes_tutorial_tracker.md`. The
user asked for an investigation of both, and a top-tier agent ran it for the
coordinating session. This is its report, as it handed it back, with the
paths turned to this folder. The coordinator verified none of its figures.

The two findings share no cause. Finding 1 is a property of the control loop, and the framework runs it as the spec prescribes. Finding 2 is a hole in the cycle classifier's design, in the spec and the code alike, and it only affects the text and the payload of a build refusal.

Everything below was run in a scratch worktree at `9b33047a` plus the increment's model patch. The scripts, their outputs, the patches and the agent's notes are in `probes/` beside this file. The gate logs the report cites, `g02_red_*.log` and `g05_green_*.log`, were not kept.

---

## Finding 1: the 50 Hz tracker limit-cycles

### Verdict

It is a modeling trap on top of a thin design margin, not a framework fault: the loop is stable in the small but falls into a rate-limit limit cycle once about 5 to 7 ms of delay is added, and a `RateLimiter` ticking at the tracker's own rate hides that delay.

### Mechanism

Three facts combine.

1. **The loop is stable in the small at every rate.** With the limiter transparent, the elevator loop has a gain crossover at 18.95 rad/s, 46° of phase margin and 42 ms of delay margin. A 50 Hz hold costs 10 ms. With the limiter removed, the loop settles at 200, 50, 25 and 10 Hz.

2. **The loop has a second regime when the limiter slews all the time.** A 50 m step asks 1.15 rad of elevator in one tick, against a 1 rad/s actuator. A limiter that slews without rest turns the command into a triangle wave. Its describing function is `N = (4R/πωa) exp(-i acos κ)` with `κ = πR/2ωa`, which is a gain that falls with amplitude and a lag of up to 90°. Harmonic balance `1 + N L = 0` then reads `Re L(jω) = -π²/8 = -1.234`. The tracker's loop reaches `Re L = -1.01` near 10 rad/s. So with no extra delay the cycle cannot sustain itself. A few milliseconds of delay rotate the Nyquist curve onto the line. This is the rate-limit oscillation known from pilot-induced oscillation, category II. The pitch loop's gain is high: the design's fastest pole is at -23.5 rad/s, and the design model has no actuator.

3. **The discrete `RateLimiter` grants a whole tick of slew at the tick.** `y = s + clamp(u - s, ±rate Δt)` jumps by `rate Δt` at the tick and then holds. While slewing, its staircase leads a continuous rate limit by half its period. The tracker's hold lags by half its own period. When both tick together, the two cancel, and the pair behaves like the delay-free continuous loop. A 50 Hz tracker behind a 200 Hz limiter keeps 10 - 2.5 = 7.5 ms of net delay, which is past the margin.

The coordinator had objected that a limiter ticking faster than its command should follow it more closely and not destabilize the loop. That objection holds in one sense and fails in another. A limiter that ticks faster does follow a real actuator more closely. But the limiter at the tracker's rate was the optimistic one. It gave the tracker 20 ms of elevator travel at the instant of each command. The old `closed_loop` flew cleanly at 50 Hz because of that artifact. The new model's 200 Hz limiter is closer to a real 1 rad/s actuator, and the cycle it shows is closer to what that loop would do.

The prototyper's attribution names the right dependence. Its implied reading, that the base-tick limiter breaks a sound loop, is backwards.

### Evidence

**What oscillates** (`f01_reproduce.jl`, `.out`, trace in `f01_cycle_trace.csv`). True state, noise off, tracker at 50 Hz, limiters at 200 Hz, 50 m step:

- Every signal of the pitch loop cycles at 0.760 s, 1.32 Hz.
- The elevator limiter's output is a triangle of ±0.190 rad about 0.023 rad. It slews at 1 rad/s in every frame where it moves.
- The tracker's raw elevator command swings ±0.483 rad about 0.031 rad. It meets the ±0.5 clamp in 5.2 % of samples.
- `q` swings ±0.45 rad/s, `θ` ±0.055 rad, `h` ±0.11 m about 1060.4 m. Peak 1068.016 m.
- The throttle swings ±0.0015 and saturates nowhere.
- Steps of 0, 0.1, 1, 2 and 5 m settle under either limiter rate. Steps of 10, 20 and 50 m cycle with the 200 Hz limiter and settle with the 50 Hz one.

The prototyper's figures hold. I re-ran its `p03` as `f08_old_loop.jl`: old `closed_loop` 1052.311 to 1052.313 m under three deployments, new model at 50 Hz with δe deviation 0.347 to 0.351, limiters at 50 Hz 1052.313 m.

**The decisive test** (`plain_loop.jl`, `f02_plain.jl`, `.out`). The plain loop takes the plant's physics, the trim and the gains from the package, and nothing of the scheduler. It is RK4 at 1/400 s. At each step end the tracker's output stage runs if due, then its update, then the limiter if due, reading the tracker's output of that same instant. All discrete outputs hold across the step. That is the order of §5.3 and §3.2.

- Against the framework frame by frame, tracker 50 Hz and limiter 200 Hz: the altitude gap is 2.3e-11 m to 5 s and 3.2e-11 m to 10 s, well into the cycle. The limiter's gap is 8e-13 rad. To 120 s the gap grows to 1.3e-4 m.
- The plain loop gives the framework's figures: 1068.016 m, swing 0.190 rad, period 0.760 s at 50/200. 1052.313 m at 50/50. 1052.327 m at 200/200.

So the plain loop cycles too, and the framework's run departs from the spec nowhere I could find.

**The rate grid in the plain loop** (`f02_plain.jl`). Trackers at 400, 200 and 100 Hz settle behind every limiter from 400 to 25 Hz. A 50 Hz tracker cycles behind limiters at 400, 200 and 100 Hz, and settles behind 50 and 25 Hz. A 25 Hz tracker cycles behind 400, 200, 100 and 50 Hz, and settles behind 25 Hz.

**Delay is the cause** (`f03_plain_experiments.jl`, `.out`; `f05_margins.jl`, `.out`).

- Tracker and limiter both at 3200 Hz, the command delayed on its way to the limiter: settles up to 6.25 ms, cycles from 7.5 ms.
- Both at 50 Hz, the limiter's ticks offset from the tracker's: 0 and 2.5 ms settle. 5, 7.5, 10 and 15 ms cycle.
- The same in the framework, limiters at `Relative(4, Φ)`: Φ = 0 settles at 1052.313 m. Φ = 1 and Φ = 2 cycle. Φ = 2 gives 1070.394 m in both the framework and the plain loop. So a 50 Hz limiter is no cure once its tick is 5 ms late.
- A 50 Hz tracker behind a 3200 Hz limiter, which is near a continuous rate limit, cycles at 0.76 s with swing 0.19.
- The cycle is no attractor of the loops that settle. Handed at 60 s from 50/200 to 200/200, 50/50, 400/400 or 100/200, it dies in each.
- With no limiter the 50 Hz tracker settles. An elevator rate of 3 rad/s settles at 50/200, and 2 rad/s still cycles.

**The describing function** (`f04_describing.jl`, `.out`). Closed-loop poles with the lag: -9.48 ± 20.26i and slower. `Re L` bottoms at -1.01 near 10 rad/s. Harmonic balance has no solution up to 7.5 ms of delay. At 10 ms it predicts 0.67 s and a triangle of 0.167 rad. At 15 ms it predicts 0.78 s and 0.195 rad. Measured: 0.76 s and 0.190 rad. The method is approximate, and it puts the threshold at 8 to 9 ms where the simulation puts it at 6.25 to 7.5 ms.

**The smallest model that still shows it** (`f07_smallest.jl`, `.out`). The plant's linearization, the elevator row of `K_fbk` sampled at 50 Hz, the ±0.5 clamp, one 200 Hz limiter at 1 rad/s and the 50 ms lag. No throttle loop, no integral term, no sensors, no noise. It cycles at 0.760 s with swing 0.190 rad.

**One disagreement, explained** (`f06_phase_gap.jl`, `.out`). At Φ = 1 the framework peaks at 1052.440 m and the plain loop at 1052.722 m. Both cycle. The two runs agree to 3e-11 m up to 10 s. The gap then grows to 2e-5 m at 15 s and 0.45 m at 20 s. That is roundoff amplified near the threshold. A scheduling fault would show as a jump at a tick right after the step, and none exists.

### Severity

For the framework: none.

For the chapter: the model as built is safe but close to the edge.

- The chapter's rates, 200 Hz tracker and 200 Hz limiter, settle with 5 ms of added command delay and cycle with 7.5 ms (`f05`, plain loop, true state).
- A 200 Hz tracker behind a near-continuous limiter settles with 2.5 ms added and cycles with 5 ms.
- Chapter 9's model as built, measured state and noise on, settles on 50, 100 and 200 m steps in the framework (`f05`, part I).

A reader who slows the tracker, offsets a rate or adds a transport delay meets the cycle. It would look like a framework bug to them, as it did here.

### Options and recommendation

1. **Change nothing in `src/`.** Recommended. The run is correct.
2. **Keep the tracker at the IMU's rate and say why in the chapter or its companion.** Recommended. The text can state the margin: the gains leave 5 to 7 ms of delay against the actuator's rate limit, and a limiter at the controller's own rate hides that. The 50 Hz case would make a good teaching aside.
3. **Add one sentence to `RateLimiter`'s docstring.** Worth considering. It would say that the output takes a whole tick of slew at the tick, so behind a slower command it leads a continuous limiter by half its period. Cost: one docstring edit.
4. **Soften the design.** Only if a 50 Hz tracker must work. Gains from `r` at δe = 0.1 rad put the fastest pole at -9.1 rad/s, and the 50 Hz tracker then settles behind the 200 Hz limiter, with a peak of 1057.9 m (`f07`, part K). This moves every pinned figure of chapter 9.

### Not verified

- The 5 to 7 ms margin is measured on the true state with noise off. With the sensors in the loop I only checked that the built model settles on three step sizes.
- The plain loop starts engaged at trim. The framework spends its first 0.1 s in `MANUAL`. The 2e-11 m agreement shows this does not matter here.
- At the chapter's rates a 400 m step does not settle in the plain loop (`f03`, part D). I did not look into it. It is likely the plant's own limits.
- The 10 Hz case: 10/10 settles on a 1 m step and cycles on a 50 m step in the plain loop. I did not analyze it further.

---

## Finding 2: a cycle through `Select` is classed `:artificial`

### Verdict

The label is wrong, the build is safe: the classifier traces each member once, at the probe point, so any stage that picks an input by a value no tracer tag can ride reports only the arm taken there, and the spec both allows this and contradicts it.

### Mechanism

`_classify` in `src/tracer.jl` evaluates each continuous member's `y_direct` once. It tags the in-cycle faces that have a walking leaf. Everything else enters untagged at its probe value.

- `Switch` is `ifelse(u.select, u.in1, u.in2)`. `tracer.jl:67` overloads `ifelse(::Bool, ::Tracer, ::Tracer)` to unite both arms' sets. So both inputs reach `y`.
- `Select` is a generated chain `select === K1 ? u[1] : …` on an enum. That is a real branch, and no tracer value takes part in the test. Only the arm of the probe point's `select` reaches `y`. In chapter 9 the latch's stage-1 value is `MANUAL`, so `CASCADE → y` and `TRACKER → y` come out dead. The member is still recorded as traced `:global`, which the message words as "checked exactly".

That is why the two differ. The prototyper's reading is right.

### Does it break the spec?

Both answers are partly true.

- **The spec allows it.** §13.8's caveats say the trace speaks for the branches its evaluations took. D-343 says the same. `test/test_build.jl:307` pins a branch decided on an untagged value from outside the cluster as traced `:global`, on purpose.
- **The spec also contradicts it.** D-349 and §13.8 call the global tracer's answer a sound over-approximation, exact in one evaluation. §5.4 says a hop holds iff the member's stage-2 function routes the face to the port. `Select` does route `CASCADE` to `y`. §13.8 also says the diagnostic carries the tracer's caveats. The message qualifies sampled hops only, and for a `:real` loop it says "checked exactly from their code".
- **The rule in `code_rules.md` overstates.** It holds for a cluster of discrete members, which is what its test covers (`test_build.jl:260`). Chapter 9's cluster has three continuous members, and all four dead hops are `Select`'s. The discrete members contribute none.
- **Two library docstrings are false in this case.** `DiscretePID` (`src/library.jl:2656`) and `DiscreteLQRTracker` (`src/library.jl:3007`) promise a cycle classified real for a tracking input computed memorylessly from the component's own `u`. Through a `Select` it comes out artificial.

### How far it reaches

`g01_reach.jl`, `.out`. Each row is a loop of two members: a picker, and a gain feeding one of its arms. With the selector at the other arm the verdict is `:artificial`, traced `:global`, for:

- `Select{Float64, K}`, behind a `Constant` or behind a latch;
- `Switch{SVector{2, Float64}}`, since the `ifelse` overload covers scalars only;
- a user component that branches on a `Bool` input;
- a user component that branches on its own `Bool` mode;
- a user component that branches on the sign of a `Float64` fed from outside the loop.

The verdict is `:real` at either arm for `Switch{Float64}` and for a user component written with `ifelse`.

So it is not `Select` alone. It is any stage 2 that routes by a `Bool`, an enum, an `Int`, a mode, the state, the time or an input from outside the cluster. §3.1 names a branch on another component's mode-derived output as the declared way to switch. So the tracer mislabels the idiom the spec recommends.

### Severity

**No model with the loop closed can be built.** The coordinator's premise, that the verdict lets the cycle be waved through, does not hold. Kahn's stall throws in `_outputs` (`src/build.jl:234`) before the label is read. `classification` has two readers: `message` (`src/diagnostics.jl:1049`) and the descriptor (`src/descriptor.jl:143`). The edges come from structure alone, and no declaration removes one. The run never meets the loop.

The harm is in the remedy. `g03_severity.jl`, `.out`, on a selector between a pilot's value and half its own output, where the loop under `AUTO` reads `y = 0.5 y`:

- Latch starting at `PILOT`: "artificial at port level: `s`'s `y` does not route `AUTO`; split `s`, or narrow the neighbor's contract if `AUTO` is consumed only in a fallback branch (§5.4)".
- The same wiring, latch starting at `AUTO`: "real … break it with a state, a `y_state` port, or a `UnitDelay`".
- The hint's `narrow` read literally, the wire into `AUTO` dropped: refused as `UnconnectedInput`.
- A `UnitDelay` in the loop: builds. After the mode flips, `y` runs 8, 4, 2, 1, 0.5, halving each tick.

So the artificial verdict names two exits that cannot work on a selector and withholds the one that does. It flips with an initial value that has nothing to do with the wiring. The descriptor exports `artificial` and `global` to any tool as fact. And in the tutorial's own chapter 9, bypassing the delays gives a message that contradicts chapter 6's lesson. This is a credibility problem for the diagnostic. It is not a correctness problem for runs.

### Options

**A. The classifier evaluates under every selector value.** A selector is a `Bool` or an enum leaf among the member's inputs or in its mode store. The member is traced once per combination, and the maps are united. Past 64 combinations the member traces structurally.

- Cost: 89 changed lines in `src/tracer.jl`, no library change. The spec's §13.8 classification paragraph and D-349's "exact in one evaluation" need new wording and a log entry, since alternatives are rejected. The `code_rules.md` sentence and the `code_map.md` entry need a touch.
- Models that build today: no effect. The classifier runs only on a refused build.
- Refused builds: a cluster that was artificial only by a selector's probe value becomes real and gets the `UnitDelay` hint. A hop no value routes stays dead. The pinned artificial verdict of `PID(hold = true, tracking = true)` stands, and the routed run confirms it.
- Not covered: a branch on an `Int`, on the state, on the time, or on a `Float64` from outside the cluster. The last one stays as `test_build.jl:307` pins it.
- One new risk: a member whose `y_direct` throws under a selector value the model never produces now ships the cluster unclassified.

**B. Fix the library only.** Write `Select` as an `ifelse` chain and `Switch` with a broadcast `ifelse`.

- Cost: about six lines on the hot path, with allocation and `Dual` checks to redo.
- It cannot cover a struct-valued `V`, which `Select` admits. It leaves every user selector mislabelled.

**C. A member with any `Bool` or enum input traces structurally.**

- Cost: about five lines. It is sound.
- It turns the documented artificial verdict of the continuous `PID` with hold and tracking into real. That breaks `test_library.jl`'s standby testset and the docstrings at `src/library.jl:2519` and `2871`. I read this from the code and did not run it.

**D. Wording only.** The message and the spec say that a hop found dead at the probe point may be routed under another value.

- Cost: a few lines of text and the rendering test.
- Chapter 9's cycle stays artificial, and the hint stays wrong.

### Recommendation

Option A. It fixes the cause in one place, in the mechanism that owns the verdict. It keeps the library plain code. It makes the two docstrings true again and covers users' selectors.

Two things in A need a ruling:

- **Modes.** I included `Bool` and enum modes because a branch on a mode is the same idiom. The input half alone is enough for `Select`, `Switch` and chapter 9. Dropping the mode half removes the `m` handling from the patch.
- **The residue.** A's uncovered cases still read "checked exactly". Option D's wording for them could ride along or wait.

Whatever the option, the `code_rules.md` sentence should say "a cluster of discrete members".

### The red test and the hunk

- Hunk: `g04_cure_tracer.patch`, a `git diff` of `src/tracer.jl`. `apply_cure.py` is how I made it.
- Tests: `g04_red_tests.patch`. It adds the fixtures `FlagPick` and `ModePick` to `test/fixtures.jl`, one testset to `test/test_build.jl` and two to `test/test_library.jl`, covering `Switch` over a scalar and a vector and `Select` at each start of its latch.
- Chapter 9's pin: `g04_red_test_examples.diff`, against the prototype's test file. It pins the cycle `:real` with an empty `dead`.
- Red before the cure: `g02_red_library_build.log`, 4073 passed and 8 failed, all in the new testsets. `g02_red_examples.log`, 312 passed and 2 failed, both in chapter 9's cycle testset.
- Green on the final patch: `g05_green_routed.log`, the row of `tracer` plus `library` under the gate's flags (`declare assembly build diagnostics leaves show descriptor library`), 6997 of 6997. `g05_green_examples.log`, 314 of 314.
- `g01_reach_cured.out`: every row reads `:real` at both arms, except the branch on an outside `Float64`, as designed.

### Not verified

- The full gate. I ran the routed subset and the examples' file only.
- Option C's effect on the `PID` tests, which I read and did not run.
- The 64-combination cap and a selector leaf inside a struct-valued face. The code handles both, and no test exercises either.
- A member that throws under a non-nominal selector value. I reasoned about it and did not test it.
- The docs pages. I did not check whether any page quotes the artificial message for a selector.
- The spec and log wording for option A. I drafted none.

---

## Files

All under `probes/`:

- `notes_investigation.md`, the notes, three milestones and the hand-on list.
- Finding 1: `plain_loop.jl`, `f01_reproduce.jl`, `f02_plain.jl`, `f03_plain_experiments.jl`, `f04_describing.jl`, `f05_margins.jl`, `f06_phase_gap.jl`, `f07_smallest.jl`, `f08_old_loop.jl`, each with its `.out`, and `f01_cycle_trace.csv`.
- Finding 2: `g01_reach.jl` with `g01_reach.out` and `g01_reach_cured.out`, `g03_severity.jl` with its `.out`, `g04_cure_tracer.patch`, `g04_red_tests.patch`, `g04_red_test_examples.diff` and `apply_cure.py`.
- `common.jl`, `variants.jl`, `scenarios.jl` and `old_closed_loop.jl` are copies of the prototyper's, with `common.jl` pointed at my worktree.

Handed on: the full gate on the cure, the spec and log text for it, the ruling on the mode half and the residue, and the chapter's wording on the tracker's rate.
