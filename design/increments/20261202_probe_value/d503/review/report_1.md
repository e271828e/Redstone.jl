## Review of the D-503/D-505 landing (8f757f2b, record bdf17032)

I found no defect against the rulings. The fallback arm does what D-503 and D-505 rule, in every branch and order I probed. Two mutants survive, and each is a missing test. Two findings are judgment calls for the user: each is a gap next to a ruling that silently gives a bad value or a false message. Two nits cover wording.

### 1. Findings, most severe first

**F1. Judgment call: a default stated on a partial application of the name is not consulted, and the probe value is a silent NaN.**
- **Where:** `src/declare.jl:1031`, which consults only `P.name.wrapper`.
- **Input** (probe `r02_chain.jl`, case 1):
  ```julia
  struct UnitPair{N,T}; v::SVector{N,T}; UnitPair{N,T}(v) where {N,T} = new{N,T}(v / sqrt(sum(abs2, v))); end
  UnitPair{N}() where {N} = UnitPair{N,Float64}(SVector{N,Float64}(ntuple(i -> i == 1 ? 1.0 : 0.0, N)))
  ```
- **Result:** a root input `UnitPair{2,Float64}` builds with `UnitPair{2,Float64}([NaN, NaN])` and no diagnostic.
  - An alias's default is not consulted either. With `const Band1{T} = Band{T,1}` and `Band1() = …`, the build reports `MissingProbeValue :refused`. Its remedy text tells the author to write `Band1{Float64}()`, beside the `Band1()` they already wrote (case 1b).
- **Why it matters:** this is X1's failure class: a silent NaN from a normalizing constructor. It comes back for a type with several parameters where the author fixes the size and leaves the scalar free. That is a natural way to write a default for such a type. D-503 says "unparameterized name", so the code conforms. But neither §9.3 nor D-503's Rejected list mentions partial applications, so the gap goes unsaid.
- **Smallest fix, either:**
  - (a) one sentence in §9.3, and a Rejected bullet in D-503, saying that only the type's own `T()` and its bare name's count; or
  - (b) widen the name's branch to try the prefix applications `W{p1,…,pk}` from longest to shortest before `W`, keeping a value only where it `isa P`. This does not reach a non-prefix alias such as `Band1`.

**F2. Judgment call: a keyword-splat constructor on the name now recurses, and the frame names a method the author never wrote.**
- **Where:** `_states_default` (`src/declare.jl:1043`), and how the overflow is framed.
- **Input** (`r06_kwsplat.jl`): `struct KVP{T}; a::T; b::T; end; KVP(; kw...) = KVP(values(kw)...)`, at a root input.
- **Result:** the method is not vararg (`isva == false`), so the name's branch calls `KVP()`, which calls itself without end.
  - The overflow is not caught by `_call_default`'s `try`. It is caught by `synthesize_probe_value`'s `try`, so the build reports "root input `in`: `probe_value(::Type{KVP{Float64}})` threw while the build synthesized a probe value". The author defined no such method.
  - The result is deterministic: 3 of 3 runs, under `-t auto` and `-t 1` (`r06_kwsplat.out`, `r06_kwsplat_t1.out`).
  - Before D-503, `KVP{Float64}` had no zero-argument method of its own, so it built from its fields. D-503 made it reachable. A non-parametric `KV` with the same idiom already behaved this way through the type's own branch.
- **Why it matters:** this is D-505's own rationale (a constructor that recurses at zero arguments, and a type that used to build stops building), reached through a keyword splat, which D-505 says still counts. The idiom is rare.
- **Smallest fix, either:**
  - (a) accept it, and add a clause to D-505 that a keyword splat which forwards positionally can recurse the same way; or
  - (b) pass over a method whose keywords are a splat: `any(k -> endswith(String(k), "..."), Base.kwarg_decl(m))`. This keeps `@kwdef` and `T(; a = 1)`.

**F3. Missing test (mutant B4): "the method that call reaches" is not pinned.**
- **Mutant:** `_states_default(callee) = hasmethod(callee, Tuple{}) && !any(m -> m.isva, methods(callee))`.
- **Result:** green on `build diagnostics`.
- **Why it is a real difference** (`r07_survivors.jl`): take a type with a vararg method beside a plain `T()`: `Both(xs::Real...)` and `Both() = Both(7.0)`. The landed code gives `Both(7.0)`. The mutant gives `Both(0.0)`.
- **Fix:** add such a fixture to the vararg testset and assert its `T()` value.

**F4. Missing test (mutant B5): D-505's "goes on … to the name's method" is not pinned.**
- **Mutant:** when the type's own zero-argument call reaches a vararg method, go straight to the fields.
- **Result:** green on `build diagnostics`.
- **Why it is a real difference:** for `OwnVa{T}(xs::Integer...)` on the type and `OwnVa() = OwnVa(2.0)` on the name, the landed code gives `OwnVa{Float64}(2.0)` and the mutant gives `OwnVa{Float64}(0.0)` (`r07`).
- **Why the tests miss it:** no fixture has a vararg method on the type itself together with a default on its name. `Flat3` is not parametric. `Vec3`'s vararg method sits on the name.
- **Fix:** one fixture of that shape, with an assertion on its value.

**F5. Nit: the lift frame's first remedy does not cure every case it is raised for.**
- **Input** (`r02` case 7): `Positive2{T}(v) = v > 0 ? new(v) : throw(...)` beside `Positive2{T}() = new(zero(T))`. The default goes through `new` and skips the constructor's own check.
- **Result:** the lift frame says "give the type and its parts constructors that take any scalar". The constructor already takes any scalar. It refuses the value. `Pinned` does cure it.
- **Fix:** none needed unless the user wants the first remedy to read as conditional. The case is an author's own inconsistency.

**F6. Nit: the docs still say "constructor" where the message now says "rebuilding".**
- The message changed because a part's constructor may be the one that throws (A6). Four places still name the type's own constructor:
  - §9.3 (spec lines 5906–5908): "The lift rebuilds the value with the type's own constructor … A constructor that throws there is framed the same way."
  - §13.2 (line 11733): "its constructor at the lift".
  - Appendix C (line 16516): "constructor at the lift".
  - `code_map.md:130`: "A throw of the type's constructor at the lift".
- Each is still roughly true. The glossary (line 17637) and §14.6 (line 14235) summarize the chain as "`T()` or else its fields' values", with no mention of the name's method. They are summaries, so this is a nit only.

### 2. What held

- **Rulings:**
  - The type's own method comes first (A2 is red).
  - The name's value is kept only where it is a `P` (A3 and A8 are red).
  - A value of another type falls through to the fields and is never `:wrong_type` (A4 is red).
  - The name's throw is framed at `P` with `fn = nameof(P)` (A5 and A7 are red).
  - The chain's miss passes the name's catch (A6 is red).
  - The vararg filter holds on both branches (B1 and B2 are red), and keyword methods count (B3 is red).
- **Probes:**
  - Two zero-argument methods that are ambiguous make `hasmethod` false, so `which` is never reached and nothing throws (`r01`).
  - A zero-argument method on an abstract supertype is taken on the own branch, and its value is right (`r02` case 5).
  - A name that returns `nothing` or a `Float64` falls through to the fields.
  - A vararg method on the type itself with a default on the name gives the name's value.
  - `RQ` nested in a `Tuple`, a `NamedTuple` and an `SVector` takes `RQ()` at every depth.
  - A name's method that throws, nested in a `Tuple` or an `SVector`, is framed at the inner type with a remedy that works.
  - Side effects: the name's method runs once per activation per occurrence, even where its value is thrown away. D-503 rules this.
  - Base names: `Complex`, `Pair`, `Some`, `Tuple`, `Rational`, `UnitRange` and `OneTo` have no zero-argument method. Only `NamedTuple()` does.
- **Messages:**
  - The lift frame is raised only at `build.jl:474`. `_embed` rebuilds only where the value's type differs from the cell's, so the frame never fires at `Float64`. "Rebuilding … at the activation's scalar" is true wherever it is raised.
  - `Pinned` cures the lift's throw, including when it is set on only one of two consumers (`r04`).
  - The zero-argument frame's sentence is true at both places it is raised, the root input's and a component's path, and its `probe_value` remedy is more specific than the fallback arm, so it works.
  - The `MissingProbeValue` text and docstring are still true.
- **Readers of the old shape:**
  - The only other zero-argument `hasmethod` calls in `src/` are in the `_states_default` helper and in tests.
  - I found no live doc, companion, `docs/`, README or example that tells authors a vararg constructor counts as a default.
- **Tests:** each new assertion pins what its testset's name says. The build tests assert kind and payload, and the rendering testset asserts message text, as `code_rules.md` requires. `Attitude` joined the `Dual` sweep, now 158 covered, 63 skipped, 118 refused.
- **My routed run** (`declare assembly build diagnostics leaves show descriptor`, gate flags, in my worktree): 3522 of 3522, exit 0, with build at 555 and diagnostics at 1164.

### 3. Mutants

Each mutant ran in its own process, through `test/runtests.jl build diagnostics` under the gate's flags, on a copy of the tree.

| ID | Edit | Result |
|---|---|---|
| Z00 | control, no edit | green (1719) |
| A1 | name's branch removed | red (5 fail, 2 error) |
| A2 | name consulted before the type's own | red (1 fail) |
| A3 | name's value kept whatever its type | red (4 fail, 3 error) |
| A4 | name's value of another type raised as a `:wrong_type` miss | red (4 fail, 3 error) |
| A5 | name's throw swallowed, falls to the fields | red (1 fail) |
| A6 | `_call_default` catch uses `_passes_frame` | red (1 fail, 1 error) |
| A7 | `_call_default` frames with `fn = "probe_value"` | red (3 fail) |
| A8 | `value isa P` changed to `value isa unparameterized` | red (4 fail, 3 error) |
| A9 | `unparameterized !== P` guard removed | green, an equivalent: when the wrapper is `P` itself, the own-branch check already returned false |
| B1 | name's branch uses plain `hasmethod` | red (1 error, `StackOverflowError`, raw in the testset) |
| B2 | type's own branch uses plain `hasmethod` | red (1 error, `StackOverflowError`, raw) |
| B3 | filter also refuses keyword methods | red (1 fail, 2 error) |
| B4 | filter refuses a type that has any vararg method | **green, a missing test (F3)** |
| B5 | a vararg method on the type itself goes straight to the fields | **green, a missing test (F4)** |
| C1 | the lift frame drops the `Pinned` remedy | red (diagnostics, 1 fail) |
| C2 | the zero-argument frame names `inner` in place of `fn` | red (diagnostics, 2 fail) |

### 4. Where I disagree with the record

- **Notes §13 and the builder's reports** list no fixture that has a vararg method beside a plain `T()`, or a vararg method on the type itself with a default on the name. The mutant table in §13 reads as complete for D-505. B4 and B5 show two rule fragments that no test holds.
- **The `pending.md` bullet** says a promoting vararg constructor "overflows the stack past every frame". That is true for that idiom: B1, B2 and `r03` show it raw. It is not true of every zero-argument recursion. In `r06` the build's outer frame caught the overflow and blamed it on the wrong method (F2).
- **Checked and consistent:**
  - `probe_value_d503.patch` is identical to commit `8f757f2b` apart from its `index` and `@@` lines: 5 files, 215 lines added and 36 removed. Its parent is `48bc1e42`.
  - The gate tail matches §13: 11602 of 11602, the sweep at 158/63/118, the examples at 344 of 344.
  - `d503/probes/mutants_results.txt` matches §13's list.
  - The builder's round-1 lift-wording mutants, X11 and X12, were not rerun after the second round. My C1 covers that ground, and it is red.

### 5. What I did not run or check

- I did not run the full gate or the examples. Nothing I found gives a reason to doubt the recorded tails.
- I did not run the doc check scripts (`linkify`, `check_refs` and the rest); I edited no doc.
- I did not test world-age effects, or a build started from code compiled before the author's methods were defined.
- I did not trace why `_call_default`'s `try` misses the overflow in `r06` while `synthesize_probe_value`'s `try` catches it.

### 6. Files I wrote

All are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_review_probes/`:
- **Notes:** `notes.md`
- **Probes:** `r01_julia_facts.jl` and `.out`, `r02_chain.jl` and `.out`, `r03_c01_copy.jl`, `r04_pinned.jl` and `.out`, `r05_methods_check.jl`, `r06_kwsplat.jl` with `r06_kwsplat.out` and `r06_kwsplat_t1.out`, `r07_survivors.jl` and `.out`
- **Routed run:** `routed.log`
- **Mutant harness:** `run_mutant.sh`, `run_all.sh`, `run_all.progress`, `mutants/*.py`
- **Mutant results:** `mutants_results.txt`, `mlogs/*.log`, `mlogs/*.diff`
- **Scratch:** `mtree/` (the copy of the tree), `depot/` (a separate compile depot). Both can be deleted.

Nothing was committed or stashed, and the review worktree and main tree are unmodified.
