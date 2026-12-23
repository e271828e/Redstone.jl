# Streamlining the core, 2026-12-23

A campaign on the whole of `src/` that simplifies the core first, then cuts
latency, then improves the API. The user asked for it on 2026-12-22 and rules
on each change. Nothing is merged or pushed. No spec or log text has changed,
and section 7 lists what each would need.

- `streamline`: the main line, 77 commits on `ba843625` plus this report.
- `streamline-replay-final`: two more commits, an API choice (section 4), now merged
  into `streamline`.
- `streamline-wires`: one commit on an older base, an API choice (section 4), rejected.

`harness/` holds the scripts and `results/` the raw figures. `ledger.md` is
the campaign's working record. Its hashes predate the last rebase.

**Correction, later on 2026-12-23.** This report missed two costs, found by
`../20261223_realtime_check/report.md`. The loop compiled inside the frames of a
paced run, and `signal` on a device's task made garbage that delayed frames. Both
are fixed in `a105a758` and `765187e8`. The suite totals below were taken under
`--check-bounds=yes`, which hid a compiler crash set off by an oversized test
function. `545f0a99` cures it, and the suite now passes under default flags too, at
14 260 assertions. The counts of commits and lines below stop at `141cd280`.

## 1. Result

| | before | after |
|---|---|---|
| code lines in `src/`, without comments, docstrings and blanks | 12 304 | 10 524 |
| full suite | 13 842 passed | 14 239 passed, at `-t 4` and at `-t 1` |
| examples' tests | 344 passed | 344 passed |
| docs with doctests | builds | builds |
| trajectories, every port at every logged boundary | | 7 941 digests, 0 differ |

The trajectories cover RK4, Heun and BS3 on the synthetic models, the event
models and five closed-loop flights of the aircraft. 52 more digests exist only
in the original. They belong to constants that the examples no longer need.

**Which aircraft.** In the timings, *aircraft* is the examples' `flight_modes`, the
full closed loop with sensors, the autopilot cascade, the LQR tracker, mode selection
and actuators. It has 33 components before and 31 after. The figures for trim and
linearization use the *bare plant* instead, the single component `Longitudinal`.

**Time to a first run**, from `build` to the end of a first `run!`, in seconds.
Best of three interleaved runs on a quiet machine with the display asleep.

| scenario | cold, before | cold, after | after a topology change, before | after |
|---|---|---|---|---|
| small, 10 components | 2.70 | 0.33 | 0.73 | 0.12 |
| aircraft | 4.45 | 0.42 | 1.79 | 0.03 |
| repeated, 128 components of 2 types | 3.15 | 0.65 | 0.68 | 0.03 |
| distinct, 64 components of 64 types | 6.03 | 2.09 | 2.20 | 0.98 |
| bare plant, simulation, trim and linearization | 3.33 | 0.19 | | |

**Warm costs.** A build takes 0.11 to 0.22 of its time, a `Simulation` 0.25 to
0.30, and peak memory falls by 12 to 15 %. A warm `trim!` of the bare plant takes
1.05 times as long and a warm `linearize` 0.58. Precompilation, the image's
size, the time of `using` and the loop's allocation are level.

**The loop.**

| | RK4 | BS3 |
|---|---|---|
| small | ×0.92 | ×0.90 |
| aircraft | ×1.05 | ×1.06 |
| repeated | ×0.81 | ×0.83 |
| distinct | ×0.90 | ×0.91 |

## 2. What it costs

1. **Models of very cheap components step more slowly.** The loop now makes one
   dynamic call per group of 16 components, which is what lets the package
   image hold it. Where a component's body takes a nanosecond or two, that call
   shows. The figures are nanoseconds per RK4 frame of the model alone.

   | distinct components | before | after | | event units of two | before | after |
   |---|---|---|---|---|---|---|
   | 1 | 63 | 126 | | 1 | 89 | 186 |
   | 16 | 145 | 206 | | 8 | 218 | 287 |
   | 64 | 445 | 739 | | 20 | 517 | 766 |
   | 128 | 1 112 | 1 406 | | 40 | 1 092 | 1 605 |
   | 300 | 3 066 | 3 364 | | 100 | 5 591 | 8 410 |

   Four rows of the original (64 to 200) spread by 21 to 35 % between runs. The
   rest agree within 18 %. In an earlier, busier run `chunk_size = 64` brought
   models of 64 components or more to 0.7 to 0.9 of the original, and event
   models of 20 units or more to 1.00 to 1.09.
2. **Staging hundreds of faces at once is slower**, by about 0.3 µs a frame at
   40 faces and 2 to 3 µs at 300. One face is faster, 19 ns against 52, and
   a 300-face device opens its first run in 0.5 s against 1.5.
3. **Trim's inner loop allocates**, since each evaluation resolves its
   condition again. At 10 decisions a warm trim read 1.02 ms against 0.72.
4. **`signal` on a simulation or a model takes about 3 µs**, against 0.1 to 0.7,
   since it goes through the one resolver and reads leaf steps. On a snapshot, a
   whole port takes a direct path since `765187e8`, and a leaf step the resolver.
5. **Two interrupts almost back to back** kill or hang the process in 1 to 2 %
   of trials, against 0.2 to 1 % before. The crashes seen are inside Julia at
   its safepoints. The hangs are unexplained. One interrupt never did it.
6. **A door holds the roster's lock while it opens a run.** A component that
   waits, during `init!`, for another task that stages on the same simulation
   would deadlock.

## 3. The main line

Numbers are positions in `git log --reverse master..streamline`.

| commits | group | what changes | lines |
|---|---|---|---|
| 1 to 10 | services | One way to apply a condition, over untyped nodes. One `Dual` type for trim and linearize. Trim compiles once for every problem. Selectors and read sets are plain data. `signal` goes through the resolver. Small usability items | −299 |
| 11 to 15 | library | Each per-channel event is written once. Every controller input is a value or a port. One `Discretized` wrapper | −145 |
| 16 to 21 | data plane | The log's slots by arithmetic. One table of run diagnostics. One lifecycle gate and one opening of a run. Staging whose types do not depend on a claim's width. One list of writers | −400 |
| 22 to 29 | build | Execution order with ties by index. Malformed wires refused by name. One conformance check in place of seven. Wiring resolved once. Declarations read once. Two expression builders in place of four | −401 |
| 30 to 37 | execution | A `t*` is a step that ends early, so one frame loop. The tick is an `Int`. One Runge–Kutta stepper over a tableau. No fingerprint. One kind of entry and of chunk. Common table blocks | −280 |
| 38 to 49 | diagnostics | Severity and path derived. A refusal's text written at its check. `refuse` and `refuse_any` | −168 |
| 50 to 57 | latency | Declarations called through `invokelatest`. One record of names and values where the build compiled per type | −4 |
| 58 to 75 | review fixes | Section 5 | +13 |
| 76 | shutdown | `run!` and `step!` share one body, and every run ends through one tail | |
| 77 | exit hang | Section 6 | −96 with 76 |

**Dropping one.** Commits 6, 10, 13 to 15, 18, 32, 36, 46, 47, 49, 53 to 58,
60 to 70 and 72 to 77 revert without a textual conflict. That says nothing of
the tests, which were not run on any revert. The rest carry later work, so
dropping one is a small job by hand.

### Public changes

| before | after |
|---|---|
| `DiscretePID(…; hold = true, tracking = true)` | `DiscretePID(…; saturation = AsPort(), engaged = AsPort(), v = AsPort())`, each a value or a port, on all four controllers |
| `DiscretizedStateSpace(…)` | `Discretized(StateSpace(…))`, and likewise for a transfer function |
| `trim!(sim, p; baseline = set())` | `trim!(sim, p)` |
| `reads(V = get_state("", :V), γ = get_state("", :γ))` | `reads(get_state("", (:V, :γ)))` |
| `LinearizeDual`, `linearize(…; width)` | `ServiceDual`, no `width` |
| `GetState` and four more types | `ReadSelector`. The `get_*` calls do not change |
| `MissingInit` | `ServiceLifecycle` at `:built`, whose text names `init!` |
| `ResidueRecord`, its `writer` | `WriterStatus`, its `who` |
| `ModelState.layout`, `ConditionShapeDrift` | gone |
| `signal(sim, "plant", :q)` | the same, and `signal(sim, "plant", "pose.q[2]")` |

New: a `Series` called at a time, `==` on series, and compact prints of a
group, a model, a checkpoint, a trace and a termination record.

### Changed behaviour

- An odd `log_max` keeps one boundary fewer.
- A trim condition may branch on the decision. It was refused.
- `m_init` and `x_projection` redefined after a build need a new build, as
  `x_init` always did.
- `TwoProducers` names the wired face once, not each input behind it.
- A component's store diagnostics come store by store.
- A `Group`'s type prints as `Group`, in the descriptor's `signature` too.
- A refusal's text is built when its check fails, so a user value whose `show`
  throws replaces the refusal with its own error.
- A logging backend that throws during shutdown propagates its own error.
- An `attach!` that lands while a run opens or runs is refused. It could enter.

### Tests that went

The total rose by 397. These properties are no longer asserted:

- no allocation in condition trees, trim's evaluation and reads outside a
  device, which now allocate by design;
- a signal that arrives while a `StepError` is built from user code, since no
  user code runs there. Two tests still catch the mask's removal;
- specialization counts per claim width, replaced by counts per port type;
- the `width` keyword's refusal and `ModelState.layout`, which are gone.

## 4. Two API choices, on their own branches

**Ruled by the user on 2026-12-23.** `step!(sim; t_to)` and the `replay!` that only
opens a run are accepted. The single `wires` list is rejected. The two accepted
commits, `1fa5561a` and `eb1dd191`, sit on `streamline` on top of both fixes of the
paced run. There the suite passes at 14 227 assertions, under the gate's flags and
under Julia's defaults. The examples (344), the docs with doctests and the
trajectories (7 941 digests, 0 differ) pass too. The text below is the case as it
was put.

**`streamline-replay-final`**, two commits. The suite passes, 14 206.

1. `step!(sim; t_to = 100.0)` advances to an instant and keeps the run open
   (F18). It rounds down to a frame, where `t_plus` and `t_end` round up.
   *Recommended.*
2. `replay!` only opens a run, and `run!` or `step!` advances it. It goes from 12
   keywords to 6, and `from = checkpoint(sim)` replaces `restore = false`.
   Against it: replaying everything takes two calls, and forgetting the second is
   silent. A paced replay with devices can no longer stop midway and stay open.
   *Recommended, less strongly.*

**`streamline-wires`**, one commit. The suite passes, 14 145. One `wires` list
replaces `input_wires`, `local_wires` and `output_wires`, since only a face of
the assembly has no slash. The examples shrink by 9 % and the core by 31 lines.
Two mistakes that the build refuses today become silent. `"u" => "sum/in1"`
written for `"ctl/u" => "sum/in1"` builds the wrong model when the group has an
input `u`, and two input wires that share a name by accident merge. Refusing a
repeated input face closes both and brings F5 back. *Not recommended as it
stands.*

## 5. The cold reviews

Three agents that had not written the code reviewed it against the original.
These are the faults the suite had missed, all fixed in commits 58 to 75:

- a PID took `saturation = nothing` and gave wrong commands;
- a bare `NamedTuple` port stored a reordered return swapped;
- the arrival derivative was evaluated before the trigger was validated, so a
  sound run could fail;
- the loop slowed past about 64 distinct component types, by about 3.6 times at 300;
- an `attach!` racing a run from another task ended it with a `BoundsError`.

The staging protocol, the log's ring, replay, trim and linearization came
through with no finding. The seven mutants planted there were all caught.

## 6. Faults of the original found on the way

- **A process told to stop while it compiles hangs.** `Base.show` on the type
  `Marker` invalidated Julia's own exit hooks at every load. 24 of 32 trials
  hung with Redstone loaded and 0 of 32 without. Fixed in commit 77, after
  which 0 of 32 hang.
- **One Ctrl-C during shutdown could leave a run at `running`**, or a device
  running and unnamed. Over 6 120 trials it happened 40 and 160 times, and over
  5 880 on the new code never. Fixed in commit 76.
- A first method for `stop_reason` and others threw away compiled package code.
  Fixed in commit 50.
- A malformed wire end escaped as a `MethodError`. Fixed in commit 23.
- Messages named a root component with empty backticks. Fixed in commit 39.
- *Not fixed.* A handler's undeclared key is ignored at run time, though the
  probe refuses it. This was read in the code and not run.
- *Not fixed.* An interrupt in the devices' init bracket, just before a
  `shutdown!` hook, skips that hook.
- *For a ruling.* After an interrupt in the tail the remaining `unblock!`s are
  skipped (§12.4 speaks of joins alone).

## 7. What acceptance obliges

**The design files.** Reversed: D-066, D-108, D-315, D-423. Amended or stale:
D-072, D-086, D-137, D-162, D-193, D-202, D-203, D-205, D-219, D-236, D-255,
D-261, D-272, D-274, D-276, D-288, D-289, D-383, D-385, D-407, D-437, D-440,
D-474, D-476, D-477, D-488, D-511, D-518, D-530, D-543 to D-545. In the spec,
mainly §8.6, §9.1, §9.7, §11.1 to §11.8, §12.6, §12.7, §13.5, §14.2 to §14.4,
§14.8, §14.10 and Appendices B to D. The list comes from the agents' reports
and may miss an entry.

The published glossary is built from Appendix D and the tutorial links the
companions `pid_anti_windup.md`, `lqr_tracker.md`, `longitudinal_aircraft.md`,
`library_inventory.md` and `linear_systems.md`, which teach the old keywords.
**So the design pass comes before the site is rebuilt.** `code_rules.md` names
helpers that are gone (lines 51 to 56, 97 and 107) and owes an exception to
D-261 for the staging ports. `comment_check.jl` needs `(Diagnostic|Warning)`.

The two accepted API commits add D-101, D-127, D-128, D-217, D-218, D-219, D-404,
D-450, D-527 and D-548 to the entries to check, since each names a keyword that is
gone. In the spec they add the rest of §12.7, "What-if replay and `restore = false`"
above all.

The ports of section 9 add D-069, D-070, D-215 and D-289 to the entries to check. In
the spec, the API inventory gives `λ₀ = 1e-3`, now `1e-16`, and the entry of
`EventHalfMissing` lacks the reason `:not_a_namedtuple`. §14.7
and D-069 say all-`Float64`, where a trim problem now takes integers too. The companion
`longitudinal_aircraft.md` says four iterations, now three.

**The work order.** The floor start is still a small deletion, now in the one
`RKStepper`: the starting bound, its fraction and its flag. This campaign left
it out, since it changes every `BS3` trajectory. Dormand–Prince 5(4) becomes a
tableau, a `dense!` and a token. The open report on removing the frame
(`56c26f56`) was written on the original `frame.jl`, whose two loops are now
one. In the API audit, F3, F7 in part,
F8, F9, F19, F21, F22, F24, F25, F46, F51 and F52 are answered.

**The inspector.** Its Julia suite passes. `scripts/synthetic.jl` needs
`Discretized` at lines 11 and 244, and three browser tests expect a signature
on a group (`cursor.spec.ts:127`, `detail.spec.ts:60` and `:367`). Its fixtures
script fails on the original too.

## 8. Not verified

- Linux and Windows. CI has not run.
- Paced lateness on the new code. The data plane and the loop both changed, so
  `../20261222_lateness_campaign/` describes the original.
- Each commit alone. Every group's end had a full suite and most commits a
  named set, but some had neither.
- The inspector's whole browser suite.

## 9. Ports from the other campaign

The user approved these on 2026-12-23, after a comparison with `streamline-fable` at
`1e829c3a`. The comparison also found regressions of this campaign that the sections
above miss. A first Heun run after an RK4 run took 1.8 s against 0.5 on the original.
`state_events(::C) = ()` failed with a bare `MethodError`. Equal read sets, tap sets
and trim problems no longer compared equal.

| commit | what it does |
|---|---|
| `38f5f9d3` | The precompile workload covers a first session, Heun included. |
| `717b4637` | The trim solver steps on residuals in their tolerances' units, undamped at the start and in least-squares form. A trim whose residuals differ widely in scale converges, where the original stalled too. |
| `17761b20` | An empty tuple from `state_events` is no events again. Any other return that is no `NamedTuple` is refused by the component's name. |
| `047204e1` | Read sets and tap sets compare by value again. |
| `5f694ee5`, `32b4b43b`, `423176b7`, `c3e09dc1` | Six small faults, all in the original too: a descriptor error on some type aliases, a log mapped too small for reals of odd size, a device crash printed without its message, a `Bool` taken as a count, an unchecked `TableBinding`, and negative or `NaN` parameters of three sources. |
| `160688a3` | Trim problems compare by value again. |
| `af68aae6` | A trim problem takes integers. They become `Float64` as it is built, so the solver and the user's functions compile for `Float64` alone. A warm trim takes as long as before, and building a problem 1.5 µs against 0.6. |

At `af68aae6` the suite passes at 14 320 assertions, under the gate's flags and under
Julia's defaults. The examples (344), the docs with doctests and the trajectories
(7 941 digests, 0 differ) pass too.

**Cost.** From one or two rough runs, the package's native image grows from 44 to
54 MB and its precompilation from 15 to 18.5 s. `using` stays level.

**Changed behaviour.** Trim solutions move at about the ninth decimal, and so does a
run started from one. The trajectory comparison starts from a stored point, so it does
not show this. A decision that moves no residual takes no step.
