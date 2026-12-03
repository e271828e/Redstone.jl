## Summary

A (D-503) and B (the lift frame's two wordings) are built in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1`, still detached at `5c7ae1ef`. Nothing is committed, stashed or branched. The deliverable is its `git diff`: 6 files, +193/−28.

All runs passed:
- **Routed runs:** 3523 of 3523, exit 0.
- **Gate:** 11599 of 11599, exit 0, using the exact command from `code_rules.md`.
- **Examples:** 337 of 337, exit 0.
- **Mutants:** all 12 are red and the control is green.

The one finding that needs your attention: **a vararg constructor on the type's unparameterized name that calls itself recursively now kills the build with a stack overflow nothing can catch.** On Julia 1.13.3, `try`/`catch` does not catch a `StackOverflowError`. The idiom `Vec3(xs::Real...) = Vec3(promote(xs...)...)` recurses when called with no arguments. Before D-503, `Vec3{Float64}` was built from its fields. Now the build dies with a raw `StackOverflowError`, and in one run the process crashed with SIGILL (signal 4). This is seam 3 below; I kept R5's `hasmethod` rule.

## 1. Readings on the seams

**Seam 1: the frame of a throwing method on the unparameterized name.**
- **Reading taken:** `UserCodeFraming` gains one field, `called::Any = nothing`. It is set only when the chain called the name's method, as in `RQuat()` for `RQuat{Float64}`. `inner` stays the declared or part type, as in every other chain frame, so the remedy is still spelled at it.
  - The frame now reads: "root input `in`: `RQuat()`, the zero-argument method of `RQuat{Float64}`'s unparameterized name, threw while the build synthesized a probe value; a method `probe_value(::Type{RQuat{Float64}})` can state its probe value instead (§9.3, §13.2)".
  - `fn` stays `String(nameof(P))`, so the descriptor's `function` reads `RQuat` either way.
  - The two refill sites copy the new field: `cell_layout` (filling the face) and `at_component` (filling the path).
  - The comment on `inner` changes from "called at" to "called for", because "at" is false for the name's call.
- **Alternatives rejected:**
  - (a) No new field, with one wording true at both raisers, such as "a zero-argument method of `$(fn)` threw while the build synthesized a probe value for `$(inner)`". It is less precise: the reader cannot tell `RQuat{Float64}()` from `RQuat()`.
  - (b) `inner = RQuat`, with the remedy spelled `probe_value(::Type{<:RQuat})`. This loses the declared or part type, and the brief requires the remedy at the declared type.
  - (c) Calling `hasmethod(inner, Tuple{})` while rendering the message. That makes the text depend on the method table at render time.
- **Probe:** `p02_built` (the `Raising` case, at the top level and inside a `Tuple`).
- **Hunks that change under alternative (a):**
  - diagnostics.jl: the `called` field and its comment go, and `_probe_value_frame`'s `callee` branch is rewritten to the single wording.
  - declare.jl: `_call_default` drops the `called =` line, and `at_component` drops its copy.
  - build.jl: the one-line copy goes.
  - Tests: the `d.called` assertions in test_build.jl, the `called` entry in test_diagnostics.jl's kinds list, and its rendering assertion.
  - Mutants X06, X08, X09 and X10 would be retired.
- **Docs gap from this reading:** Appendix C's `UserCodeFraming` entry and §13.2 list the probe-value frame's payload as "the face and the type". They do not mention `called`. I left them untouched.

**Seam 2: whether `MissingProbeValue`'s message, its docstring or a comment becomes false or incomplete.**
- **Reading taken:** nothing in `MissingProbeValue` changes.
  - The `:wrong_type` text, "a `probe_value` method or the zero-argument constructor `X()` returned it", stays true, because a value of another type from the name's method is never `:wrong_type`.
  - The `:refused` remedies, `probe_value(::Type{X})` and `X()`, still reach the type.
  - The docstring stays true.
- **What did change:** two comments that became incomplete.
  - The `UserCodeFraming.inner` comment, as above.
  - The comments above the fallback arm and `_probe_value_frame`, which now name the unparameterized name's method.
- **Alternative rejected:** naming in the `:refused` miss that the name's method existed but returned another parameterization. Probe `p02` (`Strict{Float64,2}`) shows today's text: "define `probe_value(::Type{Strict{Float64, 2}})` or a zero-argument constructor `Strict{Float64, 2}()`". That text is correct, but an author who wrote `Strict()` gets no word that it was passed over. Saying so needs the observed type carried on a `:refused` miss, which is a new payload and outside A and B.
- **Hunks under the alternative:** `ProbeValueMiss` would carry the observed type on `:refused` as well, plus the `cell_layout` copy, the message clause, and a rendering test.

**Seam 3: R5's vararg edge on the unparameterized name.**
- **Reading taken:** the name is tested with `hasmethod(name, Tuple{})`, the same rule R5 ratified for `P()`. A vararg or keyword-only outer constructor on the name therefore counts.
  - `KwOnly(; a = 1.0)` returns a value and is used.
  - `Vec3c(xs::T...) where T` and `Vec3d(xs...) = Vec3d{Float64}(xs...)` throw, and are framed with the face and a remedy. The test fixture `Splatted` pins this.
  - The recursive case behaves as in the summary.
  - The same edge already existed on master through the type's own branch. A non-parametric `Flat3(xs::Real...) = Flat3(map(Float64, xs)...)` also overflows raw.
- **Alternative rejected:** count only a method that is not vararg, for example `any(m -> !m.isva, methods(callee, Tuple{}))`. I rejected it because applied to the name's branch alone it makes the two branches differ, and applied to both it reverses the ratified R5. That is a ruling for you, not for this build.
- **Probes:** `p03_vararg` (one process per case) and `p04_overflow`. A two-line pure-Julia check confirms the overflow escapes `try`/`catch` on 1.13.3.
- **Hunks under the alternative:** one helper in declare.jl replacing the two `hasmethod(…, Tuple{})` calls in the fallback arm, the `Splatted` fixture rewritten (it would no longer be consulted), and the vararg comment in test_build.jl.

## 2. Files changed

- `src/declare.jl`: the fallback arm calls the type's own `P()`, else the name's method, keeping the value only if it `isa P`, else builds from the fields. The new `_call_default(callee, P)` frames a throw at `P` with `called`. `at_component` copies `called`. The section header cites D-503.
- `src/build.jl`: `cell_layout`'s refill copies `called`.
- `src/diagnostics.jl`: the `UserCodeFraming.called` field. `_probe_value_frame` has the name's wording and the lift's new sentence: "rebuilding `X` from the probe value `v` at the activation's scalar threw — give the type and its parts constructors that take any scalar, or mark the consuming entry `Pinned` to keep the input at `Float64` (§8.2, §9.3, §13.2)".
- `test/test_build.jl`:
  - New fixtures: `RQuat`, `Attitude` (swept), `TwoDefaults`, `KwDefault`, `Banded`, `Pegged`, `Splatted`, `HoldsPositiveBeside`, `CallsFamily` (swept) and `PinnedProbed` (a `UnionAll`, so not swept).
  - New testset: "a parametric type with no `T()` of its own takes its unparameterized name's, where that is of the declared type (§9.3, D-503)".
  - Lines added to the miss, framing, lift and component-frame testsets.
- `test/test_diagnostics.jl`: a `called` instance in the kinds list, the name-frame rendering, and the two lift assertions rewritten to the new wording.
- `design/code_map.md`: `_call_default` and D-503 in declare.jl's entry. A new diagnostics.jl bullet for `MissingProbeValue` and `_probe_value_frame`'s `called`, and §9.3, D-501 and D-503 added to its Spec line. The battery (linkify, check_refs, check_rows, check_glossary --strict, check_bold) is all OK.

The tests pin the facts measured on master as assertions: `!hasmethod(RQuat{Float64}, Tuple{})`, `hasmethod(KwDefault{Float64}, Tuple{})`, `NamedTuple() === (;)` and `!hasmethod(Tuple, Tuple{})`. They also pin:
- no `NaN` at `ProbeDual`;
- the type's own `P()` wins over the name's;
- the name's value is kept for `Banded{Float64,1}` and `Pegged{Float64,1}`;
- `Banded{Float64,2}` falls through to its fields;
- `Pegged{Float64,2}` is `:refused`, with no `observed` type;
- `NamedTuple` inputs fall through;
- the chain's own miss passes the name's catch;
- `Pinned` on the entry builds at `ProbeDual` with the input kept as `FloatOnly{Float64}(0.0)`, which confirms that remedy is true.

## 3. Figures

| Run | Before (`git archive` of 5c7ae1ef, gate flags) | After |
|---|---|---|
| Routed (`declare assembly build diagnostics leaves show descriptor`) | 3495 pass, exit 0 | 3523 pass, exit 0 |
| `build` | 528 | 552 (+24) |
| `diagnostics` | 1164 | 1168 (+4) |
| Dual sweep (covered / skipped / refused) | 155 / 63 / 118 | 156 / 63 / 119 |

- **Sweep change:** `Attitude` is covered and `CallsFamily` is refused at nominal. The pinned skipped count is unchanged.
- **Gate:** 11599 of 11599, exit 0, 13m46s.
- **Examples:** 337 of 337, exit 0.

## 4. Mutants

Harness: `p05_mutants.jl` with `p05_list.jl`, after the shape of the previous increment's `p07_mutants.jl`. Each mutant re-evaluates one definition and runs `test_build` and `test_diagnostics` whole.

| # | Edit | Files run | Result |
|---|---|---|---|
| X00 | control, no edit | build, diagnostics | green |
| X01 | name's branch removed | build, diagnostics | red (4 fail, 3 error) |
| X02 | name consulted before the type's own `P()` | build, diagnostics | red (1 fail) |
| X03 | name's value kept whatever its type | build, diagnostics | red (4 fail, 3 error) |
| X04 | name's other type made a `:wrong_type` miss | build, diagnostics | red (4 fail, 3 error) |
| X05 | name's throw swallowed, falls to the fields | build, diagnostics | red (2 error) |
| X06 | `called` not recorded | build, diagnostics | red (2 fail) |
| X07 | name's catch frames the chain's miss | build, diagnostics | red (4 fail, 1 error) |
| X08 | `cell_layout` drops `called` | build, diagnostics | red (1 fail) |
| X09 | `at_component` drops `called` | build, diagnostics | red (1 fail) |
| X10 | name's frame spelled as `P()` | build, diagnostics | red (1 fail) |
| X11 | lift names "the constructor of" again | build, diagnostics | red (2 fail) |
| X12 | lift names no remedy | build, diagnostics | red (1 fail) |

Two pins have no mutant:
- The `hasmethod` facts assert Julia's behaviour, not code in this tree.
- The `Pinned`-remedy build test pins behaviour that already existed, outside this diff, and is there to keep the wording true.

## 5. Docs the code contradicts, and things left alone

- **Appendix C and §13.2:** the `UserCodeFraming` payload does not mention `called` (seam 1).
- **§9.3 and D-503:** neither says that a vararg or keyword-only outer constructor on the name counts, nor mentions the uncaught stack overflow (seam 3). D-503 gives the rule, not these cases, so this is a gap rather than a contradiction.
- **Notes §12:** consistent with what I built.
- **Left alone:**
  - The `:refused` miss gives no word when the name's method was passed over (seam 2).
  - The non-vararg filter (seam 3).
  - `_probe_value_frame` still tells a `probe_value` frame by `fn == "probe_value"`. Setting `called` on every zero-argument frame could replace that string test, but it is a refactor outside A and B.

## 6. Paths

All in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_probes/`:
- **Notes:** `notes.md`
- **Probes:** `p01_baseline.jl` / `.out`, `p02_built.jl` / `.out`, `p03_vararg.jl` / `.out`, `p04_overflow.jl`
- **Mutant harness:** `p05_mutants.jl`, `p05_list.jl`, `p05_mutants.log`, `p05_mutants_results.txt`
- **Logs:** `baseline_routed.log`, `routed1.log`, `gate.log`, `examples.log`
- **Baseline tree:** `baseline_tree/` (a `git archive` of `5c7ae1ef` plus `Manifest.toml`), which can be deleted when the scratch is cleared.
