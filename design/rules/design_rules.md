# Design document style guide

The rules `design.md` is written to, consulted before every edit so that it
stays consistent across sessions. It is an explanation for a human reader,
**rigorous but pedagogical, economical but not terse**.

## Authority

The log is the home of the rulings, and the code is the truth about what the
framework does. The design document explains both.

- **A ruling and the code disagree.** The code is presumed wrong. It is fixed,
  or the user changes the ruling through a new entry. Until then the difference
  stands in `pending.md`, under "Deviations".
- **An unmarked sentence and the code disagree.** The sentence is presumed
  wrong, and is corrected.
- **An unmarked sentence reads as a promise, and the code breaks it.** Nobody
  corrects either in silence. The user decides whether the sentence becomes a
  ruling or goes. A promise is something that a user's model could rely on, such
  as "a device's writes land in the order it staged them".
- **The document and the log disagree on a ruling.** The latest entry on the
  matter holds, read with its annotations, and the document is corrected. In a
  section not yet rewritten to these rules the log may be the one that lags, so
  the conflict goes to the user.

## What belongs in the document

- **What stays.** A passage stays if it explains something that a reader cannot
  get from one definition or its docstring. That is a concept, a promise, a
  mechanism that spans several places, the reason for a shape, or a worked
  example.
- **What goes.** Signatures, lists of fields, every condition of a refusal,
  message texts and implementation costs go to docstrings and comments. Where the explanation needs the thing, a short summary stays, with a link to its
  source file. Where nothing depends on it, it goes without a stub. An inventory becomes an introduction and one
  link.
- **A new decision** goes to the log, the docstring and a test. It changes the
  document only where an explanation would otherwise be wrong or incomplete. It
  is then worked into the explanation, not added after it.

Sections written before these rules, which date from 2027-01-01, are rewritten
to them one at a time.

## How a section reads

- It opens with the situation the reader is in, with a concrete example and real
  output where there is one.
- It follows the mechanism in the order things happen, and states each ruling
  where the story reaches it. Parallel cases go in a table.
- **Subheadings only for entry points**, as topic labels, in an order where
  nothing is used before it is defined. A section without them ends its opening
  with one sentence naming its parts in order.
- **Display code** for what a reader would type or copy, such as a call, a
  definition or a signature. Identifiers stay inline. Quoted diagnostic messages
  stay verbatim.

## Sentences

- **One burden per sentence.** A sentence states a rule, *or* qualifies it,
  *or* explains it, *or* cites. Prefer two short sentences over one loaded one.
- **Short sentences in the active voice.** Name who does what.
- No em-dashes. At most one parenthetical per sentence, never nested. No colons
  as mid-sentence connectors.
- Plain vocabulary where it suffices. Unwind nominalizations and metaphors
  into the verb that states the fact.
- **Topic sentences are findable claims, not aphorisms.** A returning reader
  skims each paragraph's first sentence; it must state the paragraph's content.
  - Bad: "The absolute register anchors, and anchoring severs."
  - Good: "An `Absolute` entry detaches its child from the enclosing scope's
    grid."
- **No possessive citations.** Spell out what the cited section provides when
  the sentence depends on it; a bare "([§12.7][s12-7])" is fine as a
  pointer.
  - Bad: "The arity distinction that carries it into the phase-body surface —
    zero-arg interior, tick-indexed boundary — is §12.7's."
  - Good: "The two sweep variants surface in the phase-body signatures:
    interior bodies take no arguments, boundary bodies take the tick index
    ([§12.7][s12-7])."

## Terms

- **The first use of a glossary term in a section is a link, with no gloss.**
  The term stands bare afterward. Where the passage cannot be followed without
  the meaning, a sentence of its own explains it, as in "A door is one of the
  four calls that open a run". A term takes one glossary link per section,
  tables included. So does a glossary anchor: where an entry bolds several
  names, as *sweep* bolds interior sweep and boundary sweep, only the first of
  them in a section is linked.
- **A glossary entry's first sentence says what the thing is**, in words that a
  newcomer can follow. Detail comes after it. An old entry that does not is
  rewritten with the first section that links to it.
- **Glossary entries link to each other.** Inside Appendix D the first mention
  of another entry's term, in that entry's sense, is a link, and later mentions
  stay bare. No entry links into D.10, because the docs generator drops that
  group.
- **The design document stands without Flight.jl.** Outside the Origins
  paragraphs of §1, the design document names neither Flight.jl nor its
  packages, files, types or functions. No sentence argues from them, by likeness
  or by contrast. A rule says what Redstone does, never what it keeps, drops or
  replaces. The contrast with FlightCore lives in the log's Rationale, and the
  evidence in `companions/flight_case_studies.md`.
- **An example introduces itself.** A domain object in an example is
  illustrative. Its section says what it is before using it, in terms a reader
  who knows dynamical systems but not aircraft can follow. Write "an
  aerodynamics component whose stall flag sets at one angle of attack and clears
  at a lower one", never "the aero component". An illustrative type is explained
  at its first use in a section and claims no source.
- **A size is stated in framework units**, such as leaves, ports or ticks per
  second, never as the scale of a named model.
- **The kinematic notation stands only in §8.6.** Elsewhere a quantity takes
  a plain name introduced in a few words, such as `pitch_rate`.
- **`Model` is the type; the authored tree is "the component tree" or "the
  root".** Lowercase "model" names a `Model` or the modeled system as a whole
  ("model code", "model state", "a model with no continuous state"). A sentence
  about declaring, wiring, building or checking what the user wrote says the
  component tree or the root, since `build` takes the tree and a `Model` is
  downstream of it (D-317).
- **A source link names a definition and points to its file**, as in
  ``[`StepError`](../src/diagnostics.jl)``. The link text is the name in code font,
  and the target is the file, never a line. `check_refs.jl` verifies that the
  file still defines the name.
- Coinages are governed by `tools/coinage_inventory.md`: a term used in three or
  more places, or far from its definition, gets a glossary entry; a local one-
  or two-use coinage is explained where it is used. New coinages join the
  inventory.
- Link plumbing is deliberately asymmetric: section citations are
  reference-style (`[§9.4][s9-4]`, linkify-managed) because section numbers can
  change; glossary links are inline (`[drain](#g-drain)`) because glossary
  anchor ids are names, never renumbered, so the indirection would buy
  nothing. Not a defect; do not flag or convert.
- **The wrap target is 80 columns of *rendered* text**, link markup collapsed.
  A source line carrying citations runs longer than 80 and is not a defect:
  `[contract](#g-contract)` is 24 source characters for 8 rendered ones.
- `check_glossary.jl`'s WHITELIST is the record of anchors adjudicated as
  legitimately unlinked; consult it before "fixing" an unlinked term.

## Marking rulings

- **No labels.** No **Rule.**, **Why.** or **Example.** A reason follows its
  rule with a plain connective.
- **Bold marks a ruling, once, on its headline clause.** The headline clause
  is the shortest clause that states what is decided, subject and verb
  included. Its D-citation follows in the same sentence. Bold marks nothing
  else: not lead-ins, terms, definitions, consequences, recommendations or
  labels.
- **One bold per ruling, by a mechanical test.** A Position's rulings are its
  sentences and its bullets. In old entries that chain parallel rulings with
  semicolons, each chained ruling counts as a bullet. Clauses that elaborate
  one ruling share one bold. Where two sentences state one ruling, the first
  in reading order keeps the bold.
- **Bold where the section states what the entry decides.** A ruling about
  when a check runs is bold where the run is described, even if the check's
  rule lives in another chapter. Each ruling is bold in one place only.
- **Cite the entry that rules.** Prefer an entry whose Position states the
  ruling. If only a Rationale, a Rejected list or an annotation states it,
  cite that entry, keep the bold, and flag the log as owing a Position that
  states it. Never cite a superseded entry.
- **Rule first, reason after.** A "so" or "by construction" before a rule
  demotes it to a consequence.
- **Bold weight is measured in words, not spans.** A whole sentence in bold
  where its headline clause would do adds weight and no ruling.
- **An unmarked sentence settles nothing.** A sentence of the design document
  with neither marker nor an entry behind it may describe a shape inherited from
  FlightCore. Before ruling by a sentence, find its marker or its entry. If
  neither exists, say so and propose a new ruling with its rejected alternatives
  ("Authority" above says what moves meanwhile). A count, such as "a struct of
  four fields", is never an argument for where new state lives.

## Rationale

- **Constructive rationale stays** (why the rule is shaped as it is — what
  makes it believable and memorable). It follows its rule.
- **Adversarial rationale goes** (why alternative X loses). It lives in
  `log.md`, cited as "(D-nnn)". Before deleting an inline
  argument, verify the entry carries it; enrich the entry first if the inline
  version is richer.
- **Worked-example measurements are exempt.** A worked example's comparison
  (the concrete, measured cost of a losing candidate, as in §11.4's staging
  example) is evidence, not litigation, and stays at full resolution.
  Verdict-only prose (a sentence whose content is "and therefore X loses")
  still reduces to its entry. Every exempt comparative passage must cite its
  entry: the log stays the decision of record, the example its evidence. The
  case studies grounded in Flight.jl live in
  `companions/flight_case_studies.md`, outside the design document.

## Rewriting a section

A rewrite comes with a list of every ruling and of every fact removed, each with
the place that states it now. A fact stated nowhere else is moved first, or
named in the list as dropped. Section numbers never change, since the code and
the tests cite them. A sentence whose meaning is unclear is a finding for the
user, never a guess.

`check_rows.jl` fails when a decision that the document used to cite is cited
nowhere in it any more, so no ruling leaves unnoticed. A rewrite that drops one
on purpose regenerates the baseline in the same commit, with `--rebaseline`.

## The battery, and what it does not reach

- **The battery is the acceptance test**, exactly as for the log
  (`log_rules.md` rule 6): `check_refs.jl`, `check_rows.jl`,
  `check_glossary.jl --strict`, `check_bold.jl`, and `linkify.jl` as a no-op
  on re-run — after every edit, before every commit.
- **`§` is reserved for citations of the design document.** Companions cite
  their own sections as "section N.N", which is what keeps every `§` in the
  corpus checkable against the design document's outline.
- **A new file registers in both check tools' rosters** — `ROSTER` in
  `check_refs.jl`, `FILES` in `check_rows.jl` — or its citations are silently
  unchecked. Membership is about being checked, never about living in
  `companions/`: `log.md` and `rules/code_rules.md` are
  both members. `linkify.jl` keeps a third roster, also `ROSTER`, naming the
  files it rewrites besides `design.md`: `log.md` and the companions. A file
  checked but not linkified keeps plain citations, as `rules/code_rules.md` and
  `pending.md` do. The `.jl` files under `src/`, `ext/`, `test/` and `examples/`
  need no registration: both tools find them by walking, `sourcefiles` in
  `slugs.jl`, and check their `§` and `D-nnn` citations.
- **`linkify.jl` owns everything after the `<!-- citation link definitions`
  marker** in a file it rewrites. New text, a new log entry included, goes
  before it.
- **A scripted edit to a rostered file matches the linkified spelling**,
  `[§14.8][s14-8]`, not `§14.8`. It reads every file and asserts every match
  before it opens any file for writing. Check `git diff --stat` before
  committing.
- **The `.jl` sketches under `design/prototypes/` sit outside the rosters.**
  Every `§` in them is hand-verified prose that rots silently at each
  renumbering. A sketch carries its verification state in its own header; a
  renumbering that re-verifies or strands one updates that header, not this
  file.

## Document structure — settled, not open

The part order is Foundations, Authoring and build, Execution, and Failure and
services, with the appendices as back matter. It rests on conceptual
dependency — a reader meets how a model is authored before how it executes —
and deliberately *not* on forward-reference count: measured at the 2026-08-15
swap, cross-part citation traffic between Authoring and Execution ran 30 one way
against 31 the other, so the order trades one set of forward references for a
set the same size. The Part roadmaps carry what remains. Stopped-sim services
stay after Execution: §14.5 defines boundary zero in terms of §10.6's boundary
machinery.

## Part I's depth — settled, not open

Part I says what a model computes. Parts II to IV say how it is written and
checked, how it runs, and how it fails. A reader who knows hybrid systems but
not the API reads Part I alone. The owner ruled this on 2026-10-13, read
strictly; `design/reports/20261013_part1_depth/` holds the audits and the pass
that applied it.

- **Meaning, not spelling.** Part I may use an API name as a label for a
  concept it defines. It states no rule about the spelling itself: return
  types, keywords, encodings, or why a name was chosen. If renaming or
  re-encoding the API would change a sentence, the sentence belongs in
  Part II.
- **Laws, not enforcement.** Part I states each law. Which step checks it,
  the diagnostic it raises and its enforcement edge cases live where the
  check runs.
- **Mechanisms by name only.** Part I names an algorithm and cites it.
  Root-finding, bookkeeping, buffer layout and budgets are described where
  they run. A law says that a parameter exists and what it does; its default
  value lives with the mechanism.
- **Short rationale.** A reason argues a Part I claim in Part I terms. Case
  studies and worked domain examples go to the section that works them, to a
  companion or to the log, leaving a one-paragraph summary and a pointer.
- **Pointers, not prerequisites.** Every Part I sentence reads without
  following its forward citations.
- **Complete at its level.** Every semantic law Parts II to IV mechanize is
  stated in Part I: anything that changes the values a well-formed model
  produces, or which runs are equivalent. A new decision that adds such a law
  lands its statement in Part I and its mechanism where it runs.
