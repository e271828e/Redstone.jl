# Notes: the selector family takes one shape

The record of the increment that conforms the code to D-517. The user and
the coordinating session settled the design on 2026-12-11, and the docs
commit `dc3d021e` carries it in §14.4, §14.9, §14.10 and the log. This file
takes what those do not carry: the rulings made on the way, the seams the
prototype reads, the state, and the scratch.

## 1. What is settled

D-517 states the position and its rejected alternatives. In short:

- five selectors of one shape, `(path, leaf = "")`, the path always written
  and the empty path naming the level the read stands at;
- `get_state`, `get_deriv` and `get_mode` on a primitive alone;
- `get_input` and `get_output` on a primitive's ports or an assembly's
  faces, with `get_input_face` and `get_output_face` retired;
- a name asked on the wrong side refused as `:input_not_output` or
  `:output_not_input`, with the other selector at the same address in hand
  and no producer in the payload;
- the integration read as a `get_output` with the empty path.

The user ruled the mirror refusal on 2026-12-11. The alternative was a
plain miss on both sides, and D-517 records why it lost.

## 2. The size, counted at `dc3d021e`

Occurrences of the retired names, by `rg -o`:

| Where | `get_input_face` | `get_output_face` | `GetInputFace`, `GetOutputFace` |
|---|---|---|---|
| `src/` | 26 | 23 | 28 |
| `test/` | 160 | 100 | 0 |
| `examples/` | 17 | 2 | 0 |
| `docs/src/` | 16 | 5 | 2 |
| `design/companions/` | 6 | 25 | 0 |
| `README.md` | 0 | 0 | 0 |

No `get_input` or `GetInput` exists in `src/`, `test/`, `examples/` or
`docs/src/` at that tip, so the new names collide with nothing. The
inspector's repository uses neither face selector outside its design
records, so no pin bump is expected.

## 3. Seams the prototype reads

D-517 leaves these open, and the prototype takes a reading on each for the
readings round.

1. **The plain-miss reasons.** A missed input is `:unknown_root_input` at
   the root and `:no_input_face` below it. A missed output is `:undeclared`
   at a primitive and `:unknown_output_face` at an assembly.
   `:unknown_root_input` is shared with the write side of §11.3.
2. **The side a `:port_shape` refusal names**, `:input_face` beside
   `:output_port` today.
3. **The messages** that name a retired selector, among them the store
   selectors' `:assembly_path`.
4. **The tutorial's prose** where a page explains a spelling the new family
   changes, such as the leaf's path in `docs/src/tutorial/autopilot.md`.
   The renames there are mechanical, and a change of prose is the user's.

## 4. The rulings of the readings round

The prototype reported on 2026-12-11 with its gate green, and the user
ruled the same day.

1. **A miss is `:undeclared` at every level.** A missed name under
   `get_input` or `get_output` takes the reason every other selector
   uses, with the family in the payload. `:unknown_root_input`,
   `:no_input_face` and `:unknown_output_face` leave `ReadResolution`. The
   three were the face selectors' own, split by the root and by the kind of
   level, and D-517 makes neither matter to these two reads. The write
   side keeps its reasons, and the read side no longer shares
   `:no_input_face` with `ConditionResolution`.
2. **The side names are matched, by side and by kind of level.** A
   primitive has ports and an assembly has faces, so the payload says
   `:input_port` or `:output_port` at a primitive, and `:input_face` or
   `:output_face` at an assembly. The user asked for a matched pair in
   place of `:input_face` beside `:output_port`. The coordinator chose
   these four, since they follow D-517's own sentence and need no second
   vocabulary for the evened miss at an assembly. `ConditionResolution`'s
   `role` follows at a primitive, where `:input_face` becomes
   `:input_port`. `:assembly_face` stays where no side exists, at `signal`
   and at a condition on an assembly.
3. **The messages stand as the prototype wrote them.** The wrong-side
   refusal names the other selector at the same address and no longer
   offers `signal` as a second remedy.
4. **Three tutorial passages change with the names.** `autopilot.md` reads
   the face, `get_output("sensing/air_data", :h_meas)`, and says so.
   `engage.md` and `linearize.md` each name the empty path where they
   introduce a root read. The user may rework them in the review pass.
5. **A `get_output` that lands on a root input may resolve.** The old code
   refused it as an assembly's path. The user has nothing against it
   unless something breaks. The probe found that the build admits no such
   wire. An `output_wires` entry from the level's own input face is
   refused as `PathResolution` with `:unknown_child`, at the root and one
   level down, so no read reaches the case (`probes/p06_passthrough.jl`).

6. **An integration read is defined by the path, for both selectors.** A
   `get_input` or a `get_output` with the empty path is one, and one with
   any other path is an inspection read. D-517 had named `get_output`
   alone, carrying over the term's old extension. The user ruled it and
   had D-517 amended in place for this and for rulings 1 and 2, since the
   entry was the day's own and unpushed.

Agreed with them: the two asserts on D-406's refusal go from
`test_bindings.jl`, the other selector in a refusal is derived from the
authored spelling, `design/rules/code_rules.md` changes with the code, the
sketch `design/prototypes/dual_model_uses.jl` is renamed and rerun at the
landing, since it imports a retired name, and the dotted face names of `trim_environment_walkthrough.md` are
recorded in `pending.md` and left out of this increment. The write side
keeps a root and below-root split for a missed input, which the read side
no longer has, and that goes to the audit's list as F48.

## 5. The shape built

The prototype is the implementation. Its patch is `selector_family.patch`
beside this file, taken against `c61864cf`: 35 files, 770 insertions and
709 deletions. It applies cleanly to `4ce71eb0`, the docs commit of the
readings round.

- **`src/readers.jl`**, 454 lines changed at the first round.
  - Gone: `GetInputFace`, `GetOutputFace`, `get_input_face`,
    `get_output_face`, the two face rebases, `_parsed_face`, `_selpath`,
    `_spell_face_leaf`, `_read_shape(::GetOutput)` and the two separate
    table resolvers.
  - New: `GetInput(path, leaf)` and `get_input(path, leaf = "")` with their
    docstrings, and `ReadSelector` with five members. `_walked_address`
    walks a path from the mount and parses the leaf, for both rebases.
  - One table rebase, `_rebase(::Union{GetInput,GetOutput}, …)`. It finds
    the level, a primitive or an assembly, and the names on the side asked
    and on the other side. It supplies a bare primitive's `u` or `y` for a
    headless address and refuses it as `:port_shape` elsewhere. It refuses
    a wrong-side name, and a miss as `:undeclared` with the side by the
    kind of level. A primitive's output rebases to its own port. Any other
    name goes through `terminal_producer`: a `get_input` that lands on a
    root input stays a `GetInput("", x)`, and every other read becomes the
    `GetOutput` of the port it lands on.
  - One resolver for both table selectors, off `layout.addr[(path, head)]`.
  - The docstrings of `get_output`, `GetOutput`, `get_input` and `GetInput`
    state the two kinds of level, the integration read by the empty path
    and the new refusals.
- **`src/diagnostics.jl`**. `ReadResolution` loses `producer`, with
  `_feeder` and `_feeder_reads`. `_other_side_read` derives the other
  selector of a wrong-side refusal from the read as authored. The messages
  of `:input_not_output`, `:output_not_input` and `:assembly_path` are new.
  The three face-miss branches are gone, and `_declares_noun` has the four
  side nouns. The binding, read-set and tap-list texts name the five.
- **`src/linearize.jl`**. `_tap_kind` takes `GetInput` for `u` and
  `GetOutput` for `y`, `_seeded_tap` dispatches on `GetInput`, and
  `_selpath` is `authored.path`.
- **`src/conditions.jl`**. The role of a primitive's input is
  `:input_port`, with its noun.
- **`src/precompile.jl`, `src/bindings.jl`**. The workload's `u` tap and a
  comment.
- **Tests**. A scripted rename over 14 files (`probes/rename.py`), and
  `map(get_input_face, …)` in `test_library_controllers.jl` as a closure.
  New testsets in `test_readers.jl` and `test_linearize.jl`, and new
  rendering asserts in `test_diagnostics.jl`. Two asserts on D-406's
  refusal leave `test_bindings.jl`.
- **Examples, docs and design files**. The examples and their tests,
  `docs/src/api.md`, five tutorial pages with the three passages of ruling
  4, both companions, and line 170 of `design/rules/code_rules.md`.

## 6. Checks and measurements

All on the worktree, after the revision to the rulings.

- The gate: 13399 assertions, all passed, in 37 files and 301.5 s. It
  predates one docstring sentence, the integration read's, added to
  `get_input` and `GetInput` afterwards.
- The examples' tests: Longitudinal 344 of 344.
- The Documenter build of the whole site, with doctests and
  `checkdocs = :exports`: exit 0, after that sentence and the tutorial
  edits.
- The docstring roster: no forbidden token and no summary at twenty words.

No measurement was taken. The compiled reader keeps its form, a `CellRead`
at a location, the rebase runs once per resolution, and the existing
allocation testset passes.

## 7. What the tests pin, by property

Each mutant ran through `probes/mutants.jl`, and `probes/mutants_summary.txt`
holds the counts. All eighteen went red. M2 to M6, M10 to M13 and M16 ran
before the revision and not after it, since neither their needles nor the
code they test changed.

| Property | Testset | Mutant |
|---|---|---|
| A wrong-side name is refused at an assembly root, at a primitive under a mount and by path, with no candidates and the selector as authored | `test_readers`, "a name asked on the wrong side…"; `test_bindings` | M1, a plain miss in its place |
| The refusal's message names the other selector, with the leaf and the mount kept | `test_diagnostics`, rendering | M2, the message repeats the refused selector |
| A key shared by both contracts (D-210) resolves on both sides | `test_readers`, same testset | M3, the other side takes precedence |
| `get_input` and `get_output` read at an assembly's path, at the root, at a primitive's path and under a mount, and one set mixes an inner face with a store read, on a simulation and a snapshot | `test_readers`, "`get_input` and `get_output` read a level's…" | M4, `get_output` refuses an assembly's path; M5, inputs taken at the mount; M6, the path not joined to the mount |
| A headless address reads a bare primitive by path and is refused at an assembly and at a named contract | `test_readers`, the bare-port testset | M7, no default face by path; M8, an assembly takes it; M9, a named contract takes it |
| The store selectors refuse an assembly | `test_readers`, "the store selectors still refuse…" | M10, the refusal dropped |
| A `u` tap by path that lands on a root input equals the flat linearization | `test_linearize`, "a `u` tap takes `get_input` at any path…" | M11, every read lands as a `get_output` |
| A `u` tap whose input a component feeds is `:internally_wired`, with its producer | `test_linearize`, same testset | M12, every input lands as a `get_input` |
| The old one-argument spellings fail loudly | `test_readers`, the store-selector testset | M13, `get_input(::Symbol)` restored |
| A miss is `:undeclared`, with the side by the kind of level | `test_readers`, the level-reads testset; `test_bindings`; `test_linearize` | M14, ports at every level; M15, a missed root input keeps `:unknown_root_input` |
| The `u` list admits `get_input` alone | `test_linearize` | M16 |
| A condition's entry on a primitive's input has the role `:input_port` | `test_conditions` | M17, the role back to `:input_face` |
| `:input_port` prints as "input port" | `test_diagnostics`, rendering | M18 |

## 8. Bookkeeping at the landing

- The patch lands as one code commit on top of `4ce71eb0`, after the
  routed runners pass on the real tree.
- `design/prototypes/dual_model_uses.jl` takes the new spelling, is rerun,
  and has its "Verified" line updated.
- `design/pending.md` loses the deviation bullet, and its work-order
  bullet takes the stage reached.
- F23 of `design/increments/roadmap_api_audit.md` moves to the settled
  list with the commit's hash.
- The inspector's repository names neither retired selector outside its
  design records, so its pin stays.

## 9. Out of scope

- The write side's reasons for a missed input, F48 of the audit's list.
- The uneven port and face wording across the two sides, F49 there.
- The dotted face names of `trim_environment_walkthrough.md`, an
  unordered item of `pending.md`.
- The log, the reports and the other increments' records, which keep the
  vocabulary of their day.

## 10. The cold review's charter

The reviewer reads the patch against §14.4, §14.9, §14.10, Appendix C and
D-517, with an open mind, and an empty review is acceptable. It probes
outside the tree.

- The table rebase, cell by cell: the side, the kind of level, the root or
  a mount, a path or the empty one, a named or a headless address, and a
  hit, a miss or a wrong-side name.
- Every `get_output` site that kept its spelling still reads the cell it
  read at `c61864cf`.
- The scripted rename, for a site it rewrote wrongly: a headless
  `get_output_face()`, a selector passed as a function, a name inside a
  string or a message.
- `_other_side_read` under a label, a mount, a leaf with steps, and a
  `Symbol` or a string leaf.
- The rebase's branch for a read that lands on a root input without being
  a `get_input`. The build admits no wire that reaches it (ruling 5), so
  the reviewer says whether any code there is dead.
- The sweep D-517 implies: every site that constructs a holder type, every
  message, comment, docstring and `Design:` line that names a selector,
  and every retired name left outside the log, the reports and the
  increments' records.
- The docstrings of `get_input`, `get_output`, `GetInput` and `GetOutput`
  against `design/rules/docstring_rules.md`.
- The gate on the Julia floor, which also covers the docstring sentence
  the prototype's gate predates, and all eighteen mutants rerun, each
  reverted alone on a scratch copy.

No survivor is known or accepted in advance.

## 11. The review's record

An independent high-tier agent reviewed `0a36bbac` cold on 2026-12-11, in
its own worktree at `292d3080`. It found no wrong behavior.

Its checks: the gate on Julia 1.13.4, the floor, at 13399 assertions, all
passed; the examples' tests at 344 of 344; the Documenter build of the
whole site, with the peer session's `c4da0932` in, exit 0; the table
rebase cell by cell against `signal`; `series`, `gather` and linearization
by path and under a mount; the rename redone with its own regex and
diffed against the commit; and every kept `get_output` site reading the
same address key as before.

The findings, and what became of each:

| Finding | Outcome |
|---|---|
| F1. Nothing pinned that `get_input` in the `y` list is refused. It predates the increment. | `da30dca9` adds the tap `g` to the collecting testset of `test_linearize.jl`. |
| F2. The `:port_shape` message for an assembly's input face was never rendered. | `da30dca9` adds the rendering assert in `test_diagnostics.jl`. |
| F3, F4, F5. Three stale comments: "six selectors", "a face selector", and the integration read given to `get_output` alone in `src/readers.jl`. | Fixed in `da30dca9`. |
| F6. §11.2 spelled the integration read as `get_output("", name)` alone. | The docs commit `420ff8d4` names both selectors. |
| F7. §14.10, Appendix C and the `:internally_wired` message call a fed tap's input a face, which is wrong at a primitive. | `420ff8d4` says "input" in the spec. The message stays with F49. |
| F8. A wrong-side refusal can propose a read whose leaf step then fails. | No fix. The step's own refusal follows. |
| F9. "They are none" at an assembly with no faces on a side. It predates the increment. | No fix. |
| F10. One line of `get_input`'s docstring ran to 106 characters. | Rewrapped in `da30dca9`. |

The mutants. The builder's eighteen all went red under the reviewer's own
runs. Of the reviewer's ten, seven went red. X4, the `y` list widened to
take `get_input`, and X6, the assembly branch of the `:port_shape` message
narrowed to the output side, survived and are F1 and F2. After the fix the
fixer ran both red, X4 on `linearize` with one failure and two errors, X6
on `diagnostics` with one failure.

One survivor is accepted. X3 gives a wrong-side refusal a `declares`, and
no test pins its absence. Appendix C gives that field to a miss and to
`:port_shape` alone, and F49 asks whether the wrong-side refusals should
carry it, so a pin now would fix a state the messages pass may change.

The fix commit's gate read 13401 assertions, all passed, in 330.1 s.

The reviewer then read the delta, resumed with its context. Every finding
the two commits address is closed, nothing new is introduced, and it does
not object to X3. Its two touch-ups to the spec, a rewrap in §11.2 and
"a fed input" in §14.10, went into the commit that adds this section.

## 12. State and scratch

- Stage reached: the code landed as `0a36bbac` on 2026-12-11, the patch
  applied to the real tree with the sketch renamed and the deviation
  bullet deleted. On that tree the gate read 13399 assertions, all passed,
  in 327.7 s, the examples' tests 344 of 344, and the sketch ran to its
  end with the numbers its companion quotes. The record is `44e7a035`.
  The cold review is next.
- The review is done and its fixes are `da30dca9` and `420ff8d4`. What is
  left is the user's diff check of the arc, the push, and the clearing of
  the scratch.
- The reviewer's worktree is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_review`,
  with its notes in `selector_family_review_notes.md` and its probes under
  `selector_family_review_probes/` beside it.
- A peer session committed `c4da0932` to the same tree during the
  landing, on the tutorial's chapters 1 to 3. It touched
  `docs/src/tutorial/linearize.md` in other hunks than the patch's, and
  nothing of either was lost. The Documenter build has not run on the two
  together.
- The worktree is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family`,
  on the branch `proto/selector_family`, uncommitted on `c61864cf`.
- The prototyper's notes are
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_notes.md`,
  and its probes and logs are under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_probes/`.
  The four files the record rests on are copied to `probes/` beside this
  file.
