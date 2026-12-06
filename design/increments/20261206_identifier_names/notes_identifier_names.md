# Notes: every declared name is an identifier

The record of the discussion and the rulings that precede this increment's
prototype. A session drafted it on 2026-12-06, out of `../../pending.md`'s
bullet "A field name that is no identifier", which is finding F5 of
section 22 of `../20261204_leaf_locations/notes_leaf_locations.md`. No
prototype exists. Three probes ran, kept in `probes/` and listed in
section 8. The code was read at `018ca7a5`, and the line numbers below are
that tip's.

## 1. What the discussion found

**A printer and a parser, tied by D-510.** `leaf_names` (`src/leaves.jl:74`)
prints a leaf's name by joining each field's name with `.` and each index
as `[i]`. It writes a field name verbatim. `parse_leaf` and `parse_steps`
(`src/readers.jl:416`, `:426`) split an address at every `.` and `[` and
require each name to pass `Base.isidentifier`. D-510 promises that every
leaf has exactly one address and that every printed name resolves. The
leaf locations' ruling on F5 narrowed the second promise to leaves whose
field names are identifiers.

**The tie breaks on a field name that is no identifier.** The probe
`probes/probe_names.jl`, on `leaf_names`, `parse_leaf` and `resolve_leaf`:

| Field name | Printed | The parser |
|---|---|---|
| `var"a b"` in `o` | `o.a b` | `:leaf_syntax` at `.a b` |
| `Symbol("x.y")` in `pose` | `pose.x.y` | `:no_such_field` at `.x` |
| `Symbol("v[2]")` | `v[2]` | `:no_such_field` at `.v` |
| `Symbol("1")` | `1` | `:leaf_syntax` |

One case was derived from the code and not probed. In
`@NamedTuple{var"x.y"::Float64, x::@NamedTuple{y::Float64}}` both leaves
print as `x.y`, and the address resolves to the second. That breaks the
first promise too, and nothing reports it.

**A name is read in three ways, and the build refuses none.**

- A face selector matches its head against the level's face list, the
  longest first (`match_leaf`, `src/readers.jl:462`, D-418). A face name
  is an arbitrary string (D-046), and the build refuses only an empty one
  or one holding `/`.
- A path selector parses its head as an identifier (`_rebase`,
  `src/readers.jl:905`). That head is a store key on `get_state`,
  `get_deriv` and `get_mode`, and a primitive's output port on
  `get_output`.
- A step parses as an identifier.

The probe `probes/probe_heads.jl`, through a full build and the selectors.
Each declaration builds.

| Declared | Read | Result |
|---|---|---|
| output port `a.b` on a primitive | `get_output("c", "a.b")`, string or `Symbol` | `:undeclared`, field `a` |
| the same port exported as root face `a.b` | `get_output_face("a.b")` | resolves |
| state field `q r` | `get_state("c", "q r")`, string or `Symbol` | `:leaf_syntax` |
| port field `x.y` inside `inner` | `get_output("c", "inner.x.y")` | `:no_such_field` at `.x` |
| root face `.th` or `[1]` | `get_output_face(".th")`, string or `Symbol` | `:port_shape`, read as headless |

So a primitive's port is checked as a face and read as an identifier. A
face that starts with `.` or `[` cannot be read at all.

**A face can shadow a leaf.** Where faces `pose` and `pose.v` both exist,
`"pose.v[2]"` reads the face `pose.v`. The leaf `v[2]` of face `pose` has
no address through `get_output_face`. §14.4 states the rule and
`test/test_readers.jl:690` pins it.

**A child name has no check either.** The probe
`probes/probe_children.jl`: a `Group` child keyed `a b`, `a.b`, `1` or
`a/b` builds, the last with a path that reads as two segments. A
name-transparent tuple container (D-211) builds with the paths `1` and
`2`, and the passthrough default labels its root inputs `1.e` and `2.e`.

**The house style is not used by the house.** The only passthrough calls
in the examples and the tutorial pass `prefix = ""`
(`examples/src/longitudinal.jl:404`, `docs/src/tutorial/approach.md:97`),
and every face they declare is an identifier. A dotted face costs
`var"left.brake"` wherever faces key a `NamedTuple`, a condition's `u`
first. The dotted faces live in the tests: about 60 passthrough calls and
25 `var"..."` keys.

**The least restrictive rule was worked out and not taken.** It kept the
current machinery: identifiers for walked fields, store keys and a
primitive's output ports, and for a face any string that does not start
with `.` or `[` and is not another face followed by steps that resolve in
that face's type. It splits D-046's one concept, since a primitive's
output port would be an identifier and an assembly's face a free string.

## 2. The rulings

The user's, of 2026-12-06, each with its reason.

- **R1. One policy.** Every name the user declares, and an address or a
  path can mention, is a Julia identifier: a child name, a face, a
  contract key, a store key, and a field of a value the leaf walk opens.
  The user prefers coherence over permissiveness, and expects the limit
  not to bite in practice. The reasons weighed with it:
  - The dot gets one meaning, a step into a value.
  - An identifier cannot start with `.` or `[` and cannot be another name
    followed by steps, so the headless misreading and the shadowed leaf
    both go.
  - A primitive's ports stay faces, under one rule.
  - An address parses without a build in hand.
  - Loosening after the release breaks nobody, and tightening does.
- **R2. The test is `Base.isidentifier` as it stands.** It is public on
  the Julia floor, 1.13. It admits `θ`, `x′`, `x!`, `a₊b` and keywords
  such as `end`, and refuses `true` and `false`. The framework adds no
  rule of its own on top.
- **R3. The face selectors parse their head**, as the path selectors do.
  The match and its longest-wins rule retire, and so does the rule that a
  `Symbol` names a face whole. The headless form for a bare contract
  stays. This supersedes D-418, amends D-046 and D-276, and D-510 loses
  its qualifier.
- **R4. One diagnostic kind for the policy.** It replaces
  `FaceNameIllegal` and carries the site and, for a field inside a value,
  its position. The `/` and empty invariants fold into it. The message
  keeps the hint that a bare port is spelled by omitting the name.
- **R5. The passthrough helpers' default separator is `_`.**
- **R6. A child name is an identifier.** A tuple container's index is the
  one path segment that is no name, and it appears only behind its
  container's field, as `units/1`.
- **R7. Only a `NamedTuple` container may be name-transparent.** This
  amends D-211. The user would not have the framework refuse a
  combination of defaults, which a transparent tuple under R5 would be,
  its default face being `1_e`. The refusal now meets the author's own
  declaration of transparency. D-211 itself says the field segment earns
  its keep where the roster name informs, as in `"aircraft/2"`.
- **R8. It runs as an increment**, by `../../rules/increment_rules.md`.

**Rejected.**

- *The least restrictive rule of section 1:* two rules for one concept,
  and a type-aware check for the shadowing.
- *A quoting form in the address grammar*, the bullet's other option: the
  user took the refusal, and the discussion did not develop it.
- *Loosening the parser to any name without `.` or `[`:* it would admit
  `a b`, `1` and `true` to no one's use.
- *Naming a transparent tuple's children `c1`, `c2`:* one element would
  be spelled `units/1` in a named container and `c1` in a transparent
  one, the framework would invent a name the author never wrote, and the
  letter could collide with a real field.
- *Keeping the dot as the passthrough default:* R1 forbids it. D-276's
  annotation of 2026-10-01 held that no other separator marks grouping as
  the dot does. The loss is taken as cosmetic: a face name is an opaque
  token, nothing parses the prefix back out, and uniqueness is checked.

## 3. The shape to build

An outline, not built. The prototype's readings may move it.

**One name test at five sites.**

| Site | Where | Today |
|---|---|---|
| child names | `_children`, `src/assembly.jl:120`, beside `_check_child_names` | collisions only |
| assembly faces | `_check_face_names`, `src/structure.jl:757` | `/` and empty |
| contract keys | `check_contract_names`, `src/assembly.jl:700` | `/` and empty |
| store keys of `x_init`, `s_init`, `m_init` | beside `check_state_leaves` and `check_stores`, `src/assembly.jl:673`, `:715` | none |
| fields of a walked value | `place!`, `src/build.jl:394`, for ports and root inputs; `check_stores` for `s` and `m` values | none |

The last site takes a walker in `src/leaves.jl`, a sibling of
`unstorable_position`: the first field name the walk would print that is
no identifier, with its dotted position. A continuous state is flat and
has no nested name.

**Transparency.** `_check_transparent` (`src/assembly.jl:247`) refuses a
tuple container.

**The readers.** The `_rebase` methods of `get_input_face` and
`get_output_face` (`src/readers.jl:970`, `:1002`) call `parse_leaf` and
look the head up in the face list. `match_leaf` and `match_face` go, with
their callers at `:1019` and `:1126`. An unknown face is then reported by
its head: `get_input_face("left.brakes")` names `left`, where today it
names the whole address.

**The passthrough helpers.** The default `sep` in `input_passthrough` and
`output_passthrough` (`src/assembly.jl:495` to `:603`), their docstrings,
and `Group`'s at `:943`.

**Docstrings.** `leaf_names` loses its qualifier. The face-name sentences
of `src/declare.jl:187`, `:226`, `:338` and `:358` change.

## 4. What the tests owe

Six files name dotted faces or the matcher: `fixtures.jl`,
`test_assembly.jl`, `test_build.jl`, `test_descriptor.jl`,
`test_library.jl` and `test_readers.jl`. The testset at
`test_readers.jl:690` and its fixtures `DottedFaces`, `dotted_model` and
`wrapped_dotted` are replaced. New tests hold one refusal per site, with
`true` and a name that starts with a digit among the cases, and the
refusal of a transparent tuple.

## 5. What the docs owe

- **The spec.** §8.5 on containers and transparency, §8.6's face-name
  paragraph, §8.8's passthrough defaults, §14.4's matched-head paragraph
  and D-510's qualifier, §14.9's `wing.throttle` example, Appendix C's
  `FaceNameIllegal`, and the store and port sections for the new
  refusals.
- **The log.** A new entry that supersedes D-418 and amends D-046, D-211,
  D-276 and D-510.
- **The rest.** `../../code_map.md`, and the bullet of `../../pending.md`
  retires.

## 6. What is open

- **The increment's place in the work order.** The bullet sits in the
  unordered list, whose items land without breaking user code. This one
  breaks it, so it belongs ahead of the first release. The user has not
  placed it against the tutorial's increment 5 or the API audit.
- **The new kind's name and the walker's**, left to the prototype's
  readings.
- **The transparent fixtures.** `TransparentRoster` and `PassedGroup` in
  `test/test_assembly.jl` hold `NamedTuple`s. The other five there were
  not read.

## 7. Out of scope

- The descriptor's `tuple` kind, a bullet of its own in
  `../../pending.md`.
- The inspector. Its repo holds no dotted face and no code that splits or
  composes a leaf address. The name `FaceNameIllegal` appears once there,
  in a frozen record.
- Read labels, trim's decision names and event names, which are
  `NamedTuple` keys that no address mentions.

## 8. The probes

Each ran from the repository root as `julia --project=. <probe>`, on Julia
1.13.3, against `018ca7a5`.

- `probes/probe_names.jl`: what `leaf_names` prints for odd field names
  and what `parse_leaf` and `resolve_leaf` make of it.
- `probes/probe_heads.jl`: an odd port, store key, port field and face
  through a full build and the selectors; a bare state; and
  `Base.isidentifier` on fourteen strings.
- `probes/probe_children.jl`: a transparent and a named tuple container,
  and `Group` children keyed `a b`, `a/b`, `1`, `a.b` and the empty
  name, each with the passthrough default.

## 9. What the prototype must show

The coordinator's own list, drawn from sections 2 and 3 on 2026-12-06 by
the session `identifiers`. No ruling stands behind it beyond R1 to R8, and
the readings round may change it. Section 3 is the working shape.

**The test.**

- One predicate decides every name, `Base.isidentifier`. No site carries
  a test of its own.

**The refusals.** Each is raised at build, collected with the others of
its pass (§13.1), under the one kind of R4.

- A child name that is no identifier: a `Group` key, a key of a
  `NamedTuple` container, and a field declared `var"..."` that holds a
  component or a container. The cases `a b`, `a/b`, `a.b`, `1` and
  `true`.
- A face of an assembly, on either side, and a root face.
- A contract key of `u_types` and of `y_types`.
- A store key of `x_init`, of `s_init` and of `m_init`.
- A field of a walked value, with its dotted position: in an output port,
  in a root input, in an `s` value and in an `m` value; at depth; inside
  an `SArray` of structs and inside a tuple.
- A field inside an opaque leaf is not looked at, so a handle with such a
  field builds.
- The `/` and the empty name are refused under the same kind, and the
  empty name's message keeps the bare-port hint.
- A name-transparent tuple container is refused at its declaration.
- An index segment behind a container's field, `units/1`, builds as on
  master.

**The readers.**

- `get_input_face` and `get_output_face` parse their head. An unknown
  face is reported by its head, with the faces in hand. A `Symbol` leaf
  is its string.
- The headless form at a bare contract reads as on master.
- A mounted read, a binding's read and a tap go through the same parse.
- Nothing in `src/` matches a face by prefix. `match_leaf` and
  `match_face` are gone.
- D-510's promise holds with no qualifier. Over the fixture models, the
  printed name of every leaf of every port, root input and store, joined
  to its head, resolves through its selector to that leaf.

**The passthrough helpers.**

- The default labels `"aircraft"`'s face `δe` as `aircraft_δe`, a bare
  input as `integrator_u`, and `"units/1"`'s face `e` as `units_1_e`.
- An explicit `prefix` and `sep` are used verbatim, and `prefix = ""`
  reads as on master.

**What still builds.**

- Names such as `θ`, `x′`, `ω_eb_b`, `x!` and `a₊b`, at every site.
- The library, the examples package with its tests, the README's quick
  start and the docstrings' doctests, with no edit beyond the docstrings
  section 3 names.
- The precompile workload.

**Measurements.**

- The first build of a fresh process, through the real entry point,
  against the tip.
- The allocation testsets stay as they are. No evaluation path changes.

**Mutants.** Each turns a named test red.

- The test dropped at one site, once per site: the child names, the
  faces, the contract keys, the store keys, and the walked fields of a
  port, a root input, an `s` value and an `m` value.
- The walker stops at the first level.
- The walker opens an opaque leaf.
- The predicate loosened to any name without `.`, `[` or `/`.
- The transparency check dropped for a tuple.
- The default separator put back to the dot.
- A `Symbol` leaf taken as a whole face name.

A face selector that still matches the longest face changes no result
once every face is an identifier. The prototyper says what pins it, or
names it a survivor with its reason.

## 10. Delegated overnight on 2026-12-06

The user asked for the prototype to be launched right away and delegated
the night (`../../rules/increment_rules.md`). Every ruling the coordinator
makes from here is recorded below with its reason, for the user's review.
Nothing is pushed, and the coordinator reverses none of R1 to R8. A
finding that contradicts one stops the run at that stage.

The user left a fresh session, `identifiers-handover`, as the successor
should the coordinator near its context limit.

**The coordinator's rulings.**

- **C1. The bullet moves to the head of the work order.** The user's
  "right away" puts it in flight ahead of the tutorial's increment 5. It
  could not stay in the unordered list, whose items land without breaking
  user code. The coordinator had suggested second place, after the
  tutorial's closing, and the user may move it back there.

## 11. The prototype's launch, 2026-12-06

The session `identifiers` coordinates. It launched one high-tier
prototyper with section 9 as its acceptance list.

- **The worktree** is `../Redstone.jl-worktrees/identifier_names`,
  detached at `b568b76e` with no branch, and the root `Manifest.toml`
  copied in. `src/` and `test/` are unchanged since `018ca7a5`, so the
  line numbers of sections 1 and 3 hold there.
- **The prototyper's prompt** is `prototype/prompt.md` in this folder, a
  copy of `../Redstone.jl-worktrees/identifier_names_prompt.md`. Its
  notes are `../Redstone.jl-worktrees/identifier_names_notes.md`, and its
  probes, mutant patches and logs go in
  `../Redstone.jl-worktrees/identifier_names_probes/`.
- **The launch's terms**, the coordinator's own. The prototype edits
  `src/` and `test/` alone and commits nothing, so the worktree's
  `git diff` is the patch. R1 to R8 are not the prototyper's to revisit.
  Section 3 is the working shape, and each of its points comes back as a
  reading. An edit that `docs/`, `examples/` or `README.md` would need is
  reported and not made. A conflict with a ruling or with a point of
  section 3 is reported with its evidence, never worked around. The
  prototyper runs the gate and the examples' tests once and reports the
  suite's assertion total at the tip and with the patch.
- **The readings asked for** are fourteen: the diagnostic of R4, the
  walker, the child-name check, the refusal of a transparent tuple, the
  face readers after the parse, every other site that reads or composes
  a face or a child name, the passthrough helpers' own checks, the root
  faces, the places keyed by a child path, the `NamedTuple` keys no
  address mentions, the seven transparent fixtures, the library with the
  examples and the doctests, the mutant that keeps the longest-face
  match, and the first build's latency.
- **The peers at launch.** Two interactive sessions were idle on the
  tree: `redstone-jl-34` and `identifiers-handover`, the successor the
  user left.

## 12. The prototype's return, 2026-12-06

The prototyper reported once, its report saved whole as
`prototype/report_1.md`. Its context stood at 352k tokens at the end. The
patch is the uncommitted diff of `../Redstone.jl-worktrees/identifier_names`,
15 files under `src/` and `test/`, 710 lines added and 333 removed.

**The verdict.** Every item of section 9 is shown, and no reading
conflicts with R1 to R8.

- The gate passes at 12,277 of 12,277, against 12,202 at the tip.
- The examples' tests pass at 344 of 344.
- Fourteen mutants each turn a test red. The fifteenth, a face selector
  that still matches the longest face, was not run: it is equivalent once
  every face is an identifier.
- The first build of a fresh process is unchanged, a median of 0.462 s
  on both trees over five runs.

**What it did not show.** The doctests were read and not run, since the
prototype has no Documenter build. The examples' tests were not run at
the tip.

**Where it left section 3.**

- The store keys and the walked fields of an `s` and an `m` value are one
  function, `check_store_names`.
- The refusal of a transparent tuple is a new `reason` on
  `TransparentContainerUnknown`, and no new kind.
- `_face_leaf` and `_headless` went with `match_leaf`, `match_face` and
  `_field`. One function, `_parsed_face`, replaces them.

## 13. The readings round, 2026-12-06

The coordinator's rulings under section 10, none ratified by the user.
The readings are numbered as in the report.

- **C2. Readings 1 to 14 stand as built.** The points that carry a
  choice:
  - *The kind is `IllegalName`* (reading 1), in the family of
    `IllegalPortType` and `IllegalStoreField`. Its `site` is `:child`,
    `:face`, `:contract`, `:store` or `:field`, and a walked field
    carries its entry, its dotted position and the declared type.
  - *The walker is `misnamed_position`*, beside `unstorable_position`
    (reading 2). A type that is both unstorable and misnamed is refused
    as `IllegalPortType` alone, since `place!` keeps one refusal per
    entry. One walk for both was rejected: it would change
    `unstorable_position`'s three callers for no gain, and the two walks
    already share their parts.
  - *A refused child name gives no child* (reading 3). The field name of
    a transparent container is not checked, since it is no path segment.
  - *An empty tuple declared transparent is refused* (reading 4).
    Otherwise a parametric roster would pass at size zero and fail at
    size one.
  - *A headless face address with a syntax error is `:leaf_syntax`*,
    where it was `:port_shape` (reading 5). The path selectors parse
    first too, and no test pinned the old order. A parse failure carries
    no `field`, as on a path selector.
  - *The passthrough helpers check neither `sep` nor `prefix`* (reading
    7). A bad label meets the face check at build. A check in the helper
    would be a second test of one name.
  - *The longest-face mutant is an accepted survivor* (reading 13). It
    restores code the patch removes, and the test pins that
    `match_leaf` and `match_face` are gone.
- **C3. The kind `TransparentContainerUnknown` keeps its name.** With
  the reason `:tuple` it refuses a container that is known, so the name
  now says less than the kind does. A rename is the exported-name
  audit's, which reviews the diagnostics' names together.
- **C4. The new log entry is D-511.** The prototyper replaces each
  citation of D-418 that the parse outdates, in one resumed round.
- **C5. The doctests go to the cold review**, which runs the Documenter
  build's doctests on the patched tree.
- **C6. The docs amendment is drafted by a high-tier agent** in a scratch
  worktree, `../Redstone.jl-worktrees/identifier_names_docs`, and the
  coordinator reviews its diff before it lands. It lands as a local
  commit ahead of the code, as `../../rules/increment_rules.md` orders.
  The user has not seen it. Nothing is pushed, and the user verifies the
  arc's diff before the push.

## 14. The round's checks and the docs commit, 2026-12-06

**The docs draft.** A high-tier drafter wrote D-511, the spec's edits and
the code map's entries in `../Redstone.jl-worktrees/identifier_names_docs`.
Its prompt, its two reports and its notes are in `docs/`. It flagged five
questions, which the coordinator ruled:

- **C7. D-437 joins D-511's Amends line.** D-437 stated the dotted
  default label and the match as live rules, so it takes two annotations.
- **C8. D-432 and D-488 each take an annotation**, by rule 10 of
  `../../rules/log_rules.md`. Each argued from a face name that may hold
  a dot. Each position stands, and D-511 does not reopen it.
- **C9. The store rule sits in §8.2, and §7.3 takes no sentence.** §7.3
  is in the spec's Part I, which states no rule about how a name is
  spelled. The code's citations follow.
- **C10. "A bare `Symbol` is the short form of a plain name" stays**, in
  §14.4, the glossary and D-276. It is still true, and a path selector
  already parsed a `Symbol` with steps as its string.
- **C11. §9.1's list of the structure step's checks stays as it is.** It
  does not name the name checks, and it is not false without them.

The drafter found six false sentences the prototyper's list missed: the
root input `engine.mixture` in §9.3, `resolve_terminal`'s reason in
§13.3, the `signal` example and "matched as any face" in §14.4, the bare
key `"1"` in Appendix D, and D-437's dotted labels.

**The docs commit** is `01d91bf2`: the spec, the log and the rebaselined
`tools/row_baseline.txt`, which drops 418 and takes 511. The battery is
green. `audit_fragments.jl` reports two lost spans in D-276, both
stretches of prose between mis-paired backticks that HEAD already had.
The code map's hunks are `code_map.patch` in this folder, and land with
the code.

**The prototyper's two resumed rounds**, citations alone:

- D-511 replaces D-418 at four sites and joins five that the patch
  changed. The readers' file passes at 481 of 481.
- §8.2 replaces §7.3 at the three sites of the store rule and joins five
  more, with the expected message strings. `diagnostics`, `assembly` and
  `build` pass at 1217, 417 and 604.

The patch is `identifier_names.patch` in this folder: 16 files, 713
lines added and 336 removed. The prototyper's context stood at 362k at
the end.

## 15. The shape built

- **`src/leaves.jl`.** `is_identifier`, the one name test, which the
  build's sites and the parse share. `misnamed_position`, beside
  `unstorable_position`: the first field name the walk would print that
  is no identifier, with its dotted position. It stops at every leaf and
  handle, and checks no index step.
- **`src/diagnostics.jl`.** `IllegalName` replaces `FaceNameIllegal`.
  `TransparentContainerUnknown` gains `reason`.
- **`src/assembly.jl`.** `_named_child!`, called in `_children` for a
  component field, a keyed container's field and every `Symbol` key.
  `_check_transparent` refuses a tuple, and `_container_fields` lists
  `NamedTuple` containers alone. `check_contract_names` raises
  `IllegalName`. `check_store_names` checks the store keys and the walked
  fields of an `s` and an `m` value. The passthrough helpers default to
  `sep = "_"`.
- **`src/structure.jl`.** `_check_face_names` raises `IllegalName` per
  side, and the walk calls `check_store_names`.
- **`src/build.jl`.** `place!` gains the misnamed-field arm after the
  unstorable one, one refusal per entry.
- **`src/readers.jl`.** `_parsed_face` replaces `match_leaf`,
  `match_face`, `_field`, `_face_leaf` and `_headless`. Both face
  `_rebase` methods parse. `_leaf_violation` loses its keywords.
- **Docstrings and comments** in `src/declare.jl`, `src/model.jl` and
  `src/dataplane.jl`.

## 16. Measurements

- The first build of a fresh process, through `build`, five timed runs
  per tree after one untimed: a median of 0.462 s at the tip (0.457 to
  0.480) and 0.462 s with the patch (0.458 to 0.470). The probe is
  `prototype/probes/probe_first_build.jl`, its log `first_build.log`.
- The gate: 12,277 of 12,277 with the patch, 12,202 at the tip
  (`prototype/probes/gate_patch.log`, `gate_tip.log`). The citation
  rounds ran their routed files after it, and the landing runs it again.
- The examples' tests: 344 of 344 with the patch.
- The `Dual` sweep of `test_build.jl`: 166 covered and 127 refused,
  against 164 and 118 at the tip. The skipped count stays at 63.

## 17. What the tests pin, by property

The mutant that turns each red is in `prototype/mutants/`, its text as
`mutant_<name>.txt` and the sweep's summary as `mutants.log`. The script
is `prototype/probes/scripts/mutants.py`.

- **A name that is no identifier is refused at every site that declares
  one** (`assembly_identifier_names`, `test/test_assembly.jl:1761`): the
  child names, the faces on either side, the contract keys and the store
  keys. Mutants `child_names`, `faces`, `contract_keys`, `store_keys`,
  and `predicate_loosened` for the test itself.
- **Every field a walked value opens is an identifier, refused with its
  position** (`build_field_names`, `test/test_build.jl:2995`): a port, a
  root input, an `s` value and an `m` value, at depth, inside an `SArray`
  and a tuple. Mutants `port_fields`, `root_input_fields`, `s_fields`,
  `m_fields` and `walker_first_level`.
- **A field inside an opaque leaf is not looked at**, the same testset's
  `HandleOut`. Mutant `walker_opens_opaque`.
- **A tuple container is never name-transparent**, in
  `test_assembly.jl:1761`. Mutant `transparent_tuple`.
- **The passthrough helpers join with `_` by default**
  (`test_assembly.jl:1226` to `:1358`). Mutant `sep_dot`, 23 failures.
- **A face selector parses its head** (`test/test_readers.jl:691`): an
  unknown face is named by its head, and a `Symbol` leaf is its string.
  Mutant `symbol_whole`. The same testset pins that `match_leaf` is
  gone, which is what holds the accepted survivor of C2.
- **Every printed leaf name resolves to its leaf through its selector**
  (`test_readers.jl:746`), over three fixture models.
- **The messages**, in `test/test_diagnostics.jl`'s rendering testset.

Tests that flipped: `test_assembly.jl:576`, `:1651` and `:1660` to
`IllegalName`, and `Pathological` at `:304` from `ChildNameCollision`
to `IllegalName`. The dotted-face testset of `test_readers.jl` became
the parse testset, and its fixtures were renamed. The report's section 6
has the count per file.

## 18. Bookkeeping and what is out of scope

- **The code map**: the entries of `src/assembly.jl`, `src/build.jl`,
  `src/diagnostics.jl`, `src/leaves.jl`, `src/readers.jl` and
  `src/structure.jl`, as `code_map.patch` has them.
- **`../../pending.md`**: the bullet retires at the push.
- **Out of scope**, beside section 7: the rename of
  `TransparentContainerUnknown` (C3), and `src/descriptor.jl:461`'s own
  use of `Base.isidentifier`, which resolves docstring links.
- **For the user's review**: C1 to C11, and §9.1's list (C11).

## 19. The cold review's charter

One independent high-tier reviewer, over the docs commit `01d91bf2` and
the code commit together, with an open mind. An empty review is
acceptable.

- **The gate** on the Julia floor of `Project.toml`, and the examples'
  tests.
- **The doctests**, through the Documenter build, which the prototype
  never ran (C5).
- **The policy's reach.** Every site where a user declares a name that an
  address or a path can mention: is each checked, and is any name checked
  that the policy does not cover? Probes outside the tree.
- **D-510's promise with no qualifier**, on types the fixtures do not
  hold.
- **The refusals' payloads and messages**, read against Appendix C and
  §8.2, §8.5, §8.6.
- **The readers**: every reader that takes a face selector, a binding's
  and a mounted one included, and each refusal's payload after the parse.
- **The docs against the code**: D-511, each annotation, and every spec
  sentence the amendment changed. Any sentence it left that the policy
  makes false.
- **The mutants**: each of section 17 reverted alone on a scratch copy.
  A surviving mutant is a missing test, or an accepted survivor named
  with its reason. The longest-face match is accepted already (C2).
- **The sweep**: the tree for any dotted face, any name-transparent
  tuple, and any "arbitrary string" or "matched" that the patch left, in
  `src/`, `test/`, `docs/`, `examples/` and `README.md`.

## 20. The landing and the cold review's launch, 2026-12-06

**The landing.** The coordinator applied `identifier_names.patch` and
`code_map.patch` to the real tree at `b4ddc42f`, ran the gate and the
examples' tests there, and committed the code as `36ec1dba`.

- The gate passes at 12,277 of 12,277 on Julia 1.13.3, the floor
  (`landing/gate.log`).
- The examples' tests pass at 344 of 344 (`landing/examples.log`).

**The state at the tip.** Three commits carry the increment, none pushed:
the docs as `01d91bf2`, the record as `b4ddc42f` and the code as
`36ec1dba`. The prototype's and the docs drafter's worktrees are still
in place, `../Redstone.jl-worktrees/identifier_names` and
`identifier_names_docs`.

**The cold review.** One independent high-tier reviewer, launched by the
session `identifiers` with section 19 as its charter.

- Its worktree is `../Redstone.jl-worktrees/identifier_names_review`,
  detached at `36ec1dba`, with the root `Manifest.toml` copied in.
- Its prompt is `review/prompt.md` in this folder. Its notes are
  `../Redstone.jl-worktrees/identifier_names_review_notes.md`, and its
  probes, mutants and logs go in
  `../Redstone.jl-worktrees/identifier_names_review_probes/`.
- It reads the diff before the record's account of it, and the builder's
  report last.

## 21. The cold review, 2026-12-06

The reviewer reported once, its report saved whole as
`review/report_1.md`. Its probes, mutants and logs are in
`../Redstone.jl-worktrees/identifier_names_review_probes/`. Its context
stood at 280k tokens at the end.

**The verdict.** No wrong result, and nothing in the record contradicted.

- The gate passes at 12,277 of 12,277 on Julia 1.13.3, the floor. The
  examples' tests pass at 344 of 344.
- The doctests pass, 1 of 1, through `Documenter.doctest` under the
  `docs` environment. The tree holds one `jldoctest`, in `Group`'s
  docstring.
- D-510's promise held on 51 leaves of types the fixtures do not hold,
  every name unique and resolving.
- The builder's fourteen mutants all go red on the commit. Of the
  reviewer's twenty-four, three survive: `r_headless_syntax_old_order`
  (F1), `r_transparent_field_checked` (F2) and `r_store_key_no_continue`
  (F4).
- The reach table found no name the policy covers and no check reaches,
  bar F2, and no name checked that the policy does not cover.

**The findings.**

- **F1.** No test holds the new order of a headless face address with a
  syntax error, `:leaf_syntax` ahead of `:port_shape`.
- **F2.** The field name of a transparent container is unchecked, and the
  rate declaration's sugar keys on it (§8.7). A transparent field
  declared `var"a/b"` builds, and its sugar key reads as the path `a/b`.
  No test holds the exemption either.
- **F3.** The docstring of `resolve` and two comments in
  `src/assembly.jl` still give `"1"` as a transparent tuple's bare key.
- **F4.** One entry can draw two refusals: a store key that is misnamed
  and holds an illegal value, and a face misnamed and declared twice. No
  test holds the `continue` after a store key's refusal.
- **F5.** `place!` checks names after the storable test and before the
  leaf tests, and the docs gave the first half alone.
- **F6.** The bullet of `../../pending.md` lagged at the reviewed commit.
- **F7.** Four wordings in `IllegalName`'s message.
- **F8.** The test that `match_leaf` is undefined pins a name and no
  behaviour.
- **F9.** D-511 calls `:root_input` a declaration, which it is not.

## 22. The rulings on the review, 2026-12-06

The coordinator's, under section 10, none ratified by the user.

- **C12. A transparent container's field name is checked** (F2), as a
  child's name is. The user writes it as a key beside child paths, so R1
  reaches it, and one rule with no exemption is the more coherent. This
  reverses the part of C2 that left it unchecked.
- **C13. A store entry misnamed at its key is reported at its key
  alone** (F4), as a port is by the order of its passes. The code stays,
  and a test pins it. A key that is misnamed and holds an illegal value
  draws both refusals, since they are two defects. A face misnamed and
  declared twice keeps its two entries, as `FaceNameIllegal` had them.
- **C14. Three of the four wordings change** (F7): a `Group` key is
  named as a key, a field that holds several children says so, and the
  position is dropped where it equals the name. The `_` hint stays as it
  is. The pass over the diagnostics' messages reviews wording.
- **C15. The test that `match_leaf` is undefined goes** (F8). The
  accepted survivor of C2 stands on its own reason, that the match
  changes no result once every face is an identifier.
- **C16. D-511 says `:root_input` for a field of a root input** (F9),
  and the code stays.
- **F1 and F3 are fixed as proposed.** F5 is a sentence in Appendix C.
  F6 was already done in `ea726513`.

The docs landed first, as `75d1d603`: D-511 edited in place, since it is
unpushed and this increment's own, with §8.5 and Appendix C. A fresh
fixer then fixes F1, F2, F3, F4's test, F7 and F8 in a scratch worktree,
`../Redstone.jl-worktrees/identifier_names_fix`, and the coordinator
lands its patch as one commit. Its prompt is `fix/prompt.md` in this
folder.

## 23. The fixer's return and the fix commit, 2026-12-06

The fixer reported once, its report saved as `fix/report_1.md`, with its
notes, its patch, its gate and examples logs and its mutant runner beside
it in `fix/`. Its context stood at 148k tokens at the end.

**What it fixed.**

- **F1.** Two cases in the parse testset of `test/test_readers.jl`: a
  headless face address with a syntax error is `:leaf_syntax` with no
  `field`, at a named contract and at a bare one.
- **F2.** `_children` checks a transparent container's field name too.
  The refusal is `IllegalName` with site `:child`, the field's name, and
  the field as its declaration, the payload a keyed container's misnamed
  field already drew. Two fixtures hold it, `SlashTransparent` and
  `SpacedTransparent`.
- **F3.** The bare `"1"` is gone from `resolve`'s docstring and from the
  comment over `_children`.
- **F4.** A fixture `OddStoreKey` in `build_field_names`: a store entry
  misnamed at its key, whose value opens a misnamed field, draws one
  `IllegalName`.
- **F7.** Three wordings, within what the payload can tell.
- **F8.** The `isdefined` assertion is removed.

**The mutants.** The three survivors of section 21 each turn a test red
on the fix: `r_headless_syntax_old_order` at `test_readers.jl:749`, the
exemption restored at `test_assembly.jl:1775`, and
`r_store_key_no_continue` at `test_build.jl:3001`.

**The runs.** The gate passes at 12,283 of 12,283, six more than before
(`fix/gate.log`). The examples' tests pass at 344 of 344
(`fix/examples.log`).

**The coordinator's rulings on the return.**

- **C17. Appendix C says a `:child` refusal's declaration is the field
  that names or holds the child**, a transparent container's included.
  The fixer found the row's old wording stretched by F2. It landed as
  `93842047`, ahead of the fix.
- **C18. The message's two wordings stay within the payload.** It cannot
  tell a `Group` from a user's own field named `children`, nor one child
  from a container of several. So a `Group`'s key is named "the key",
  and a field "holds a child or a container of children". A payload
  field for either was not ordered and is not worth one.
- **C19. C13's second case takes no test.** A misnamed key that holds an
  illegal value draws both refusals by two independent checks, each
  tested alone.

**The fix commit** is `c33b7534`, "Fix the identifier names' review
findings": seven files, 73 lines added and 21 removed. The coordinator
applied the fixer's patch to the real tree and ran nothing more, since
the fixer's gate ran on the same tree.

**The delta check.** The reviewer is resumed with its context intact, on
`75d1d603`, `93842047` and `c33b7534`. It re-runs its three survivors,
probes F2's fix, and runs no gate.

## 24. The delta check and the state at the tip, 2026-12-06

**The delta check.** The reviewer verified `75d1d603`, `93842047` and
`c33b7534`, its report saved as `review/report_2.md`. Its context stood
at 298k tokens at the end.

- All nine findings are verified, each fix against its finding and its
  ruling, and each amended sentence of D-511, §8.5 and Appendix C
  against the code as fixed.
- Its three survivors each turn a test red on the fix commit, at
  `test_readers.jl:749`, `test_assembly.jl:1775` and
  `test_build.jl:3001`.
- Its probe of F2's fix: a transparent field declared `var"a/b"` is
  refused, a transparent field named `units` builds with its rate sugar,
  and a misspelled sugar key is refused as `RatesViolation`.
- It found nothing new, bar one over-long line in the code map, which
  the coordinator rewrapped in the commit of this section.
- It ran no gate, since the fixer's ran on the same tree. It did not
  re-run the other mutants, the doctests or the docs battery.

The reviewer's probes, its mutants with their summary, its logs and its
notes are kept in `review/`.

**The state at the tip.** The increment is whole and nothing is pushed.

| Commit | What |
|---|---|
| `01d91bf2` | D-511 and the spec's conforming edits |
| `b4ddc42f` | the record, with the patch and the prototype's artifacts |
| `36ec1dba` | the code, the gate at 12,277 |
| `75d1d603` | D-511, §8.5 and Appendix C amended for the review |
| `93842047` | Appendix C's wording for a child refusal's declaration |
| `c33b7534` | the review's fixes, the gate at 12,283 |

The commits between them hold this record alone.

**What is left**, each the user's or after the user's word:

- The user reviews the coordinator's rulings C1 to C19, none ratified.
  The ones that carry a design choice are C1 (the bullet's place in the
  work order), C3 (`TransparentContainerUnknown` keeps its name), C12
  (a transparent container's field name is checked) and C13 (one
  refusal for a store entry misnamed at its key).
- The user verifies the arc's diff, `b568b76e..HEAD` for `src/` and
  `test/`, then the push.
- After the push, the bullet of `../../pending.md` retires, and the
  scratch is cleared by `../../rules/increment_rules.md`'s step 8: the
  worktrees `identifier_names`, `identifier_names_docs`,
  `identifier_names_review` and `identifier_names_fix` under
  `../Redstone.jl-worktrees/`, with their probes, prompts, notes and
  watch files there. What the record rests on is already in this folder.
- No agent is running. A successor needs this file, the bullet and the
  tip's hash, and no transcript.

## 25. The ratification, the push and the scratch, 2026-12-06

The user approved the coordinator's rulings C1 to C19 as recorded, and
the coordinator pushed master at `b12132b8`, sixteen commits from
`b568b76e`. The worktrees `identifier_names`, `identifier_names_docs`,
`identifier_names_fix` and `identifier_names_review` were removed after
their uncommitted diffs were checked equal to `identifier_names.patch`,
`code_map.patch`, `fix/identifier_names_fix.patch` and the docs commit
`01d91bf2`. The review's worktree held none. Their prompts, notes, probes,
mutants and watch files were deleted by explicit path, each kept file
first checked equal to its copy in this folder. None of this unit's
scratch is left, and the bullet of `../../pending.md` retires with this
section.
