## Delta review of `8c65300a`, with `fddbb265` and `712c4d80`

**Verdict.** F1 to F7 are closed. Every surviving mutant from the first round now goes red in the suite, and F2's messages read right on all my fixtures, flat, at a mount and pinned. One new nit, F9: three spots still state the un-narrowed F5 claim. I re-ran no gate, since no probe gave a reason. Nothing is handed on. The worktree is clean, detached at `8c65300a`.

All probe paths are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/`. Mutant results are in `mutants/results.log`, below the line "######## delta".

### Per finding

- **F1: closed.**
  - The readers file passes twice in one process: `== readers first: pass=466 fail=0` and `== readers second: pass=466 fail=0` (`p06_compile_pins.jl` with `P06_ORDER=readers`, log `p06_delta.log`).
  - M6, applied as a file, still turns the new delta pin red on a first run, at `test_readers.jl:359`, beside `:344`, `:345` and `test_log.jl:294-296, 374, 382` (`mutants/m6_whole_gather.log`).
- **F2: closed.** Messages are quoted below. A mutant that disables the step-back (`mutants/f2_no_stepback.py`) goes red at `test_linearize.jl:608, 641-643`.
- **F3: closed.** g3a no longer applies to the new code, so I rewrote it as `g3a2_fixed_part_leafparent.py`, which sets `holder = length(chain) - 1`. It goes red at `test_linearize.jl:608, 644`.
- **F4: closed.** x7 goes red at `test_readers.jl:308, 309, 328`.
- **F5: closed in D-510 and §14.4.** Three leftovers are F9.
- **F6: closed.** I redefined g4d in a session whose package loaded unmutated, then ran `test_linearize()` (`p11_g4d_in_session.jl`). It goes red at `test_linearize.jl:817, 818, 829-831, 925` (`p11.log`).
- **F7: closed.** `code_map.md` now names `_leaves_before` and `_location`.

### F2: the messages verbatim

Probe `p09_fixed_part.jl`, log `p09.log`. Each line below follows the shared prefix "the read labeled `t` is get_input_face("…") (tap `u`), and", and each ends "…, which stays as declared at the seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)".

- **A tuple field**, `WithTup{T}` holding `t::Tuple{T,Float64}`, tapped at `in.t[2]`:
  `` `Main.P09.WithTup{Float64}` fixes the type of `.t[2]` ``
- **A `NamedTuple` field**, at `in.nt.b`:
  `` `Main.P09.WithNT{Float64}` fixes the type of `.nt.b` ``
- **The middle of the chain**, at `in.o.p.b`:
  `` `Main.P09.Outer2{Float64}` fixes the type of `.p` ``
- **An `SArray` of tuples**, `v::SVector{2,Tuple{T,Float64}}`, at `in.v[1][2]`:
  `` `Main.P09.WithArrTup{Float64}` fixes the type of `.v[1][2]` ``
  The control `in.v[2][1]` is accepted.
- **A struct nested in a struct**, `An{T}` holding `b::Bn{T}`, which holds `t::Tuple{T,Float64}`, at `in.b.t[2]`:
  `` `Main.P09.Bn{Float64}` fixes the type of `.t[2]` ``
- **A `NamedTuple` inside a tuple inside a struct**, at `in.x[2].b`:
  `` `Main.P09.Cx{Float64}` fixes the type of `.x[2].b` ``
- **Unchanged cases:**
  - an `SArray` of fixed structs: `` `WithArr{Float64}` fixes the type of `.arr` ``
  - a fixed `SVector` field: `` `WithFixedVec{Float64}` fixes the type of `.v` ``
  - `Plain`: `` `Main.P09.Plain` fixes the type of root input `in`, which stays as declared at the seeded scalar, so no leaf of it takes a seed — … ``
- **At a mount** (`mount="g"`, rendered "…, mounted at `g` (tap `u`), and …"): the same payloads and messages for `WithTup` (`.t[2]`), `WithArrTup` (`.v[1][2]`), `An` (`Bn{Float64}`, `.t[2]`), `Outer2` (`.p`) and `Plain`.
- **Pinned:** a pinned `WithTup` tapped at `in.t[2]` still names its consumer: "root input `in` is declaredly unseedable: consumer `c` declares `Redstone.Pinned{Main.P09.WithTup{Float64}}` — …"

**Stepping past an `SArray` reads right.** For `.v[1][2]`, the `SArray` of tuples changes type with the scalar, so the struct that declares it is the one a user can edit. The joined steps say exactly which element is fixed.

**A root input whose own type is a tuple does not mislead, in my reading.**
- `Tuple{Float64,Inner2}` tapped at `in[2].a` gives: `` `Tuple{Float64, Main.P09.Inner2}` fixes the type of `[2]` ``
- A root `@NamedTuple{p::Inner2, q::Float64}` at `in.p.b` gives: `` `@NamedTuple{p::Main.P09.Inner2, q::Float64}` fixes the type of `.p` ``

The original F2 complaint was that the printed tuple showed every slot as `Float64`, so the reader could not see which slot was fixed. That cannot happen with a tuple root input. The walk retypes its `Float64` elements: the control, a root `Tuple{Float64,Float64}` tapped at `[2]`, is accepted. So a tuple root input only fixes a struct-typed element, and that element is visible in the printed type. It reads like "`Outer2{Float64}` fixes `.p`".

What remains is wording only. D-510 says a tuple "fixes nothing", while this message says the tuple "fixes" `[2]`. It is consistent with the ruling's "or the root input's type", so I do not count it as a finding.

### Docs against the code

- D-510's refusal bullet and Rationale, §14.4's narrowed name claim, Appendix C's `:unseedable` (the nearest struct, with tuple, `NamedTuple` and `SArray` fixing nothing), and the `linearize.jl` and `readers.jl` entries of the code map all match the code and the probes above.
- The `_fixed_part` comment and the payload field's comment in `diagnostics.jl` match too.

### New finding

**F9. The un-narrowed name claim survives in three places.** Severity: doc disagrees with code, nit. Each still says every printed name resolves, without the identifier condition `fddbb265` added to D-510 and §14.4:
- `design/log.md:12976`, D-510's annotation on D-276: "`[i]`, so every name printed for a leaf resolves as a leaf address."
- `design/code_map.md:895-896`: "so every name it prints resolves as a leaf address (D-510)."
- `src/leaves.jl:70`, the `leaf_names` docstring: "so every name resolves as a leaf address".

Smallest fix: add "where the leaf's field names are identifiers", or an equivalent, to each.

### Other notes

- The other session's commits `23216bc4` and `02b72f3a` broke nothing my probes reached.
- The delta mutants: `mutants/m6_whole_gather.patch`, `x7_tuple_opaque.py`, `g3a2_fixed_part_leafparent.py`, `f2_no_stepback.py`, driven by `batch3.sh`. Each was applied, run and reverted, and the tree was restored each time. `patch`'s `.orig` backups were removed.
- Notes are appended under "Delta check" in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_notes.md`.
