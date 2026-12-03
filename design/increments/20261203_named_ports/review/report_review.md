# Cold review: named ports on the junction and the unpack

The report of the independent high-tier agent that reviewed the whole
increment at `33cb9800` on 2026-12-03, by the charter in section 12 of
`../notes_named_ports.md`. The text is the reviewer's, as handed back. It
names its probes and logs by file under its scratch folder,
`named_ports_review_probes/`. The probes with their outputs, the mutant
driver and the two mutant summaries are kept in `probes/` here. The gate's,
the examples' and each mutant's full log stayed in the scratch. Section 13
of the notes holds the rulings on the findings, and `report_delta.md` the
check of the fixes.

## 1. Verdict

The increment is sound. The gate and the examples suite are green. Every route to a `Junction` and an `Unpack` runs the construction check. The named forms of `SumJunction`, `Or` and `And` allocate nothing and build under `Dual`. The tracker change keeps everything the dropped guard protected. I found no defect in the code. Two pins are missing:
- a named `Unpack`'s vector length is checked at two names only, and a surviving mutant shows it;
- nothing tests that the build refuses a `Pack` whose length and names disagree.

A handful of doc sentences are imprecise.

## 2. Measurements

- **Gate**, Julia 1.13.3 (the floor `Project.toml` declares is 1.13), under the flags in `code_rules.md`, in the worktree at `33cb9800`: Redstone **11571 of 11571**. Test time was 12m22s and wall time 1031 s, precompile included and my light probes running alongside. Of that, `library` read 3710/3710 and `build` 528/528. Log: `named_ports_review_probes/gate.log`.
- **Examples** (`julia --project=examples -e 'using Pkg; Pkg.test()'`): Longitudinal **344 of 344**, 47.2 s test time, 69 s wall. Log: `examples.log`.
- **Docs battery**, run from `design/` in the worktree: `linkify` changed nothing (git stays clean), and `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` all read OK. `design/tools/docstring_roster.jl` is clean on all six checks (`roster.tsv`).
- **Mutants** of `src/library.jl`, each run on its own against the routed runner `library build`, on a scratch copy (driver `mutants.py`, results in `mutants.log` and `mutant_M*.log`):

| Mutant | Result | Red at (`test/test_library.jl`) |
|---|---|---|
| MA: `Pack`'s length under names fixed at 2 | killed, 1 failed | 1004 |
| MB: `Pack`'s length under a count fixed at 2 | killed, 1 failed | 980 |
| MC: empty tuple admitted (`Tuple{Vararg{Symbol}}`) | killed, 12 failed | 947, 948 |
| MD: `resolve_names` returns names reversed | killed, 8 failed | 918, 920, 926, 998, 1009, 1014, 1045, 1047 |
| ME: `Unpack`'s `y_feedthrough` keys reversed | killed, 9 failed | 1023, 1032, 1036, 1037, 1047, 1050, 1053, 3677, 3687 |
| MF: `check_ports(…, n::Integer)` | **survived**, 3710/3710 | acceptable, reason below |
| MG: named `Unpack`'s `u_types` length fixed at 2 | **survived**, 3710/3710 | missing pin, finding 1 |

`build` read 528/528 under every mutant.

## 3. Findings, most severe first

**F1. Missing test: a named `Unpack`'s vector length is pinned at two names only.**
- **Where:** `src/library.jl:236`, `u_types(::Unpack{V, P}) = SVector{length(resolve_names(Val(:out), Val(P))), V}`. The named testset asserts `u_types(named) == SVector{2, Float64}` (`test/test_library.jl:1044`). For one name it asserts only `y_types` (`:1046`). Every named unpack the suite and the examples run has two outputs.
- **Evidence:** mutant MG replaces the length with `P isa Int ? P : 2` and survives `library build` (`mutant_MG.log`, 3710/3710). A user with one or three named outputs would get a wrong input type and a build failure.
- **Fix:** add `@test u_types(Unpack{Float64, (:δe,)}()) == SVector{1, Float64}`, or a three-name case, to the testset at `:1041`.

**F2. Missing test: D-504's claim on a disagreeing `Pack`.**
- **Claim:** D-504's Rationale says a `Pack` whose length and names disagree is refused "as any wrong `Out`".
- **Verified true** with `named_ports_review_probes/p2_build.jl`:
  - `Pack{Float64,(:h,:V),3}(pack)`, `Pack{Float64,2,3}(pack)` and `Pack{Float64,(:h,:V,:q),2}(pack)` are each refused as `ConformanceFailure`. One message reads "y_feedthrough returns `y`::SVector{2, Float64}, declared SVector{3, Float64}".
  - The same holds under `LinearizeDual`, and for `Junction{Float64,SVector{3,Float64},2}(pack)`.
- **Gap:** no test pins it.
- **Fix:** one `@test ConformanceFailure in kinds(failure(() -> build(pack_model(Pack{Float64, (:h, :V), 3}(Redstone.Library.pack), "h", "V"))))` in the named pack's testset.

**F3. Docs mismatch: the `Junction` and `Unpack` docstrings omit the fourth refusal.**
- **Where:** `src/library.jl:47` and `:226` say "A count below one, an empty tuple and a repeated name are each refused as an `ArgumentError`."
- **What is left out:** the spec (§13.7) and D-504 add "a parameter that is neither". That covers `Or{:armed}()`, the one-name slip D-504's own Rationale names, as well as `(:a, 1)` and `2.0`.
- **Evidence:** `p1_routes.jl` shows each of these refused with "takes a count or at least one input name; got :armed."
- **Fix:** under `docstring_rules.md` rules 21 and 23, add ", and a parameter that is neither, such as a bare `:name`," to both sentences.

**F4. Docs mismatch: D-504 says "An input named `u` or `y` is legal…, and the check lets it pass"** (`design/log.md:23565`).
- **True below the root** (`p2_build.jl`):
  - `SumJunction{Float64,(:y,:u)}` builds and runs.
  - `signal(sim, "s", :y)` reads the output.
  - `signal(sim, "s", :u)` gives a clear `ReadResolution` ("`u` is an *input* of `s`…").
  - The descriptor lists inputs and outputs apart.
- **False at a primitive root:** `build(SumJunction{Float64,(:y,:b)}())` and `build(Unpack{Float64,(:u,:v)}())` are each refused as `FaceNameCollision` (`:root`).
- **Fix:** add "below the root; at a primitive root it collides with the output's face (§8.6)". The notes' F3 carries the same imprecision.

**F5. Docs mismatch, minor: D-504 Rationale says "`SumJunction`, `Or`, `And` and `Pack` gain names with no code of their own"** (`design/log.md:23547`).
- U1 said this of the first three. `Pack` needed its alias reordered and a new constructor that computes `N` (`src/library.jl:146`).
- **Fix:** "…so `SumJunction`, `Or` and `And` gain names with no code of their own, and `Pack` only a constructor that fills its length."

**F6. Docs mismatch, minor and historical: D-504 says "A count below one constructed before and never built, refused as `BundleFieldError` or `IllegalPortType`"** (`design/log.md:23563`).
- I checked this on the pre-increment tree `3b49047d` with `p4_old_refusals.jl`:
  - Count 0: `BundleFieldError` for `SumJunction` and `Or`, `IllegalPortType` for `Pack` and `Unpack`.
  - Count −1 at the root: `UserCodeFraming` ("`u_types` threw…"), which the entry does not name.
- "Never built" holds, so "break no model that ran" stands.
- **Fix:** "…refused as `BundleFieldError`, `IllegalPortType` or, below zero, `UserCodeFraming`", or drop the list.

**F7. Observation, wording: "applied in the order of their names"** (`src/library.jl:44`).
- One reading is lexical order. Under a count of 10 or more, lexical order would put `in10` before `in2`.
- The spec says "in the tuple's order" and "positional order". The `Pack` docstring's "in the order of their names" has the same ambiguity.
- **Fix:** "in the order `P` lists them".

**F8. Observation, spec wording: "`SumJunction{V, P}`, `Or{P}`, `And{P}` and `Pack{V, P}` as its named forms"** (`design/spec.md:12666`).
- "Named forms" meant the aliases. Now that "named" means names in the braces, the phrase can be misread.
- **Fix:** "as its aliases".

**F9. Observation: a non-`Int` count gets a confusing message.**
- `Junction{Float64,Float64,Int32(2)}(+)` is refused with "takes a count or at least one input name; got 2." (`p1_routes.jl`). The message reads as a contradiction.
- Mutant MF, which admits any `Integer`, survives. It is an acceptable survivor: `Int32` counts are unidiomatic, and today they are refused at construction anyway. Under MF they would fail later in `resolve_names` and `NamedTuple`.
- **Fix, if wanted:** show the type in the fallback, `got $(repr(ports))::$(typeof(ports))`. Otherwise no action.

**F10. Cosmetic: a comment lost its function** (`examples/test/test_longitudinal.jl:131-134`).
- `e3008fe9` inserted `tracker_commands` with its comment under `design_taps`'s comment. The two comments now stack above `tracker_commands`, and `design_taps()` at `:142` has none.
- **Fix:** move lines 131-132 down to just above `:142`.

**What I inferred but did not run:** the Documenter build. The tutorial's three code blocks are byte-equal to the examples' code (`diff` of `tracker`, `design_loop` and `lqr_gains`), and the examples suite runs that code. The docstrings step reported the docs build green.

## 4. Checked and sound, by charter bullet

- **Construction check against every route** (`p1_routes.jl`, 22 parameters × 8 routes):
  - Routes: `Junction` with three parameters and with four, the `Type` fold, `SumJunction`, `Or`, `And`, `Pack` and `Unpack`.
  - Refused as `ArgumentError`, each with its own fragment: counts ≤ 0, `()`, `(:a,:a)`, `(:a,1)`, `(1,2)`, `(1,:a)`, `:a`, `2.0`, `true`, `Tuple{}`, `(:a,(:b,))`, `Int32(2)` and `UInt8(2)`.
  - `("a","b")` fails earlier, as Julia's `TypeError` when the type is formed.
  - No argument-form constructor exists. `Pack{V,P,N}()` with no fold is a `MethodError`.
  - `Symbol("")` and `Symbol("a/b")` pass construction and are refused at the build as `FaceNameIllegal` (`p2_build.jl`), which is §8.6's home for that rule.
  - The one bypass is `Unpack{V,0}.instance`, which only poking the internals reaches.
- **Disagreeing `Pack`:** see F2. The claim is true and only the test is missing.
- **Section 9's "no mutant needed":** `0a3e4774`'s diff touches only the alias, the constructors and the removed argument forms. MA and MB show the computed length is pinned for names (`:1004`) and for a count (`:980`). MD and ME show the names' order is pinned for both components.
- **Allocations and `Dual` for named `SumJunction`, `Or`, `And` and a custom named `Junction`** (`p3_dual_alloc.jl`): every phase body, `boundary!` and `offtick_boundary!` reads 0 bytes. Each builds under `LinearizeDual` and `ProbeDual`. A named sum linearizes to `D = [1 1]`.
- **Abstract field (F1/U9):** `p5_abstract_field.jl` builds a struct assembly with a field typed `Pack{Float64,2}`, now abstract, and one typed `Pack{Float64,(:h,:V)}`. Each allocates 0 and builds under `LinearizeDual`, so the abstractness costs the loop nothing.
- **Names colliding with a face or keyword:**
  - `y` and `u`: sound below the root; see F4 for the root.
  - `Pack{Float64,(:in2,:in1)}` packs in the names' order, `[2.0, 0.3]`.
  - The descriptor keeps the alias, `Redstone.Library.SumJunction` for a named sum, and prints the tuple in `signature`.
- **Tracker and tutorial against the model:**
  - `lqr_gains` refuses any label set other than `{V,γ,θ,q,h}`, `{h,V}` and `{δe,δt}`, by `Set` equality, before the limits are read. So the guard's one remaining job, refusing other names, is covered.
  - Every order-dependent piece follows the labels: the four packs, the unpack, `x₀`, `u₀` and `y₀`, and the limits. The fixed-length pieces are symmetric.
  - The test permutes all three label sets. The examples pass.
  - The two companion sentences and the tutorial text match the code.
- **Landed docs against the code:** I checked these sentence by sentence and found them true, apart from F3 to F8:
  - §6.2;
  - §13.7, with its five bolds matching D-504's five rulings;
  - the glossary's *summing junction*;
  - D-504's Position and its Rejected list;
  - the annotations on D-037 and D-311;
  - the inventory's two rows;
  - the code map's entry;
  - the six docstrings.
- **Passages left alone (U15, U16, R2):** §8.1 (`spec.md:2641`), Appendix A (`:15531`), `wr_sum` in §6.2 and §6.3 (`:1870`, `:4932`), inventory lines 124 and 199, and Appendix A's "Fold order is the positional order" (`:15560`). Each is still true under a count, and the order of a names tuple is positional too. The rest of the spec, the companions and `docs/src` state the count as the rule nowhere else. `engage.md`'s `in1` is `Switch`'s.

## 5. Scratch left

- `/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review`: the worktree at `33cb9800`, unchanged except for an untracked `Manifest.toml` copied from the real tree. `git status` is clean.
- `/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review_mutant`: an rsync copy without `.git`, with `src/library.jl` restored and checked by `diff`.
- `/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review_old`: a `git archive` of `3b49047d` plus `Manifest.toml`.
- `/Users/miguel/.julia/dev/Redstone.jl-worktrees/named_ports_review_probes`:
  - notes: `notes.md`;
  - logs: `gate.log`, `examples.log`, `mutants.log`, `mutant_MA.log` to `mutant_MG.log`;
  - probes with their outputs: `p1_routes.jl`/`.out`, `p2_build.jl`/`.out`, `p3_dual_alloc.jl`/`.out`, `p4_old_refusals.jl`/`.out`, `p5_abstract_field.jl`/`.out`;
  - the mutant driver `mutants.py`, and the roster output `roster.tsv`.

Nothing was committed or pushed. The real tree was not touched.
