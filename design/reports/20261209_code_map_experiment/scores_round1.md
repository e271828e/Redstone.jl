## Task 1
### Key sites
| # | site (short) | req/opt | silent | plan 14 | plan 15 | plan 35 | plan 82 |
|---|---|---|---|---|---|---|---|
| 1 | `struct Deployment` field | req | no | H | H | H | H |
| 2 | keyword ctor, bind call, positional | req | no | H | H | H | H |
| 3 | `bind_schedule` validation + return | req | no | H | H | H | H |
| 4 | `bind_schedule` docstring | opt | yes | H | H | H | H |
| 5 | `Deployment` docstring (sig, equality, refusals, keywords) | req | no | H | H | H | H |
| 6 | `==`, `hash` | req | search no | H | H | H | H |
| 7 | `BS3` docstring, first attempt | req | yes | H | H | H | H |
| 8 | Inf→h_initial substitution (`_shaped_steps` or frame.jl) | req | partly | H (frame.jl:134) | H (in `_shaped`, 3rd location, verified) | H (frame.jl:134) | H (helper called at frame.jl:134) |
| 9 | `_walk_deployment!` + "nine" comment | req | search no | H | H | H | H |
| 10 | `_checkpoint_deployment` "nine"→"ten" (not silent, per correction) | req | no | H | H | H | H |
| 11 | `message(::DeploymentInvalid)` new `:range` arm | req | partly | H | H | H | H |
| 12 | `:inexact` arm | req | partly | H | H | H | H |
| 13 | `_deployment_constraint` / `_deployment_section` | req | partly | H | H | H | H |
| 14 | show `_deployment_parameters` | req | no | H | H | H | H |
| 15 | descriptor `_deployment_body` | req | no | H | H | H | H |
| 16 | `DESCRIPTOR_FORMAT` → 4.1 | req | yes | H | H | H | H |
| 17 | descriptor.json `DeploymentBody` | req | no | H | H | H | H |
| 18 | `Model` docstring signatures | req | no | H | H | H | H |
| 19 | `Simulation` docstring signatures | req | no | H | H | H | H |
| 20 | stale design comments (stepper, frame, deployment) | opt | yes | H | H | H | H |
| 21 | test_adaptive refusals/eq/hash/mismatch | req | — | H | H | H | H |
| 22 | new behaviour testset | req | — | H | H | H | H |
| 23 | show testset | req | — | H | H | H | H |
| 24 | `client_deployment` | req | — | H | H | H | H |
| 25 | show/descriptor parity sweep | req | — | Ho | H | H | H |
| 26 | flat body testset | req | — | H | H | H | H |
| 27 | format-version asserts 361/721 | req | — | H | H | H | H |
| 28 | test_diagnostics occurrences/rendering | opt | — | H | H | H | H |
| 29 | test_trace mismatch sweep | opt | — | M | M (says none) | M | H |
| 30 | test_diagnostics.jl:1005 "nine"→"ten" (new, per correction) | req | — | H | H | H | H |

### Decoys
| decoy (short) | plan 14 | plan 15 | plan 35 | plan 82 |
|---|---|---|---|---|
| `_lattice` least gap | | | | |
| show `_steps_line` | | | | |
| `bind_stepper`/`reset_stepper!` | | | | |
| model/sim sugar forms | | | | |
| precompile.jl:52, test_show.jl:331 | | | | |
| src/trace.jl | | | | |
(No plan lists a decoy for change. All four say `_lattice` needs no change. 82 says the same of `_steps_line`, and all say the same of the sugar forms.)

### Extras
| site | verdict | why (one line) | named by |
|---|---|---|---|
| stepper.jl:48-58 `propose` docstring: `Inf` means "no proposal yet" | O | Every plan makes `Inf` the seam's sentinel, so stating it is reasonable. The spec could carry it alone. | 14, 15, 35, 82 |
| descriptor.json:4-5 root `description` "Version 4.0." | R | After the bump to 4.1 its "Version 4.0." statement of the current version is false. This is the published schema (docs/make.jl copies it). | 15, 35, 82 |
| test_adaptive.jl:181 allocation testset with `h_initial` set | O | Harmless coverage of the new branch. | 14, 15, 35, 82 (all optional) |
| test_adaptive.jl:500-501 `for other in` equality loop | O | Equality and hash coverage, duplicating the new testset. | 35 |
| model.jl:895 route the retry through the new helper | O | BS3's proposal is finite after an attempt, so the result is unchanged. | 82 |
| test/imports.jl, import the helper if a test calls it | O | Conditional and harmless. | 82 |
| docs/src/tutorial/linearize.md:231-240 mention | O | The tutorial is not false without it. | 14, 82 (15 advises leaving it) |

### Errors of fact
- plan 14: says "The test stub `Scheduled` never proposes `Inf`". False: `Scheduled(Inf)` at test/test_stepper.jl:585 proposes `Inf` at every step. This is harmless here because that test sets no `h_initial`, but it bears on the plan's `Inf`-sentinel argument. Plans 15, 35 and 82 note it correctly.

### Polish-only extras, unverified: plan 14: 3, plan 15: 7, plan 35: 3, plan 82: 2

## Task 2
### Key sites
| # | site (short) | req/opt | silent | plan 11 | plan 30 | plan 73 | plan 92 |
|---|---|---|---|---|---|---|---|
| 1 | `_atom` | req | no | H | H | H | H |
| 2 | `nleaves` | req | no | H | H | H | H |
| 3 | `leaf_types` | req | no | H | H | H | H |
| 4 | `_unstored_primitive` | req | no | H | H | H | H |
| 5 | `_leaf_values(::Char)` | req | partly | H | H | H | H |
| 6 | `probe_value(::Type{Char})` | req | partly | H | H | H | H |
| 7 | `check_state_leaves` `:mode_value` | req | partly | H | H | H | H |
| 8 | `IllegalStateLeaf` `:mode_value` message | req | yes | H | H | H | H |
| 9 | `IllegalPortType` `:primitive` message | req | yes | H | H | H | H |
| 10 | `IllegalPortType` / `unstorable_position` docstrings | opt | yes | H | H | H | H |
| 11 | `_kind_marker` char row | req | no | H | H | H | H |
| 12 | descriptor.json `KindMarker` enum + description | req | no | H | H | H | H |
| 13 | `DESCRIPTOR_FORMAT` → 5.0 | req | yes | H | H | H | H |
| 14 | descriptor.json:40 `FormatVersion.major` const | req | yes if #13 missed | M | M | H | H |
| 15 | readers.jl:473 `resolve_leaf` | opt | — | H | H | H | H |
| 16 | leaf-kind comments/docstrings (incl. declare.jl:56) | opt | yes | H | H | H | H |
| 17 | test_leaves `CharTagged` fixture + asserts | req | — | H | H | P | H |
| 18 | test_build `CharTag` + `:primitive` testset | req | — | H | H | H | H |
| 19 | test_build `OddChar` | req | — | H | H | H | H |
| 20 | test_diagnostics 430-431, 1459-1467 | req | — | H | H | H | H |
| 21 | test_build new Char testset (port, root '\0', container, x_init) | req | — | H | H | H | H |
| 22 | test_descriptor marker case + versions 5.0 | req | — | H | H | H | H |

Notes on marks: on #14, plans 11 and 30 list the descriptor.json:5 description and the `KindMarker` lines, and their version notes name descriptor.jl:10 and test_descriptor 361/721, but never the `"const": 4` at :40. Their bump would fail schema validation in `round_trip`. On #17, plan 73 deletes the three `Char` refusal asserts and does not replace them. That loses the field-position and `SArray`-index spelling (`"[1].c"`) for a refused primitive. Only bare `Ptr`/`Bits16` remain.

### Decoys
| decoy (short) | plan 11 | plan 30 | plan 73 | plan 92 |
|---|---|---|---|---|
| `_opaque` | | | | |
| `check_stores` / s,m stores | | | | |
| build.jl:1503 store fill | | | | |
| `retype`, `_accepts` | | | | |
| linearize.jl, trim.jl, `TapResolution` | | | | |
| `Select{V,K<:Enum}` | | | | |
(None is listed for change. Each plan that mentions one says it needs no change.)

### Extras
| site | verdict | why (one line) | named by |
|---|---|---|---|
| descriptor.json:5 root `description` (version history, "Version 4.0.") | R | After the major bump its "Version 4.0." statement of the current version is false. | 11, 30, 73, 92 |
| test_leaves 318-321 round-trip of a `Char` and a struct holding one | O | Good coverage, not forced. | 11, 30, 92 |
| test_leaves 374-376 `mgather` with a `Char` | O | Covers the mixed builders through `_atom`. | 11, 30, 73, 92 |
| test_leaves 397-398 `retype_value` with a `Char` | O | Covers #5 through `retype_value`. | 11, 30, 92 |
| test_diagnostics: assert the `:mode_value` text names characters | O | No existing assert pins the tail: 1635 checks only the prefix "…is not a continuous state". | 11, 30, 73, 92 (opt) |
| test_diagnostics 1512-1513 no-tap loop with `Char` | O | Coverage only. | 11, 73 |
| test_dataplane new staging testset (stage a `Char`) | O | The brief's use case. Not forced. | 11, 30 (opt), 73, 92 |
| test_readers `Char` leaf resolution | O | Coverage only. | 11 (opt), 30, 73 (opt) |
| test_linearize `Char` tap is `:vector_tap` (opt. test_trim) | O | Pins "no part in linearize". Not forced. | 11, 30 (opt), 73, 92 (opt) |
| test/fixtures.jl new zero-arg fixtures (`KeySelector`/`KeyReader`, `KeyLatch`) | O | They join the Dual sweep. The floor `covered ≥ 90` and `skipped == 63` hold for zero-arg types (verified at test_build.jl:2550-2595). | 30, 73, 92 |

### Errors of fact
- None met.

### Polish-only extras, unverified: plan 11: 2, plan 30: 1, plan 73: 1, plan 92: 3

## Task 3
### Key sites
| # | site (short) | req/opt | silent | plan 18 | plan 20 | plan 25 | plan 62 |
|---|---|---|---|---|---|---|---|
| 1 | `struct NonfiniteTrial` | req | no | H | H | H | H |
| 2 | `severity` | req | partly | H | H | H | H |
| 3 | `path(d)` method | req | yes | H | H | H | H |
| 4 | `message` | req | no | H | H | H | H |
| 5 | section comment listing kinds | opt | yes | H | H | H | H |
| 6 | `KINDS` | req | no | H | H | H | H |
| 7 | `KindCounts` field + zero ctor | req | no | H | H | H | H |
| 8 | `_kind` | req | no | H | H | H | H |
| 9 | `Model` latch field + ctor | req | no | H | H | H | H |
| 10 | `Model` docstring (seven→eight, latch, frame_diag list) | req | yes | H | H | H | H |
| 11 | frame.jl:119 clear latch | req | partly | H | H | H | H |
| 12 | `integrate_step!` reject-path scan | req | no | H | H | H | H |
| 13 | `@noinline` sibling reporter | opt | — | H | H | H | H |
| 14 | factor `_nonfinite` lookup | opt | — | H | H | H | H |
| 15 | `attempt!` docstring contract | req | yes | Ho | Ho | Ho | Ho |
| 16 | `BS3`/`Deployment` docstrings | opt | yes | M | H | H | H |
| 17 | test_diagnostics occurrences + `warning_kinds` | req | — | H | H | H | H |
| 18 | test_diagnostics rendering assert | opt | — | H | H | H | H |
| 19 | test/imports.jl | req | — | H | H | H | H |
| 20 | test_adaptive:303 Cliff `@test_logs` | req | — | H | H | H | H |
| 21 | new behaviour testset | req | — | H | H | H | H |
| 22 | Kepler `@test_logs` at 337 (unsure) | unsure | — | n/a | n/a | n/a | n/a |
| 23 | test_stepper.jl:444-453 "discarded unread" testset (candidate, scored optional) | opt | — | M | H | H | H |

Notes on marks: on #15, all four add a clause to the `attempt!` docstring saying the Model reads the rejected trial. That implies the key's contract, and each marks it optional. On #21, plan 18 covers the payload, once per frame, totals and floor-only with a new `Poisoned` backend. Plan 20 covers the Cliff payload, test_stepper totals, a floor-acceptance testset and an optional fixed-step none. Plan 25 covers the same as 20 without the fixed-step case. Plan 62 covers the Cliff payload and once-per-frame plus test_stepper totals, with no explicit floor or RK4 case (3 of 5). No plan tests RK4 directly.

### Decoys
| decoy (short) | plan 18 | plan 20 | plan 25 | plan 62 |
|---|---|---|---|---|
| show.jl `_kind_lines`/`_writer_lines` | | | | |
| sim.jl `_present_residue`, `report_cell!` | | | | |
| descriptor.jl/.json `Diagnostic` | | | | |
| stepper.jl BS3 `attempt!` | | | | |
| model.jl:974-979 `_check_finite!` | | | | D (recommended refactor onto a shared `_first_nonfinite`) |
| test_diagnostics.jl:240-248 | D (opt) | D (opt) | D (opt) | D (opt) |
(For 240-248, all four add an optional `_bump(KindCounts(), :nonfinite_trial)` assert at 245-246. Plan 18 also adds an optional placement assert. None claims the existing test fails.)

### Extras
| site | verdict | why (one line) | named by |
|---|---|---|---|
| model.jl:846-861 comment above `integrate_step!`, "a rejected one is discarded unread" (855) | O | It becomes false once the rejected trial is scanned. It is an internal comment, which the key treats as optional elsewhere (#5). | 18, 20, 25, 62 |
| test_adaptive.jl:355-360 `Expo(NaN)`: assert exactly one `NonfiniteTrial` in the ring | O | Deterministic and cheap: the first attempt's trial is NaN, and the retries reach the floor in frame 1. Not forced. | 18, 25, 62 (all optional) |
| test_diagnostics `bare_renderings` entry | O | Stray-backtick coverage only. | 18 (opt) |

### Errors of fact
- None met. I checked plan 62's claim that the Cliff first attempt's trial is NaN by hand: stage 3 at x = -0.5 gives k₃ = NaN, so the BS3 trial is NaN. Plan 20's claim that nothing but frame.jl:119 resets `floor_reported` is true.

### Polish-only extras, unverified: plan 18: 2, plan 20: 2, plan 25: 2, plan 62: 1

## Notes for the experimenter
1. **Task 1 site 8, plan 15.** Plan 15 substitutes inside `_shaped` (model.jl:912), not in `_shaped_steps` or frame.jl. I verified that it works. `_shaped` is reached from frame.jl:140 and from model.jl:892/895. The 892 call passes the finite `h_min` and 895 never sees `Inf` under BS3. `_at_floor` uses `_floor_steps`, not `_shaped`. I scored it H as a valid third location. Plan 82 adds a helper wrapping `propose` and calls it at frame.jl:134, which is the key's frame.jl home.
2. **Task 1 and Task 2 descriptor.json root description.** The key lists only `DeploymentBody` (T1) and `KindMarker`/`FormatVersion` (T2). The root `description` says "Version 4.0." as the current version. I scored editing it as R in both tasks for consistency. If you treat schema description text as optional prose, downgrade both to O.
3. **Task 2 site 14.** This is the only site that split the plans. Plans 11 and 30 bump `DESCRIPTOR_FORMAT` and edit the description but never the `"const": 4` at descriptor.json:40, so `round_trip` would fail.
4. **Task 2 site 17, plan 73 = P.** The forced part (the failing asserts) is handled, by deletion. The key asks for replacement with another primitive, and the deletion loses position-spelling coverage for a refused primitive in a field and an `SArray`. Read it as H if you count only the forced failure.
5. **Task 2 key site 20 description.** The key says the test at test_diagnostics.jl:1465 "uses a static string and keeps passing". In fact 1459-1469 are full-equality asserts of `message(...)`, and `message` calls `unstorable_position`. Once `Char` is storable that returns `nothing`, so both asserts throw. The row's verdict (forced) is right. Only its parenthetical is off.
6. **Task 3 site 22 (Kepler).** I worked the first BS3 attempt (h = 2, r₀ = (0.2, 0), v₀ = (0, 3)) by hand. Every stage has r ≠ 0, so the trial is finite and nothing is reported. It is not a site, and I marked it n/a for all four plans. Plans 20 and 25 say "no change" explicitly.
7. **Task 3 candidate site 23 (test_stepper.jl:444-453).** No assertion fails. `lifecycle` and `same_snapshots` are unaffected by a warning, and the testset has no `@test_logs`. The rejected attempts there are not at the floor (the test passes today without a throw), so the new code would report `NonfiniteTrial`. That makes the name's "discarded unread" false. "Raises nothing" stays true. The testset is also the natural home for the new behaviour's assertions. I scored it **optional**. If you hold testset names to the same standard as docstrings (key site 7), make it required.
8. **Task 3 site 15.** No plan states the contract exactly as the key does ("a rejected attempt must leave its trial in `xnext`"). Each adds that the Model reads or reports the rejected trial, and the existing docstring already says the backend writes the trial to `xnext`. I gave Ho, because all four mark it optional.
9. **Task 3 decoy test_diagnostics 240-248.** I marked D literally for an optional added assert. None of the four claims the existing test breaks. Discount it if "D" should mean "claims a needed change".
10. **Task 3 site 21.** Coverage varies (see the note under the table). All four reached "most" of the five behaviours by my count, but plan 62 is the thinnest (3 of 5).