# The inbound periphery, from the ground up

*A companion explainer, not normative text. The ground truth is
`design.md` [§11.3][s11-3] (root inputs, claims, the roster freeze, the harness cell), [§11.4][s11-4] (staging and the
drain), [§11.7][s11-7] (GUI write path) and decision [D-044][d-044], [D-093][d-093], [D-096][d-096], [D-106][d-106], [D-174][d-174], [D-176][d-176], [D-177][d-177]. Written
2026-07-31 after the round-3 write-surface settlement; rewritten 2026-08-01 for the roster freeze
([D-106][d-106]–[D-107][d-107]) and 2026-08-11 for the surface unification ([D-174][d-174]–[D-177][d-177]: the GUI as an ordinary
enumerated writer, the harness writer as the sole derived surface, uniform sparse trace records,
declared binding traits). If this document and the design document ever disagree, the design
document wins.*

Everything in [§11.3][s11-3]–[§11.4][s11-4] answers one question: **how do things outside the loop
feed values into a simulation that owns its data exclusively?** FlightCore's
answer was a lock around the live model. This design's answer is a small
pipeline of immutable handoffs, configured entirely while the simulation is
stopped and frozen for the duration of each run. Each concept below names one
station of that pipeline; they are introduced in dependency order, each with a
code shape, then one step runs end to end, and the write-surface rule closes
the story.

## 1. Root inputs and faces: *what* can be written

The root component exports input faces ([§8.6][s8-6]) — named, typed inputs that no
component inside the model produces. Say our aircraft's root exports four:

```julia
input_faces(world)  # ["throttle", "elevator", "flaps", "brake"] — all Float64 here
```

A **root input** is the storage backing one such face: a source cell of
the signal table. "Root input" is reserved for exactly these. Conceptually:

```julia
# inside the Simulation, part of the signal table the loop owns:
inputs = (throttle = 0.62, elevator = -0.03, flaps = 0.0, brake = 0.0)
```

Two rules give root inputs their character. They are **constants within a step**:
the sweep reads them like any other signal, and nothing may change them
between the step's start and its end, at a `t*` included. And they are **the only thing the periphery
may write** — the entire outside world (joysticks, network peers, GUI, your
REPL) influences the model *only* by proposing new root-input values. The write
side addresses them by face *name* (`"throttle"`), never by structural path —
the root contract is the vocabulary. (The read side is different: snapshot
consumers address table cells by path or face, [§11.2][s11-2]/[§14.4][s14-4].)

## 2. The roster, attaching, claiming: *who* may write

The **roster** is the registry of attached devices, and the first thing to
know about it is *when* it can change: **only while no run is open**
(`built` or `stopped` — never `initialized` or `running`, and pause is
inside a run). `attach!` and `detach!` are configuration operations in
the same family as `init!` and trim; a run begins by reading the roster
once, as a plain immutable value, and nothing about it moves until the run
ends. One entry per device:

```julia
struct RosterEntry
    dev::AbstractDevice       # the device instance
    id::Int                   # never reused within a simulation
    required::Bool            # whether the device's departure stops the run
    handle::Any               # the device's handle: its binding and its writer (section 3)
end
```

**Attaching** (`attach!(sim, device, binding)`) is: admit through [§11.3][s11-3]'s
two-part ordered check — **identity** (`AlreadyAttached`), **claims** (face
names against the root contract, unknown face → `AttachUnknownFace`, then face
exclusivity, `ClaimConflict`) — ordered so a
`ClaimConflict` always names two *distinct* devices, then compile the staging shape
([section 3](#3-batches-and-staging-cells-how-a-write-is-proposed)), add the entry.
A **claim** is exclusive ownership of a face: one writer per root input at any
time, and `detach!` releases the claims. The claim set comes from the
**binding**, by one of two routes — *returned*, the declarative table that
also drives the mapping, or *computed*, when the binding declares
`is_greedy`:

```julia
joystick_binding = TableBinding(stick_y  = (face = "elevator", expo = 0.6),
                                throttle = (face = "throttle",))
# ⇒ claims = ("elevator", "throttle")           # returned: enumerated by the table

is_greedy(::StandardGUIBinding) = true
# ⇒ claims = every root-input face not already claimed, computed at attach
```

Past that point nothing can tell the two apart: the complement is disjoint
from every incumbent claim by construction, so it validates for exclusivity
like any other claim and gets the same schema, cell, drain and trace
([§11.3][s11-3]). A second greedy binding attached afterwards finds nothing left
and stakes the empty claim — legal, and reported as `EmptyGreedyClaim`.

Because the roster is frozen per run, so is the **partition of the face set**
it induces: every face is either claimed by exactly one device or belongs to
the harness remainder ([section 5](#5-two-modes-of-use-not-more-machinery)), and that partition is a static,
printable fact of the run — who writes what, decided before the first step.

One consequence is deliberate and worth stating early: **device death is not
detach**. A task that crashes, returns voluntarily, or loses its hardware
mid-run simply stops filling its cell; the [§12.2][s12-2] heartbeat reports the death
by name, and the entry — claims included — persists to run end. A device attached
as `required`, as by default, stops the run there. With `required = false` the run
goes on. The orphaned root inputs hold their last-drained values, and the GUI
renders the fact where the user is looking ("claimed by `T16000M` — task dead", [§11.7][s11-7]). Recovery is
between runs: stop, `detach!`, then `init!` for a fresh trajectory or
`replay!`-to-end + `run!` to continue the interrupted one ([§12.7][s12-7]).

## 3. Batches and staging cells: *how* a write is proposed

Nobody outside the loop ever assigns a root input. Instead, a writer produces a
**batch** and deposits it in its **staging cell**. The cell is part of the
writer that the device's handle holds. Each writer has two batches, one that
stagers fill and one that the loop took last, and a word that says whether the
first is empty, pending or busy ([D-558][d-558]):

```julia
struct Batch
    staged::Vector{Any}       # position → a typed box for the root input's declared type
    touched::Vector{Bool}     # position → staged since the last take
end

mutable struct Writer         # the fields of this story
    const faces::Vector{Symbol}    # position → face name: the schema
    @atomic word::UInt8            # empty, pending or busy
    pending::Batch                 # the batch stagers fill
    taken::Batch                   # the batch the loop took last
    ...
end
```

The batch's shape is **fixed at attach**, a position per face of the writer's
surface. Untouched positions keep an old value that nobody reads. Authors never
build a batch by hand. `map_input` returns sparse face ⇒ value pairs, and
`stage!` places them by the writer's schema:

```julia
map_input(datum, binding(handle))   # ⇒ ("throttle" => 0.70, "elevator" => -0.05)
# stage! places them by the schema, faces = [:elevator, :throttle]:
#   staged  = [-0.05, 0.70], each in its box
#   touched = [true, true]          # false where nothing was staged
```

**Staging** is depositing that batch into your own cell. It happens at any
wall-clock moment, on the device's own task, and touches nothing the loop is
using. Staging three times between two drains leaves one batch. Each incoming
write **merges** into the pending batch at its position, where the newest value
wins, and every other position keeps what it holds. Merge is the only
policy because it is always correct: for a *complete* writer (a joystick: full
write-set every poll) merge and overwrite are provably the same operation,
while for a *sparse* writer (the GUI: only what the user touched) overwrite
would silently lose the untouched pending edits. Staged values are **levels,
never deltas** (`press_count = 17`, never `presses += 1`): levels are
idempotent and survive coalescing.

## 4. The drain: *when* proposals become root-input values

At the start of each step, and only there, the loop takes each cell's batch and
applies it, in attachment order (the harness cell last,
[section 5](#5-two-modes-of-use-not-more-machinery)). A sketch of `drain!`:

```julia
for (i, writer) in enumerate(writers)            # a step's start, loop task
    _take_batch!(writer, false) || continue      # swaps the two batches, or nothing staged
    trc === nothing || _record!(trc, i, writer, t)   # the batch, under the drain's clock
    for k in eachindex(writer.taken.touched)     # no checks, see section 6
        writer.taken.touched[k] && _write_input!(writer.ports[k], writer.taken.staged[k])
    end
end
```

The loop never waits for a writer. A stage still in flight at that moment counts
as nothing staged, and its batch lands at the next step's start.

Note what is *absent*: the drain validates nothing. Every check ran at
staging ([section 6](#6-the-write-surface-rule-d-044-d-106-and-d-174)), so the drain is pure application — and since the roster is a
fixed value for the run, no name is resolved at a step's start.

**Draining** is that swap-and-apply. It is the single point where the
periphery's proposals become the step's root-input constants, and everything after
it — the sweep, the boundaries, the published snapshot — is a pure function
of the drained batches. That purity is what makes the **input trace** a complete
record. It holds the sequence of drained batches, each with its writer and the
time of its drain, beside the header's initial state and root-input values and
the per-writer schemas ([D-584][d-584]). A replay applies each batch at the first step's
start that has reached its time, and an identical build gets a bit-identical
trajectory.
One retention detail ([D-176][d-176]): **every** drained batch is recorded as sparse
(position ⇒ value) pairs against the writer's schema, so
trace size tracks information rather than surface width and every consumer
meets one record format; replay converts back once, up front, off the loop
([§12.7][s12-7]).

## 5. Two modes of use, not more machinery

The one mechanism above is used in two sanctioned ways, and neither adds
machinery:

- **The claimed mode**: enumerate faces in your binding — or declare
  `is_greedy` and let the framework enumerate the remainder for you — claim
  them at attach, own them exclusively. The joystick lives here; so does the
  GUI ([§11.7][s11-7]), which is an ordinary claimed writer whose claim happens to
  be computed, and so do several interactive front ends at once when their
  claims are explicit and disjoint (a web console on the autopilot faces, a
  local GUI on the stick faces).
- **The harness writer**: the framework-owned task-free entry point
  `stage!(sim, "face" => value, ...)` and its always-present cell
  ([§11.3][s11-3]). This is the design's one **derived** surface — the unclaimed
  remainder of the run's partition, the complement of the union of all
  claims, computed rather than staked and every bit as static for the run as
  a claim set. It has its own writer over that set, built again at each
  stopped-sim `attach!`/`detach!`, and nobody
  declares residency in it: it belongs to whoever is holding the REPL.

The one sequencing rule: the harness cell drains **last**. With every surface
disjoint the order is unobservable, so this is a convention that keeps traces
reading the same way, not an arbitration policy.

## 6. The write-surface rule (D-044, D-106 and D-174)

**Every writer has a write surface, and staging enforces it**: a batch entry
reaches a root input iff the named face is inside the writer's surface; anything
else is rejected in `stage!`'s normalization, on the writer's own task. A
device's rejection is a runtime warning. The harness writer refuses at its
caller a face that names no root input and a pair that does not name its root
input's declared type ([D-492][d-492], [D-494][d-494], [D-546][d-546]), and a
write of that type to a claimed face is the recorded warning. A device's
surface is its claim set, however that set was acquired; the harness writer's is
the derived remainder — and under the roster freeze both are static per run,
which is why staging can be the *only* enforcement point: there is no fact left
that only the drain could know. Two warning kinds cover the violations:

- `OutOfClaimEntry` — a device-surface violation: the face has no position in
  the writer's schema. A harness face that names no root input is refused at
  the caller instead ([D-492][d-492]). Face, discarded value, the claim set
  (plus the incumbent's id when the face is claimed elsewhere). The cell the
  warning lands in names the writer, never the payload.
  "Your peer drifted from your binding." The GUI's out-of-surface writes are
  this kind too, its claim being an ordinary one — though its widgets cannot
  produce them, since liveness renders out-of-claim root inputs read-only.
- `ClaimedFaceEntry` — a harness-writer violation, and only that:
  `stage!` named a face some device claims in this run's partition. Face,
  incumbent device id, discarded value.

Worked illustration: attach a UDP telecommand peer whose binding enumerates
`("brake",)`; its remote peer sends `{"flaps": 0.5}` — a face it never
enumerated, currently unclaimed. `map_input` dutifully produces
`("flaps" => 0.5,)`, and `stage!`'s normalization rejects it on the spot:
`flaps` has no position in the peer's schema → `OutOfClaimEntry`, attributed
to the device whose mapping drifted, before the value ever nears the loop.

The GUI is therefore not an exception: one device contract ([§11.6][s11-6]), one
claim mechanism with two claim *sources*, one staging rule, one checkless
drain. Opportunistic writing by autonomous devices does not exist — a device
that wants a face enumerates it, and greediness is an explicit declaration —
so cross-writer races on one root input
structurally cannot arise: every claim is exclusive whatever its source, the
unclaimed remainder admits only the harness, and drain order is a diagnostic
fact, not an arbitration policy.

`stage!` works while stopped, so a pending harness batch may predate an
`attach!` that reshapes the unclaimed set. The attach drops it with the old
cell, as the next door would have, so every run starts with empty cells
matching the run's schemas. The enumeration's other enforcement point is `attach!` itself
(`AttachUnknownFace`, `ClaimConflict`); the frozen roster is what extends
its authority, unchanged, to every step of the run.

## 7. One step, end to end

Joystick attached while stopped (claims `throttle`, `elevator`); GUI
attached next under the greedy binding (claim computed at that instant:
`flaps`, `brake`); `run!` reads the roster; root inputs as above.

1. *While earlier steps run*: the joystick task polls at its own rate, runs
   `map_input` (deadzone, expo — pure, on the device task), and stages
   `("throttle" => 0.70, "elevator" => -0.05)` into the two positions of its
   batch. Three polls happen before the next drain, so the cell holds only
   the newest. You drag the flaps slider; the GUI stages `flaps = 1.0` into
   *its* cell, at the flaps position of its own claim's shape. The throttle
   slider renders read-only — its face is claimed by the joystick and so
   falls outside the GUI's own claim, a fact baked at run start.
2. *The step's start*: drain. Both cells swap and write — no checks, both
   surfaces were enforced at staging. Root inputs are now
   `(throttle = 0.70, elevator = -0.05, flaps = 1.0, brake = 0.0)`, frozen
   for the step. Both batches enter the trace in the one record format, under
   the step's start time —
   the joystick's as `(throttle ⇒ 0.70, elevator ⇒ -0.05)`, the GUI's as
   `(flaps ⇒ 1.0)`.
3. The integration runs against those constants; the boundary at the step's
   end completes; the snapshot publishes; the GUI's next render reads the snapshot and shows
   flaps at 1.0 — its own write, round-tripped, no model poking anywhere.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-044]: ../log.md#d-044--slot-exclusivity-and-the-write-surface-rule
[d-093]: ../log.md#d-093--spawn-device-tasks-per-run-not-per-attach
[d-096]: ../log.md#d-096--define-the-harness-writer-stagelateststep-duration
[d-106]: ../log.md#d-106--freeze-the-device-roster-for-the-duration-of-a-run
[d-107]: ../log.md#d-107--match-trace-record-density-to-batch-density-not-surface-width
[d-174]: ../log.md#d-174--re-class-the-gui-as-an-ordinary-enumerated-writer
[d-176]: ../log.md#d-176--unify-trace-retention-on-one-sparse-record-format
[d-177]: ../log.md#d-177--re-found-the-periphery-on-mandatory-roots-plus-declared-traits
[d-492]: ../log.md#d-492--the-harness-writer-refuses-at-its-caller-a-write-no-run-of-the-build-could-apply
[d-494]: ../log.md#d-494--the-harness-writer-judges-a-value-against-its-root-inputs-type-whoever-claims-the-face
[d-546]: ../log.md#d-546--stage-exact-types-alone-at-no-allocation-on-either-writer-and-withdraw-the-peek
[d-558]: ../log.md#d-558--stage-into-typed-boxes-in-two-batches-that-a-writer-swaps-with-every-writer-one-record
[d-584]: ../log.md#d-584--key-the-trace-by-the-time-of-the-drain-and-carry-the-last-drain-in-a-checkpoint
[s11-2]: ../design.md#112-outbound-snapshot-publication
[s11-3]: ../design.md#113-inbound-root-inputs-claims-and-the-frozen-roster
[s11-4]: ../design.md#114-inbound-per-device-staging-representation-and-the-drain
[s11-6]: ../design.md#116-devices-one-authoring-contract-no-taxonomy
[s11-7]: ../design.md#117-the-gui-write-path-port-resolution-and-the-staging-contract
[s12-2]: ../design.md#122-loop-scheduling-wait-primitive-yields-thread-budget
[s12-7]: ../design.md#127-replay-the-trace-re-drives-the-ordinary-loop
[s14-4]: ../design.md#144-applying-a-resolved-condition-and-the-read-selectors
[s8-6]: ../design.md#86-paths-wiring-and-faces
