# Notes: signals are bits types, the code half

The record of the increment that conforms the code to D-518. Drafted at
`4a7e0a23`. The prototype is the scratch worktree
`../Redstone.jl-worktrees/bits_only_signals/wt`, its probes, briefs and the
prototypers' notes beside it in `probes/`.

## Coordination

On 2026-12-14 the user ruled that the session sweeping `src/` comments
(brief at `design/reports/20261214_comment_cleanup/brief.md`) sweeps all of
`src/` first, this patch's files included, and that the patch is rebased
onto the swept tip. The comments the patch adds or touches meet the
"Comments" section of `design/rules/code_rules.md` (`c6b30486`).

The rebase commits the patch on a scratch branch at `4a7e0a23` and rebases
it onto the tip that session names. A comment conflict resolves by three
rules. A comment the patch deletes goes. A comment the patch rewrites keeps
the patch's text. A comment the patch leaves alone keeps the sweep's text.
Each resolved `src/` file, comments and docstrings stripped, must parse to
the same syntax tree as the prototype's, and a grep for the retired names
(`_opaque`, `opaque_position`, `:handle_at_root`, `:opaque_leaf`, D-237,
D-243, D-264, D-344, D-513, D-514) finds no stale comment.

## Rulings

D-519 carries the three below in the log. This file keeps when each was
ruled and what decided it.

- **R5, `u_types` entries (2026-12-14).** Placement tests every `u_types`
  entry, wired or a root input. A concrete entry answers to every cause, and
  an abstract one, a bound under D-078, is refused only when it subtypes
  `Function`. Reason: §8.2 already said a type that is not isbits, met in an
  entry of either contract, is `IllegalPortType`. The code tested an input
  entry only at a root input, so a wired entry was refused at the wrong
  site. The structure step was rejected, since the failure descriptor would
  lose its faces. The user asked for the cost first, and the probe
  (`r5_cost.jl`, to be kept with the record) read under 1 µs warm per tree
  against a warm build of 1.3 to 1.8 ms. A first call pays 7 to 23 ms of
  compile for a type the process never walked, and nothing for an entry
  wired to a port of its own type.
- **R6, the store rule (2026-12-14).** The store check shares the port
  predicate: an `s` or `m` store field is refused by the same causes as a
  port type, and `IllegalStoreField` reports the cause. Reason: §7.3 says
  stores and signals follow one rule, so that a mode returned from
  `y_state` publishes. An isbits closure or a `Char` in a store, which
  `isbits` alone admits, would be refused at the port.
- **R8, a self-referential immutable struct (2026-12-14).** The walk guards
  its path and refuses a type that recurs on it by a seventh cause,
  `:recursive`. Reason: before D-518 such a type was one opaque leaf; now
  the walk recurses without end and the build dies on a stack overflow
  with no location. Folding it into `:mutable` gives the wrong remedy.

D-520 carries R12 and the bound check's order. The user ratified the rest
on 2026-12-14, with each recommendation as taken.

- **R1 to R4, R7, R9 and R10, as the prototype took them.** The six
  causes are tested in order at each type before the walk descends.
  `:big_real` is reserved for a concrete `Real`, so an abstract `Real`
  field is `:not_concrete`. A mutable `Real` is `:big_real` and a mutable
  callable `:function`, as the order gives. An abstract or `Union`
  `y_types` entry is `:not_concrete` at position `""`. The enum block's
  start is factored into `initial_blocks` so a test can see it, since the
  seed overwrites every cell inside `compile`. The docstrings of `y_types`
  and `Constant` state the refusal. `_walking_leaf`'s second arm is live
  (`p02_walking_leaf.jl`) and takes a pin.
- **R11, a crash in the walk clause.** Since the opaque leaf went, a
  struct with a `Union` field walked into a `Pinned` entry made
  `leaf_types` throw inside the structure step. `_walking_leaf` returns
  `nothing` on a type the causes refuse, and placement names the cause. A
  fix, not a ruling, so no entry.
- **R12, a refused root input reported once (D-520).** It is reported at
  each consumer's entry, site `:face`, and not again at `:root_input`.
  Reason: its type is its consumers' declaration, so a second report names
  the same fault twice.
- **The bound check defers to the causes (D-520).** An unpinned
  `SizedVector` over a `Vector` was refused as `:scalar_bound`, whose
  message offers `Pinned`, and the pinned entry then met `:mutable`. Now
  the cause is reported at the structure step. The prototype has not
  implemented this yet.
- **§8.2's `Table` example.** It walked and built (`p02`), so it no longer
  showed a bound refusing. The docs commit drops it and keeps the
  `AbstractFloat` case. Editorial, no entry.
