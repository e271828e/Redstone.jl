I made the three edits you asked for and re-ran the battery. Everything passes except `check_rows.jl`, which still reports 418 until your rebaseline. Nothing is committed, staged or stashed. Only the three files in my worktree changed.

**D-432**, placed after its 2026-11-26 annotation and before **Rejected.**:
"Annotation (2026-12-06): amended by D-511. A face name is an identifier since D-511, so the rejection of level-relative endpoints loses its reason that a face name may hold a dot. Its other reason stands, and so does the position, which D-511 does not reopen."

**D-488**, placed at the end of its Rationale, before **Rejected.**:
"Annotation (2026-12-06): amended by D-511. A face name is an identifier since D-511, so the reason that a face name may hold a dot no longer holds. The position stands, and D-511 does not reopen it."

**Amends line, unchanged:** "Supersedes D-418. Amends D-046, D-211, D-276, D-437 and D-510." I did not add D-432 or D-488. The log rules do not tie an annotation to an Amends line: rule 10 asks only for the annotation on the older entry. These two positions are not changed either.

**§14.4 sentence now:** "Then `get_input_face("wing_throttle")` and `get_input_face("wind[1]")` both resolve, and `get_input_face("wing.throttle")` is refused as an unknown face, by its head `wing`."

**Battery**, from `design/`, each tool as its own command:

| Tool | Last line |
|---|---|
| `linkify.jl` (first run) | "contents: 115 entries" |
| `check_refs.jl` | "OK — every citation and every anchor resolves." |
| `check_rows.jl` | "COVERAGE SHRANK — rows no longer cited by the spec: [418]" |
| `check_glossary.jl --strict` | "OK" |
| `check_bold.jl` | "OK — every bold span in a rewritten chapter carries its D-citation." |
| `linkify.jl` (last run) | "contents: 115 entries", and spec.md and log.md are byte-identical before and after, so it changed nothing |

`audit_fragments.jl HEAD`: D-432 and D-488 each gain D-511 citations and lose nothing. The two LOST entries are the same D-276 mis-paired backtick stretches I reported before.

**`git diff --stat`:**
```
 design/code_map.md |  77 ++++++++++++--------
 design/log.md      | 206 ++++++++++++++++++++++++++++++++++++++++++++++++++++-
 design/spec.md     | 164 ++++++++++++++++++++++++++----------------
 3 files changed, 356 insertions(+), 91 deletions(-)
```
