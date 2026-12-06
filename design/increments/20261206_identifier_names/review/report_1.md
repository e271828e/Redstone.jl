# Cold review: identifier names (D-511), commits 01d91bf2 (docs) and 36ec1dba (code)

## 1. Verdict

No result is wrong. The gate, the examples' tests and the doctests all pass. Every check the increment adds refuses what D-511 says it refuses, with the payload Appendix C gives. D-510's promise held on 51 leaves of types the fixtures do not hold. Of the builder's 14 mutants, all 14 go red. Of my 24 extra mutants, 21 go red and 3 survive the wide routed sets. That gives 9 findings. Two are missing tests (F1, and the test half of F2). One is an open design point (F2). One is a docs error in an exported docstring (F3). The rest are bookkeeping or taste. Nothing in the record was contradicted.

## 2. Gate, examples, doctests

- **Gate.** I ran `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl` in the worktree on Julia 1.13.3, which is the floor (`julia = "1.13"`). It passed: `Redstone | 12277  12277  12m20.4s`, exit 0. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_probes/gate.log`. This matches the builder's 12,277.
- **Examples.** After one `Pkg.instantiate()` of `examples/test`, I ran `julia --project=examples -e 'using Pkg; Pkg.test()'`. It passed: `Longitudinal | 344 344`, "RedstoneExamples tests passed", exit 0. Log: `.../identifier_names_review_probes/examples.log`. This matches the builder's 344.
- **Doctests.** `docs/make.jl` runs them only in a whole-site `makedocs` (`doctest = whole_site`), with `DocTestSetup = :(using Redstone)`. I ran exactly that doctest pass without the HTML build: `Documenter.doctest(Redstone; manual = true)` under `--project=docs`, same setup. Script: `.../identifier_names_review_probes/run_doctests.jl`. It passed, `Doctests: Redstone | 1 1`, exit 0. Log: `.../doctests.log`. The tree holds exactly one `jldoctest`, in the `Group` docstring, and it passes `prefix = ""`. `docs/src` and `README.md` hold none.
- `git status --short` in the worktree was empty after every run and every mutant.

## 3. Findings

**F1. Missing test: the new order for a headless face address with a syntax error is unpinned.**
- D-511's rationale and C2 reading 5 record a behaviour change. A headless face address with a syntax error, such as `get_output_face(".1")` at a named contract, is now `:leaf_syntax` where it was `:port_shape`. The D-437 annotation states it as a rule.
- Mutant `r_headless_syntax_old_order` restores the old order in `_parsed_face` (`src/readers.jl:993-996`). A parse failure on an address that starts with `.` or `[` falls through to the shape logic.
- It survives `readers conditions trim linearize bindings devices dataplane roster`.
- Patch: `.../identifier_names_review_probes/mutants/mutant_r_headless_syntax_old_order.patch.txt`; summary in `.../mutants/summary.log`.
- Probe `probe_readers.log` shows the patched behaviour, which matches the docs: `get_input_face(".1")` at a named root gives `reason=leaf_syntax field=nothing step=".1"`.
- The suite's `"1st.x"` test covers a headed address only.
- Fix: in the parse testset of `test/test_readers.jl:691`, add one headless syntax error at a named contract (`".1"` → `:leaf_syntax`, `field === nothing`), and one at a bare contract.

**F2. Missing check or missing test, a design point for the coordinator: a name-transparent field's own name is unchecked, though the `sample_times` sugar keys on it.**
- D-511 says "The field name of a transparent container is no path segment and is not checked". The code skips it: `bare || _named_child!(…)` at `src/assembly.jl:180`.
- But §8.7 (spec l. 4652-4655) says the bare field name is the `sample_times` sugar key, and "a name-transparent container keeps it unchanged". So the user does write that name in the same key space as child paths.
- Probe `probe_edges.jl`, log `probe_edges.log`: a transparent `NamedTuple` field `var"a/b"` with `sample_times = (var"a/b" = Relative(2),)` gives `BUILT`, paths `["x"]`. The sugar key `"a/b"` reads as the path `a` / key `b`. `var"my units"` builds the same way.
- Separately, the exemption has no test. Mutant `r_transparent_field_checked` drops the `bare ||` so the field is checked. It survives `declare assembly build diagnostics leaves show descriptor library readers`.
- Fix: either check the transparent field's name too (drop `bare ||`, one line, and adjust D-511's sentence), or keep the exemption and add a test that pins it, with a sentence in D-511 saying why the sugar key is exempt.

**F3. Docs error: stale text on a transparent tuple's bare `"1"` key.**
- `src/assembly.jl:383-386`, the docstring of `resolve`, which `docs/src/api.md:49` renders: "The elements of a container declared name-transparent … go by their bare keys, `"1"` or `"left"`." A tuple can no longer be transparent.
- `src/assembly.jl:99`, the comment above `_children`: "contributed under their bare keys — `"key"`, `"1"` —". And `:103`: "the declared symbol must name a container field", which is now a `NamedTuple` container field.
- These are the only `"1"` hits the sweep found outside the descriptor's tuple fields, which are spec-sanctioned and already a `pending.md` item.
- Fix: drop `"1"` from both, and say "a `NamedTuple` container field" at `:103`.

**F4. Taste / consistency: one entry can draw two refusals.**
- `probe_reach.log`:
  - An `s_init` key `var"q r"` holding a `Vector` gives `IllegalStoreField` plus `IllegalName (:store, "q r")`.
  - An `x_init` key `var"q r"` holding an `Int` gives `IllegalStateLeaf` plus `IllegalName`.
  - By contrast, a port whose key and type field are both misnamed gives the key alone, since the structure barrier precedes placement.
  - A face `"a b"` declared twice gives two identical `IllegalName` entries plus `FaceNameCollision`. That is the old `FaceNameIllegal` per-occurrence behaviour, carried over.
- D-511's "one refusal per entry" is said of placement only, and Appendix C says nothing on the store case.
- Linked untested branch: the `continue` after a store-key refusal (`src/assembly.jl:745`). Mutant `r_store_key_no_continue` survives the wide set. Under it, a misnamed key whose value also opens a misnamed field would draw a second `IllegalName`.
- Fix: decide whether a store entry gets one refusal. Either way, add a misnamed-key-with-misnamed-value case to `build_field_names`, or name this an acceptable survivor.

**F5. Taste / docs: `place!` precedence beyond "unstorable".**
- `place!` (`src/build.jl:395-425`) checks in this order: unstorable, then misnamed, then leafless, then nested `StopFlag`.
- `probe_edges.log`: a leafless port type with a misnamed field, and a port type holding `StopFlag` beside a misnamed field, are both refused as `IllegalName`, not `IllegalPortType`.
- D-511 and C2 mention only "both unstorable and misnamed → `IllegalPortType` alone". Appendix C's "A value refused as `IllegalPortType` … is not checked for names" stays true, but leaves the precedence implicit.
- Harmless. If you want the record exact, say in Appendix C that the name check runs after the storable test and before the leaf tests.

**F6. Bookkeeping: `design/pending.md:14-27` lags.**
- The increment's bullet still says "the prototype is launched" and does not cite D-511.
- The docs and code commits have landed, so the stage should read "docs and code committed, cold review", or the bullet retires at the push as section 18 plans.

**F7. Taste: message wording (`src/diagnostics.jl:702-726`).**
- The `:face` hint "join words with `_`" is printed for names with no words to join, such as `"true"` and `"1st"`.
- For a misnamed keyed container field, the `:child` message says "the field `my units` holds a child" when it holds several (`probe_reach.log`, `VarRoster`).
- A `Group` key's message says "container field `children` names a child `a b`", a field the author never wrote. The probe and the suite both show it.
- At top level the `:field` message repeats itself: "whose field `x.y` at `x.y`".
- None is wrong. Consider "the `Group` key `a b`", dropping the position when it equals the name, and a hint only for names that hold a separator.

**F8. Taste: a test that pins names, not behaviour.**
- `test/test_readers.jl:743` asserts `!isdefined(Redstone, :match_leaf) && !isdefined(Redstone, :match_face)`.
- C2 rests the accepted longest-face survivor on it. But a matcher brought back under any other name passes it, and it reads as a test of deletion.
- The accepted survivor stands on its own reason, that it changes no result. The line could go.

**F9. Taste: `declaration = :root_input`.**
- D-511 says `IllegalName` carries "the `declaration` that writes it". For a root input's field the code stores `:root_input` (`src/build.jl:409`), which names no declaration.
- Appendix C lists it explicitly, so the code and the docs agree.
- The spelling of the root input's declaration is `u_types` at a primitive root and `input_wires` at an assembly root. If it is kept as is, consider rewording D-511 to "the declaration, or `:root_input`, …".

## 4. The policy's reach

Probes: `.../identifier_names_review_probes/probe_reach.jl` (log `probe_reach.log`), `probe_edges.jl` (`probe_edges.log`), `probe_d510.jl` (`probe_d510.log`), `probe_readers.jl` (`probe_readers.log`).

| Site | Checked | Evidence |
|---|---|---|
| `Group` key (`a b`, `a/b`, `a.b`, `1`, `true`), `Group(g; children)` with a bad key | yes, `:child`, `:children` | suite; `probe_reach` #5 |
| keyed `NamedTuple` container key; component field and container field named `var"…"` | yes, `:child` | suite |
| tuple index `units/1` | not a name; builds | suite; mutant `r_index_checked` red |
| transparent tuple, empty included | refused `TransparentContainerUnknown :tuple` | suite; `probe_edges` |
| transparent `NamedTuple` field's own name | **not checked**, by D-511; the `sample_times` sugar keys on it | F2 |
| container of containers, bad inner key | `ContainerNested` first (nesting refused) | `probe_reach` #4 |
| inert-data field names, an empty container's field name | not checked (no path segment; an empty container cannot be told from data) | code reading |
| assembly face, either side, root or below; `/`; empty name | yes, `:face` | suite; `probe_reach` #18-19 |
| `u_types` / `y_types` key, root and below, empty key | yes, `:contract` | suite; `probe_reach` #10 |
| `x_init` / `s_init` / `m_init` key | yes, `:store` | suite; `probe_reach` #7-8 |
| port field at depth (tuple > `SArray` > struct > struct) | yes, position `[2][1].inner.x.y` | `probe_reach` #2 |
| root input through an alias, parametric struct; primitive and assembly root | yes, `:field`, `:root_input` | `probe_reach` #1; suite |
| `s` value with a `NamedTuple` nested 3 deep; bare `m` struct | yes, position `b.c d` | `probe_reach` #3; suite |
| inner primitive's input entry of a misnamed type | caught at its producer's port (the wire fit forces the same type) | `probe_reach` #11 |
| field inside a handle or closure | not opened (by D-511) | suite (`HandleOut`) |
| passthrough with an explicit `sep = "."` | refused at build as `:face` | `probe_reach` #17 |
| `sample_times` keys, mount prefixes, condition `u` keys, read labels, tap labels, trim decision and residual names | not declared names an address or path mentions; looked up against checked names or out of policy | code reading |
| descriptor | renders built names only; a failure's `IllegalName` and `:tuple` payloads validate against `src/descriptor.json` | `probe_edges` |

No name is checked that the policy does not cover. I found no other site the policy covers that no check reaches.

**Readers.** `get_input_face` and `get_output_face` were probed at a bare root, at a named root, mounted at `inner`, through `attach!` (binding), and through `linearize` taps. All parse first. An unknown face is reported by its head with the faces in hand (`W.ok` → `field=:W`, candidates `[:w]`). A parse failure carries `field=nothing`. A `Symbol` leaf with steps resolves as its string. `get_output_face("w.ok")` on an input face gives `:input_face_not_output`, `field=:w`.

**D-510.** `leaf_names` names were joined to their heads over nested tuples, an `SArray` of tuples, an `SMatrix`, a `FieldVector`, a `NamedTuple` with fields `θ`, `end` and `x′`, an enum, a `Bool`, an `Int`, `s` values holding a tuple, a `NamedTuple`, a `Symbol` and an `SArray` of tuples, and a bare `x`. All 51 resolve to the leaf, and all names are unique. The nonfinite sweep's `x[i]` names for a bare `x` resolve.

## 5. Mutants

Summary: `.../identifier_names_review_probes/mutants/summary.log`. Patches: `.../mutants/mutant_<name>.patch.txt`. Runner: `.../mutants/mutants_review.py`.

The builder's 14 were re-run on `assembly build diagnostics`, and `symbol_whole` on `readers`. All are red:
- `child_names`: `test_assembly.jl:309`, `:1761`
- `faces`: `:576`, `:578`, `:1651`, `:1761`
- `contract_keys`: `:1654`, `:1660`, `:1761`
- `store_keys`: `:1761`
- `port_fields`: `test_build.jl:2998`, `:3001`
- `root_input_fields`: `:3009`
- `s_fields`, `m_fields`: `:2995`
- `walker_first_level`: `:2995`, `:2998`, `:3001`
- `walker_opens_opaque`: `:3005`
- `predicate_loosened`: `test_assembly.jl:1654`, `:1761`, `test_build.jl:2998`
- `transparent_tuple`: `test_assembly.jl:1761`
- `sep_dot`: 23 failed and 7 errored in `assembly`, 8 in `build`
- `symbol_whole`: `test_readers.jl:691`

Mine:
- Red:
  - `r_child_component_field`, `r_child_container_field`, `r_child_key`, `r_refused_child_kept` (`test_assembly.jl:278`)
  - `r_index_checked`, `r_candidates_tuples` (`:1781`), `r_reason_no_container` (`:1781`), `r_empty_tuple_ok` (`:1761`)
  - `r_walker_index_named`, `r_walker_tuple_named`, `r_place_declaration` (`test_build.jl:2998`), `r_place_order` (`:2998`, `:3003`)
  - `r_face_side` (`test_assembly.jl:580`, `:1789`, `:1795`), `r_contract_declaration` (`:1801`), `r_store_check_dropped`
  - `r_headless_drops_steps` (`test_readers.jl:944`), `r_output_input_face` (`:392`, `:600`), `r_input_unknown_field` (`:585`, `:729`), `r_output_unknown_candidates` (`:380`, `:730`), `r_parse_failure_field` (`:741`)
  - `r_empty_message` (`test_diagnostics.jl:1085`)
- Survived, each re-run on a wide set (`w_*`) and surviving there too:
  - `r_transparent_field_checked`: a missing test, or a missing check (F2).
  - `r_store_key_no_continue`: a missing test, or acceptable if one refusal per store entry is not wanted (F4).
  - `r_headless_syntax_old_order`: a missing test (F1).
- Not run, as agreed: the longest-face survivor (C2).

## 6. Sweep hits

- `src/assembly.jl:99`, `:103` and `:383-386` (F3).
- No dotted face, `var"…"` dotted key, name-transparent tuple, "arbitrary string", stale "longest" or stale `sep` remains in `src/`, `test/`, `docs/`, `examples/` or `README.md`. The remaining "longest" hits are unrelated (`h_max`, path-typo prefix). The remaining "matched" hits mean "matched whole", which is true.
- In `design/`, no stale phrase outside the log's history. `pending.md`'s stage lags (F6). The descriptor's tuple `fields` `"1"`, `"2"` are spec-sanctioned (§13.9) and already a `pending.md` item.
- I checked D-511 clause by clause and each 2026-12-06 annotation (D-046, D-211, D-276 ×2, D-432, D-437 ×2, D-488, D-510) against the code. The spec's changed sentences in §8.2, §8.5, §8.6, §8.8, §9.3, §13.3, §14.4, §14.9 and Appendices B, C and D all agree with the code, except the precedence gap in F5.

## 7. What I could not check

- I ran the doctests through `Documenter.doctest`, not a full `makedocs`, to skip the HTML and CairoMakie build. It runs the same doctest pass with the same setup.
- I did not re-run the first-build timing.
- I did not run the gate under `-t 1`, or the coverage workflow.
- The notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_notes.md`.
