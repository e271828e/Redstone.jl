# Redstone.jl versus PathSim, 2026-12-10

This report compares Redstone at `f8bd90a8` with
[PathSim](https://github.com/pathsim/pathsim) 0.33.0, at `f115f5a`. It
replaces the comparison of 2026-09-17. That one read PathSim 0.25.1 and a
Redstone with no library, no adaptive method and no documentation site.
Section 10 lists what changed since.

## 1. Summary

**The two tools share a subject and little else.** PathSim is a general
block-diagram simulator in Python, built to get a model running in minutes.
Redstone is a Julia framework for hybrid control models that must be
checked, fast and repeatable.

- **PathSim is ahead on breadth, maturity and first use.** It has 31
  integrators to Redstone's three, stiff and DAE solvers, about 100 blocks to
  35, a graphical editor, FMI import, eight toolboxes and a published paper.
  It installs with `pip` and starts twice as fast.
- **Redstone is ahead on correctness, speed and analysis.** It refuses at
  build the mistakes that PathSim runs with. It resolves events and rates
  by stated rules. It replays a run bit for bit. It solves trims and gives
  exact Jacobians. On the non-stiff models measured, each step runs 20 to
  1400 times faster.
- **Strong stiffness reverses the speed result.** On the Robertson problem to
  10 000 s, PathSim takes 0.07 s and Redstone 5.5 s. On a milder one, Van der
  Pol, they are about even.
- **FastSim is the new factor.** It is a Rust engine from PathSim's author
  with the same Python API and a C code generator. Its site claims 50 to
  100 times PathSim's speed. It costs money for commercial use, and this
  report could not run it.

| If you need | Use |
|---|---|
| a quick study, a class, a notebook | PathSim |
| stiff, DAE or circuit-like models | PathSim |
| FMUs, or C code for a target | PathSim, with `pathsim-fmi` or FastSim |
| a graphical editor | PathSim, with PathView |
| flight control with several rates, modes and events | Redstone |
| trim, linearization and gain design on one model | Redstone |
| a run that replays exactly, or hundreds of components in real time | Redstone |
| an API that will not change under you | neither; both are before 1.0 |

## 2. Scope, method and limits

**What was read.** PathSim's source, its open issues, its release notes and
its sites. Redstone's spec, log, source, reports and work order.

**What was run.** The same models in both tools on one Apple M4, with Julia
1.13.4 and Python 3.12.8. Every figure below comes from a script in
`probes/`, unless the text names another source. Judgements of who is ahead
are the author's.

**What limits it.**

- The report is written from inside Redstone's repository. Redstone's own
  fault lists were in hand, and PathSim's only as far as they are public.
- FastSim was not built or run. Its PyPI name belongs to an unrelated
  vehicle package, its latest release carries only a browser wheel, and the
  session's permission check refused a build from source. What the report
  says of it is its author's claim.
- The speed models are small. None has the size of a full vehicle.

## 3. At a glance

| Criterion | PathSim 0.33 | Redstone | Ahead |
|---|---|---|---|
| Signals | `float64` channels, with named groups | any immutable typed value | Redstone |
| Algebraic loops | solved at each evaluation | refused at build | PathSim |
| DAEs, boundary-value problems | four DAE blocks, `BVP1D` | excluded by design | PathSim |
| Evaluation order | per block, sometimes by a numerical test | per stage, from declarations | Redstone |
| Hierarchy | a subsystem is one node of its parent | flattened for scheduling | Redstone |
| Integrators | 31, explicit and implicit | RK4, Heun, BS3 | PathSim |
| Events | one pass per step | iterated until none fires | Redstone |
| Rates and time | float periods, summed clock | rational periods, indexed clock | Redstone |
| Speed, non-stiff | interpreted Python | compiled, no allocation in the step | Redstone |
| Speed, stiff | implicit methods | explicit only | PathSim |
| Start-up and first run | 0.7 s | 1.5 s | PathSim |
| Operating point | `steadystate()` | `trim!` | Redstone |
| Linearization | numerical, cuts at any port | exact, from root inputs only | split |
| Periodic steady state | `pss()` | none | PathSim |
| Replay | none | bit-identical | Redstone |
| Checkpoints | on disk | exact, in memory | split |
| Change during a run | blocks, wires, parameters, solver | root inputs only | split |
| Errors | few and short, many mistakes run | 85 kinds, at build | Redstone |
| Library | about 100 blocks, eight toolboxes | 35 components | PathSim |
| Graphics | PathView edits and runs | an inspector that reads | PathSim |
| Plotting | `Scope`, `Spectrum` | none of its own | PathSim |
| Interoperation | FMI, JSBSim, all of Python | none yet | PathSim |
| Embedded code | FastSim, under licence | none | PathSim |
| Documentation | guides, examples, API | tutorial, API, a full spec | split |
| Testing | about 1360 tests, Linux CI | about 12 000 assertions, Linux and Windows CI | Redstone |
| Maturity | 100 releases, a paper, outside contributors | unregistered, one author | PathSim |
| Licence | MIT; FastSim noncommercial | MIT | even |

## 4. The modeling formalism

### 4.1 Signals

A PathSim port carries one `float64`. A vector is a range of ports, as in
`Connection(a[0:3], b[1:4])`. Since 0.29 a `Carrier` can name a group of
channels, and a wire between two carriers checks their names. Booleans are
0.0 and 1.0.

A Redstone port carries any immutable value, such as a struct, a static
vector, an enum or a `Bool`. The build checks the types across each wire.
This suits attitude, wind and mode signals. The cost is that the author
declares every input and output.

### 4.2 Algebraic loops and DAEs

**PathSim solves what Redstone refuses.** It finds loops by graph search and
iterates on the wires that close them. The probe's loops, at gains -0.5 and
-3, converged to the exact answer. It also offers semi-explicit,
mass-matrix, fully implicit and sparse DAE blocks.

Redstone rejects every algebraic loop at build and excludes DAEs. The author
adds a state or a delay, or restructures. That bounds the work of each step.
It also rules out models whose physics is a constraint, such as circuits and
closed kinematic chains.

### 4.3 Evaluation order

Each tool must know which outputs depend at once on inputs. Redstone reads
it from the code's shape. `y_state` never receives the inputs, so its outputs
cannot depend on them.

PathSim asks each block for a single length, 0 or 1. Its `DynamicalSystem`
block decides by a numerical Jacobian at the initial point. **That test can
be wrong, and nothing reports it.** The probe is `y = x·u` in the loop
`u = 1 + y`, started at `x = 0`, where the derivative happens to vanish.
PathSim saw no loop and returned 0.9935 where the answer is 1. Started at
0.1 it was exact.

### 4.4 Hierarchy

Both nest components freely. A PathSim `Subsystem` is one node of its parent
graph. If one of its paths feeds through, all of it does, so a subsystem can
create a loop that its blocks alone would not. Redstone orders the leaves
across the whole tree, so grouping never changes the order.

## 5. Numerics

### 5.1 Integrators

PathSim ships 13 explicit methods up to order 8 and 18 implicit ones, from
BDF and GEAR to ESDIRK. A run can swap its method midway. The default is
SSPRK22 at a fixed 10 ms.

Redstone ships RK4, Heun and an adaptive Bogacki–Shampine 3(2). Its spec
argues that low order suits a model whose discrete ticks cap the step
(§10.2). That holds in its home domain. A stiff model has no good path today.

PathSim's implicit methods have a limit of their own. Each block solves its
own equations, and an outer iteration joins them. Stiffness across blocks
converges slowly. Its open issue
[#273](https://github.com/pathsim/pathsim/issues/273) is a four-block PID
loop. On it ESDIRK43 took 1.7 s here, against 0.02 s for an explicit method.
Issue [#308](https://github.com/pathsim/pathsim/issues/308) adds that the
convergence test ignores the scale of the state.

### 5.2 Events

| Probe | PathSim | Redstone |
|---|---|---|
| one event enables a second | the second never fires | both fire at the same instant |
| error in locating a crossing, defaults | 2e-5 s | 6e-11 s |
| elastic bounce for 5 s, energy kept, fixed 10 ms step | 127% | 100.000001% |
| the same, PathSim adaptive | 100.006% | |

PathSim tests each event once per step. A fixed step, its default, resolves
an event on the state at the step's end and does not redo the step. Adaptive
steps shrink toward the crossing, and a tighter tolerance reaches 1e-12 s.
**PathSim users with events should choose an adaptive method.** Its issue
[#284](https://github.com/pathsim/pathsim/issues/284) records that two
events at one instant give a result that depends on their order.

Redstone locates the crossing on the step's interpolant and repeats the
checks until nothing fires.

**Both share a trap.** A ball whose handler sets its height to exactly 0
falls through the floor, in Redstone and in PathSim's adaptive mode. The
guard then already holds, so no new crossing appears. Neither tool warns. A
handler that writes `abs(x)` holds the floor in both.

### 5.3 Rates and time

A PathSim discrete block holds its own float period. The clock adds steps, so
10 000 steps of 0.1 s end 1.6e-10 s late. The tick counts in the probes were
all exact.

Redstone computes each instant from an index and keeps periods as exact
rationals. Rates compose down the hierarchy, and a tick never falls between
steps. The benefit is in multi-rate design more than in the last digit.

### 5.4 Operating points and linearization

**Trim.** PathSim's `steadystate()` sets every derivative to zero in one
call. It fails when a loop sets the equilibrium, as any integral controller
does. That is its open issue
[#242](https://github.com/pathsim/pathsim/issues/242), and it still fails at
0.33. Redstone's `trim!` solved the same model in five evaluations. It also
takes bounds, free inputs and named residuals. It asks for more, since the
author writes the problem out.

**Linearization.** Redstone differentiates exactly. On `sin(50x) + x³`
PathSim's numerical Jacobian was off by 4e-5, and Redstone's by nothing. That
error rarely matters in control design. PathSim has one real advantage here.
It can cut a loop at any port and return the open-loop model. Redstone seeds
root inputs only, so the author must rebuild the model with the loop open.
PathSim refuses a model that holds a switch or a discrete block. Redstone
holds those parts fixed and linearizes the rest.

**Periodic steady state.** Only PathSim has it.

## 6. Performance

### 6.1 Cost of a step

The timings ran one after another on a quiet machine. The first three rows
are N copies of a small feedback loop, three components each, at RK4 and
1 ms. The heat rows are one component with n states.

| Model | PathSim | Redstone | Ratio |
|---|---|---|---|
| 1 loop, per step | 36 µs | 0.21 µs | 170 |
| 10 loops, per step | 250 µs | 0.32 µs | 780 |
| 100 loops, per step | 2300 µs | 1.6 µs | 1400 |
| plant with a 50 Hz controller, per step | 26 µs | 0.20 µs | 130 |
| heat equation, n = 10, per step | 26 µs | 0.22 µs | 120 |
| heat equation, n = 400, per step | 30 µs | 1.3 µs | 23 |
| heat equation, n = 2000, per step | 45 µs | not run | |
| Van der Pol, μ = 1000, 2000 s | 0.22 to 0.78 s | 0.31 s | about even |
| Robertson, 40 s | 0.03 s | 0.02 s | about even |
| Robertson, 10 000 s | 0.07 s | 5.5 s | 1/80 |
| fresh process to first result | 0.7 s | 1.5 s | 1/2 |
| build 100 loops, first time | 5 ms | 1.2 s | 1/250 |
| build 100 loops again | 5 ms | 54 ms | 1/10 |

Both reach the same errors on the loops, about 2e-12. The loop figures are
with Redstone's log off. With it on, the 100 loops cost 2.0 µs. The stiff
rows use PathSim's implicit methods and Redstone's BS3. At 1 kHz PathSim
cannot run 100 loops in real time. It reaches 0.43 of it, and Redstone 620
times it.

### 6.2 Reading the figures

- **The gap follows granularity.** PathSim pays about 8 µs per block and
  step, whatever the block does. Many small blocks are its worst case, and
  its documentation advises one large `ODE` block instead.
- **The gap closes on large vectors.** NumPy does the work of a 400-state
  block, and the ratio falls from 120 to 23. Redstone compiles slowly
  past 512 elements in one array.
- **Cost per step is not cost per answer.** An adaptive high-order method
  can take a few dozen steps on a smooth model. PathSim has better ones.
- **Neither speed helps a short study.** On one loop at 1 kHz, Redstone's
  compilation pays for itself after about 27 s of simulated time. On 100
  loops it takes half a second.

### 6.3 FastSim

FastSim compiles the Python callbacks and runs the diagram in Rust. If its
claim of 50 to 100 times held on the 100-loop model, a step would take 23 to
47 µs, against Redstone's 1.6 µs. That is arithmetic on a claim, not a
measurement.

## 7. Running, recording and repeating

### 7.1 Repeatability

Redstone records every input and replays a run bit for bit. A checkpoint
taken midway through a noisy run and restored gave the same final state as
the unbroken run.

PathSim has no replay. Its checkpoints restore a deterministic model exactly.
**They do not restore a noisy one.** `WhiteNoise` saves its last sample and not
its generator, so the restored run ended elsewhere. Two runs of 1 s also
differ from one of 2 s, because each start draws a sample. The
`RandomNumberGenerator` block has no seed of its own.

PathSim's checkpoints have one clear advantage. They are files. Redstone's
live in memory, and saving to disk is an open item.

### 7.2 Real time and devices

PathSim's `run_realtime` paces a run by a speed factor and yields to a
callback. That is enough for a demo. Blocks are changed directly from the
callback.

Redstone has a full design. Devices stage writes, read snapshots and never
touch the model. Pacing has deadlines, pause and resume. **Two reservations
apply.** No device ships with it, so the user writes the joystick or the
socket. And each publication allocates, so a garbage collection can break a
deadline. The work order lists that as open.

### 7.3 Changing a running model

PathSim can add a block, remove a wire, switch the solver or set a gain
during a run. Redstone allows none of it. A value that must change has to be
an input. That is restrictive for exploration and safer for a record.

## 8. Using them

### 8.1 What a mistake costs

| Mistake | PathSim | Redstone |
|---|---|---|
| an input left unconnected | runs, reads 0 | build error naming it |
| a port number out of range | runs, reads 0 | cannot occur, ports have names |
| a misspelled port name | error naming it | build error listing the ports |
| two wires into one input | "Connection conflict detected" | build error naming both wires |
| a block missing from the list | a log warning, then runs | build error |
| a derivative of the wrong length | runs | build error |
| a state that diverges | runs on with `nan` | error with component, time and a replay point |

This is Redstone's clearest advantage. Its messages have a cost too. They
are long, and they cite a spec that a new user has not read. Redstone's own
review lists both.

### 8.2 Writing a model

PathSim's README example is about 20 lines, and each is a block or a wire.
Redstone's is about 40. The author defines a type, its states, inputs and
outputs, and two or three functions. It imports 21 names by hand, because
the package exports nothing yet.

The order reverses as models grow. A PathSim event is a closure outside the
blocks that writes into their engines. A custom block overrides `update`,
`step`, `solve` and `__len__`, and nothing checks the last. In Redstone the
modes, events and rates are part of the component, and the build checks them.

### 8.3 Library, tools and documentation

- **Library.** PathSim covers sources, filters, logic, math, converters, RF
  and spectra. Redstone's 35 components cover control, and its controllers
  go further, with hold, tracking and bumpless transfer. PathSim's
  `AntiWindupPID` has back-calculation alone.
- **Flight.** `pathsim-flight` is small. Its source holds a standard
  atmosphere, airspeed conversions and a JSBSim wrapper. Redstone ships one
  longitudinal aircraft as an example.
- **Graphics.** PathView edits and runs models in a browser. Redstone's
  inspector draws a model and its build errors, and edits nothing.
- **Documentation.** PathSim teaches by dozens of examples. Redstone has nine
  tutorial chapters, an API reference and a 19 000-line spec. The spec
  records every rule, and it is no way in for a newcomer.

## 9. Engineering and risk

### 9.1 Code and tests

| | PathSim | Redstone |
|---|---|---|
| source lines, comments included | 27 300 | 26 700 |
| test lines | 29 500 | 32 100 |
| tests | about 1360 functions | 840 test sets and 12 300 assertions, by its own audit of 2026-12-06 |
| line coverage | not read | 99.4%, by the same audit |
| CI | Ubuntu, one Python | Ubuntu and Windows, Julia 1.13 |

PathSim's code is even, documented and easy to read. Its weak points are a
2300-line `Simulation` class, logic repeated in `Subsystem`, almost no type
hints, and docstrings that describe an automatic differentiation the package
no longer contains.

Redstone tests what others promise, such as no allocation and type
stability. Its weak points are size and weight. Three files hold 29% of
the source. The spec and log run to 44 000 lines. Anyone who joins must learn
them.

### 9.2 Maturity and people

| | PathSim | Redstone |
|---|---|---|
| first commit | 2024 | July 2026 |
| releases | 100 on PyPI | none |
| stars | 524 | 1 |
| downloads | 8 100 a month, robots included | not registered |
| contributors | one main, over a dozen others | one |
| issues | 72 filed, 57 closed | none filed |
| publication | JOSS, 2025 | none |

**Both depend on one person.** PathSim's author has about nine commits in
ten. It still has users who report faults and send fixes, and Redstone does
not yet. That is the larger gap, since outside use finds what tests miss.

PathSim's author now sells FastSim and consulting. That funds the work. It
may also draw the performance work away from the MIT package.

Redstone's platform is narrower. It needs Julia 1.13. PathSim runs on
Python 3.8 and in a browser.

## 10. What changed since September

- **PathSim fixed its run length.** In September `run(10)` ended at 10.001.
  It now ends within 1e-12 s of 10.
- **Two September findings stand.** The missed second event and the wrong
  feedthrough test both reproduce at 0.33.
- **The compile cost fell.** The 100-loop model took 29 s to first run in
  September and takes 1.2 s now.
- **Redstone closed most of its list.** It gained the library, an adaptive
  method, linearization, checkpoints, exact time, CI and documentation.
- **September graded a plan.** It assessed Redstone as if every pending item
  were built. This report grades what exists.

## 11. What Redstone could take from this

Each is a suggestion, not a ruling. They stand in order of value for cost.

1. **Release.** Registration and exports matter more than any feature here.
   The work order already says so.
2. **Cut a loop in `linearize`.** A tap that seeds a fed port as though its
   wire were cut would give the open-loop model without a rebuild. The log
   shows no entry that weighed it. D-516 refuses such a tap today, for want
   of a free cell to seed.
3. **Warn on a handler that leaves its own guard holding.** That is the ball
   through the floor. A warning at the first such firing would name it.
   Some models do it on purpose, so it needs thought.
4. **Save a checkpoint to disk.** The work order has it, unordered.
5. **A stiff method, when a user brings a stiff model.** The stepper seam
   admits a one-step implicit method, and §10.2 keeps it as a guarded
   addition.

Nothing here argues for solving algebraic loops or for DAEs. Redstone's
guarantees rest on excluding them.

## 12. Reproduction

`probes/README.md` lists the scripts and how to run them.
