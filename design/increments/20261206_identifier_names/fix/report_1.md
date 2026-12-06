## Fixer report: identifier names, F1 F2 F3 F4 F7 F8

All six fixes are in, as an uncommitted diff in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix`, on HEAD `3b839d8d`. Nothing is committed, staged or stashed. The gate passes at 12,283 of 12,283, up 6 from 12,277. The examples pass at 344 of 344. All three mutants go red. Two of the F7 wordings meet a limit of the payload, explained under F7.

### The fixes

- **F1** (`test/test_readers.jl:742-750`). Added to the parse testset: `get_output_face(".1")` at the named contract `at("c", …)` (ParsedFaces) and at the bare root `BareScale`. Each must be `:leaf_syntax` with `field === nothing`.
- **F2, by C12.**
  - The code: `src/assembly.jl:183` now calls `_named_child!(diags, path, name, name) || continue` without `bare ||`.
  - The comments: the one above it (`:177-182`) and the one over `_named_child!` (`:214-217`) now say a transparent field's name is checked because the §8.7 sugar keys on it. No other comment or docstring in `src/`, `test/` or `docs/src` said the field was unchecked.
  - The code map: `design/code_map.md:43-44` said `_children` checks "a keyed container's field name". It now says "each container's field name, a transparent one's included".
  - The test (`test/test_assembly.jl:1789-1795`, fixtures `SlashTransparent` and `SpacedTransparent` at `:1733-1746`): a transparent `NamedTuple` field declared `var"a/b"` and one declared `var"my units"` are each refused as `IllegalName` `("", :child, name, Symbol(name))`. The fixtures are parametric, so the `Dual` sweep never sees them and its skipped count stays 63.
  - **The payload**, probed in `identifier_names_fix_probes/probe_f2.log`: `IllegalName(path = "", site = :child, name = "a/b", declaration = Symbol("a/b"))`, with `entry`, `position` and `declared` all `nothing`. The message reads "the root component: the field `a/b` holds a child or a container of children, and `a/b` is no Julia identifier, and every name a path or a leaf address can mention is one — rename the field (§8.5)".
  - **Against Appendix C:** the site and the name fit the row. It is the same payload a keyed container's misnamed field already draws (`VarRoster`). But the row says a `:child` declaration is "the field that names the child", and a transparent field names no child: its name is the sugar key. The row's wording stretches here. The spec was off limits, so I left it.
- **F3** (`src/assembly.jl:99`, `:104`, `:388-389`). Dropped `"1"` from the `_children` comment and from `resolve`'s docstring, which now reads "go by their bare keys, as `"left"`". The comment now says the declared symbol must name "a `NamedTuple` container field".
- **F4, by C13.** No code change. Added fixture `OddStoreKey` (`test/test_build.jl:2994-2998`): `s_init = (var"q r" = OddField(1, 2),)`. The new assertion (`:3022-3024`) checks that it draws exactly one `IllegalName`, `("", :store, "q r", :s_init, nothing, nothing)`. The fixture is zero-argument and refused at nominal, so the sweep files it as refused and no pinned count moves.
- **F7, by C14** (`src/diagnostics.jl:710-728`). The `_` hint is unchanged.
  - **The position:** the `:field` arm drops " at `pos`" when the position equals the name.
  - **The `Group` key:** the key arm now reads "the key `a b` names a child, …" for `declaration === :children`, and "the key `a.b` of container field `units` names a child, …" otherwise. The payload cannot tell a `Group` from a user's own container field named `children`. A message that says "`Group` key" would then be false for that user, so the `:children` case leaves the key unqualified and is true either way. A one-line comment at the site says why.
  - **The field that holds several children:** this arm cannot tell one child from a container either, since both share `name == declaration`. It now says "holds a child or a container of children". I also dropped "so its name is a path segment" from this arm. After F2 it fires for a transparent field too, whose name is no path segment, so the phrase would be false there.
  - **The tests** (`test/test_diagnostics.jl:1090-1118`): the rendering testset's strings are updated, with two new cases, a keyed container's key and a field at the top of its entry.
- **F8, by C15** (`test/test_readers.jl:743`). Removed the `isdefined` assertion and its comment.

### Mutants

Runner: `identifier_names_fix_probes/mutants.py`. It restores each file from its saved text, never through `git checkout`. Summary: `identifier_names_fix_probes/mutants_summary.log`; one log per mutant, `mutant_<name>.log`.
- `r_headless_syntax_old_order`: red in `readers`. The test fails at `test_readers.jl:749`: the named contract gives `:port_shape`. It errors at `:691`: the bare contract reads the whole port with no refusal.
- The exemption restored (`bare || _named_child!…`): red in `assembly`. It errors at `test_assembly.jl:1775` because the model builds.
- `r_store_key_no_continue`: red in `build`. It errors at `test_build.jl:3001` because `only` meets two `IllegalName`s.

After the runs, `git diff` holds only the fix, and `src/readers.jl` is unchanged.

### Runs

- Routed subset `declare assembly build diagnostics leaves show descriptor readers`, under the gate flags: green at 4,185. Per file: assembly 419 (+2), build 605 (+1), diagnostics 1,219 (+2), readers 482 (+1, after the F8 removal). Log: `identifier_names_fix_probes/subset_1.log`.
- The gate, with the exact command from `code_rules.md`: `Redstone | 12283 12283 12m18.9s`, exit 0. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_probes/gate.log`.
- The examples: one `Pkg.instantiate()` of `examples/test`, then `julia --project=examples -e 'using Pkg; Pkg.test()'`. Result: `Longitudinal | 344 344`, "RedstoneExamples tests passed", exit 0. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_probes/examples.log`.

### git diff --stat

```
 design/code_map.md       |  4 ++--
 src/assembly.jl          | 23 +++++++++++++----------
 src/diagnostics.jl       | 14 +++++++++-----
 test/test_assembly.jl    | 21 +++++++++++++++++++++
 test/test_build.jl       |  9 +++++++++
 test/test_diagnostics.jl | 12 ++++++++++--
 test/test_readers.jl     | 11 +++++++++--
 7 files changed, 73 insertions(+), 21 deletions(-)
```

### Found and left

- Appendix C's `IllegalName` row describes a `:child` declaration as "the field that names the child". A transparent field's refusal now uses that slot for a field that names no child. Rewording the row is a spec edit, outside my scope.
- The rulings hold as written, but the payload cannot carry two of the F7 wordings exactly: "the `Group` key" and "a field that holds several children says so". I chose wordings that are true in every case, described under F7. Saying exactly "Group" or "several" would need a payload change, which the rulings do not order.
- D-511's sentence "A store entry refused for its key is not walked for its fields" and C13 now have a test. C13's other case, a misnamed key holding an unstorable value, which draws both refusals, has none, and none was asked.

### Could not do

Nothing. Notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_notes.md`.
