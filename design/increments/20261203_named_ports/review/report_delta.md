# Cold review, the delta check: named ports' fixes

The report of the same reviewer, resumed with its context intact, on the
fix commit `0366db5c`. The text is the reviewer's, as handed back. Its one
new finding, on D-504's sentence about a port named `u` or `y`, was fixed
as `9784278a`, which no agent checked. Section 13 of
`../notes_named_ports.md` holds the rulings.

## Delta check of `0366db5c`

**Verdict.** The fixes close F1 to F8 and F10. Both new tests turn red under a mutant. Every changed sentence is true of the code except one. The reworded F4 sentence in D-504 says an input named **`u`** collides at a primitive root. The build accepts a root junction with an input named `u`, so that half is false.

I moved the worktree with `git checkout --detach 0366db5c` and read `git diff 33cb9800 0366db5c`, which touches 5 files with 25 lines added and 18 removed. I did not run the gate: nothing in the delta made me doubt your figures. In the worktree the docs battery passes: `linkify` changes nothing, and `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` all read OK. `git status` is clean.

### Each finding

- **F1, closed.** `test_library.jl:1050` adds `@test u_types(Unpack{Float64, (:δe,)}()) == SVector{1, Float64}`. I reran mutant MG, which fixes a named unpack's vector length at 2. It now dies: `library` 3711 of 3712, red at `:1050`, `build` 528 of 528 (`mutants_delta.log`, `mutant_MG_delta.log`).
- **F2, closed.**
  - The test at `:1005-1007` builds `Pack{Float64, (:h, :V), 3}(pack)` and asserts a `ConformanceFailure`.
  - My mutant MH adds a `Pack`-only method, `y_types(::Junction{V, SVector{N, V}, P, typeof(pack)}) = SVector{length(resolve_names(Val(:in), Val(P))), V}`. It reads the declared output off the names, so a disagreeing `Pack` builds.
  - MH dies: `library` 3711 of 3712, red at `:1007` alone, `build` 528 of 528 (`mutant_MH_delta.log`).
  - That one red line also shows the new test is the only pin on this claim.
- **F3, closed.** Both docstrings (`src/library.jl:47-48` and `:226-227`) now add "a parameter that is neither, such as a bare `:name`". `p1_routes.jl` already showed `Or{:armed}()`, `SumJunction{Float64, :a}()` and `Unpack{Float64, :a}()` each refused as `ArgumentError`.
- **F4, one half false.** The changed text is `log.md`, D-504 Rationale: "An input named `u` or `y` is legal below the root… At a primitive root it meets the output's face and is refused as `FaceNameCollision`."
  - True for `y`: `p2_build.jl` shows `build(SumJunction{Float64, (:y, :b)}())` refused as `FaceNameCollision`.
  - False for `u`: a junction's output is `y`, so an input named `u` meets nothing. The same probe shows `build(SumJunction{Float64, (:u, :b)}())` builds ("SumJunction{F64,(:u,:b)} as the root (u is no output) BUILT", `p2_build.out`).
  - The mirror case, an unpack output named `u` at the root, is refused (`p2_build.out`).
  - Suggested wording: "An input named `u` or `y` is legal, since wires resolve by direction, and the check lets it pass. At a primitive root an input named `y` meets the output's face, as an unpack's output named `u` meets its input's, and the build refuses either as `FaceNameCollision` (§8.6)."
- **F5, closed.** "…and `Pack` with a constructor that fills its length" matches `src/library.jl:146`.
- **F6, closed.** I checked "below zero, `UserCodeFraming`" on the pre-increment tree `3b49047d` with `p6_old_negative.jl`. `SumJunction{Float64,-1}`, `Or{-2}`, `Pack{Float64,-1}` and `Unpack{Float64,-1}`, in a group and at the root, are all refused as `UserCodeFraming`: "`u_types`" or "`y_types` threw while the build read its declarations". Count 0 was `BundleFieldError` or `IllegalPortType` (`p4_old_refusals.out`).
- **F7, closed.** "taken in the order `P` gives them" (`Junction`), "holds the inputs in the order `P` gives them" (`Pack`) and §13.7's "in the order `P` gives them" (`spec.md:12751`) are true. A count gives `in1` to `inN` in order, and a tuple is taken as written. Probes MD and ME and the swapped-pack test at `:1014` pin that order.
- **F8, closed.** §13.7 reads "as its aliases" (`spec.md:12666`).
- **F9, open**, waiting for the user. MF stays an acceptable survivor.
- **F10, closed.** The `design_taps` comment now sits directly above `design_taps()`, and `tracker_commands` keeps its own.

### Mutant outcomes

| Mutant | `library` | Red at | `build` |
|---|---|---|---|
| MG (rerun) | 3711 of 3712 | `test_library.jl:1050` | 528 of 528 |
| MH (new, F2) | 3711 of 3712 | `test_library.jl:1007` | 528 of 528 |

I refreshed the scratch copy `named_ports_review_mutant` from `0366db5c` before running. Its `src/library.jl` was restored afterwards and checked with `diff`.

### New
The F4 wording above is the only new finding. Nothing else in the delta states something the code does not do.

### Scratch
Everything is under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`:
- `named_ports_review`: the worktree, now at `0366db5c`, with the untracked `Manifest.toml`.
- `named_ports_review_mutant`: the mutant copy, refreshed to `0366db5c` and restored.
- `named_ports_review_old`: the tree at `3b49047d`.
- `named_ports_review_probes/`: new since the first report are `p6_old_negative.jl` with its `.out`, `mutants_delta.log`, `mutant_MG_delta.log` and `mutant_MH_delta.log`. `mutants.py` gained MH and a `MUTANT_TAG` log suffix, and `notes.md` is appended.

Nothing was committed, and the real tree was not touched.
