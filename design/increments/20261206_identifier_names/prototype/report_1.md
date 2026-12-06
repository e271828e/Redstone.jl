# Prototype report: every declared name is an identifier

## 1. State

The increment is built. The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names` holds the uncommitted patch: 15 files, all under `src/` and `test/`, +710/−333. Nothing is committed, staged or stashed.
- The gate passes: 12,277 of 12,277 (12,202 at the tip).
- The examples' tests pass: 344 of 344.
- All 14 mutants I ran fail a test. The 15th, the longest-face matcher, is argued equivalent and was not run (item 13 below).
- Nothing is handed on.

Probes, logs and scripts are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_probes/`. My notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_notes.md`.

## 2. Acceptance list (section 9)

**The test**
- One predicate decides every name: **done**. `is_identifier(name) = Base.isidentifier(name)` in `src/leaves.jl`. Every build site calls it, and so do `parse_leaf` and `parse_steps`. The `predicate_loosened` mutant turns red.

**The refusals**, each `IllegalName`, collected with its pass:
- Child names: **done**, `test/test_assembly.jl:1761`.
  - `Group` keys `a b`, `a/b`, `a.b`, `1` and `true`.
  - A key of a keyed `NamedTuple` container.
  - A component field declared `var"my counter"` and a container field declared `var"my units"`.
  - These refusals are collected in `_children`'s pass.
- Faces: **done**, `test_assembly.jl:1761`.
  - Both sides: `1st` on `input_wires` and `g.out` on `output_wires`. The first is also a root face.
  - One face below the root, at path `inner`.
  - `test_assembly.jl:576` (flipped) refuses `sensors/out`.
- Contract keys of `u_types` and `y_types`: **done**, at a primitive root and below it.
  - `test_assembly.jl:1761`.
  - `test_assembly.jl:1660` (flipped) covers the `/` keys.
- Store keys of `x_init`, `s_init` and `m_init`: **done**, `test_assembly.jl:1761`.
- A walked value's field, with its position: **done**, `test/test_build.jl:2995`.
  - Covered: a port at depth (`inner.x.y`), inside an `SArray` of structs (`[1].x.y`), inside a tuple (`[2].x.y`), and a `NamedTuple` key (`k k`).
  - A root input, at a primitive root and at an assembly root.
  - An `s` value (`inner.x.y`) and a bare `m` value (`x.y`).
- A field inside an opaque leaf is never opened, so `HandleOut` builds: **done**, `test_build.jl:2995`.
- `/` and the empty name come under the same kind, and the empty name keeps the bare-port hint: **done**.
  - `test_assembly.jl:1651` (flipped).
  - The hint text is pinned in `test/test_diagnostics.jl` (rendering testset, `:855`).
- A name-transparent tuple is refused at its declaration: **done**, `test_assembly.jl:1761`. The empty tuple is refused too. The kind is `TransparentContainerUnknown` with the new `reason = :tuple`.
- `units/1` still builds: **done**, `test_assembly.jl:1761` and `:278`.

**The readers**
- `get_input_face` and `get_output_face` parse their head: **done**, `test/test_readers.jl:691`.
  - An unknown face is reported by its head: `"left.brake"` gives `field = :left`, with the faces as candidates.
  - A `Symbol` leaf is read as its string: `Symbol("pose.v[2]")` reads `pose`'s field.
- The headless form at a bare contract reads as on master: **done**. The existing tests stay green (`test_readers.jl` around `:884`).
- A mounted read, a binding read and a tap go through the same parse: **done**.
  - Mounted read: `test_readers.jl` mount testset, block "Parsed faces behind a mount".
  - Binding read: `:691`.
  - Taps: the `test_linearize.jl` taps `get_input_face("in.pose.v[2]")` (face `in` plus steps) now go through the parse and pass.
- Nothing in `src/` matches a face by prefix: **done**.
  - `match_leaf`, `match_face`, `_field`, `_face_leaf` and `_headless` are removed.
  - `test_readers.jl:691` pins `!isdefined(Redstone, :match_leaf)`.
- D-510's promise with no qualifier: **done**, `test_readers.jl:746`.
  - Over `parsed_model`, `readable` and `pose_model`, every `leaf_names` entry of every port, store and root input is joined to its head and read through `get_output`, `get_state` or `get_input_face`.
  - Each read returns the matching `_leaf_values` leaf, more than 20 leaves in all.

**The passthrough helpers**
- `aircraft_δe` at `test_assembly.jl:1358`, `integrator_u` (as `gain_u`) at `:1670`, `units_1_e` at `:1351`: **done**.
- An explicit `prefix` and `sep` are used verbatim, now tested with `sep = "__"`, and `prefix = ""` reads as on master: **done**, `test_assembly.jl:1321` and `:1351`.

**What still builds**
- `θ`, `x′`, `ω_eb_b`, `x!` and `a₊b` at every site, and a face named `end`: **done**, `test_assembly.jl:1761`.
- The library, the examples package, the README, the doctests and the precompile workload: **done**, with no edits outside `src/` and `test/`.
  - The library and precompile tests pass in the gate.
  - The README, `docs/src` and `examples/` declare no refused name (item 12 below).
  - I did not run the doctests themselves: no Documenter build (section 11).

**Measurements**
- First build: **done**, section 7.
- The allocation testsets are unchanged and green in the gate.

**Mutants**: section 8.

## 3. Readings

**1. The diagnostic of R4.**
- Reading: one kind, `IllegalName`, with fields `path`, `site`, `name`, `declaration`, `entry`, `position` and `declared`.
  - `site` takes five values, one per site: `:child`, `:face`, `:contract`, `:store`, `:field`.
  - `name` is always the refused name.
  - `declaration` says where the name is written:
    - for a child, the component field it comes from (`:children` for a `Group`);
    - for a face, `:input_wires` or `:output_wires`;
    - for a contract key, `:u_types` or `:y_types`;
    - for a store key, `:x_init`, `:s_init` or `:m_init`;
    - for a walked field, the entry's declaration: `:y_types`, `:root_input`, `:s_init` or `:m_init`.
  - `entry`, `position` and `declared` are used for walked fields only. `position` follows `leaf_names`' spelling and ends in the refused name.
- Collection:
  - A child refusal joins `_children`'s pass, which throws at the end of the level, as `ContainerMixed` does.
  - Face, contract-key and store refusals join the walk's list.
  - A port's or root input's field refusal joins `place!`'s layout list. It does not fight `IllegalPortType`: `place!` keeps one refusal per entry, and an unstorable type is refused first.
- `FaceNameIllegal` and its two invariants are gone. `Base.isidentifier` refuses `""` and `a/b` itself. The empty name's message keeps the bare-port hint.
- Alternative rejected: a separate kind per site, or keeping `FaceNameIllegal` beside a new kind. R4 asks for one kind, and both would split one policy.
- Probe: `probe_sites.jl`, log `probe_sites.log`, 24 refusals across every site.
- Hunks that change under the alternative: `diagnostics.jl` and every site's `push!`.

**2. The walker.**
- Reading: `misnamed_position(P)` in `src/leaves.jl`, a sibling of `unstorable_position`.
  - It shares `_named_parts`, `_joined` and `_atom`, and stops at every leaf and handle.
  - Index steps into an `SArray` or a tuple are not checked, since they name nothing. `NamedTuple` keys are checked.
  - It returns `(position, name)`.
  - For an `s` or `m` value, which `place!` never sees, it runs from the new `check_store_names` on the type of each isbits value.
  - A type that is both unstorable and misnamed gets `IllegalPortType` alone (`test_build.jl:2995`, `OddChar`).
- Alternative rejected: one generic walk serving both `unstorable_position` and the name check. It would change `unstorable_position`'s two predicate uses in `build.jl` and the `:primitive` message arm in `diagnostics.jl`, which reads `last(unstorable_position(...))`, for no gain. The two walks already share their parts.
- Probe: `probe_sites.jl`, the "unstorable and misnamed" case.
- Hunks under the alternative: `leaves.jl`, `build.jl` lines 395–460, and `diagnostics.jl`'s `:primitive` arm.

**3. The child-name check.**
- Reading: inline in `_children`, through `_named_child!(diags, path, field, name)`. It covers:
  - a component field's own name, `var"..."` included;
  - a keyed container's field name, when the container gives at least one child;
  - every `Symbol` key of a container, `Group` and keyed `NamedTuple` alike.
- A refused name gives no child, the same way a shadowed key gives none. So `Pathological`'s key `var"units/1"` is now `IllegalName`, not a collision.
- What it skips:
  - Indices. R6 allows them.
  - An empty or inert container's field name: it reaches no child, the D-212 reasoning.
  - A transparent container's field name, which is no path segment. Only `sample_times`' field sugar spells it, as a NamedTuple key.
- Alternative rejected: checking inside `_check_child_names`. It sees only the joined `"field/key"` segment and cannot split a key that holds `/`.
- Probe: `probe_sites.jl`.
- Hunks under the alternative: `assembly.jl` `_children` and `_check_child_names`.

**4. The refusal of a name-transparent tuple.**
- Reading: the kind stays `TransparentContainerUnknown`, with a new field `reason = :no_container | :tuple`.
  - `candidates` now lists only `NamedTuple` container fields.
  - The message for `:tuple` points to the `field/1` spelling.
  - An empty tuple declared transparent is refused by its type, since `()` is not a `NamedTuple`.
- Alternatives rejected:
  - Accepting the empty tuple: a parametric roster would pass at size zero and fail at size one.
  - A new kind: the problem is the same as today's, a declaration that names a field that cannot be transparent.
- Probe: `probe_sites.jl`, the transparent tuple and empty tuple cases.
- Hunks: `assembly.jl` `_check_transparent` and `_container_fields`, `diagnostics.jl`.

**5. The face readers after the parse.**
- Reading: `_parsed_face` replaces `_face_leaf` and the matcher. It works the way the path selector does:
  - `parse_leaf`; a refusal there goes through `_leaf_violation`;
  - then a supplied bare head, or `:port_shape`.
- What the two `_rebase` face methods share with the path selectors: `parse_leaf`, `_leaf_violation` and `_supplied_head`. What stays apart: the face-list lookup and the export chain.
- Payloads:
  - An unknown face gives `field = head` with `candidates = faces`.
  - `:input_face_not_output` gives `field = head`.
  - A parse failure carries `field = nothing`, as a path selector's does. Before, it carried the matched face or the whole address.
  - The old refusal at `readers.jl:1019` becomes `face in inputs`.
- A `Symbol` leaf is parsed as its string.
- `_leaf_violation`'s `kw...` lost its last user, so I removed it.
- Behaviour change: a headless face address with a syntax error now gives `:leaf_syntax` instead of `:port_shape`, matching the path selectors. No test pinned the old order.
- Alternative rejected: keeping a textual head supply (`string(head, leaf)`) in front of the parse. That is a second path beside the one the path selector already has.
- Probe: `test_readers.jl:691`.

**6. Other sites that read, split, match or compose a name.** None needed a code change except `signal`'s docstring.
- A condition's `u` entry: stays. It is an exact lookup in `_face_producer`.
- `TableBinding`'s `face`: stays. It is an exact name.
- The export chain and the mount step: simplified by the parse.
- Linearize taps: simplified. They go through `_rebase`.
- `trim.jl`: stays.
- `resolve_terminal`: stays. It splits on `/`.
- `descriptor.jl`: `chopprefix` on `field/` and `membership` both stay. The `isidentifier` call at `:461` is for docstring links, a separate concept, and stays.
- `descriptor.json` and `show.jl`: stay, they only print.
- `signal`: its docstring example was false and is fixed (section 5).

**7. The passthrough helpers.**
- Reading: they check neither `sep` nor `prefix`.
  - A bad label meets the face check at build, as `IllegalName` with `site = :face` and the `input_wires` or `output_wires` declaration named.
  - The message says to join words with `_`, as the helpers' default does.
  - The default labels are always identifiers, since child segments are identifiers or indices.
- Alternative rejected: checking in the helper. That is a second test of the same name, and the face check would still be needed for hand-written faces.

**8. The root faces.**
- Reading: no new site.
  - At an assembly root, the root inputs are `input_wires` keys, so `_check_face_names` covers them.
  - At a primitive root, they are `u_types` keys, so `check_contract_names` covers them. It runs for every primitive.
  - Root outputs are covered the same way, through `output_wires` and `y_types`.
- Probe: `probe_sites.jl`, "contract keys (primitive root)", and `test_assembly.jl:1761`.

**9. Rate keys, `at` prefixes and other places keyed by a child path.**
- Reading: untouched. A `sample_times` key refers to a child segment (`var"units/1"` stays valid for a tuple element) or to a field name for the sugar. `at` prefixes are paths. Neither declares a name, and the walk is matched against declared names.

**10. NamedTuple keys that no address mentions.**
- Reading: confirmed that none reaches an address or a path, by reading the call sites. No probe.
  - Read labels, trim's decision names and event names are keys of user tuples.
  - Bundle fields (`u`, `x`, …) are framework names.

**11. The seven name-transparent fixtures.**
- Reading: none holds a tuple in its transparent field.
  - `TransparentRoster`, `Colliding`, `Pathological`, `SelfNamed`, `Shadowed`, `TwoDeclared` and `PassedGroup` all name a `NamedTuple` field. `Pathological`'s tuple field `units` is not the transparent one.
  - `OpaqueDeclared` names a component field. `AbsentDeclared` names no field.
  - Only `Pathological` changes, because its key `units/1` is now refused.

**12. Library, examples, README and doctests.**
- Reading: none declares a refused name.
  - The two passthrough calls outside `test/` pass `prefix = ""`: `examples/src/longitudinal.jl:404` and `docs/src/tutorial/approach.md:97`.
  - `Group`'s doctest uses `prefix = ""`.
  - `rg` finds no `var"`, no dotted face and no "arbitrary string" in `README.md`, `docs/src` or `examples`.

**13. The mutant that keeps the longest-face match.**
- Reading: it is equivalent, so I name it a survivor and did not run it.
  - Once every face is an identifier, no face contains `.` or `[`.
  - A face that is a prefix of the address and is followed by the end, a `.` or a `[` is therefore exactly the parsed head.
  - The match and the parse return the same head for every address. They differ only on a face that is no identifier, and the build now refuses that face.
- The only honest pin is structural: `test_readers.jl:691` asserts `match_leaf` and `match_face` are undefined.

**14. The first build of a fresh process.** Unchanged, section 7.

## 4. Conflicts with R1–R8 or section 3

None with R1–R8. Departures from section 3, each above:
- Store keys and walked `s`/`m` fields are one new function, `check_store_names`, rather than two checks beside `check_state_leaves` and `check_stores`.
- The transparency refusal carries a new `reason` field rather than a new kind.
- `_face_leaf` and `_headless` went too, not only `match_leaf`, `match_face` and `_field`.

## 5. The shape built

**`src/leaves.jl`**
- `is_identifier`: added. The one name test, shared by the build sites and the parse.
- `misnamed_position` and `_misnamed_position`: added.
- `leaf_names`' docstring: lost its qualifier.

**`src/diagnostics.jl`**
- `FaceNameIllegal`: removed. `IllegalName`: added, with its message per site.
- `TransparentContainerUnknown`: gained `reason`, with a `:tuple` message arm.
- Two `ReadResolution` field comments: "matched face" became "face".

**`src/assembly.jl`**
- `_named_child!`: added, called in `_children` for fields, container field names and `Symbol` keys.
- `_container_fields`: lists `NamedTuple` containers only.
- `_check_transparent`: refuses a tuple container.
- `check_contract_names`: uses `IllegalName`.
- `check_store_names`: added.
- `input_passthrough` and `output_passthrough`: default `sep = "_"`, docstrings updated.
- `Group`'s docstring: gained a sentence on key names.

**`src/structure.jl`**
- `_check_face_names`: uses `IllegalName` per side.
- `_walk!`: calls `check_store_names`.

**`src/build.jl`**
- `place!`: gained the misnamed-field arm after the unstorable arm, and its comment says so.

**`src/readers.jl`**
- Removed: `match_leaf`, `match_face`, `_field`, `_face_leaf`, `_headless`.
- Added: `_parsed_face`.
- Both face `_rebase` methods: rewritten to parse.
- `parse_leaf` and `parse_steps`: use `is_identifier`.
- `_leaf_violation`: lost `kw...`.
- Comments updated, `signal_addr`'s included.

**`src/declare.jl`** (docstrings only)
- `u_types`, `y_types`, `input_wires`, `output_wires`: name `IllegalName`.
- `transparent_container`: `NamedTuple` only, and the tuple refusal.
- `x_init`, `s_init`, `m_init`: gained a sentence on `IllegalName`.

**`src/model.jl`**
- `signal`'s docstring example: `"pose.v"` as a face became `"pose"`.
- Its design comment: lost "holding a dot". D-418 stays in its citation list.

## 6. Tests that flipped, went or were renamed

**`test/test_assembly.jl`**: 33 changed `@test` lines.
- 61 dotted face literals renamed to `_` (from the passthrough default and the hand-written `HandWired` and `ldg`).
- The two explicit-`sep` tests moved from `"_"` to `"__"`.
- Testsets flipped to `IllegalName`: `:576`, `:1651` and `:1660`.
- `Pathological` (`:304`) flips from `ChildNameCollision` to `IllegalName`. Its collision point goes with its reason: a key can no longer spell a composite name.
- The `TwoProducers` producer is now `inner_a`.
- The `ldg` comment lost its sentence on dotted names.
- Added: the `assembly_identifier_names()` testset, and the `aircraft_δe` check.

**`test/test_readers.jl`**: 14 changed `@test` lines.
- Fixtures renamed: `DottedFaces`/`dotted_model`/`dotted_condition`/`wrapped_dotted` became `ParsedFaces`/`parsed_model`/`parsed_condition`/`wrapped_parsed`. The faces are now `left_brake`, `att_theta`, `pose` and `v`.
- The testset "a face name may hold a dot" became "a face selector parses its head" (`:691`). Its "longest face wins" point now pins the opposite: `"pose.v"` reads `pose`'s field, so no face can shadow a leaf, and `"v"` reads the other face.
- The mounted read now crosses a renamed export chain (`outer_left_brake`) and also reads `pose.v[2]`, `v[2]` and `pose.m[1,2]`.
- The mount-refusal fields are now `:att_theta` and `:left_brake`.
- `signal`'s testset: "a dot is part of the name" goes with its reason. `Symbol("pose.v")` is now refused, like any name with steps.
- Added: the D-510 testset (`:746`).

**`test/test_diagnostics.jl`**: 4 changed `@test` lines. The kind list gained 9 instances, the rendering uses `IllegalName`, and the message pins are new.

**`test/test_descriptor.jl`**: 1 changed `@test` line, `dut.k` to `dut_k`, with two comments.

**`test/test_library.jl`**: 1 changed line, `dut.k` to `dut_k`.

**`test/test_build.jl`**: added `build_field_names()`.

**`test/imports.jl`**: `FaceNameIllegal` replaced by `IllegalName`.

Recounts: 60 passthrough calls and 25 dotted `var"..."` keys in `test/`, confirmed with `rg -o`.

## 7. Measurements

- First build through `build` in a fresh process (`--startup-file=no --project=test`). I ran `probe_first_build.jl` once untimed, then five timed runs per tree on an idle machine, against the tip copy and the patch. Log: `first_build.log`.
  - Tip median 0.462 s (0.457–0.480).
  - Patch median 0.462 s (0.458–0.470).
  - The second build is 0.6 ms on both.
- The Dual sweep in the gate: 164 covered and 118 refused at the tip, 166 covered and 127 refused with the patch. The skipped count is unchanged at 63.

## 8. The mutants

Each was applied by `scripts/mutants.py`, run on one test file, and reverted. The mutant text is in `mutant_<name>.txt` and each run's log in `mutant_<name>.log`. The summary is in `mutants.log`. All 14 turned red:

| Mutant | Test turned red |
|---|---|
| `child_names` | `test_assembly.jl:309` (Pathological) and `:1761` errors |
| `faces` | `:578`, `:576`, `:1651`, `:1761` |
| `contract_keys` | `:1654`, `:1660`, `:1761` |
| `store_keys` | `:1761` |
| `transparent_tuple` | `:1761` |
| `sep_dot` | `:1226`–`:1229`, `:1254`, 23 failures in all |
| `predicate_loosened` | `:1654` (empty key admitted) and `:1761` |
| `port_fields` | `test_build.jl:2998` and `:3001` |
| `root_input_fields` | `test_build.jl:3009`, twice |
| `s_fields` | `test_build.jl:2995` errors |
| `m_fields` | `test_build.jl:2995` errors |
| `walker_first_level` | `test_build.jl:2998`, `:3001`, `:2995` |
| `walker_opens_opaque` | `test_build.jl:3005` (`HandleOut`) |
| `symbol_whole` | `test_readers.jl:691` errors |

Several mutants show as "Error During Test" rather than a failed assertion: an `only(...)` throws, and the rest of the testset does not run. They are still red. Every mutant was reverted; I checked with `rg` for each mutated string.

## 9. The gate and the examples

- Gate: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`, run in the worktree.
  - **Pass**: 12,277 of 12,277 in 12 min 17 s. Log: `gate_patch.log`.
  - Tip: 12,202 of 12,202, run from the copy `identifier_names_probes/tip`. Log: `gate_tip.log`.
- Examples: `julia --project=examples -e 'using Pkg; Pkg.test()'`.
  - **Pass**: 344 of 344, `Longitudinal`. Log: `examples_patch.log`.
  - Not run at the tip.

## 10. Bookkeeping for the coordinator

**`code_map.md`**
- `leaves.jl`: `is_identifier`, the one name test that the parse shares, and `misnamed_position` beside `unstorable_position`. `leaf_names` loses "where the leaf's field names are identifiers".
- `assembly.jl`:
  - `_named_child!` in `_children`.
  - `check_contract_names` refuses a contract key that is no identifier as `IllegalName`, replacing the `FaceNameIllegal` sentence.
  - `check_store_names` checks store keys and the walked fields of `s` and `m` values.
  - `_check_transparent` refuses a `Tuple` container (`:tuple`); `_container_fields` lists `NamedTuple` containers only.
  - The passthrough default `sep` is `_`.
- `structure.jl`: `_check_face_names` refuses a face that is no identifier as `IllegalName`, replacing "containing `/` or empty as `FaceNameIllegal`".
- `build.jl`: `place!` has a misnamed-field arm after the `IllegalPortType` arms, one refusal per entry.
- `diagnostics.jl`: `IllegalName` replaces `FaceNameIllegal`'s `:empty` among the shape arms. `TransparentContainerUnknown` gains `reason`.
- `readers.jl`: replace "On a face selector `match_leaf` matches the head …" and "`get_input_face` matches an input face …" with: the face selectors parse their head as the path selectors do, through `_parsed_face`.

**The new diagnostic, for Appendix C.** `IllegalName`: error, build, collected.
- Payload: component path, `site` (`:child | :face | :contract | :store | :field`), the refused `name`, and `declaration`. For `:field` it also carries `entry`, `position` and `declared`.
- Collection:
  - child names with `ContainerMixed`;
  - faces, contract keys and store keys in the walk;
  - port and root-input fields in placement;
  - `s` and `m` fields in the walk.
- `FaceNameIllegal`'s row goes.
- `TransparentContainerUnknown`'s row gains `reason` (`:no_container | :tuple`), and its candidates become the `NamedTuple` container fields.

**Spec and log sentences the policy makes false**
- §8.5:
  - `:3939` "path-named … `"field/1"`" stays.
  - `:3965–3968`: "`"key"` and `"1"` in place of `"field/key"` and `"field/1"`" — the tuple case goes.
  - `:4005`: "must name a container field" — it must name a `NamedTuple` one.
  - Child names need an identifier sentence.
- §8.6:
  - `:4134–4135` (a transparent container goes by bare key) needs "a NamedTuple container".
  - `:4206–4216`, the whole face-name paragraph: "arbitrary strings with three … invariants", "`pilot.throttle_axis`", "house style without legislating it".
  - `:4221` "opaque derived-contract tokens".
- §8.8: `:4819` (`sep = "."`), `:4844` (example `sep = "_"`, now the default), `:4856`, `:4940–4942`.
- §14.4: `:13900–13909` (matched head, longest wins, `Symbol` names the face whole, `wing.throttle`, `a`/`a.b`), and `:13918–13919` (D-510's qualifier).
- §14.9: `:15061–15062`, `"wing.throttle"` becomes `"wing_throttle"`.
- §7.3 and §8.2: the store-key and walked-field refusals.
- Appendix D, `:17259`: "opaque tokens".
- Log: D-046, D-211, D-276 (annotations), D-418 and D-510 (the qualifier), as section 5 of the record already lists.
- Code comments citing D-418 remain in `model.jl`'s design line. They now need the new entry's number.

**What section 5 of the record misses**
- `signal`'s docstring and its spec counterpart in Appendix B or §11.2, if the spec has the `pose.v` example. I found none by `rg`.
- The `x_init`, `s_init` and `m_init` docstrings, now edited.
- Appendix D's "opaque tokens".

## 11. Out of scope, and not shown

- The doctests were not run as a Documenter build. Only the doctest bodies were checked by reading: `Group`'s doctest uses `prefix = ""`, and no doctest prints a dotted label.
- The descriptor's `tuple` kind and the inspector were left alone.
- `descriptor.jl:461`'s `isidentifier` (docstring link resolution) stays outside the policy.
- The examples' tests were not run at the tip, only with the patch.
- The longest-face mutant was not run (item 13).
