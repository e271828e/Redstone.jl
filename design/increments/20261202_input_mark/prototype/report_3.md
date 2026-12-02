# The input mark `NoFeedthrough{V}`: the rebase's report

The report of the high-tier agent that rebased the prototype's patch from
`a1f8656a` onto `508be433` on 2026-12-02 and verified the result, as it
handed it back. The coordinator wrote it to this file. Its section 9 is
the agent's second report, on the tutorial's section after the user's
rulings.

## 1. Verdict

The rebased patch is the implementation, and it is verified on `508be433`.
The gate (11274 of 11274), the examples (337 of 337) and both docs builds
pass, and all 23 mutants are killed.

## 2. Conflicts

`git apply --3way` applied 23 files cleanly. The 24th, `design/code_map.md`,
conflicted in one place: the Spec line of the `src/show.jl` entry. Master
had added D-496 and D-497, and the patch had added §8.2. Both are kept:
`Spec: §8.2, §9.2, … D-484, D-496, D-497, D-500.` D-500 is added to the
Spec line of each of the nine entries the patch touches: assembly, build,
declare, descriptor, diagnostics, leaves, library, model and show. The
index was reset afterwards, so nothing is staged and `git diff HEAD` is
the whole increment.

## 3. Semantic findings

None needed a code hunk.

- **`show.jl` (`ecdb91e5`, `0b0504e5`):** master rewrote the schedule block
  and added `_status_lines`. `_feedthrough(structure, outputs)` has one
  caller, `_lines(::Build)`, and the rebased hunk already passes it two
  arguments. No other reference exists, and nothing passes the function as
  an argument.
- **`model.jl` (`de64d958`, `3c347ebb`, D-499):** a throw skips
  `_clear_dispatch!`, so the cursor still names the failing `y_feedthrough`
  when `_species` runs. `_hosted` clears the cursor on entry. The two agree.
  The `LateMarkedReader` testset passed in the gate. It pins a read of a
  marked face on an unprobed branch as a `StepError` carrying a
  `BundleFieldError` with reason `:no_feedthrough`.
- **`build.jl`:** master changed one line, so that `body(...)` passes the
  cursor to `chunked_body`. Nothing new reads the stage-2 input group.
- **`test_descriptor.jl`:** master changed `client_schedule` only. It added
  no pin on the format.
- **Readers of a raw `u_types` entry, swept again:** the same four as
  before, all handled. They are `classify_tier` (assembly.jl),
  `_primitive_faces` (descriptor.jl), `withheld_faces` (declare.jl) and
  `_seeded_tap` (linearize.jl, R13). `check_contract_names` reads only the
  keys. Everything else reads through `contract_at`, `declared_at` or
  `_contract`, which strip the mark. Master added no reader.
- **Copies:** "split or refactor" appears only in README.md (the new text)
  and `test_diagnostics.jl`, outside the frozen records. No live copy of
  format 2.0 remains.

## 4. Code against the landed docs

No disagreement in §5.2, §5.3, §5.4, §8.2, §13.2, §13.8, §13.9, Appendix C
(`BundleFieldError`, `IllegalPortType`) or D-500. One wording note, not
counted as a disagreement: §13.8 says "the message names the two remaining
exits, a narrowed contract or a split", and the code's message, as ruled by
R12, ends "split or refactor that member (§5.4, §8.2)". "Refactor" and
"narrowed contract" name the same remedy. The companions agree with the
code where checked: `direct_parameters`, the rosters, `selection()` and the
inventory.

## 5. Figures

| Run | Result |
|---|---|
| Gate | 11274 of 11274; the testset in 18m43.3s, 24m58s wall with precompile |
| Per file, from the gate | build 458, library 3549 (7m34s), diagnostics 1117, descriptor 930, show 244, linearize 194, the rest all green |
| `Dual` sweep | 149 covered, 63 skipped, 115 refused, unchanged |
| Examples (`Pkg.test()`) | Longitudinal 337 of 337, 1m46s |
| Mutants | 23 run, each alone on its routed runner, on scratch copies: all 23 killed |
| `docstring_roster.jl` | 201 entries, 221 docstrings, every check empty (base: 200 and 220) |
| `docstring_signatures.jl` | identical to the base export's output |
| `check_refs.jl`, `check_rows.jl` | OK |
| Pages build (`engage tracker`) | exit 0, 269 s; only the unresolved links a pages-only build expects |
| Whole-site build | exit 0, 138 s; only the deployment-skip warning, so every docstring link resolves, the four controllers' links to `NoFeedthrough` included |

- **Gate time:** inflated. A precompile and the docstring tools ran on a
  base export while the gate ran, and another session was loading the
  machine.
- **Gate count:** the 17 over 11257 are master's own new tests, in
  failures, roster, show and executor.
- **Sweep counts:** unchanged, because master added no zero-argument
  fixture.
- **Mutant failure counts:** the same as the prototype's, for example M01
  with 2 errored, M21 with 38 failed and M22 with 1 failed and 28 errored.
- **Page outputs:** against the cut's `engage_outputs.txt` and
  `tracker_outputs.txt`, every output is identical, except the new block of
  R10 and master's D-497 `status:` line on each `Simulation` display. So
  every prose number on both pages still holds.

## 6. The patch

24 files, against `508be433`. Plain `git apply --check` passes on a fresh
`git archive` export. Section 9 gives its final size.

## 7. `longitudinal_aircraft.md`, section 4

Method: `../probes/p_companion.jl`, run on two trees. It follows the
tutorial-tracker review's probe `r04_companion.jl` and the examples'
helpers. The pull-up handovers and the 65.2 s slope are reconstructions. On
the base export (`508be433`, which still has the delays) it reproduces
every quoted figure, which validates each method. The new values come from
the rebased tree.

| Quoted | Measures | Base | Rebased | Status |
|---|---|---|---|---|
| 3.1e-5 | actuator δe, the snapshot after the 30.2 s engage (`piloted`) | 3.06e-5 | 3.06e-5 | holds |
| 0.527 | standby tracker's peak gap, at 5.01 s | 0.5268 | 0.5268 | holds |
| 0.1 rad, 50 ms | back under 0.1 | 5.050 s | 5.050 s | holds |
| 0.033 | tracker δe gap over [5.5, 60) | 0.0330 | 0.0330 | holds |
| 0.011 | tracker δe gap over [15, 60) | 0.0112 | 0.0112 | holds |
| 0.017 | tracker δt gap over [15, 60) | 0.0172 | 0.0172 | holds |
| 0.011 | standby cascade δe over [15, 60) | 0.0108 | 0.0101 | moved to 0.010 |
| 0.017 | standby cascade δt over [15, 60) | 0.0168 | 0.0147 | moved to 0.015 |
| 0.0037 | C→T at 60 s, δe jump | 3.70e-3 | 3.56e-3 | moved to 0.0036 |
| 2.3e-4 | C→T at 60 s, actuator | 2.27e-4 | 2.27e-4 | holds |
| 0.0032 | T→C at 60 s, δe jump | 3.22e-3 | 2.80e-3 | moved to 0.0028 |
| 0.0135 | C→T at 10 s, δe jump | 1.349e-2 | 1.366e-2 | moved to 0.0137 |
| 0.018 | C→T at 10 s, δt jump | 1.773e-2 | 1.774e-2 | holds |
| 6.7e-4 | C→T at 10 s, actuator | 6.744e-4 | 6.767e-4 | 6.8e-4 at two digits |
| 3.6e-4 | T→C at 10 s, δe jump | 3.64e-4 | 2.70e-4 | moved to 2.7e-4 |
| 0.013 | T→C at 10 s, δt jump | 1.268e-2 | 1.826e-2 | moved to 0.018 |
| 0.028 | C→T staged at 7 s (step at 5 s) | 2.774e-2 | 2.785e-2 | holds |
| 0.005 | T→C staged at 7 s | 4.88e-3 | 4.38e-3 | moved to 0.004 |
| about 0.026 | tour, sel(65.3) − sel(65.2) | −2.575e-2 | −2.574e-2 | holds |
| 6.4e-4 | tour, actuator over 0.1 s after 65.2 | 6.35e-4 | 6.35e-4 | holds |

The figures that moved are those of a handover into the cascade, or of the
standby cascade. Removing the delays changed what the cascade's tracking
reads. No test pins any of them; the examples' bounds still hold.
`f3bf90fd` corrects the eight in the companion.

## 8. The tutorial's section, first placement

The coordinator's call threw `ArgumentError: tracking = true follows v at
rate 1/Tt, which an infinite Tt switches off`. The call became
`DiscretePID(Kp = 1.0, Tt = 0.02, hold = true, tracking = true)`, with the
cascade's `Tt`. The five factual claims of the section were checked on the
built `piloted` (`../probes/p_r10.out`):

1. The cascade's `δe` is `q_ctl/u`. True.
2. `select_δe` is a continuous `Switch` whose `y` comes from
   `y_feedthrough`, and it withholds nothing. True. The switch passes `in1`
   only while the latch is true.
3. The terminal producer of `cascade/q_ctl/v` is `selection/select_δe/y`.
   True. No feedthrough edge enters `q_ctl/v`: the withheld faces are
   `[:saturation, :engaged, :v]`, and the received ones `[:r, :y]`.
4. The order within a tick holds. `q_ctl` comes before `select_δe` in the
   execution order, and `s_update` runs after the sweep and reads the
   switch's cell of that sweep.
5. The throttle's ring is the same, through `V_ctl` and `select_δt`.
   `V_ctl` ticks at 10 Hz, so its update reads the selected command only at
   its own ticks.

The link `[quick start](../index.md)` resolves in the whole-site build to
the home page.

## 9. The second report, after the rulings on the section

The section "The tracking wires" was replaced with the coordinator's
revised text, the condition paragraph still after it.

- **The import.** `import Redstone: u_types, NoFeedthrough` left the
  `Redstone.` prefix on the output all the same, so `NoFeedthrough` came
  out of the import again.
- **The links.** The page mentions none of `y_state`, `y_feedthrough` or
  `u_types` above the section, so the first two are linked at their first
  mention there, in the page's own form. `u_types` and `NoFeedthrough` are
  linked as given.
- **The block's output:**
  `(r = Float64, y = Float64, saturation = Redstone.NoFeedthrough{Int8}, engaged = Redstone.NoFeedthrough{Bool}, v = Redstone.NoFeedthrough{Float64})`.
  The prose quotes no spelled type.
- **The code map.** The `src/linearize.jl` entry gains R13's sentence:
  "`_seeded_tap` names each consumer's pinning entry with its
  `NoFeedthrough` mark stripped, since the mark has no part in the pinning
  (§8.2, D-500)."
- **The builds.** The page's build exits 0, with the engage outputs
  identical to the first placement's. The whole-site build exits 0, and
  the four new links resolve into `api.html`. `check_refs.jl` and
  `check_rows.jl` pass.
- **The patch.** 24 files, 698 lines added and 378 removed. Plain
  `git apply --check` passes on a fresh `git archive f3bf90fd` export.
