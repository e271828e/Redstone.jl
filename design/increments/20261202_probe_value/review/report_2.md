## Delta verification of the probe-value fixes

I checked the docs commit `42165be4` and the fixer's uncommitted diff in `probe_value`. I read that worktree and never edited it, staged in it or ran anything there. All runs used rsync copies of its tree, `fixP` (pristine) and `fixW` (mutants), in my probes folder. I did not rerun the gate. My own worktree is clean.

### Per finding

- **F2: closed.**
  - Each of the three `:wrong_type` sentences is true at the raisers that reach it.
    - `Fixed <: Real` with `zero` returning `Float64` renders "…a `probe_value` method or `zero` returned it…".
    - `OtherP{Float64}()` returning `OtherP{Int}` renders "…or the zero-argument constructor `OtherP{Float64}()` returned it…".
  - Residual, practically unreachable: in the struct and static-array arms, `_construct` also calls the type's positional constructor. A value of another type from there would read as a method's or `T()`'s. That needs an author to overwrite a default constructor with one returning another type, which `--warn-overwrite` flags. No action needed.
  - §9.3, Appendix C and D-501's corrected bullet all match the code.
- **F3: closed for ordinary types, with one misfire (N1 below).**
  - `LoudOnly{T}`, which accepts only `Float64`, renders "root input `in`: the constructor of `LoudOnly{Dual…}` threw while the build lifted the probe value `LoudOnly{Float64}(0.0)` to the activation's scalar". The face is set, and so are fn and inner.
  - `inputs` reaches no reader beyond `message`:
    - the descriptor writes `kind`, `severity`, `path`, `message` and `function` only;
    - `show` renders through `message`;
    - `at_component` copies `inputs` but never sees a lift frame, since `cell_layout` runs outside it.
  - §9.3's new sentences and D-501's bullet ("So is the type's constructor where it throws at the lift") hold.
- **F4: closed.**
  - A declaration calling the chain, `x_init` on `g/c`, renders "`g/c`: `probe_value(::Type{Thrower})` threw while the component's code called the probe-value chain".
  - A `y_state` calling the chain at the probe renders the same at `c`.
  - Mutant MC is now red.
- **F5: closed.** `ZeroAsFloat` pins the check on the framework's own `zero` arm, and MB is now red.
- **F6: closed for Tuple and NamedTuple.**
  - `Tuple{Q4,Float64}` and `@NamedTuple{q::Q4}` now render "…refuses no values of its own, so a part of it cannot be rebuilt from its leaves", with no piracy remedy.
  - A Tuple holding a struct that refuses its own fields still names that part, `Pos`.
  - The struct form, `HoldsQ4`, keeps the old sentence. That is X2, open by decision.
- **F8: closed.** `VA()` now ends with "a method `probe_value(::Type{VA})` can state its probe value instead".
- **F9: closed.** The `declare.jl` comment, the `code_map.md` sentence and the `test_trim.jl` comment all read correctly.
- **F7 (docs): closed.** The parenthesis in §14.6 now reads "(zero, the first enum value, `T()` or the fields' values)".

### New findings

**N1. Defect, minor. The lift frame misfires into a `T()` frame when the value's `show` prints nothing.**
- Where: `src/diagnostics.jl` `_probe_value_frame` (`isempty(d.inputs) ||`) together with `src/build.jl`'s lift catch (`inputs = _value_spelling(value)`).
- Input: `QuietOnly{T}`, whose constructor accepts only `Float64`, with `Base.show(io::IO, ::QuietOnly) = nothing`, built at `(Float64, ProbeDual)`.
- Output: "root input `in`: `QuietOnly{Dual…}()` threw while the build synthesized a probe value; a method `probe_value(::Type{QuietOnly{Dual…}})` can state its probe value instead".
- Why it matters: both clauses are false. No `T()` ran, and a method at a `Dual` type can never be called, because the chain runs at the declared type.
- A user meets this only with a deliberately empty `show`, which is rare. A `show` that throws gives "<unshowable>", which is not empty and renders correctly.
- Smallest fix: tell the lift frame apart by something other than the spelling. For example, `_value_spelling` could return a placeholder such as "<empty>" when the spelling is empty. A cleaner option is to test `d.fn`/`d.inner` against a marker set only at the lift. Add a fixture with an empty `show`.

**N2. Nit. The lift frame names the cell type, not the part whose constructor threw.**
- Input: `SVector{3, LoudOnly{Float64}}`.
- Output: "the constructor of `SVector{3, LoudOnly{Dual…}}` threw…". The descriptor writes `function = "SArray"`, though its schema says that field holds "the user method at fault".
- The cause line does name `LoudOnly`. The same happens for a struct that holds `LoudOnly`.
- Smallest fix: for a nested refusal, accept "a constructor inside `X` threw". Or leave it, with the cause as the pointer.

**N3. Nit, an omission in the docs.**
- §13.2 line 11704 and Appendix C's `UserCodeFraming` entry still describe only a root input's `probe_value` method and its `T()`.
- Neither mentions the lift's constructor frame, which carries the face, the cell type and the lifted value's spelling in `inputs`.
- Neither mentions the frame at a component's path, with no face, when that component's code calls the chain.
- Appendix C's payload line "the synthesized inputs as a spelling" now also covers the lifted value.
- §9.3 does cover the lift, so nothing stated is false. It is incomplete.
- Smallest fix: one sentence in each place.

### Rules conformance

- The new locals (`lifted`, `where_ran`, `during`, `source`) and the helpers `_value_spelling` and `_probe_value_frame` follow the naming rules.
- The comments are concise.
- The testset names state their property and cite sections.
- The rendering assertions sit in `test_diagnostics.jl`, and the build tests assert kind and payload, as the rules route them.
- `endswith(d.inputs, …)` avoids the module-prefix trap.
- `CallsChain` is a new zero-argument component fixture. It joins the `Dual` sweep, and the fixer's gate is green, so the pinned counts hold.
- I found no violations.

### Mutants on the fixed tree

Copy `fixW`, gate flags, runner `test/runtests.jl build diagnostics`.

| Mutant | Result |
|---|---|
| control | green (build 510, diagnostics 1161) |
| MB, no type check for `Real` | red (build 1) |
| MC, `at_component` drops `face`/`inner` | red (build 1) |
| MN, lift unframed (rethrow) | red (build 1) |
| MO, lift frame without `inputs` | red (build 1) |
| MP, frame ignores the path (always "root input") | red (diagnostics 1) |
| MQ, Tuple clause removed | red (diagnostics 2) |
| MR, `:wrong_type` `Real` sentence replaced | red (diagnostics 1) |

### What I did not check

- I did not rerun the gate or the examples. The fixer reports 11387 of 11387 and 337 of 337.
- I did not run the battery on `42165be4`.
- I did not re-verify sections 9 and 10 of the record beyond the code and docs diffs.
- I did not re-probe X1, X2 or X3.

### Files I wrote

All under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review_probes/`:
- `probe5.jl` and `probe5.log`, the delta probes
- `mutants.py`, extended with the delta mutants
- `run_mutants2.sh`
- `mutants_D.txt` and `mutlogs2/`
- `notes.md`, appended
- `fixP/` and `fixW/`, the scratch copies, which can be deleted
