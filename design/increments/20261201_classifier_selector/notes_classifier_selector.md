# Notes: the cycle classifier under a selector

The increment that makes the cycle classifier trace a member once per
value of each selector it reads and unite the maps, so that a loop through
`Select`, through a `Switch` over a vector or through a user's own branch
on a `Bool` or an enum is no longer classed `:artificial` by the arm the
probe point takes. The item is the bullet "The cycle classifier under a
selector" of `../../pending.md`. The finding, the reach and the options
are `../../reports/20261201_limit_cycle_and_select_verdict/report.md`,
finding 2, and the user accepted its option A on 2026-12-01. This file
holds the rulings with their reasons and the state reached. When the
prototype settles it becomes the increment's record.

## 1. The state on 2026-12-01

- The amendment is landed and pushed as `88f7ef76`: §13.8, D-491, the
  annotations on D-349, D-343 and D-012, and `../../pending.md`. Another
  session's push carried it.
- The code lands with the commit that follows `f45fd577`, which holds
  ruling 9's sentences. The prototype is the implementation, so this
  file is the increment's record and no brief is written. A high-tier
  agent prototyped it in `../Redstone.jl-worktrees/classifier_selector`,
  from the report's `probes/g04_cure_tracer.patch` and
  `probes/g04_red_tests.patch`, with rulings 1 to 8 applied. Its patch is
  `classifier_selector_tip.patch` beside this file. Its probes, its mutant
  scripts and its own notes are in `probes/` here.
- The coordinator ran no gate on the real tree. The patch was gated in
  the prototype's worktree at `4abf785c`, no file under `src/`, `test/`
  or `examples/` moved between that commit and the code's, and the real
  tree's diff was compared with the patch line by line before the commit.
- The tutorial's increment 4 landed first, as `847a50ae`, so the pin on
  chapter 9's bypassed cycle is in the patch.
- The cold review ran on `c2fefa78`, its fixes landed as `e1d60c3b`, and
  the reviewer verified the delta. Section 11 is its record. The
  increment is closed. The user asked for the push, and master went to
  the remote at `e91a9278` on 2026-12-01. The scratch is cleared: the
  four worktrees and the three probe folders of this increment under
  `../Redstone.jl-worktrees/`. What the record rests on is in `probes/`,
  `review/` and `fix/` here.

## 2. The user's rulings

Each is the user's, made in conversation on 2026-12-01, with the reason
given at the time.

1. **A branch on the component's own mode is covered.** A selector is a
   `Bool` or enum leaf among the member's inputs or in its mode store, as
   the prototype has it. The alternative covered inputs alone. Reasons:
   §3.1 gives mode logic two factorings, an internal mode and an external
   FSM feeding the mode through a port, and the two must read alike; a
   condition may set a mode before a run, so a verdict tied to `m_init`'s
   value speaks for one condition while the build serves all; and uniting
   maps only adds hops, so a verdict can move from artificial to real and
   never the reverse. The cost accepted: the tracer evaluates `y_direct`
   under mode values the component may never reach, so a loop artificial
   under every reachable mode can read real, and inputs and modes share
   the cap of 64 combinations.
2. **The message qualifies an artificial verdict's globally traced dead
   hops, and a real verdict drops "exactly".** Each such hop takes the
   clause "(on the branches taken at the build's probe; if a branch on a
   number, the state or the time routes it, the loop is real)", shaped
   like the one a sampled hop carries today. A real verdict says "traced
   from their code" where it said "checked exactly from their code", and
   its dead chords take no clause. The alternatives were to leave the
   text, with the spec's caveat alone carrying the limit; to qualify once
   per message; and the prototyper's, a closing sentence that names the
   third exit and repeats the whole remedy, which nearly doubles the
   message. Reasons: the wrong remedy is the harm and it arises only on
   an artificial verdict; the amendment rewrites D-349's "exact in one
   evaluation", so the message stops saying "exactly" in the same
   increment; and the clause carries the consequence, that the loop is
   real, without the remedy's text. "The build's probe" is the phrase
   `UserCodeFraming`'s message already uses. The cost accepted: every
   artificial message grows, the correct one for `PID` with hold and
   tracking included.
3. **A member whose evaluation throws traces structurally**, under any
   combination, the probe point's own included. The rule replaces
   §13.8's sentence that shipped the cluster unclassified, and D-012
   takes an annotation. The user first ruled for the prototype's reading,
   unclassified, and moved on the prototyper's probe `b7_modes.jl`: an
   arm that relies on its mode's invariant, as
   `m.saturated ? sqrt(x.q - 1.0) * u.a : u.b` does with `q ≥ 1`, throws
   when the classifier runs it at the probe point's state, and the
   cluster lost a verdict that was correct, real through `b`. With modes
   covered that shape is ordinary. Reasons: structure alone is sound,
   every hop assumed alive; a member already degrades from the global
   tracer to sampled states to structure, and one member's failure
   taking the whole cluster's verdict was the odd case; the other
   members keep their maps; and it is one rule for one event. The
   alternatives were the cluster unclassified, and the member structural
   only under a combination the probe point does not take, which keeps
   two rules. A skipped combination can drop a live hop. The
   unclassified form stays as the guard for a failure outside a member's
   trace.
4. **The spec coins no term for such a leaf, and the code drops the word
   "selector".** The report and the patch call a `Bool` or enum leaf a
   stage routes by a selector, and the glossary gives that word to the
   read-selector family. The amendment says that the member is traced
   once per combination of the values of its `Bool` and enum leaves,
   among its inputs and its modes. Reason: the tracer never knows whether
   a stage branches on a leaf, only that the leaf's type has few values,
   so the plain statement is also the exact one. The helpers' names are
   the prototyper's, under `../../rules/code_rules.md`. The bullet of
   `../../pending.md` and this folder keep the word as a title until the
   bullet retires.
5. **The cap is 65,536 combinations**, past which the member traces
   structurally. The report had 64, borrowed from the face bitmask, which
   has no tie to this count. The user asked for a much higher figure than
   the coordinator's first 1,024, a refused build's milliseconds being
   nothing. The cap must exist, since thirty `Bool` leaves make a billion
   evaluations, and it must be a count, since a time budget would make
   the verdict depend on the machine. 65,536 admits 16 `Bool` leaves. The
   coordinator recommended it and the user has not confirmed the figure
   in so many words: it stands in the draft the user sees, with the
   prototyper's timing of the heaviest stage in the repository.
6. **The verdict speaks for the member's code, whatever feeds the leaf.**
   A `Switch` whose `select` comes from `Constant(false)` reads real
   through the arm it never picks. The classifier evaluates each member
   in isolation and tries every value. The alternative held the leaf at
   its probe value when its producer is constant, which needs a way to
   know that a producer never changes. The reading is safe: the build
   refuses the cycle on structure alone, so only the remedy's text is at
   stake. The coordinator put it to the user as a reading and the user
   raised no objection; the draft marks the sentence.
7. **A member's catch reaches its whole trace**: its declarations at the
   tracer's scalar, the values the classifier makes for its faces, every
   evaluation and the sampled fallback. The prototyper's reading, ratified.
   The alternative caught the evaluations alone, and a throw while a
   face's value is made would still ship the whole cluster unclassified.
   Reason: one fate for every failure that belongs to one member. The
   spec's paragraph on a throwing member gains one sentence saying what a
   member's trace covers.
8. **Both of the classifier's catches rethrow an interrupt.** The outer
   catch swallowed every exception but an internal invariant before this
   increment, `InterruptException` included, and the member's catch copied
   it. Classification took about a millisecond then, and at the cap it
   can take seconds, so the window is now real: an interrupt would make a
   member structural and let the build carry on to its refusal. The
   alternative left the code and filed a pending note. A fixture whose
   `y_direct` throws `InterruptException` pins it with no real signal.
9. **The spec and the 1.15 item name the classifier's interrupt.** The
   user asked whether an interrupt during a classification is handled as
   during a run, and whether the code will be found when Julia 1.15
   changes the delivery. It is handled as the build handles it, not the
   run: the user-code frame passes an `InterruptException` unwrapped
   (§13.2, `_passes_frame`), and the classifier now does the same, while
   it still swallows a `DiagnosticError`, which must not replace the
   cycle error. §13.8 gains a sentence tying the classifier to §13.2's
   rule, D-491 an annotation, and the bullet on the operator interrupt
   of `../../pending.md` names the build's sites, which its reports do
   not cover. A shared predicate was not taken: it would be a second
   spelling beside the 14 literal tests in `src/`, and the 1.15 work is
   where one name belongs.
10. **The clause names what was tried, not what was not.** It reads "(on
    the branches taken at the build's probe; if a branch on a value other
    than a `Bool` or enum leaf routes it, the loop is real)", which
    replaces ruling 2's text. The cold review showed that a `Symbol`
    face, an opaque leaf and a `Bool` inside one are held at the probe
    too, so "a number, the state or the time" left out a cause, and a
    member that routes by `u.k === :auto` got a clause none of whose
    causes applied. A `Symbol` has no finite set of values, so wording is
    the only cure. The reviewer's "any other value" was shorter and did
    not say what "other" excludes. §13.8's two sentences change to match,
    and D-491 takes an annotation.
11. **A member traced on sampled states under any combination records
    sampled states**, and §13.8's paragraph on the source of a member's
    map says so. The code did it and no sentence stated it.

## 3. Outside the increment

- A face on the loop of `NamedTuple` type, or of a struct with no
  zero-argument constructor, ships the whole cluster unclassified, before
  and after the cure: the classifier makes the face's value with
  `probe_value`, whose default calls the type's zero-argument constructor.
  The prototyper's probe is `probes/b6_tuple_on_loop.jl`. Under ruling 3
  that member traces structurally and the loop reads real. The bullet "A
  structured face on a cycle leaves it unclassified" of `../../pending.md`
  holds the rest.

## 4. The shape built

Per file of `classifier_selector_tip.patch`, 11 files, 372 lines added and
82 removed.

- `src/tracer.jl`. A new part, "the `Bool` and enum leaves", holds
  `_is_bool_or_enum`, `_every_value` and `_substitute_leaves!`, which
  rebuilds a value with each such leaf replaced by the next value of a
  choice. `_member_inputs` makes a member's seeded inputs and reads its
  mode store. `_trace_direct` and `_trace_sampled` take the choice, and
  `_trace_direct` hands `y_direct` a fresh `Ref` of the substituted modes.
  `_trace_member` is new and is one member's whole trace: the tier and
  face-count test, the declarations at the tracer's scalar, the
  walking-leaf test, the count of combinations against 65,536 in
  `Float64`, one evaluation per combination with the sampled fallback on
  `Undecidable`, and the union. It returns the mode and a matrix of
  whether each hop holds. `_classify` calls it under a catch that makes
  the member structural, and both that catch and the outer guard rethrow
  an `InternalInvariant` and an `InterruptException`. The comment above
  the lifted functions and `_classify`'s docstring say structural where
  they said unclassified.
- `src/diagnostics.jl`. `message(d::AlgebraicCycle)` gives each dead hop
  of a globally traced member, on an artificial verdict, the clause of
  ruling 2. `_modes` says "traced from their code". The kind's docstring
  says when the classification is absent.
- `src/descriptor.json`. The `Cycle` description says the classification
  is absent when a failure outside the members' traces threw. No field
  changes.
- `test/fixtures.jl`. `FlagPick`, `ModePick`, `AllFlagsPick{N}`,
  `Command{T}` with `CommandPick` and `CommandPacker`, `ThrowingArm`,
  `InterruptingArm` and `Latched`.
- `test/test_build.jl`, `test/test_library.jl`, `test/test_diagnostics.jl`,
  `test/test_descriptor.jl`, `examples/test/test_longitudinal.jl`: the
  testsets of section 7.
- `design/code_map.md`, the `src/tracer.jl` entry, and
  `design/rules/code_rules.md`, the caveat on a cluster of discrete
  members.

## 5. Measurements

Every figure is the prototyper's, under the gate's flags with
`--check-bounds=yes`, on Julia 1.13.3.

- The gate at `4abf785c` with the patch: 11333 of 11333 in 11 min 33 s.
  The tip's baseline is 11297, and the patch adds 36: build 16, library
  17, descriptor 2, diagnostics 1. The `Dual` sweep covers 153 and skips
  63, the pinned count unchanged.
- The examples' runner at the tip with the patch: Longitudinal 340 of
  340, the tip's 339 plus the pin.
- The cap's pins, `probes/c1_cap_time.out`: `AllFlagsPick{16}` runs its
  65,536 evaluations in 1.07 s, 1.44 s on the first call, about 16 µs
  each. `AllFlagsPick{17}` goes structural in 0.17 s. The build file took
  about 3 s more in the gate.
- The heaviest continuous stage 2 in the library,
  `probes/c2_heavy_stage.out`: `LQRTracker` with hold and tracking at 12
  states, 6 inputs and 6 tracked outputs runs 64 combinations in 1.85 ms,
  at most 28.8 µs each with the build's fixed cost included. At the cap
  that is about 1.9 s, and about 15 s under the sampled fallback's eight
  evaluations. D-491's Rationale carries the two figures.
- A refused build with 64 combinations took 1.4 ms against 1.3 ms with 2,
  `probes/b1_cap_after.out`.

## 6. Readings the prototype took

Rulings 1 to 8 of section 2 settle the seams the prototyper raised. It
took three more readings in its last round, which no ruling covers and
the cold review weighs.

- The interrupt's pin is one test through the member's path, which pins
  both catches, since the member catch's rethrow is the only way a test
  reaches the guard's line. A test of the guard alone would need a
  fixture with state across calls.
- The unclassified form has no pin at the build. It is pinned at the
  descriptor on a hand-made carrier, and its message by the rendering row
  that was there. A fixture that throws on its second probe would need
  state across calls, and the `Dual` sweep would build it too.
- Chapter 9's testset title gains "real", since a testset's name states
  its property.

## 7. What the tests pin, by property

Each line gives the testset, its file, and the mutant that turns it red
with the count of failing assertions. The mutant scripts are
`probes/mutate.py`, `mutate2.py` and `mutate3.py` with their runners.

- "a member that picks an input by a `Bool` or an enum is traced under
  every value of it (§13.8)", `test_build.jl`. The cure reverted: 8, with
  the two library testsets below. Inputs only, the modes dropped: 2,
  `ModePick` here and `Latched` below.
- "a `Bool` inside a struct-valued face is traced under both its values
  (§13.8)", `test_build.jl`. Leaves read only at a value's top: 6, across
  this testset, the cap's and `ModePick`.
- "past 65,536 combinations of `Bool` and enum values a member traces
  structurally (§13.8)", `test_build.jl`. The cap doubled: 1, 17 flags
  traced `:global`. The cap halved: 1, 16 flags `:structural`.
- "a member whose trace throws traces structurally, and the others keep
  their maps (§13.8)", `test_build.jl`, three cases: a `TypedGain` pair,
  `ThrowingArm` beside `DerivativeFed` with the dead hop kept, and
  `Latched` through `b`. No member catch: 8, one of them
  `test_descriptor.jl`'s. The throwing combination skipped: 4.
- "an interrupt inside a member's trace leaves the build, never the
  verdict (§13.8)", `test_build.jl`. The member catch swallowing the
  interrupt: 1. The guard swallowing it: 1.
- "a loop through the input a switch is not picking is real (§5.4,
  §13.8)" and "a loop through an input a select is not picking is real
  (§5.4, §13.8)", `test_library.jl`. The cure reverted, as above. The
  first also pins ruling 6, a `Switch` fed by a constant.
- The rendering rows of `test_diagnostics.jl`. The global clause dropped:
  1. The clause added on a real verdict's chord: 1. "exactly" restored:
  3. A sampled hop taking the global clause: 1.
- The unclassified carrier at the descriptor, `test_descriptor.jl`.
- "chapter 9: the tracking wires without the delays close one real
  algebraic loop through both selects and both controllers (§5.4,
  §13.8)", `examples/test/test_longitudinal.jl`. The cure reverted: 2,
  with the four `Select` hops listed dead.

The pinned artificial verdict of the continuous `PID` with hold and
tracking stands, its `engaged` enumerated and `v` dead under both values.
The docstrings of `DiscretePID` and `DiscreteLQRTracker` on a cycle
classified real are true again, `probes/b4_docstrings_after.out`.

## 8. Bookkeeping

- The docs commit `88f7ef76`: `design/spec.md` §13.8, `design/log.md`
  D-491 with the annotations, `design/pending.md`.
- The code commit: the patch's eleven files, this file, the patch and
  `probes/`. `design/pending.md`'s bullet takes the stage reached.
- After the review and its fixes the bullet retires.
- `docs/src/tutorial/engage.md` prints chapter 6's two cycle messages
  live, and each changes in one phrase, "checked exactly" to "traced".
  No committed output holds the old text.

## 9. Out of scope

- A structured face on a cycle, the bullet of `../../pending.md` named in
  section 3.
- A branch on a number, the state or the time, which the trace follows at
  the probe point and the message now qualifies.
- A flag on the members whose evaluation decided a branch on an untagged
  value, rejected in D-491.

## 10. The cold review

An independent high-tier agent reviews the code commit with an open mind,
and an empty review is acceptable. Its charter:

- The gate on the Julia floor `Project.toml` declares, and the examples'
  runner.
- Each rule reverted alone on a scratch copy to show a test goes red: the
  enumeration, the modes, the nested leaves, the cap, the member catch,
  each interrupt line, each wording clause. A surviving mutant is a
  missing test or a survivor named with its reason.
- The code against §13.8 as amended and D-491, sentence by sentence, and
  against `../../rules/code_rules.md`, the naming rules included.
- Probes of its own outside the tree: a sampled member with a `Bool`
  leaf, so that the fallback runs per combination; an enum with one
  instance; a member with no such leaf, which must trace as before; a
  `Bool` on a face inside the cluster; a mode store that is one bare
  `Bool`; a workspace or a stage-1 hand-down beside the substituted
  modes.
- The three readings of section 6.
- One item the coordinator already holds: the comment in `_trace_member`
  that still calls the global tracer "exact in one evaluation", which
  D-491 reworded.
- Every remaining statement of the old rules in `src/`, `test/`, `docs/`
  and the companions: one evaluation per member, and a cluster
  unclassified on a member's throw.

## 11. The review's record

An independent high-tier agent reviewed `c2fefa78` with the docs commits
`88f7ef76` and `f45fd577`. Its gate passed 11333 of 11333 and the examples
340 of 340, the record's figures. It found the code to do what §13.8 and
D-491 say in every case it probed, and ten things to fix. Its notes, its
probes and its two mutant harnesses are in `review/`; the fixer's notes,
driver and patch are in `fix/`.

Findings and their fate:

1. The clause's three causes left out a `Symbol`, an opaque leaf and a
   `Bool` inside one. The user ruled the wording, ruling 10; docs
   `33523832`, message and a build pin on a `Symbol` branch `e1d60c3b`.
2. Ruling 7's reach had no test. Pinned by an author's `probe_value`
   override with no method at the tracer's scalar, since the other
   session's `3a6d95ac` made the reviewer's `NamedTuple` face build.
3. The sampled fallback per combination had no test. Pinned in both
   orders of the sampled combination.
4. The `InternalInvariant` pass-through had no test in either catch.
   Pinned beside the interrupt.
5. `README.md` printed "checked exactly". Corrected. Section 8's sentence
   that no committed output held the old text was false when written.
6. The comment in `_trace_member` on "exact in one evaluation". Reworded.
7. The union, the substitution order of mixed leaves, and the hop through
   an untraceable face or port each let a mutant through. Three tests,
   which kill all four mutants.
8. A leaf with one value entered the product: 256 of them took 14 s for
   one combination. An enum of one instance now stays out of the
   combinations, 0.36 s for the same case.
9. Stale text in `_decide`'s docstring, a test comment and a testset's
   title. Corrected.
10. A member sampled under any combination records `:sampled`, stated
    nowhere. Ruling 11; §13.8 and the docstring.

The fix commit's gate passed 11357 of 11357 in the fixer's worktree at
`33523832`, 18 over the 11339 before it, and the examples 340 of 340. The
reviewer reran its mutants on the suite alone at `e1d60c3b`: every one
that had survived is red, and the routed subset passed 7038 of 7038.

Survivors, accepted:

- The one-valued filter reverted. The verdict is the same and only the
  cost differs, and a test may not fail by taking long.
- The count of combinations kept in `Int`. A test of it would hang
  rather than fail.
- The tier check dropped. The member's catch makes a discrete member
  structural anyway, so the mutant is equivalent.

Left as they are, the reviewer calling each defensible:

- The name `_is_bool_or_enum`, which is now false for an enum of one
  instance. Its docstring says so. A rename would also touch
  `../../code_map.md`.
- `GearPick` standing above the `Gear` enum it uses in
  `test/fixtures.jl`. Its bodies resolve at call time.

One defect the review met predates the increment and is filed in
`../../pending.md`: the classifier's outer guard swallows a diagnostic
thrown while the prefix is laid out.
