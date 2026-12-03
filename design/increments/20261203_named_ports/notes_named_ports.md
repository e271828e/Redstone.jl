# Notes: named ports on the junction and the unpack

The record of the change that lets a junction's inputs and an unpack's
outputs take names in place of a count, as in `Pack{Float64}(:h, :V)` and
`Unpack{Float64}(:δe, :δt)`. The user settled the shape in session on
2026-12-02 and ordered the work in three steps: the code with its tests, the
docstrings, and the records. Step 1 is built and landed. Steps 2 and 3 are
left, each for the user's approval. The user was away for step 1 and asked
for the findings and the decisions to be recorded for review, so this file
holds what the spec and the log do not carry yet: the rulings, the shape
built, the measurements, what the tests pin, the findings and what is left.
The item's bullet is in `../../pending.md`'s deviation list.

## 1. The state on 2026-12-03

- Step 1 was built in the scratch worktree
  `../Redstone.jl-worktrees/named_ports`, cut at `8441dd36`. It touches
  `src/library.jl`, `test/test_library.jl` and the library entry of
  `../../code_map.md`.
- The code is ahead of the spec. §6.2, §13.7 and D-311 still name a
  junction's inputs `in1` to `inN` alone, and the deviation bullet says so.
  No log entry is written. D-503 was the next free number on 2026-12-03.
- The docstrings of `Junction`, `SumJunction`, `Or`, `And`, `Pack` and
  `Unpack` are unchanged. Each is still true of the count form and silent on
  the names. Finding F6 lists what step 2 owes them.
- No agent built or reviewed the change. The user asked the session to build
  step 1 itself, so the pipeline of `../../rules/increment_rules.md` did not
  run. Whether a cold review follows is the user's call.

## 2. The rulings

The user's, made in session on 2026-12-02, each with its reason.

- **U1. The names live in the junction.** The third parameter of
  `Junction` is a count or a tuple of names, and `u_types` reads the names
  off it. The junction already owns the names of every N-to-1 component, so
  `SumJunction`, `Or` and `And` gain names with no code of their own.
  Rejected: a separate `NamedPack` beside `Pack`, a second mechanism for one
  problem; and `Pack` as its own struct with a count-or-names parameter,
  which fixed `Pack` alone and retired the fold D-311 gives it.
- **U2. `Pack`'s alias carries both the length and the names.**
  `Pack{V, N, P}` is `Junction{V, SVector{N, V}, P, typeof(pack)}`. An alias
  cannot compute the length of a names tuple, so the length is a parameter
  of its own and the constructors keep the two agreeing. The price is a
  type a hand can spell with the two disagreeing, which the build refuses as
  any wrong `Out`.
- **U3. A count goes in the braces and names go in the arguments.**
  `Pack{Float64, 2}()` and `Pack{Float64}(:h, :V)`, and likewise
  `SumJunction{V}(names...)`, `Or(names...)`, `And(names...)`,
  `Junction{In, Out}(f, names...)` and `Unpack{V}(names...)`. It is the one
  spelling `Pack` can offer cleanly, so the others follow it.
- **U4. The constructor refuses no name and a repeated name.**
- **U5. The constructor refuses a count below one.**
- **U6. `Unpack` takes the same choice on its outputs.**
- **U7. The code lands first**, then the docstrings, then the records, each
  step approved on its own. Step 1 is built in a worktree and lands after
  coordinating with the sessions `input-mark-handover` and `redstone-jl-98`.

The coordinator's, made while the user was away, for review.

- **C1. One generated helper resolves the names of both components.**
  `resolve_names(Val(prefix), Val(P))` numbers a count under the prefix,
  `in` or `out`, and returns a names tuple as it is. It replaces
  `unpack_names` and the plain `input_names` of the user's sketch.
  `Unpack` builds its names inside `y_feedthrough`, so they must be constants
  there, and one helper is one naming rule.
- **C2. One check serves both, in each struct's inner constructor.**
  `check_ports(owner, kind, P)` throws an `ArgumentError`, as `Fields` does.
  Every route to a junction ends in the full-parameter constructor, the
  aliases and both spellings included, so the inner constructor is the one
  place that catches them all. A parameter that is neither a count nor a
  tuple of symbols is refused there too, where it was a `MethodError` at the
  build.
- **C3. `Pack`'s braces refuse names.** `Pack{Float64, (:h, :V)}()` put the
  names in the vector's length, constructed, and failed at the build on a
  raw `TypeError` from StaticArrays (`probes/brace_pack.jl`). It now throws
  an `ArgumentError` that points to `Pack{V}(:a, :b)`. Rejected: making the
  brace form work, which goes through the meaningless type
  `SVector{(:h, :V), Float64}` and adds a second spelling U3 does not ask
  for.
- **C4. The braces of the other four accept names, unadvertised.**
  `SumJunction{V, (:a, :b)}()`, `Or{(:a, :b)}()`, `And{(:a, :b)}()`,
  `Junction{In, Out, (:a, :b)}(f)` and `Unpack{V, (:a, :b)}()` work, since
  the names sit in that parameter. The check covers them. Nothing documents
  the form, and step 2's docstrings would show the argument form alone.
  This leaves `Pack` the one alias whose braces refuse names, by C3.
- **C5. The struct parameters are renamed `P`**, on `Junction` and `Unpack`,
  since they no longer always hold a count. The aliases `SumJunction{V, N}`,
  `Or{N}` and `And{N}` keep `N` until step 2 settles their signature lines.
- **C6. The code lands ahead of the spec, with a deviation bullet.**
  `increment_rules.md` lands a doc amendment first. U7 orders the code
  first, so the commit adds the bullet `pending.md`'s deviation list asks
  for, and step 3 retires it.
- **C7. The code map's library entry is edited with the code.**
  `unpack_names` went and two helpers appeared, which the map's own rule
  makes an edit of the entry. Its citations wait for the log entry.

## 3. What the verification measured

All in the worktree, under the gate's flags.

- **Red first.** The new tests ran against the unchanged source:
  `library` read 3329 passed, 54 failed and 10 errored. Every failure and
  error was in the five testsets the change adds or extends.
- **The routed files** on the first cut of the patch: `library` 3640 of
  3640, `build` 500 of 500, `descriptor` 930 of 930, `precompile` 1 of 1.
- **The gate** on the first cut: 11446 of 11446 in 15m30s. On the final
  patch, with C3: 11452 of 11452 in 14m30s.
- **The examples**: 337 of 337 on the first cut, and 337 of 337 on the
  final patch.
- **Allocations.** The named round trip joins the stateless components'
  allocation testset, whose phase bodies and quiet boundaries read zero.
  A probe before the build measured a named pack and a named unpack against
  the counted ones in one model, and each pair allocated alike.
- **`Dual`.** The named pack, the named unpack and the named round trip
  each build under `(Float64, LinearizeDual)`, and the round trip
  linearizes to the identity.

## 4. The shape built

- `Junction{In, Out, P, F}`, `P` a count or a tuple of names. Its inner
  constructor calls `check_ports("Junction", "input", P)`.
  `Junction{In, Out}(f, port_names::Symbol...)` is the names form.
- `resolve_names(::Val{prefix}, ::Val{P})`, generated, and `check_ports`,
  three methods: a count, a tuple of one or more symbols, and anything else.
- `const Pack{V, N, P} = Junction{V, SVector{N, V}, P, typeof(pack)}`.
  `Pack{V, N}()` builds `Pack{V, N, N}` and refuses an `N` that is not an
  `Int`. `Pack{V}(port_names...)` builds
  `Pack{V, length(port_names), port_names}`.
- `SumJunction{V}(port_names...)`, `Or(port_names...)` and
  `And(port_names...)`, each one line over the alias's brace form.
- `Unpack{V, P}`, a struct with the same check on its outputs, and
  `Unpack{V}(port_names...)`. Its vector's length is the length of the
  resolved names.
- The size: `src/library.jl` 57 lines added and 16 removed, `test/test_library.jl`
  94 added and 3 removed.

## 5. What the tests pin

The mutants ran one at a time against `library`, in a second worktree, on
the first cut of the patch. The driver and its output are
`probes/mutants.py` and `probes/mutants.log`.

| Mutant | `library` | Testsets red |
|---|---|---|
| M1, a count of zero admitted | 14 of 3640 failed | the refusals |
| M2, a repeated name admitted | 16 failed | the refusals |
| M3, the junction's check dropped | 40 failed | the refusals |
| M4, the unpack's check dropped | 14 failed | the refusals |
| M5, names resolved as a count | 8 failed and 3 errored of 3586 | the junction's names, the named pack, the named unpack, the stateless allocations |
| M6, the pack's names reversed | 6 failed | the named pack, the named unpack's round trip |
| M7, the unpack's names reversed | 5 failed | the named unpack |
| M8, the fallback's message swapped for the count's | 11 failed | the refusals |

All eight died.

C3's refusal has no mutant run. Its three assertions fail without it, since
the brace form then constructs for a tuple and throws a `MethodError` or
the check's own message for the other two.

The testsets, all in `test/test_library.jl`:

- "names in place of a count name a junction's inputs, and the fold takes
  them in the names' order" pins the four name constructors, their types and
  the fold's order.
- "a junction and an unpack refuse a count below one, no name, a repeated
  name and a parameter that is neither, at construction" pins the check,
  each fault by a fragment of its own message, so one refusal cannot stand
  in for another, and C3.
- "a pack under names takes them as its inputs and packs in their order,
  the junction still" pins the type, the alias membership, the descriptor's
  `Pack` label, a run, the vector's order under swapped names, and the
  `UnknownPort` a wire to `in1` earns on a named pack.
- "an unpack under names takes them as its outputs, and a named round trip
  linearizes to the identity" pins the type, both contracts, the stage's
  return, a run and the linearization.
- The stateless allocation testset takes the named round trip.

## 6. The findings

- **F1. `Pack{V, N}` is no longer a concrete type.** It is a `UnionAll`
  over the names parameter. Calling it works as before, and
  `typeof(Pack{Float64, 2}())` is unchanged. A field or a `Vector` typed
  `Pack{Float64, 2}` would now be abstract. Nothing in `src/`, `test/`,
  `examples/` or `docs/` types anything so.
- **F2. A count below one constructed before and never built.**
  `SumJunction{Float64, 0}()` was refused by the build as
  `BundleFieldError`, and `Pack{Float64, 0}()` as `IllegalPortType`. U5
  therefore breaks no model that ran.
- **F3. An input named `y` or `u` is legal and harmless.** Wires resolve by
  direction, and a read takes the bare output as `signal(sim, "p")`. A names
  tuple taken from a linearization's labels makes the case likelier. The
  check does not refuse it.
- **F4. A repeated name, unchecked, surfaced as Julia's own error.**
  `duplicate field name in NamedTuple`, thrown from `u_types` with no
  component named. U4 replaces it.
- **F5. The tracker of the examples would read better with names.**
  `tracker` in `examples/src/longitudinal.jl` packs by position and guards
  the linearization's label order by hand. `Pack{Float64}(x_labels...)` and
  wires such as `"x_pack/V"` would let the labels order the vector, and a
  missing label would fail at its wire. The tutorial's tracker chapter shows
  the same wires. Neither is touched. It is a candidate for the tutorial's
  closing or an item of its own.
- **F6. What the docstrings owe, for step 2.** `Junction`: a signature line
  for the names form, "the inputs `in1` to `inN`" made conditional on a
  count, and the refusals. `SumJunction`, `Or`, `And`: a signature line each,
  and "its `N` inputs" in the summaries. `Pack`: a signature line and the
  order of the vector. `Unpack`: a signature line, "the outputs `out1` to
  `outN`" made conditional, and the refusals. The drafts shown to the user
  on 2026-12-02 are in the session and are not copied here.
- **F7. `AGENTS.md` understates the code map's size.** It says about 27k
  tokens, and the file reads as about 50k. For this change the session read
  the first 772 lines whole and the entries of `src/library.jl`,
  `src/precompile.jl` and `test/imports.jl`, and searched the rest for the
  names it touches.
- **F8. A session named `pack-update-opus` was live** when step 1 began. The
  user did not name it among the sessions to coordinate with. Section 7 says
  what the landing found.

## 7. The landing

- Both sessions answered that nothing of theirs overlapped and asked for
  this change to land first. `redstone-jl-98` holds a fix commit for the
  probe value's review, on `src/declare.jl`, `src/build.jl`,
  `src/diagnostics.jl`, three test files and the code map's entries for the
  first two. `input-mark-handover` plans the input mark review's fixes,
  which may add testsets to `test/test_library.jl` beside the input mark's
  own. Each was sent the hash.
- Master moved from `8441dd36` to `3b49047d` while step 1 was built, by
  docs commits alone. The patch applied clean, and the four files were
  byte for byte the worktree's.
- The battery was green on the real tree. The routed runners there read
  `library` 3646 of 3646 and `build` 500 of 500. The gate was not run again
  on the real tree, whose `src/` and `test/` were the worktree's.
- The code is `b270bb90`. This record is the commit after it. Nothing is
  pushed.
- `pack-update-opus` was no longer listed at the landing, and no commit
  between `f3bf90fd` and `b270bb90` but the input mark's `bde15d9b` touches
  `src/library.jl` or `test/test_library.jl`.

## 8. What is left

- **Step 2, the docstrings**, by `../../rules/docstring_rules.md`. F6 lists
  them. Each new sentence is checked against the code, rule 23.
- **Step 3, the records.** §6.2 and §13.7 of the spec, which state `in1` to
  `inN` as the rule. A log entry, D-503 if still free, with U1's two
  rejected alternatives and C3's. The row of `Pack` and `Unpack` in
  `../../companions/library_inventory.md`. The code map's citations. Then
  the deviation bullet retires.
- **Open for the user**: C3 and C4 together, whether the braces should take
  names everywhere, nowhere, or as built; F5; and whether a cold review
  runs.
- **The scratch.** The worktrees `../Redstone.jl-worktrees/named_ports` and
  `../Redstone.jl-worktrees/named_ports_mutants` and the folder
  `../Redstone.jl-worktrees/named_ports_probes` stay until the user has
  reviewed step 1. The probes this record cites are copied to `probes/`
  here, with the tails of the runs in `probes/runs.txt`.

## 9. The second round, 2026-12-03

The user reviewed step 1 and ruled again. This section amends sections 2,
4, 6 and 8, and holds where they differ.

- **Why names in `Pack`'s braces failed.** The alias put the vector's
  length ahead of the names, so `Pack{Float64, (:h, :V)}` bound the names
  to the length and gave the output type `SVector{(:h, :V), Float64}`.
  Julia forms that type, and the constructor reused the parameter as the
  names. Nothing read the length until the build's layout pass:
  `cell_layout`, `place!`, then `leaf_types` at `src/leaves.jl:46`, whose
  `length` reaches StaticArrays' `Size`, which asserts a tuple of integers.
  The frames are `probes/swapped_alias.jl`'s first half.
- **U8. The braces are the one spelling of the names.**
  `Pack{Float64, (:h, :V)}()`, `Unpack{Float64, (:δe, :δt)}()`,
  `SumJunction{V, (:a, :b)}()`, `Or{(:a, :b)}()`, `And{(:a, :b)}()` and
  `Junction{In, Out, (:a, :b)}(f)`. It supersedes U3, C3 and C4, and the six
  argument-form constructors are gone. For five of the six the names live
  in the parameter the braces fill, so the argument form was sugar over the
  brace form, and refusing names in those braces was not possible. U3's one
  reason was that `Pack` could offer no other form cleanly, which U9
  removes. A tuple of labels passes with no splat, what is written is what
  a type prints, and sugar added later breaks nothing where sugar removed
  after a release would. The costs are a noisier literal and the comma of a
  one-name tuple, `Or{(:armed,)}()`. `Or{:armed}()` is refused at
  construction, its message showing `:armed`.
- **U9. `Pack`'s alias is `Pack{V, P, N}`**, the names ahead of the length.
  `Pack{Float64, (:h, :V)}` then binds the names and leaves the length
  free, and the constructor fills it with the names' count. Each form makes
  an instance of the type it is called on. `Pack{V, P}` is a `UnionAll`
  over `N`, so F1 stands with the two parameters' roles exchanged.
  `probes/swapped_alias.jl`'s second half tried the shape before it was
  built.
- **U10. The tracker example takes the names.** It was the user's first
  reason for the change, and it is the next step. F5 describes it.
- **U11. The order of what is left**: the tracker example with the
  tutorial's page, then the docstrings, then the records. The deviation
  bullet retires with the records.
- **U12. The code map's length is an item of its own**, on `pending.md`'s
  unordered list, taken up after this increment. F7 is its origin.

What the second round measured, in the worktree
`../Redstone.jl-worktrees/named_ports_braces`, cut at `5a606732`:

- Red first: the rewritten tests against step 1's source read 5 failed and
  3 errored in `library`, all on `Pack`'s braces.
- The gate: 11571 of 11571 in 11m45s. The examples: 337 of 337.
- On the real tree, the routed runners: `library` 3710 of 3710 and `build` 528 of 528.
- No mutant ran. M1 to M5 and M8 mutate code this round left as it was. M6
  and M7 mutated two of the constructors U8 removed. The one new
  expression, the length `Pack`'s constructor computes, is pinned by the
  type assertions of the named pack's testset.
- `src/library.jl` lost 14 lines and gained 7, and `test/test_library.jl`
  changed 25 for 23.

The landing: master stood at `274d6f79`, clean. `input-mark-handover` was
no longer listed. `redstone-jl-98` and `redstone-jl-fe` were idle, were told
the paths and the window, and raised nothing. The code is `0a3e4774`, and
this section is the commit after it.

## 10. The tracker example, 2026-12-03

U10's step, built in `../Redstone.jl-worktrees/named_ports_tracker`, cut at
`5d483b5a`, and landed as `e3008fe9`.

- **The shape.** `tracker` in `examples/src/longitudinal.jl` gives each
  pack the labels of its vector, `Pack{Float64, x_labels}()`, and the
  unpack the input labels. The wires stay written by hand and name a label
  each, as in `"x_pack/V"`. The tutorial's page shows the same code in both
  of its blocks, the design loop's and the tracker's, and the testset's
  copy of the design loop follows.
- **It supersedes K8** of
  `../20261201_tutorial_tracker/notes_tutorial_tracker.md`, which wrote the
  wires by position and had `tracker` refuse another label order. K8
  rejected wires built from the labels as a block the reader cannot read.
  Named ports are a third shape, which K8 did not have: the wires are still
  read, and the labels order the vectors.
- **The limits were positional too.** `u_min` and `u_max` were written in
  the order `(δe, δt)`. With the guard gone, a linearization with its
  inputs in another order would have swapped the two controls' limits in
  silence. They are now `NamedTuple`s by label, ordered by `u_labels`. This
  is the coordinator's addition to what the user asked, and the page shows
  it.
- **The guard is dropped, and nothing is lost.** Its one job left was
  labels of other names. `lqr_gains` refuses those first, since its default
  weights name the labels, and the testset now pins that refusal.
- **What the tests pin**, in chapter 9's testset of
  `examples/test/test_longitudinal.jl`. A permuted linearization gives the
  commands of the standard one to 1e-9 in three cases: both commands inside
  their limits with the throttle above 0.5, both saturated, and not engaged
  with two unequal tracking inputs. The probe's largest gap was 8.7e-15
  (`probes/tracker_permuted.jl`). The five mutants each take one vector or
  the limits by a fixed order, and all five died
  (`probes/tracker_mutants.py`, `probes/tracker_mutants.log`): the limits,
  the state's pack, the unpack and the two output packs fail three
  assertions each, and the tracking pack fails the not-engaged one.
- **The measurements.** The examples read 344 of 344, in the worktree and
  on the real tree. The whole docs build was green in the worktree. The
  page's numbers are the testset's pins, which hold. No file of `src/` or
  `test/` changed, so the gate did not run.
- **The companions.** One sentence each of
  `../../companions/longitudinal_aircraft.md` and
  `../../companions/examples_inventory.md` said that `tracker` refuses
  another label order, and now says it gives the same controller.
- **The log entry's number.** D-503 was taken on 2026-12-03 by the probe
  value's increment, so step 3's entry takes the next free one.
- **The landing.** Master stood at `5b01ad83`, clean. `redstone-jl-98`,
  `redstone-jl-1a` and `redstone-jl-fe` were told the paths and the window
  and raised nothing.

What is left is U11's last two steps, the docstrings and then the records.

## 11. The handover, 2026-12-03

The first session, `pack-update-fable`, hands over at about 391k tokens of
context. The successor is the session `pack-update-handover`. It reads this
file, `../../pending.md`'s deviation bullet and the rules, never the old
transcript.

**The state at the tip.** Master is `ce9a73e5`. Origin holds step 1's first
cut, `b270bb90` with its record `58bf4bb6`. Unpushed and this increment's:
`0a3e4774` with `5d483b5a`, the braces, and `e3008fe9` with `ce9a73e5`, the
tracker example. The push is the user's.

**Step 3, the docstrings, is the first session's to land.** The user
approved the drafts on 2026-12-03. The six docstrings and the aliases'
parameter renamed `P` are built in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_docstrings`,
cut at `ce9a73e5`, with the patch at
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_docstrings_probes/landing.patch`.
`design/tools/docstring_roster.jl` reads clean, and `claims.jl` in that
probes folder checks each new sentence against the code. The gate and the
whole docs build were running there at the handover. The first session
lands the step with the bullet's sentence on the docstrings removed, adds
the hash below, and tells the successor.

**Step 4, the records, is the successor's.** It is proposed to the user
before any edit, since the spec's wording is not settled, and it lands as
one docs commit that retires the deviation bullet.

- The spec. §6.2 says a junction has "N inputs of one type, `in1` to
  `inN`". §13.7's paragraph "Arity and port types come from type
  parameters" says `Junction{In, Out, N, F}` builds `(in1 = In, …, inN =
  In)`, and its code sketch spells the struct and `SumJunction{V, N}`. A
  search for `in1`, `Pack` and `Unpack` over `spec.md`, Appendix B
  included, finds the rest. `rules/spec_rules.md` is read first.
- The log. One new entry at the next free number, D-504 on 2026-12-03. Its
  position is sections 2, 9 and 4 here: the port parameter is a count or a
  tuple of names, on `Junction` and on `Unpack`; the braces are its one
  spelling; `Pack{V, P, N}`; the construction-time check. Its rejected
  alternatives are a separate `NamedPack`; `Pack` as its own struct; the
  names as arguments, U3, with C3's refusal on `Pack`'s braces; and sugar
  kept beside the braces. D-311's position says `(in1 = In, …, inN = In)`,
  so `rules/log_rules.md` decides whether it takes an annotation.
- `../../companions/library_inventory.md`, the row of `Pack{V, N}` and
  `Unpack{V, N}`, which calls `Pack` "a junction alias at a named fold".
- `../../code_map.md`, the citation line of the `src/library.jl` entry and
  its two bullets, for the new entry's number.
- `../../pending.md`: the deviation bullet goes with that commit.
- The battery, and the post-commit hook's PDFs, which a commit on the spec
  or the log rebuilds.

**Where each ruling lives.** The user's rulings U1 to U12 and the
coordinator's C1 to C7 are sections 2 and 9. Section 9 holds where the two
differ. Section 10 holds the tracker example and K8's supersession. Nothing
is ruled anywhere else.

**What is open.** Whether a cold review runs, which is the user's call.
The item on the code map's length, on `pending.md`'s unordered list, which
the user wants to look into once this increment is finished.

**How the user works here.** A change is proposed before it is made, and
each step waits for the user's word. Before a landing the session lists the
peers, tells them the paths and the window, stages explicit paths alone and
sends the hash.

**The scratch**, all of it this increment's, cleared after the push by
`increment_rules.md`'s rule 8. Under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/`: the worktrees
`named_ports`, `named_ports_mutants`, `named_ports_braces`,
`named_ports_tracker` and `named_ports_docstrings`, and the folders
`named_ports_probes`, `named_ports_braces_probes`,
`named_ports_tracker_probes` and `named_ports_docstrings_probes`. The
first two worktrees hold step 1's patch uncommitted, which is on master.
What the record rests on is already in `probes/` here.

## 12. The docstrings and the records, 2026-12-03

**The docstrings, step 3**, landed as `d769b8e7` by `pack-update-fable`,
which reported these figures. In the worktree `named_ports_docstrings` the
gate read 11571 of 11571 in 13m52s, and the whole docs build was green, its
one warning the skipped deployment. `design/tools/docstring_roster.jl` read
clean on all six checks, and `claims.jl` in `named_ports_docstrings_probes`
checked each new sentence against the code. On the real tree the routed
runners read `library` 3710 of 3710 and `build` 528 of 528. The aliases
`SumJunction`, `Or` and `And` spell their parameter `P`, which closes C5.

**The records, step 4**, landed as `9f9128a7` by the successor,
`pack-update-handover`. It touches `spec.md`, `log.md`,
`companions/library_inventory.md`, `code_map.md` and `pending.md`, whose
deviation bullet is gone.

The user's rulings, made in session on the drafts.

- **U13. D-504 and the spec's text as drafted.** The entry amends D-311,
  which takes an annotation and stays ratified. §6.2 is in Part I, so it
  says that the inputs are numbered or named and spells nothing. §13.7
  carries the braces, the refusals, `Pack` and `Unpack`, and one bold for
  each of the entry's five rulings. The spec now names `Pack` and
  `Unpack`, which no ruling spelled before.
- **U14. The site-specific junction's paragraph of §13.7 is reworded, and
  D-037 takes an annotation.** The paragraph said that a named
  site-specific junction documents a fixed contributor set better than
  generated input ports. The generic junction under names now documents
  the same set where the inputs share a type. The site-specific junction
  keeps the one case the generic one cannot spell, inputs of different
  types. A fold with logic of its own is no second reason, since
  `Junction{In, Out, P}(f)` takes any fold.
- **U15. The aliases' parameter reads `P` in §13.7 and in the glossary's
  *summing junction*, and `N` in §8.1 and in Appendix A's "Contracts by
  type".** Those two speak of arity, and `Or{N}` at a count is a true
  spelling still.
- **U16. §6.2's running example stays counted.** `wr_sum` keeps `in1` to
  `in3`, since the bullets under "What the explicit form buys" argue from
  the count. The named form appears once, in §13.7.
- **U17. A cold review runs**, by the charter below. The code map's length
  stays an item of its own, which the user takes up separately.

The successor's, made while the user was away, for review.

- **R1. The refusals are reported "at construction".** The draft the user
  approved said the fault "is reported where the type is written". A
  field annotation writes the type and reports nothing, so §13.7 says "at
  construction, before any build".
- **R2. Three passages are left as they are.** The inventory's sentence on
  `in1…inN` says "usually". The code map's line on bare contracts, "`in1`
  and `out1` at one", holds under a count. The annotations of 2026-10-12
  on D-062 and D-073 spell `Junction{In, Out, N, F}` and
  `SumJunction{Wrench{Float64}, 3}` in the vocabulary of their day, which
  `rules/log_rules.md`'s rule 2 keeps.
- **R3. The spec's sketch simplifies the code.** It shows two plain
  methods, `input_names`, where the source reads the names through the
  generated `resolve_names`. `rules/spec_rules.md` allows a simplified
  sketch, and the generated form is an allocation matter the code map
  records.
- **R4. Step 4 was built in a worktree while step 3's gate ran**, since
  the main tree was the first session's until its hash. The worktree is
  `named_ports_records`, cut at `caaab0ea`, and its patch is
  `named_ports_records_probes/landing.patch`. The patch applied clean on
  `d769b8e7`, and the bullet was deleted on the real tree.

The measurements. The battery read green in the worktree and on the real
tree: `linkify`, `check_refs`, `check_rows`, `check_glossary --strict` and
`check_bold`, with `linkify` a no-op on re-run. The post-commit hook rebuilt
the three PDFs. No file of `src/` or `test/` changed, so no runner ran.

The landing. Master stood at `d769b8e7`, clean. `redstone-jl-98`,
`redstone-jl-1a`, `redstone-jl-fe` and `walk-refusals` were told the paths
and the window. `redstone-jl-98` and `walk-refusals` answered that nothing
of theirs overlapped, and the other two had not answered at the commit.

**The state at the tip.** Origin holds `58bf4bb6`. Unpushed and this
increment's: `0a3e4774` with `5d483b5a`, `e3008fe9` with `ce9a73e5`,
`caaab0ea`, `d769b8e7`, `9f9128a7` and this record. The push is the
user's, after the review.

**The cold review's charter.** One independent high-tier agent reviews the
whole increment at `9f9128a7`: the code of `b270bb90` and `0a3e4774`, the
tracker example of `e3008fe9`, the docstrings of `d769b8e7` and the records
of `9f9128a7`. It reads with an open mind, and "empty is acceptable". Its
probes stay outside the tree. It runs the gate on the Julia floor
`Project.toml` declares, and the examples' suite. No agent built or
reviewed any step, so it has no fix to revert and writes its own mutants
where a pin looks weak. Beyond what it finds by itself, it weighs:

- The check at construction against every route to a `Junction` and an
  `Unpack`: the four aliases, the full-parameter form, a tuple that mixes
  a symbol with another value, and a tuple of no symbol at all.
- A `Pack` whose length and names disagree, spelled by hand as
  `Pack{V, P, N}(pack)`. D-504's Rationale says the build refuses it as
  any wrong `Out`, and no test of section 5 or 9 is named for it.
- Section 9's claim that no mutant was needed for the second round, and
  whether `Pack`'s computed length is pinned for a count and for names.
- Allocations and the `Dual` activation for the named forms of
  `SumJunction`, `Or` and `And`, which the testsets reach through `Pack`
  and `Unpack` alone.
- A name that collides with a face or a keyword, such as `y`, `u` or
  `in1` beside a count's own `in1`, on a wire, a read and the descriptor.
- The tracker example and the tutorial's page against the built model,
  with section 10's claim that dropping the guard loses nothing.
- The landed docs against the code, sentence by sentence: §6.2, §13.7,
  the glossary's *summing junction*, D-504 with its two annotations, the
  inventory's two rows, and the six docstrings.
- The passages U15, U16 and R2 left alone, and any other sentence of the
  spec, the companions or `docs/` that still states the count as the rule.

**The scratch**, added to section 11's list: the worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_records` and
the folder
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_records_probes`.

## 13. The cold review and its fixes, 2026-12-03

One independent high-tier agent reviewed the whole increment at `33cb9800`,
by section 12's charter, in the worktree `named_ports_review`. Its report is
`review/report_review.md`, its check of the fixes `review/report_delta.md`,
and its probes with their outputs `review/probes/`. The user was away, so
the rulings below are the successor's, for review.

**The verdict.** The increment is sound, and the review found no defect in
the code. Two pins were missing, and some sentences of the docs were
imprecise.

**The reviewer's measurements**, at `33cb9800`. The gate read 11571 of 11571
in 12m22s of test time, on Julia 1.13.3, the floor. The examples read 344 of
344. Seven mutants of `src/library.jl` ran against `library build`. MA to ME
died: `Pack`'s length fixed at 2 under names and under a count, an empty
tuple admitted, and the names reversed in `resolve_names` and in the
unpack's stage. MF and MG survived, and the rulings on F9 and F1 take them.
Every route to a `Junction` and an `Unpack` runs the check, 22 parameters
over 8 routes. The named forms of `SumJunction`, `Or`, `And` and a custom
junction allocate nothing and build under `LinearizeDual` and `ProbeDual`.
A field typed `Pack{Float64, 2}`, abstract since U9, costs the loop
nothing.

**The rulings on the findings.**

- **V1. F1 accepted.** A named `Unpack`'s vector length was pinned at two
  names alone, and mutant MG, the length fixed at 2, survived. One test at
  one name is added.
- **V2. F2 accepted.** D-504 says the build refuses a `Pack` whose length
  and names disagree, which the reviewer's probe confirms, and no test
  pinned it. One test is added on `Pack{Float64, (:h, :V), 3}(pack)`.
- **V3. F3 accepted.** The docstrings of `Junction` and `Unpack` named
  three refusals where the code has four. They now add "a parameter that is
  neither, such as a bare `:name`".
- **V4. F4 to F6 accepted, and D-504's Rationale is reworded in place.**
  `Pack` gained names with a constructor that fills its length, and not
  with no code. A count below zero was refused as `UserCodeFraming` before
  the increment. A port named `u` or `y` is legal except at a primitive
  root. `rules/log_rules.md`'s rule 1 annotates an entry and never rewrites
  it. The entry had landed the same day and nothing was pushed, and the
  sentences were imprecise as first written, with no position changed. So
  the successor corrected them where they stand. The user may prefer an
  annotation.
- **V5. F7 accepted, with other wording than the reviewer's.** "In the
  order of their names" can read as lexical order, which puts `in10` ahead
  of `in2`. The reviewer proposed "in the order `P` lists them". Under a
  count `P` lists nothing, so the two docstrings and §13.7's sentence on
  the vectors say "in the order `P` gives them", after the docstring's own
  "A count `N` gives `in1` to `inN`".
- **V6. F8 accepted.** §13.7's list said "as its named forms", which now
  reads as the forms under names. It says "as its aliases".
- **V7. F9 is left for the user.** `Junction{Float64, Float64, Int32(2)}(+)`
  is refused with "takes a count or at least one input name; got 2.",
  which reads as a contradiction. The reviewer's fix shows the type in the
  fallback's message. Mutant MF, which admits any `Integer`, survives, and
  the reviewer calls it acceptable, since such a count is refused at
  construction today and would fail later under the mutant.
- **V8. F10 accepted.** `e3008fe9` left the comment of `design_taps` above
  `tracker_commands` in `examples/test/test_longitudinal.jl`. It is moved.

V3 and V5 change sentences of the docstrings the user approved at step 3.

**The fixes**, built in the worktree `named_ports_fix`, cut at `33cb9800`,
and landed as `0366db5c`. They touch `src/library.jl` in its docstrings
alone, `test/test_library.jl`, `examples/test/test_longitudinal.jl`,
`log.md` and `spec.md`. In the worktree the gate read 11573 of 11573 in
11m02s of test time, with `library` 3712 of 3712 and `build` 528 of 528.
The examples read 344 of 344. `design/tools/docstring_roster.jl` read clean
on its six checks, and the whole docs build was green, its one warning the
skipped deployment. The battery read green, and `audit_fragments.jl` found
every fragment of the log kept. On the real tree the routed runners read
`library` 3712 of 3712 and `build` 528 of 528 before the commit.

**The delta check**, by the reviewer resumed with its context intact. The
fixes close F1 to F8 and F10. MG now dies at the new test,
`test/test_library.jl:1050`. A new mutant MH reads `Pack`'s declared output
off its names, so a disagreeing `Pack` builds, and it dies at
`test/test_library.jl:1007` alone, which makes that test the one pin on the
claim. The reviewer did not run the gate again, since the fixer had.

It found one new fault, the successor's. The reworded sentence of V4 said
that an input named `u` or `y` collides at a primitive root. That holds for
`y` and not for `u`. A junction's output is `y`, so a root junction with an
input named `u` builds. An unpack's output named `u` collides with its
input at the root. The sentence is corrected as `9784278a`, which no agent
checked. It rests on lines 54 to 60 of `review/probes/p2_build.out`.

**The landings.** At each of the two, master was clean and the peers
`redstone-jl-98`, `redstone-jl-1a`, `redstone-jl-fe` and `walk-refusals`
were told the paths and the window. `walk-refusals` answered at the first
that nothing overlapped. Nobody else had answered at either commit, and
nobody raised anything.

**The state at the tip.** Origin holds `58bf4bb6`. Unpushed and this
increment's: `0a3e4774` with `5d483b5a`, `e3008fe9` with `ce9a73e5`,
`caaab0ea`, `d769b8e7`, `9f9128a7` with `33cb9800`, `0366db5c`, `9784278a`
and this record. `5c7ae1ef` and `5b01ad83`, unpushed too, are other
increments'.

**What is left, all of it the user's.**

- The review of this section's rulings and of section 12's R1 to R4, with
  V4's choice between a correction in place and an annotation.
- F9, the message for a count that is no `Int`.
- The diff-verification of the arc, then the push.
- The clearing of the scratch after the push, by
  `rules/increment_rules.md`'s rule 8. Beside section 11's and section 12's
  lists, under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`: the
  worktrees `named_ports_review` and `named_ports_fix`, the copies
  `named_ports_review_mutant` and `named_ports_review_old`, which are no
  worktrees, and the folders `named_ports_review_probes` and
  `named_ports_fix_probes`. What the record rests on is in `review/probes/`
  here. The full logs of the gates, the examples and the mutants stay in
  the two probes folders until then.
- The code map's length, on `pending.md`'s unordered list.

## 14. The user's review, 2026-12-03

- **U18. F9 is left as it is.** A count that is not an `Int` is rare and
  is refused at construction, so the fallback's message stays. Mutant MF
  survives.
- **U19. V1 to V8 and R1 to R4 are accepted as built.** D-504's Rationale
  keeps V4's correction in place, with no annotation.

What is left is the diff-verification of the arc, the push and the clearing
of the scratch.
