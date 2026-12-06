## 1. State

The draft is done. It is the uncommitted diff in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_docs`, touching only `design/spec.md`, `design/log.md` and `design/code_map.md`. Nothing is committed, staged or stashed. The battery is green except `check_rows.jl`. That tool fails only because D-418 is no longer cited by the spec, which is expected, and the fix lands with the commit (section 9). My notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_docs_notes.md`.

## 2. D-511 in full (citations shown bare; the file holds them linkified)

### D-511 — Make every declared name a Julia identifier

**Status.** ratified

**Position.** Every name the user declares, and an address or a path can mention, is a Julia identifier. The bundled rulings:

- The rule covers a child name, a face, a contract key, a store key, and a field of a value the leaf walk opens. The test is `Base.isidentifier` as it stands, and the framework adds no rule of its own.
- A tuple container's index is the one path segment that is no name. It appears only behind its container's field, as `units/1`.
- Only a `NamedTuple` container may be name-transparent. A tuple container declared so is refused as `TransparentContainerUnknown` with reason `:tuple`, an empty tuple included.
- The face selectors parse their head, as the path selectors do, on every reader that takes them, a binding's reads and a mounted read included. The head is then looked up among the level's faces. A `Symbol` leaf is its string. An unknown face is reported by its head, the level's faces in hand. The headless form at a bare contract stays (D-437).
- One diagnostic kind, `IllegalName`, refuses a name that is no identifier at every site, and replaces `FaceNameIllegal`. It carries the component path, a `site` of `:child`, `:face`, `:contract`, `:store` or `:field`, the refused `name` and the `declaration` that writes it. A field of a walked value also carries its `entry`, its dotted `position` and the `declared` type. The message for an empty name keeps the hint that a bare port is spelled by omitting the name.
- The passthrough helpers' default separator is `_`. They check neither `sep` nor `prefix`, and a label that is no identifier meets the face check at build.
- Every leaf has exactly one address, and every name the framework prints for a leaf resolves as a leaf address.

Supersedes D-418. Amends D-046, D-211, D-276, D-437 and D-510.

**Spec.** §8.2, §8.5, §8.6, §8.8, §14.4, Appendix B, Appendix C

**Rationale.** `leaf_names` prints a leaf's name by joining each field's name with `.` and each index as `[i]`, and it writes a field name verbatim. The parser splits an address at every `.` and `[` and requires each name to pass `Base.isidentifier`. D-510 promised that every leaf has exactly one address and that every printed name resolves, and narrowed the second promise to leaves whose field names are identifiers. The tie broke on any other field name. A `NamedTuple`'s `Symbol("x.y")` inside `pose` printed `pose.x.y`, which the parser refused at `.x`, and `var"a b"` printed a name no selector parses. In `@NamedTuple{var"x.y"::Float64, x::@NamedTuple{y::Float64}}` both leaves printed `x.y`, the address resolved to the second, and nothing reported it.

A name was read in three ways, and the build refused none. A face selector matched its head against the level's face list, the longest first (D-418), and a face name was an arbitrary string with no `/` (D-046). A path selector parsed its head as an identifier, and that head is a store key or a primitive's output port. A step parsed as an identifier. So a primitive's port was checked as a face and read as an identifier. An output port `a.b` built, and `get_output("c", "a.b")` was refused as an undeclared port `a`. A root face that starts with `.` or `[` could not be read at all. Where faces `pose` and `pose.v` both existed, the leaf `v[2]` of the face `pose` had no address through `get_output_face`. A `Group` child keyed `a b`, `a.b`, `1` or `a/b` built, the last with a path that reads as two segments.

The user prefers coherence over permissiveness, and expects the limit not to bite in practice. The dot gets one meaning, a step into a value. An identifier cannot start with `.` or `[` and cannot be another name followed by steps, so the headless misreading and the shadowed leaf both go. A primitive's ports stay faces, under one rule. An address parses without a build in hand. Loosening after the release breaks nobody, and tightening does.

`Base.isidentifier` is public on the Julia floor, 1.13. It admits `θ`, `x′`, `x!`, `a₊b` and keywords such as `end`, and refuses `true` and `false`. It refuses the empty name and a name holding `/`, so the no-`/` and non-empty invariants of D-046 fold into the one test. Uniqueness across an assembly's two boundary declarations stands (D-170).

The dotted faces lived in the tests, about sixty passthrough calls and twenty-five `var"..."` keys. The only passthrough calls in the examples and the tutorial pass `prefix = ""`, and every face they declare is an identifier. A dotted face cost `var"left.brake"` wherever faces key a `NamedTuple`, a condition's `u` first.

A child name is a path segment, so it falls under the rule. A refused child name gives no child. The field name of a transparent container is no path segment and is not checked. A tuple's index names nothing, so it is the one segment that is no name, and it stands behind its field. A transparent tuple would put a bare index where a name goes, and its default face under the `_` separator would be `1_e`. The user would not have the framework refuse a combination of defaults, so the refusal meets the author's own declaration of transparency. D-211 itself says the field segment earns its keep where the roster name informs, as in `"aircraft/2"`. An empty tuple declared transparent is refused too, since a parametric roster would otherwise pass at size zero and fail at size one.

With every face an identifier, a face that is a prefix of the address and is followed by the end, a `.` or a `[` is exactly the parsed head. The match and the parse return the same head for every address the build admits, so the match retires with nothing lost. A headless face address with a syntax error is now `:leaf_syntax`, where it was `:port_shape`, since the path selectors parse first too. A parse failure names no face, as on a path selector. A value read is untouched. `signal` takes a name and no address, and looks it up whole (D-488).

`IllegalName` sits in the family of `IllegalPortType` and `IllegalStoreField`. A type that is both unstorable and misnamed is refused as `IllegalPortType` alone, since placement keeps one refusal per entry. The refusal of a transparent tuple is a new reason on `TransparentContainerUnknown`, so that kind now refuses a container that is known and its name says less than it does. Its rename is left to the exported-name audit, which reviews the diagnostics' names together.

The helpers' default labels are identifiers, since every child segment is an identifier or an index. A check of `sep` and `prefix` in the helper would be a second test of one name.

The probes and the prototype are in `increments/20261206_identifier_names/`.

**Rejected.**
- *The least restrictive rule, identifiers for walked fields, store keys and a primitive's output ports, and for a face any string that does not start with `.` or `[` and is not another face followed by steps that resolve in that face's type:* two rules for one concept, since a primitive's output port would be an identifier and an assembly's face a free string, and a type-aware check for the shadowing.
- *A quoting form in the address grammar:* the user took the refusal, and the discussion did not develop it.
- *Loosening the parser to any name without `.` or `[`:* it would admit `a b`, `1` and `true` to no one's use.
- *Naming a transparent tuple's children `c1`, `c2`:* one element would be spelled `units/1` in a named container and `c1` in a transparent one, the framework would invent a name the author never wrote, and the letter could collide with a real field.
- *Keeping the dot as the passthrough default:* the policy forbids it. D-276's annotation of 2026-10-01 held that no other separator marks grouping as the dot does beside an identifier's underscores. The loss is taken as cosmetic. A face name is an opaque token, nothing parses the prefix back out, and uniqueness is checked.
- *Accepting an empty tuple declared transparent:* a parametric roster would pass at size zero and fail at size one.
- *A check of `sep` and `prefix` in the passthrough helpers:* a second test of one name.
- *One walk for the storable test and the name test:* it would change `unstorable_position`'s three callers for no gain, and the two walks already share their parts.
- *Renaming `TransparentContainerUnknown` here:* the exported-name audit reviews the diagnostics' names together.
- *Superseded position — a face name is an arbitrary string, checked only for `/`, emptiness and uniqueness (D-046):* the free string let a face shadow a leaf, left a face that starts with `.` or `[` unreadable, and gave a primitive's port two readings.
- *Superseded position — a face selector's head matched against the level's face list, the longest name first, and a `Symbol` naming the face whole (D-418):* the match existed because a face name could hold a dot. It equals the parse once every face is an identifier.
- *Superseded position — the decline to reserve `.` in face names (D-276's annotation of 2026-10-01, D-418's Rejected list):* it kept a build warning addable after a release, which a reservation was not. The user ruled the other way round, that loosening after the release breaks nobody and tightening does.
- *Superseded position — every printed name resolves only where the leaf's field names are identifiers (D-510):* the build now refuses any other field name.

## 3. Annotations on older entries (all dated 2026-12-06, "amended by D-511")

- **D-046**, at the end of the entry: a face name is a Julia identifier, an assembly face or a contract key alike. That folds the no-`/` and non-empty invariants into one test, refused as `IllegalName`. Uniqueness stands. The passthrough default separator is `_`, not the dot.
- **D-211**, at the end of the entry: only a `NamedTuple` container may be name-transparent, so the bare `"1"` goes and a tuple's elements keep `"field/1"`. Every child name is an identifier.
- **D-276**, first bullet, after the 2026-10-29 annotation: every face name is an identifier, so the face selectors parse their head as the path selectors do, and a `Symbol` leaf is its string. The 2026-09-30 match retires and the 2026-10-01 decline is reversed.
- **D-276**, the diagnostics bullet, after the 2026-12-05 annotation: every field name the walk opens is an identifier, so every printed name resolves.
- **D-418**: its Status becomes `superseded → D-511`. No annotation added.
- **D-437**, passthrough bullet: the default label is `integrator_u` or `integrator_y`.
- **D-437**, readers bullet ("amended by D-511, which supersedes D-418"): a face selector parses its address, and a headless one takes the default face as its head, which is then looked up as any face. A headless address with a syntax error is `:leaf_syntax`, before the shape is read.
- **D-510**, the bullet with the qualifier: the build refuses a field name that is no identifier, so every printed name resolves, with no qualifier.

## 4. Spec edits

- **§8.2 State and mode declarations:** new paragraph after "a bare `x` may sit beside a named `m`". A store's keys are identifiers, and so is every field name the leaf walk opens in an `s` or `m` value. A continuous state opens none. A failure is `IllegalName`, a field with its dotted position.
- **§8.2 `u_types`:** new paragraph after "written `(;)`". A contract's keys are faces and so identifiers, and so is every field the walk opens in a value the table places (an output port or a root input). A failure is `IllegalName`.
- **§8.5:**
  - "Field names are path segments." gains: a child's name is an identifier, and any other is refused as `IllegalName` (D-511).
  - Container children gain the bold R6 ruling: a tuple's index is the one segment that is no name and appears only behind its field, as in `"aircraft/2"`. A NamedTuple's keys are child names.
  - Transparency: "`"key"` and `"1"` in place of `"field/key"` and `"field/1"`" becomes "`"key"` in place of `"field/key"`". A new paragraph follows with the bold R7 ruling, only a `NamedTuple` container may be declared name-transparent, because an index is no name.
  - Bullet "must name a container field" becomes "a `NamedTuple` container field". A tuple container is refused the same way with `:tuple`, the empty tuple included.
- **§8.6:** the face-name paragraph is rewritten.
  - Before: "Face names are arbitrary strings with three build-checked invariants … `FaceNameIllegal` … `"pilot.throttle_axis"` … document the house style without legislating it."
  - After: the bold R1 policy and the sites it covers. Then the `Base.isidentifier` test, with what it admits and refuses. A face name therefore holds no `/`, no `.` and no `[` (with a glossary link for leaf address). Then the bold R4 ruling, the `IllegalName` refusal. Uniqueness (D-170) and the bare-port sentences are kept. Author convention now holds "within the identifiers", and the helpers' default joins with `_`.
- **§8.8:**
  - The sketch: `sep = "."` becomes `"_"`. The comments become `aircraft_pilot_throttle_axis` and `ldg_damaged`. The example's explicit `sep = "_"` is dropped, since it is now the default, and the comment is realigned.
  - "A face name containing dots is a legal final path segment … slash is the only structural separator" becomes the bold R5 ruling, the helpers' default separator is `_`, so a default label is an identifier.
  - The labels become `integrator_u`/`integrator_y` and `"gear_1_…"`.
  - "An explicit `prefix` is used verbatim" becomes "An explicit `prefix` and `sep` are used verbatim, and the helpers check neither". A bad label meets the face check as `IllegalName`.
  - `left.brake` becomes `left_brake` in two places.
- **§9.3:** `engine.mixture` becomes `engine_mixture`, in the prose and in the quoted message.
- **§13.3:** "unambiguous because face names may contain dots but never slashes" becomes "because a face name is an identifier and never holds a slash".
- **§14.4:**
  - "is then matched as any face" becomes "resolved as any face".
  - The matched-head passage becomes the bold R3 ruling, the face selectors parse their head as the path selectors do. The head ends at the first `.` or `[` and is looked up among the level's faces. A `Symbol` leaf is read as its string. An unknown face is refused by its head. In the example, `wing.throttle` becomes `wing_throttle`, and `get_input_face("wing.throttle")` is now refused naming `wing`. The `a`/`a.b` clause goes.
  - The D-510 qualifier sentence becomes the bold "Every name the framework prints for a leaf resolves as a leaf address" (D-511), since the build refuses a non-identifier field.
  - The `signal` example `"pose.v"` becomes `"pose"`.
- **§14.9:** `"wing.throttle"` becomes `"wing_throttle"`.
- **Appendix B:** `input_passthrough(…; sep = "_", …)`.
- **Appendix C:**
  - The `FaceNameIllegal` row is replaced by `IllegalName`: owning sections §8.2, §8.5 and §8.6, the collection points, the payload per site with the `:field` extras, the rule that a value refused as `IllegalPortType` or `IllegalStoreField` is not name-checked, and the empty-name hint.
  - The `TransparentContainerUnknown` row now lists `NamedTuple` container fields as candidates and gains `reason` (`:no_container` or `:tuple`).
- **Appendix D:** *container children* drops `"1"`, and the bare key now applies "where a `NamedTuple` field is declared". *face* reads "opaque tokens, each a Julia identifier".
- Mechanical renames of dotted example names: 12 occurrences.

## 5. Code map edits

- `src/assembly.jl`: `_children` calls `_named_child!` on child names, keyed container field names and keys. `_check_transparent` refuses a tuple (`:tuple`), and `_container_fields` lists `NamedTuple` containers only. `check_store_names` joins `check_stores` and `check_state_leaves`. `check_contract_names` now refuses as `IllegalName`, and the `FaceNameIllegal` sentence is gone. The passthrough default `sep` is `_`, with neither label checked. D-511 is added to Spec.
- `src/build.jl`: the layout gains `IllegalName`'s field arm after the unstorable arm, read off `misnamed_position`, one refusal per entry. D-511 is added.
- `src/diagnostics.jl`: `FaceNameIllegal`'s `:empty` becomes `IllegalName`'s empty name among the shape arms. A new bullet covers `IllegalName` with its sites and `TransparentContainerUnknown`'s `reason`. §8.5, §8.6 and D-511 are added.
- `src/leaves.jl`: `misnamed_position` sits beside `unstorable_position`. A new bullet covers `is_identifier`, shared with `parse_leaf` and `parse_steps`. `leaf_names` loses its qualifier. §14.4 and D-511 are added.
- `src/readers.jl`: a `Symbol` is read as its string. The mount step "matches" becomes "looks its head up". `_face_leaf` becomes `_parsed_face`. The `match_leaf` sentence becomes "a face selector parses its address as a path selector does". D-511 is added.
- `src/structure.jl`: `_check_face_names` refuses a non-identifier as `IllegalName` on its declaring side. The walk runs `check_store_names`. D-511 is added.

I checked every claim against the prototype's diff.

## 6. What I carried from D-418

- Its scope, the two face selectors with a binding's reads included. D-511 says "on every reader that takes them, a binding's reads and a mounted read included".
- "The path selectors parse the head as before, a field name being an identifier." It is now the model the face selectors follow.
- "A `Symbol` leaf names the face whole" did not carry. It is replaced by "a `Symbol` leaf is its string" (R3).
- D-418 says nothing about `signal`. Only `model.jl`'s comment cited it there. The live rule for `signal` is D-488's ("a string is a name and never an address"). D-511's Rationale restates that `signal` looks a name up whole, so the code's new citation of D-511 there lands on text.

## 7. False sentences the prototyper's list missed

- §9.3: the root input `engine.mixture`, twice.
- §13.3: `resolve_terminal`'s "face names may contain dots but never slashes".
- §14.4: `signal(sim, "", "pose.v")` reads the face named `pose.v`. The prototyper found none by `rg`, but it is at old line 14126.
- §14.4: "is then matched as any face" in the bare-contract sentence.
- Appendix D, *container children*: the bare key `"1"`.
- Log D-437: the default label `integrator.u`/`integrator.y`, and "matched as any face (D-418)". I annotated it (section 8, item 1).

Items on the prototyper's list I left:
- §8.6 old :4134, "A container declared name-transparent … goes by bare key". It is still true, since only a `NamedTuple` can be transparent.
- §8.6 old :4221, "opaque derived-contract tokens". It is still true: the notes' own R5 rejection says "a face name is an opaque token". The *face* glossary only gains "each a Julia identifier".
- §7.3: see section 8, item 3.

## 8. Questions flagged and left

1. **D-437 added to D-511's Amends line.** Your brief listed only D-046, D-211, D-276 and D-510. D-437 states the dotted default label and the D-418 match as live rules, and log rule 10 asks for an annotation. I added two annotations and the Amends mention. If you want the stated list kept, drop both.
2. **Two older entries argue with reasons that are now false.** I left them alone, since annotating a Rationale or a Rejected list goes beyond the policy's rules.
   - D-432, Rejected: "*Level-relative endpoints such as `engine.thrust`:* a face name may contain a dot (D-418)". Its second reason stands.
   - D-488, Rationale: "An assembly's and the root's names are faces, which may hold a dot, so no field access spells them."
   - Reading A: annotate each. Reading B: leave them, since each position stands.
3. **§7.3 got no sentence.** §7.3 is Part I, and spec_rules' "Meaning, not spelling" puts a rule about how names are spelled in Part II. So the store rule went into §8.2. The patched code cites §7.3 for it, so the code would need §8.2 instead:
   - the `check_store_names` comment, "§7.3, §14.4";
   - the `IllegalName` docstring, "§7.3, §8.5, …";
   - its `:store` message, "(§7.3, §8.6, §14.4)".
   - Reading A: change those citations to §8.2. Reading B: add a §7.3 sentence despite the Part I rule.
4. **"A bare `Symbol` is the short form of a plain name"** (D-276's bold sentence in §14.4, the *leaf address* glossary, D-276 bullet 1). I left all three as they are.
   - Reading A: it is an example, still true.
   - Reading B: it limits a Symbol to a plain name, which is now too narrow, since `Symbol("pose.v[2]")` reads `pose`'s field. The path selectors already parsed it that way before the patch.
5. **§9.1's list of structure-step checks** does not mention the name checks. That is not false, so I left it.

## 9. The battery (run from `design/`, each tool as its own `julia --startup-file=no` call)

- `linkify.jl`: pass. Last line "contents: 115 entries".
- `check_refs.jl`: pass. "OK — every citation and every anchor resolves."
- `check_rows.jl`: fail, exit 1. "COVERAGE SHRANK — rows no longer cited by the spec: [418]". This is expected, since D-418 is superseded and must not be cited. The fix is `check_rows.jl --rebaseline`, which edits `tools/row_baseline.txt` (drops 418, adds 511), as D-510's commit 4a410a36 did. That file is outside my three, so I did not touch it. I checked in a scratch copy that after the rebaseline the tool passes ("OK — every decision citation names an existing entry", exit 0).
- `check_glossary.jl --strict`: pass. "OK" (three existing advisory unmatched terms).
- `check_bold.jl`: pass. "OK — every bold span in a rewritten chapter carries its D-citation."
- `linkify.jl` re-run: a no-op. Byte comparison of spec.md and log.md is identical.
- `audit_fragments.jl HEAD`: 23 additions and 2 LOST.
  - The additions are D-511 itself, the new citations of D-511 in D-046, D-211, D-276 (×2), D-418, D-437 (×2) and D-510, and the annotations' new code spans and names. Those are `/`, `IllegalName`, `_`, `"1"`, `"field/1"`, `NamedTuple`, `:leaf_syntax`, `integrator_u` and `integrator_y`. D-437 also gains a citation of D-418.
  - The 2 LOST spans, with 3 matching junk "added" spans, are all in D-276. They are not real code spans. They are stretches of prose such as "` on a bare discrete struct, … A `", made by a backtick mis-pairing that already exists at HEAD (both LOST strings are HEAD's text). My annotations inserted text inside those stretches, so they changed. Every real code span in D-276 survives.

## 10. `git diff --stat`

```
 design/code_map.md |  77 +++++++++++++--------
 design/log.md      | 197 ++++++++++++++++++++++++++++++++++++++++++++++++++++-
 design/spec.md     | 164 +++++++++++++++++++++++++++-----------------
 3 files changed, 347 insertions(+), 91 deletions(-)
```
