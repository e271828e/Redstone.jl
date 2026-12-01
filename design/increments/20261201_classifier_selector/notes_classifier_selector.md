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

- The amendment lands with the commit that adds this file: §13.8, D-491,
  the annotations on D-349, D-343 and D-012, and `../../pending.md`. The
  user approved its wording, and the sentence on what a member's trace
  covers with ruling 7.
- The code is prototyped and not landed. The prototype's worktree is
  `../Redstone.jl-worktrees/classifier_selector`, with its probes and the
  prototyper's notes in
  `../Redstone.jl-worktrees/classifier_selector_probes/`. It started from
  the report's `probes/g04_cure_tracer.patch` and
  `probes/g04_red_tests.patch` at `772b4fde`, passed the gate there with
  rulings 1 to 7 applied, 11329 of 11329, and is being moved to master's
  tip `4abf785c` with ruling 8.
- The tutorial's increment 4 landed first, as `847a50ae`, so the pin on
  chapter 9's bypassed cycle, `probes/g04_red_test_examples.diff` in the
  report's folder, lands with this increment's code.
- Next: the record's sections in this file, shown to the user; the code
  commit; the cold review.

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

## 3. Outside the increment

- A face on the loop of `NamedTuple` type, or of a struct with no
  zero-argument constructor, ships the whole cluster unclassified, before
  and after the cure: the classifier makes the face's value with
  `probe_value`, whose default calls the type's zero-argument constructor.
  The prototyper's probe is `b6_tuple_on_loop.jl`. It takes a bullet of its
  own in `../../pending.md`, committed with the amendment.
