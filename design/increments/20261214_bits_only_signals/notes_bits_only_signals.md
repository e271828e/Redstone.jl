# Notes: signals are bits types, the code half

The record of the increment that conforms the code to D-518. Drafted at
`4a7e0a23`. The prototype is the scratch worktree
`../Redstone.jl-worktrees/bits_only_signals/wt`, its probes, briefs and the
prototypers' notes beside it in `probes/`.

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
  predicate: an `s` or `m` store field is refused by the same six causes as
  a port type, and `IllegalStoreField` reports the cause. Reason: §7.3 says
  stores and signals follow one rule, so that a mode returned from
  `y_state` publishes. An isbits closure or a `Char` in a store, which
  `isbits` alone admits, would be refused at the port. Needs §7.3 and
  Appendix C amended, docs commit first.
- **R8, a self-referential immutable struct (2026-12-14).** The walk guards
  its path and refuses a type that recurs on it by a seventh cause,
  `:recursive`. Reason: before D-518 such a type was one opaque leaf; now
  the walk recurses without end and the build dies on a stack overflow
  with no location. Folding it into `:mutable` gives the wrong remedy.
  Needs D-518, §4.3 and Appendix C amended, docs commit first.
