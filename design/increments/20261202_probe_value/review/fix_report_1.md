All the adjudicated fixes (F2, F3, F4, F5, F6, F8, F9) are applied in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value`, uncommitted, on 42165be4. Each new pin has a mutant, and all seven mutants go red. The gate passes 11387 of 11387 and the examples 337 of 337. I stopped on nothing.

`git diff --stat`: 7 files, +174 −27 (`design/code_map.md`, `src/build.jl`, `src/declare.jl`, `src/diagnostics.jl`, `test/test_build.jl`, `test/test_diagnostics.jl`, `test/test_trim.jl`). I did not touch the spec, the log or pending.md.

## Per fix (line ranges are on the new files)

**F2, the `:wrong_type` clause by kind of `inner`.**
- `src/diagnostics.jl` 819–824: the docstring now says a value of another type comes "out of a `probe_value` method, a `zero` or a `T()`".
- `src/diagnostics.jl` 843–850: the clause is chosen by `inner <: Real`, `<: StaticArray`, or anything else.
- Tests: three rendering assertions, at `test/test_diagnostics.jl` 1290–1301 (the struct one rewritten, the Real and StaticArray ones new). Two new kinds-list occurrences (Real and SVector `:wrong_type`), at 399–402.
- Mutant (restores the old single sentence): **red**, 3 failures in diagnostics.

**F5, the type check on the framework's arms.**
- Fixture `ZeroAsFloat <: Real` with `Base.zero(::Type{ZeroAsFloat}) = 0.0`, at `test/test_build.jl` 796–801.
- The test at 960–963 asserts `MissingProbeValue`, `reason === :wrong_type`, `inner === ZeroAsFloat`, `observed === Float64`.
- Mutant MB (`value isa P || P <: Real || throw(...)`): **red** in build. The build does not pass silently, as the review said it would. It throws `InternalInvariant`, the `_probe_input` fence R4 names, so the test errors at 934 (now 965).

**F3, the lift's constructor is framed.**
- `src/build.jl` 467–478: `_embed(cell_type, value, T)` is wrapped in a `try`. `_passes_frame` throws are rethrown. Anything else becomes `DiagnosticError(UserCodeFraming(fn = String(nameof(cell_type)), face, inputs = _value_spelling(value), inner = cell_type, cause = err))`, fail-fast. `_embed_ports` is untouched.
- `src/declare.jl` 1126–1137: the show-safe one-liner in `_inputs_spelling` is factored out as `_value_spelling(value)`, and `_inputs_spelling` calls it.
- `src/diagnostics.jl` 1254–1255: the `inputs` field comment adds "at a probe value's lift, the value lifted".
- Fixture `FloatOnly{T}`, whose inner constructor throws unless `T === Float64`, at `test/test_build.jl` 803–808.
- New testset at 1005–1014:
  - it builds at `Float64` alone;
  - at `(Float64, ProbeDual)` it gets `UserCodeFraming` with `path == ""`, `face === :in`, `fn == "FloatOnly"`, `inner === FloatOnly{ProbeDual}`, an `ArgumentError` cause, and `inputs` ending in `FloatOnly{Float64}(0.0)`.
- Mutant (`lifted = _embed(cell_type, value, T)` with no frame): **red**. The build throws a raw `ArgumentError`, and the testset errors.

**F3's three cases, my choice:** the lift's frame carries the probe value it was lifting, spelled in the existing `inputs` field, and a probe-value frame with a non-empty `inputs` reads as the lift, so no field is added and `fn` stays the user method the descriptor writes as `function`. Otherwise `fn == "probe_value"` is the method and any other `fn` is `T()`. One edge, which I did not guard: if an author's `show` printed nothing at all, the lift frame would read as `T()`.

**F4, a frame under a component.**
- `src/diagnostics.jl` 1268–1290: the probe-value head moves into a new helper `_probe_value_frame`. With `face === nothing` it opens with `_at_path(d.path)` and says the component's code called the chain.
- Fixture `CallsChain <: AbstractComponent`, with `x_init(::CallsChain) = (x = probe_value(PartialDefault).a,)`, at `test/test_build.jl` 810–815. It reuses `PartialDefault`, whose `P()` throws.
- New testset at 1016–1020, under `Group((; c = CallsChain()))`: `path(d) == "c"`, `face === nothing`, `fn == "PartialDefault"`, `inner === PartialDefault`, an `UndefKeywordError` cause.
- The rendering assertion is in `test_diagnostics.jl` 1378–1382, with a kinds-list occurrence at 485–486.
- Mutant MC (drops `at_component`'s copy of `face` and `inner`): **red**, failing the `inner` assertion.
- A second mutant puts back the false "the build synthesized" text in the faceless arm: **red** in diagnostics.

**F6, a `Tuple` or `NamedTuple` miss.**
- `src/diagnostics.jl` 836–839 (comment) and 857–859: a clause for `inner <: Union{Tuple,NamedTuple}`, placed before the struct clause. It names no method and no `X()`. The cause line is unchanged. The struct clause is as it was.
- Fixture `ZeroArgOnly`: only `ZeroArgOnly() = new(1.0, 0.0)`, plus a `probe_value` override. It is at `test/test_build.jl` 817–823.
- The test at 965–969 builds `Tuple{ZeroArgOnly,Float64}` and gets `:refused`, with `inner` the tuple type and a `MethodError` cause.
- Kinds-list occurrence at `test_diagnostics.jl` 395–396. Rendering assertions at 1276–1286, including that "define" does not appear.
- Mutant (removes the tuple clause): **red**, 2 failures.

**F8, the remedy on a throwing `T()`.**
- In `_probe_value_frame`'s last arm.
- Rendering at `test_diagnostics.jl` 1368–1372 (rewritten, now with a face) and 1378–1382. The kinds-list occurrence of `fn = "Some"` now carries `face = :in`, at 481–482.
- Mutant (removes the remedy): **red**, 2 failures.

**F9, the three comments.**
- `src/declare.jl` 1021: "a static array type has a `P()` that throws for every size but zero."
- `design/code_map.md` 380–382: "`_construct` builds a value from its parts' values: it flattens them to leaves and rebuilds the type with leaves.jl's `reconstruct`".
- `test/test_trim.jl` 282–283: "so 2·re(z) = 0.6 and re = 0.3. Had the decision left the baseline's gear `up`, the gain 1, the solution would be re = 0.6."

**code_map.md, other updates.**
- 130–132: `cell_layout` also frames the lift's constructor, with the face and the probe value in `inputs`.
- 398–399: `_value_spelling` is listed.

## The exact new message text
- `:wrong_type`, a `Real`: "… the value synthesized for `X` is a `Y` — a `probe_value` method or `zero` returned it, and each returns a value of the type it is called at (§9.3)"
- `:wrong_type`, a static array: "… — a `probe_value` method returned it, and such a method returns a value of the type it is called at (§9.3)"
- `:wrong_type`, anything else: "… — a `probe_value` method or the zero-argument constructor `X()` returned it, and each returns a value of the type it is called at (§9.3)"
- `:refused`, a tuple: "… `X` refuses no values of its own, so a part of it cannot be rebuilt from its leaves (§9.3)\n  cause: …"
- The method, at a root input (unchanged): "root input `f`: `probe_value(::Type{X})` threw while the build synthesized a probe value (§9.3, §13.2)"
- `T()`, at a root input: "root input `f`: `X()` threw while the build synthesized a probe value; a method `probe_value(::Type{X})` can state its probe value instead (§9.3, §13.2)"
- The lift: "root input `f`: the constructor of `X` threw while the build lifted the probe value `V` to the activation's scalar (§9.3, §13.2)"
- Under a component: "`a/b`: `X()` threw while the component's code called the probe-value chain; a method `probe_value(::Type{X})` can state its probe value instead (§9.3, §13.2)". The method arm reads the same up to "chain", with no remedy. If the root itself is the component, the path renders as "the root component".

Every frame keeps its "\n  cause: …" line.

## Runs
- **Gate**, with the exact command from `code_rules.md`: **11387 of 11387**, exit 0. Against 11355 that is +32: `test_build.jl` 500→510 (+10) and `test_diagnostics.jl` 1139→1161 (+22). Every other file is unchanged.
- **Examples**: `Pkg.instantiate()` first, then `julia --project=examples -e 'using Pkg; Pkg.test()'`: **337 of 337**.
- **Routed subset** (declare, assembly, build, diagnostics, leaves, show, descriptor, trim): 3805 of 3805.
- **Battery** (`code_map.md` changed): linkify left nothing changed, and check_refs, check_rows, check_glossary --strict and check_bold are all OK.
- **Dual sweep**: before, 152 covered, 63 skipped, 114 refused at nominal. After, 152, 63 and 115. `CallsChain` is the new refused entry, and that count is not pinned. No pinned count changed, and the other three fixtures sit under `Probed{P}`, which the sweep never sees.
- **No mutant left behind**: every mutant ran on a fresh rsync copy outside the worktree. A grep of the worktree's `src/` for the mutant edits finds none, and `git status` shows only the 7 intended files.

## Left open
- I did not touch F1/X1, X2, X3 or F7.
- The record's section 5 sentence "No build path frames a probe value under a component frame" is still in the notes file, which I did not edit.

## Probes and logs (all under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_fix_probes/`)
- `baseline_build_diag.log`, `routed_1.log`, `gate.log`, `examples.log`, `examples_instantiate.log`
- `mutants.sh` (the harness), `mutants_run.log`
- `mutants/{F2,F3,F4,F4msg,F5,F6,F8}.{diff,log}`, one pair per mutant
