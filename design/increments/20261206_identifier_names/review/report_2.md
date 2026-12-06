## Delta verification of the identifier names fix (c33b7534; docs 75d1d603, 93842047)

All nine findings are verified, and all three survivors now go red. I found nothing new that the fix breaks or leaves wrong. My worktree is detached at `c33b7534`, and `git status --short` was empty after each mutant and probe.

**Findings**
- **F1, verified.** `test/test_readers.jl:742-750` adds `get_output_face(".1")` twice. Mounted at the named primitive `c` and at the bare root `BareScale`, each must give `:leaf_syntax` with `field === nothing`.
- **F2 (C12), verified.**
  - Code: in `_children` (`src/assembly.jl:181`) the `bare ||` skip is gone, so `_named_child!` runs on every container field name, a transparent one included. The comments at `:177-180` and `:214-217` and the code map say so.
  - Tests: `SlashTransparent` (`var"a/b"`) and `SpacedTransparent` (`var"my units"`) are each refused as `(:child, name, Symbol(name))`.
  - Docs: D-511's rationale drops "is not checked" and cites the §8.7 sugar. §8.5 adds a sentence. Appendix C now says "that names or holds the child, a name-transparent container's field included". No leftover exemption wording remains in D-511 or the spec.
- **F3, verified.** `src/assembly.jl:99` now reads "`"key"`", `:104` reads "`NamedTuple` container field", and the `resolve` docstring (`:388-389`) reads "as `"left"`".
- **F4 (C13), verified.** The code is unchanged. The new `OddStoreKey` test (`test_build.jl:2994-2998`, `:3022-3024`) pins one `IllegalName (:store, "q r", :s_init)` for a misnamed key over a misnamed field. D-511 and Appendix C both say an entry refused for its key is not walked.
- **F5, verified.** Appendix C now says that at placement the name check runs after the storable test and before the leaf tests. That matches the order in `place!` (`src/build.jl:395-425`). The sentence also covers `IllegalStoreField`, which matches the `!isbits` skip in `check_store_names`.
- **F6, verified.** `design/pending.md:14-30` at the tip names D-511 as `01d91bf2` and the code as `36ec1dba`, and says the cold review is launched. That is the state before the fix, and the coordinator says `ea726513` updated it.
- **F7 (C14), verified.** The three message changes in `src/diagnostics.jl:710-727`:
  - A `Group` key goes unqualified: "the key `a b` names a child…".
  - A keyed container's key: "the key `a.b` of container field `units`…".
  - A field: "holds a child or a container of children".
  - The `:field` position is dropped when it equals the name.
  - The `_` hint stays. The rendering testset adds the cases (`test_diagnostics.jl:1090-1118`).
  - The fixer is right that `declaration === :children` cannot tell a `Group` from a user's own field `children`. The chosen wording is true either way.
- **F8 (C15), verified.** The `isdefined` assertion is removed.
- **F9 (C16), verified.** D-511 now says "`:root_input` for a field of a root input". The code is unchanged.

**Mutants on c33b7534**
Each was applied alone and reverted. Patches and summary are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_probes/mutants/`.
- `v_headless_syntax_old_order`: red on `readers`, at `test_readers.jl:749` (and an error at `:691`).
- `v_transparent_exempt` (puts `bare ||` back): red on `assembly`, at `test_assembly.jl:1775`.
- `v_store_key_no_continue`: red on `build`, at `test_build.jl:3001`.

**F2 probe, outside the tree**
Script `probe_f2_verify.jl`, log `probe_f2_verify.log`, both in the probes directory.
- A transparent `NamedTuple` field declared `var"a/b"`, with `sample_times = (var"a/b" = Relative(2),)`, is refused as `IllegalName ("", :child, "a/b", Symbol("a/b"))`. The message reads "the field `a/b` holds a child or a container of children…".
- A transparent field named `units`, with `sample_times = (units = Relative(2),)`, builds with paths `["x", "y"]`.
- A misspelled sugar key `unitz` is refused as `RatesViolation :unknown_child`, so the key space is checked.

**New issues:** none. One cosmetic point: the code map line edited at `design/code_map.md:43-44` runs past the usual wrap width.

**Not checked:** As you directed, I did not run the gate or the examples. I did not open the fixer's `fix/gate.log` (12,283) or `fix/examples.log` (344). I re-ran only the three survivors, not the other 35 mutants. I did not run the docs battery on the docs commits, and I did not re-run the doctests: the fix touches no docstring example.
