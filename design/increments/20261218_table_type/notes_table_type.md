# The table's type as a parameter: the increment's notes

The prototype is meant to be the implementation, so this file becomes the
increment's record and there is no brief. The ruling in outline and the
proposed shape are in `../roadmap_publication_garbage.md`, under "Ahead of
step 2". This file takes what that section does not carry.

## State, 2026-12-18

- Built, reviewed and fixed overnight, and not pushed. It waits for the
  user's review of the rulings C1 to C16 and for the diff-verification.
- The commits: the docs as `99bf0059`, the code as `86ebe710`, the
  review's fix as `727b8ba1`, and this record's own. On `727b8ba1` the gate
  passes with 13 668 assertions and the examples with 344.
- `prototype.patch` is the prototype's diff over `31da09d9`, before the
  review. The first two commits are that patch, with the roadmap's section
  edited beside it.
- The probes, the mutant scripts and their outputs are in `probes/`,
  `review/` and `fix/`, with the three prompts and the agents' notes.
- The scratch is `../Redstone.jl-worktrees/table_type/`: the worktrees `wt`
  and `wt_review`, a copy of the base in `base/`, and the logs of the
  gates and the mutants. It goes after the push.
- What is open for the user is the last section.

## 1. Delegated overnight on 2026-12-18

The user asked for the item to start as an overnight increment
(`../../rules/increment_rules.md`). Every ruling the coordinator makes from
here is recorded below with its reason, for the user's review. Nothing is
pushed. The coordinator reverses nothing that the roadmap's section rules
or rejects: the model's type first, the constructor's check, the roster and
the run's log left as they are, and the three rejected forms. A finding
that contradicts one of them stops the run at that stage.

**The coordinator's rulings.**

- **C1. The prototyper drafts the docs commit in its worktree.** The
  spec's edits, the log entry and the line for `code_rules.md` come back in
  the prototype's diff under `design/`. The coordinator reviews them and
  lands them as the docs commit ahead of the code. The spec's sentences on
  who holds the table's type are found by the same greps as the code's
  sites, so one agent does both.
- **C2. Step 2 stays out.** No pool, no slots and no change to what
  `latest` returns. The wake lock's two findings stay open in the roadmap.
- **C3. The prototype measures what the roadmap lists as not measured**,
  and adds a bit-for-bit comparison of trajectories with the base, since
  the change is meant to move no number.

## 2. The readings round, 2026-12-18

The prototype reported at 291k tokens of context. Its gate passes on the
base with 13 658 assertions and on the prototype with 13 666, and the
examples pass with 344. The coordinator ruled on its readings, for the
user's review.

- **C4. The parameter is `ST`**, for signal table, on `Simulation`,
  `DataPlane`, `Published` and `DeviceHandle`. `Snapshot`'s `S` becomes `ST`
  too, so that `dataplane.jl` names the table's type one way. Rejected: `S`,
  which names the stepper in `Model{T,E,S}` and the simulation in
  `LoopHooks{S}`, and `X`, which names the state's container in
  `Chunk{E,S,X}`.
- **C5. The inner constructor derives the table's type and checks
  nothing.** `Simulation(model, control, run)` reads
  `ST = typeof(model.exec.table)` and builds the plane itself. An inner
  constructor removes Julia's default ones, so `Simulation{M,X}(…)` has no
  method and a mismatched pair cannot be built. **This departs from the
  roadmap's wording**, which had the constructor check. It keeps what the
  wording was for, and the pending bullet's "ties" still holds. Rejected:
  a constructor that takes the plane and throws an `InternalInvariant` on a
  mismatch, since no caller could reach the throw. A mutant that writes
  `ST = SignalTable` there fails at precompile.
- **C6. `DataPlane{ST}(layout)`.** The plane reads no table, so it takes
  the type as a parameter and no table as an argument. Rejected:
  `DataPlane(layout, table)` and `DataPlane(exec)`.
- **C7. The handle is `DeviceHandle{B,G,ST}`**, the table's type last. A
  user's `loop(::MyDevice, ::DeviceHandle{<:MyBinding})` and `check_device`'s
  `DeviceHandle{typeof(b)}` name the first parameter. The mutant that puts
  the table's type first errors 41 assertions.
- **C8. The roster does not change**, as the roadmap has it.
  `RosterEntry.handle::Any` and `_handle`'s assertion stay.
- **C9. `_stop_hit` reads `latest(sim)` bare**, as `_record` does. It
  infers `Union{Nothing,Requester}` and allocates nothing.
- **C10. D-537 amends nothing in D-534.** D-534's text does not say that
  `Simulation` takes one parameter. That ruling is in
  `../20261216_model_stepper/notes_model_stepper.md` alone, so D-537 cites
  D-534 in its rationale.
- **C11. One revision round**, to the prototyper resumed, on three checks.
  The first run costs 24 ms more, and every model has a table type of its
  own, so the round measures whether a session pays it per model and
  whether `@nospecialize` on the plane's door-time methods recovers it. The
  cure is kept only if it recovers most of the cost and the inference and
  allocation probes read as before. The round also asks whether
  `publish!`'s `::Snapshot` assertion is now redundant, and for one more
  grep for a recovery the parameter makes redundant.

## 3. The revision round's return, 2026-12-18

The prototyper's context stood at 330k tokens at the end. The diff did not
change.

- **C12. The first run's 24 ms are accepted.** A process pays them once
  for each table type, and a table's type follows from the set of leaf
  types the model holds, not from the model. A second model with `Float64`
  leaves alone costs 2 ms more than on the base, which is noise. A third
  with a `Bool` leaf pays 25 ms. `@nospecialize` on the plane's seven
  door-time methods recovers 9 ms of the 24. With `Base.@nospecializeinfer`
  none of the seven specializes, the first run recovers 6 ms, and the first
  attach costs 20 ms more. The cure is reverted whole, and `probes/cure.py`
  applies it again. Where the rest of the cost falls was not found. The
  sibling increment accepted 17 ms on the same grounds: compile time, paid
  on first use, of a fixed size.
- **C13. `publish!` keeps its `::Snapshot` assertion.** Without it the
  re-read infers `Union{Nothing,Snapshot{ST}}`, so the assertion still
  rules `nothing` out and gives the dynamic `log!` a concrete argument. A
  publication allocates 976 B either way.
- The last grep found no other recovery to remove.

## The shape built

```julia
struct Snapshot{ST<:SignalTable} … table::ST … end
mutable struct Published{ST<:SignalTable}
    @atomic latest::Union{Nothing,Snapshot{ST}}
end
mutable struct DataPlane{ST<:SignalTable} … published::Published{ST} … end
DataPlane{ST}(layout::Layout) where {ST}
mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader},ST<:SignalTable}
    … const published::Published{ST} …
end
mutable struct Simulation{M<:Model{Float64},ST<:SignalTable}
    const model::M
    const data_plane::DataPlane{ST}
    const control::Control
    run::Run
    function Simulation(model::M, control::Control, run::Run) where {M<:Model{Float64}}
        ST = typeof(model.exec.table)
        new{M,ST}(model, DataPlane{ST}(model.exec.act.layout), control, run)
    end
end
```

- `src/dataplane.jl`: `Snapshot`'s parameter renamed, and `Published` typed.
- `src/roster.jl`: `DataPlane{ST}` and its constructor. `RosterEntry`,
  `_handle` and `check_device` do not change.
- `src/devices.jl`: the handle's third parameter. `_record_received!` goes,
  and `wait_next_snapshot` records the count inline.
- `src/sim.jl`: the second parameter and the inner constructor. The
  keyword constructor ends in `Simulation(model, Control(…), run)`.
  `_stop_hit` loses its assertion. `publish!` and `LoopHooks{S<:Simulation}`
  do not change.
- The docs: D-537, a paragraph in each of §11.2, §11.6 and §12.6, and a
  caveat in `../../rules/code_rules.md` that `Simulation{M}` is abstract.

`Simulation(model, control, run)` is a positional method that skips the
claim's check. The default `Simulation{M}(model, plane, control, run)`
exposed the same before.

## The measurements

Taken in the worktree against `base/`, with the probes in `probes/`.

- **The gate passes**, 13 666 assertions, the base's 13 658 and 8 new ones.
  The examples pass, 344.
- **Trajectories are bit-identical** (`bitid.jl`), 23 670 lines a tree. It
  extends the sibling's probe with a device that stages and gathers through
  its handle at every frame, and a localized stop request.
- **Every snapshot read infers** (`infer.jl`). `latest(sim)`,
  `latest(handle)` and `wait_next_snapshot(handle)` infer
  `Union{Nothing,Snapshot{SignalTable{…}}}`, against `Union{Nothing,Snapshot}`
  on the base. A take-then-gather infers `Float64`, against `Any`.
  `_stop_hit` infers `Union{Nothing,Requester}` with no dynamic call. The
  one dynamic call left in `publish!` is `log!`.
- **A device's take-then-gather allocates 0 B**, against 80 B on the base.
  A wait past a counter of 511 allocates 0 B with no barrier. A paced run
  with a device that waits and gathers at every publication allocates
  1403 B a frame, against 1499 B.
- **A warm `frame!` and every phase body allocate 0 B** (`alloc.jl`) at
  `Float64` and at `LinearizeDual`, under `RK4`, `Heun` and `BS3`, on both
  trees.
- **First use** (`firstuse.jl`, ten fresh processes a tree, alternating),
  medians in seconds with the extremes:

  | | first `Simulation`, `init!` and `run!` | first `attach!`, `init!` and paced `run!` |
  |---|---|---|
  | base | 1.090 [1.084, 1.106] | 0.702 [0.697, 0.702] |
  | prototype | 1.114 [1.109, 1.120] | 0.699 [0.698, 0.703] |

  Three models in one process (`firstuse_multi.jl`), the second sharing the
  first's table type and the third not:

  | model | base | prototype |
  |---|---|---|
  | A | 1.014 [1.001, 1.017] | 1.038 [1.024, 1.052] |
  | B, A's table type | 0.796 [0.785, 0.807] | 0.798 [0.785, 0.804] |
  | C, a new table type | 1.241 [1.223, 1.310] | 1.266 [1.253, 1.275] |

- **The package precompiles in the same time** (`precompile_time.sh`),
  14.8 to 15.0 s on both trees. `test_precompile.jl`'s bound of 0 holds, and
  `test_build.jl`'s specialization pins pass unchanged.
- **The inspector spells none of the types**, at `ba01225`. No pin bump.

## What the tests pin

`probes/mutant.py` applies each mutant, and `mutants.out` and
`mutants_named.out` hold the results. No mutant survives.

- `test_dataplane.jl`, the simulation, its plane and its handles carry the
  model's table type, so every snapshot read infers (4 assertions). Red
  when the plane's field is a bare `Published`, when the handle loses its
  parameter (2), and when `Published.latest` is untyped (3). A constructor
  that writes `ST = SignalTable` does not precompile.
- `test_devices.jl`, a wait allocates nothing once the counter passes the
  boxed-`Int` cache (2). Red when the handle loses its parameter and when
  `Published.latest` is untyped.
- `test_readers.jl`, the gather's pin now reads a take-then-gather through
  the handle. Red under the same two mutants.
- `test_localization.jl`, an honoured requester that never holds adds
  nothing to a frame (2). Red when the plane's field is a bare `Published`
  and when `Published.latest` is untyped.
- Tests that existed catch two more. Dropping the inline record turns red
  the test that a wait never returns a publication twice. The table's type
  as the handle's first parameter errors 41 assertions.

## Bookkeeping

- The docs commit: `../../spec.md`, `../../log.md` with D-537,
  `../../rules/code_rules.md`, and the roadmap's section, which says what
  the prototype settled.
- The code commit: the four files of `src/` and the four of `test/`.
- `../../pending.md`: the item's bullet is retired once the review's fixes
  land, and the bullet of publication's garbage then names step 2's
  prototype as next.

## Out of scope

- Step 2, the pool and the slots, and the wake lock's two findings
  (`../roadmap_publication_garbage.md`).
- `ModelState.table::SignalTable` in `src/checkpoint.jl`, an abstract
  field on the model's side. Not measured.
- `wait_next_snapshot` beats its heartbeat twice, once on entry and once
  in `latest(handle)`. It predates the increment.
- Where the first run's other 15 ms fall (C12).

## The cold review's charter

An open-mind review of the whole increment, docs and code, by an agent that
took no part in it. Empty is acceptable. Beside its own questions:

- Can any path build a `Simulation`, a `DataPlane` or a `DeviceHandle`
  whose table type is not its model's, the positional constructor
  included?
- Does any field, container, closure or signature in `src/` hold a
  `Simulation{M}`, a `DeviceHandle{B,G}`, a bare `DataPlane` or a bare
  `Published`, and box?
- Is every hot path inferred and free of allocation as on the base, a
  roster change and a second run on one simulation included?
- Does a user's `loop` narrowed on the binding, on the binding and the
  reads, or on nothing still dispatch, and does `check_device` still
  refuse a device with no `loop`?
- Is a recovery of the table's type left that the parameter makes
  redundant, `publish!`'s assertion among the candidates (C13)?
- Do the spec, D-537 and the code say the same thing? Does any sentence
  in the spec, the companions or a docstring still say that a reader
  recovers the type, or that the handle has two parameters?
- Revert each change of behaviour alone and name a mutant no test catches.

It runs the gate on the Julia floor of `Project.toml`.

## The cold review

The reviewer found the increment sound. Its gate passes at `86ebe710` with
13 666 assertions and the examples with 344, the battery and
`comment_check.jl` pass, and no path builds a mismatched simulation. Its
probes, its mutants and its notes are in `review/`. Nine findings:

1. Nothing pins that a mismatched pair cannot be built. With the inner
   constructor deleted Julia's default ones return, and the routed files
   stay green.
2. The positional `Simulation(model, control, run)` skips the claim, the
   consistency check and the check of `join_timeout`. A second simulation
   built so shares a claimed model. The base's default constructor allowed
   the same.
3. §12.6's new paragraph stands between "four fields" and "one of the
   four".
4. "The one constructor" in §12.6 and in D-537 reads as if `Simulation` had
   one method.
5. D-537 says that `Simulation{M}` keeps the meaning D-534 gave it, and
   D-534 does not mention the parameter.
6. D-537 cites §9.8 for a pool that the spec does not hold, and spells a
   rejected assertion with names that exist nowhere.
7. The pending bullet cited D-534 alone. Its stage was already brought up
   to date in `35008473`.
8. Five small defects of prose in the docs. Among them, D-537 gives the
   80 B of a gather as general, and a handle with one read allocates 16 B
   on the base.
9. `check_device` refuses a `loop` narrowed on the handle's second
   parameter, the reads, as `:no_loop`. It looks the method up on
   `DeviceHandle{typeof(b)}`. The base does the same.

Of its seven mutants one is red, one is finding 1, and five survive as
equivalent or neutral: the table's type as the handle's second parameter,
an abstract assertion back in `_stop_hit`, the barrier restored, `publish!`
without its assertion, and the wait's record without its `max`.

**The coordinator's rulings on the findings**, for the user's review:

- **C14. The checks and the claim move into the inner constructor**
  (finding 2). `Simulation(model; join_timeout)` becomes the one method
  that builds a simulation, so none is built around a model it has not
  claimed. The hole predates the increment, but the increment wrote the
  constructor by hand, and §12.6 says a model is claimed at construction
  and never shared. Rejected: the positional method left as it is, which
  the user may still prefer, since the base had the same.
- **C15. Findings 1, 3, 4, 5, 6 and 8 are fixed as the reviewer
  proposes.** Finding 5 withdraws the last sentence of C10: D-537 no longer
  attributes the parameter to D-534.
- **C16. Finding 9 is left alone and stays open.** It predates the
  increment and is a question of the device contract: either `attach!`
  checks against the handle's concrete type, or §11.6 rules that a `loop`
  narrows on the binding alone.
- The reviewer agrees with C4, C6, C8, C9, C11, C12 and C13. On C12 it
  names one lever not tried: a precompile workload that covers the table
  type with `Float64` leaves alone, if it does not already.

## The fix and its check

The fixer landed the eight fixes as `727b8ba1`, and reverted none.

- `Simulation(model; join_timeout)` is the inner constructor and the one
  method that builds a simulation. Its body is the keyword constructor's,
  ending in `new{M,ST}(…)`. The positional method is gone. The docstring
  sits on a bare signature outside the struct, `Simulation(::Model{Float64})`,
  which keeps the struct short.
- `test_dataplane.jl` gains two assertions: every method of `Simulation`
  takes one argument, and `Simulation{M,ST}` has no method. Both turn red
  when Julia's default constructors return, and the first when a positional
  method is restored.
- D-537 gains C14 as a bundled ruling, with the positional method among the
  rejected. §12.6 states it in bold.
- The gate passes with 13 668 assertions, the review's 13 666 and the two
  new ones. The examples pass with 344, and the battery and the docs build
  pass.

The reviewer then checked the delta and rejected no fix.

- The old and the new constructor differ in the signature and the last
  statement alone, so the diagnostics and the claim's place are the same.
  Its probe that shared a claimed model is now a `MethodError`.
- Its mutants on the fix: the default constructors back, red at both new
  assertions. A positional method restored, red at the first. The claim
  dropped, red at five assertions of `test_lifecycle.jl`.
- One survivor, accepted: the claim moved after `new`. The order matters
  only when two tasks race for one model, and no test forces that race
  without timing. The base did not pin it either.
- The API page shows the struct's docstring and not the constructor's, at
  the base and at the fix alike. `?Simulation` and the two docstring tools
  see both as before.

## The user's review, 2026-12-18

- **Accepted:** C1 to C15. On C13 the user agreed that `publish!` keeps its
  assertion. It is neutral for allocation, and step 2 rewrites the stretch.
- **C16 is ruled as D-538.** A device's `loop` narrows its handle on the
  binding's type alone, and `check_device` does not change. The reads' type
  and the table's stay the framework's. The ruling is `14835470`, with a
  sentence in §11.6, and `loop`'s docstring states it as `8ccdd47c`. No test
  pins the refusal of a `loop` narrowed on the reads.
- **The API page shows the constructors' docstrings.** `docs/src/api.md`
  lists `Simulation(::Model{Float64})` and `Group(::Any)`, as `4818cac7` and
  `84f58dff`. A bare name in a `@docs` block matches the type's docstring
  alone. A scan of the module's docstrings found these two exported names
  and no other.
- **`ModelState.table` stays abstract.** A `ModelState` is restored once a
  call, by `restore!`, `trim!` and `linearize`, and its stores and its
  stepper are untyped too.
- **The wait's second heartbeat stays.** It marks that the device woke, and
  it costs one `time()` and one atomic store on the device's task.

## Open for the user

- **§12.6's bold ruling** could read "Every form of the constructor runs
  its checks and claims the model", the reviewer's suggestion. The
  coordinator recommends it.
- **The `:no_loop` message** says that the device defines no `loop`, also
  where it has one narrowed on the reads. It could state D-538's rule. That
  is a change in `src/diagnostics.jl`, which routes the gate.
- **The precompile workload** could cover the table type with `Float64`
  leaves alone, if it does not already (C12). Dropped unless the user
  wants it.
- The reviewer's comment on the bare signature is not taken. The API page
  now asks for that docstring by its signature, so deleting the line fails
  the docs build.
- The gate on the final tip, the user's diff-verification and the push.
  Then the bullet's retirement and the scratch.
