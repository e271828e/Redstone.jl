HEAD: 87b378ff078cf7d3c720330360a0fc90be3bc530

I did not open `design/code_map.md` in any version. I took the keys from `src/`, `test/`, the spec by section, the log entries D-460, D-507 and D-513, and the diffs of 4367fa55 (D-460), 44d52cce (D-467), 6d9f7c47, d042debe and 0293b0fa. I ran no tests. In the "silent?" column, *search* asks whether a grep for an identifier already used at the obvious sites reaches the site (for Task 1, `attempt_budget` or `h_min`; for Task 2, `Enum`; for Task 3, `StepFloor` or `floor_reported`). *Test* asks whether an existing test fails when the site is missed.

## Task 1: a tenth deployment parameter, `h_initial`
### Brief
<<<BRIEF
Add a tenth deployment parameter, `h_initial`: the length of the first step an adaptive method takes after `init!`. Today that step has no error to propose from, so it takes all that `h_max` and the span to the next mandatory instant allow, and under a coarse frame its stages reach far ahead of the state. A user who knows the model's time scale should be able to say how long the first step is.

`h_initial` is a keyword of `Deployment`, and so of the `Model` and `Simulation` forms that take deployment keywords. Its default is `nothing`, which keeps today's behaviour. It takes the values `h_max` takes and is refused alike as `DeploymentInvalid`: `:inexact` for a float, `:not_a_quantity` for a value that is no number, `:range` for one that is not positive and finite or does not fit `Rational{Int}`. It is held exact, as given, never resolved. It is also refused as `DeploymentInvalid` `:range` when it lies above the resolved `h_max`, or below `h_min` where one is given, with the bound it crosses as the related value; the rendered message names that bound and its value. Every fault joins the constructor's one throw. A fixed-step method leaves it unused, as it leaves `h_min`, but it is still validated.

The `Model`, never the backend, applies it: wherever the backend has no proposal yet, which is the first attempt after `init!` (and after restoring a checkpoint taken before any step), the `Model` takes `h_initial` in place of the missing proposal and shapes it by the ordinary rule. A rejection of that attempt then proposes as it does today. `h_initial` is trajectory-determining: deployments that differ in it compare unequal and hash apart, and `restore!` and `replay!` refuse a mismatch as `CheckpointMismatch` naming `h_initial`. `show` prints it after the step floor, only when set, in both the compact and the full form. The descriptor's deployment body carries it as an exact rational after `h_min`, present only when set.
BRIEF>>>
### Answer key
| # | file:line | construct | change and why | req/opt | silent? |
|---|---|---|---|---|---|
| 1 | src/deployment.jl:552-566 | `struct Deployment` | Add field `h_initial::Union{Nothing,Rational{Int}}` after `h_min` (557). | required | no (search) |
| 2 | src/deployment.jl:568-570, 586, 592-595 | `Deployment(build; …)` | Add keyword `h_initial = nothing`, pass it to `bind_schedule`, and add it to the positional construction. | required | no |
| 3 | src/deployment.jl:218-242, 339-340 | `bind_schedule` | Run the value through `_exact` and `_positive_finite`. Then refuse `:range` with `related` set to the bound, against `h_max_r` (above) and `h_min_r` (below). Return it in the named tuple. It must live here: `h_max_r` and `h_min_r` exist only here, and `bind_schedule` returns `nothing` on any fault. Doing it in the constructor would duplicate the resolution. | required | no (sits beside the h_min block) |
| 4 | src/deployment.jl:186-217 | `bind_schedule` docstring | Describe the new door. | optional (yes) | yes |
| 5 | src/deployment.jl:475-551 | `Deployment` docstring | Signature (476-479), the equality sentence (493-496), refusals (512-523), the keyword list (534-548). | required (doc of an exported name) | no |
| 6 | src/deployment.jl:607-618 | `==`, `hash` | Compare and hash `h_initial`. Missing it lets replay accept a changed `h_initial` in silence. | required | search no; test yes |
| 7 | src/deployment.jl:399-403 | `BS3` docstring | It says the first attempt "takes all that `h_max` and the span allow… set `h_max`". That is now false when `h_initial` is set, and `h_initial` is the better remedy. | required (doc accuracy) | yes |
| 8 | src/model.jl:923-931 **or** src/frame.jl:133-140 | `_shaped_steps` / `_frame_steps!` | Replace an infinite proposal with `h_initial` when it is set, either in `cap` or before `_shaped`. Only the stepper's start state proposes `Inf` (stepper.jl:285, 296). Either location is correct; I prefer `_shaped_steps`, which owns the clamp. | required (one of two) | partly: neither names a deployment parameter |
| 9 | src/checkpoint.jl:186-198 | `_walk_deployment!` | Add `:h_initial` to the name list. Fix the comment, which says "the nine". If missed, `==` refuses, the walk adds nothing, and `_check_checkpoint!` (model.jl:1442) accepts the restore silently. | required | search no; test yes |
| 10 | src/diagnostics.jl:2805 (comment 2789) | `_checkpoint_deployment` message | User-visible text "the nine trajectory-determining deployment parameters" must say ten. | required | **yes**: no identifier, and no test checks the text |
| 11 | src/diagnostics.jl:1565-1587 | `message(::DeploymentInvalid)` | Add an arm for `:h_initial` `:range` with `related`. Without it the generic arm at 1583 renders it as the Δt_unit lattice message. | required | **partly**: the h_min arm is found by search, but the trap at 1583 is not, and no test fails |
| 12 | src/diagnostics.jl:1588-1593 | `:inexact` arm | `d.parameter in (:h_max, :h_min)`: add `:h_initial`, or the message says "grid derivation is GCD arithmetic". | required | partly (holds `:h_min`; no test) |
| 13 | src/diagnostics.jl:1501-1517 | `_deployment_constraint`, `_deployment_section` | Add `:h_initial` to the time-quantity arm and to §10.2. Otherwise it reads "is outside its constraint" with no section. | required | partly (same) |
| 14 | src/show.jl:291-296 (comment 288-290) | `_deployment_parameters` | Print `h_initial = …, ` after the floor, only when set. Covers the compact and the full form. | required | no |
| 15 | src/descriptor.jl:64-68 (comment 59-63) | `_deployment_body` | Merge `h_initial = _rational(...)` after `h_min`, only when set. | required | no |
| 16 | src/descriptor.jl:10 | `DESCRIPTOR_FORMAT` | Bump to `(major = 4, minor = 1)`. §13.9: "A minor bump only adds fields", and "the rules bind". | required | **yes**: no identifier; tests assert 4.0 and only fail after the bump |
| 17 | src/descriptor.json:47, 53-55 | `DeploymentBody` | Add the property (`Rational` ref), keep it out of `required` (63-64), and update the description. `additionalProperties: false`, so `round_trip` refuses a body without it. | required | no (rg finds `h_min`); missed by a `*.jl`-only search |
| 18 | src/model.jl:29-38 | `Model` docstring signatures | Add the keyword to the listed forms. | required (doc) | no |
| 19 | src/sim.jl:313-321 | `Simulation` docstring signatures | Same. | required (doc) | no |
| 20 | src/stepper.jl:233-237, 264-266; src/frame.jl:97-112; src/deployment.jl:456-474 | design comments | "the first step takes what the bound and the span allow" and "the three event parameters" become stale. | optional (yes) | yes |
| 21 | test/test_adaptive.jl:460-533 | testset "h_min and attempt_budget are deployment parameters…" | Add refusals (inexact, range, above h_max, below h_min, related), compare/hash, the fixed-step case, and a replay mismatch naming `:h_initial`. | required | — |
| 22 | test/test_adaptive.jl (new, near 330 or 405) | new testset | With `Watched` or `_shaped`: the first attempt after `init!` has length `h_initial`; with `nothing`, behaviour is unchanged; a rejection proposes as before. | required | — |
| 23 | test/test_adaptive.jl:553-565 | show testset | Both forms with `h_initial` set. | required | — |
| 24 | test/test_descriptor.jl:261-270 | `client_deployment` helper | The client renderer must rebuild the new `show` text. | required | partly (holds `h_min`) |
| 25 | test/test_descriptor.jl:949-959 (testset 935) | show/descriptor parity sweep | Add a deployment with `h_initial`. | required | — |
| 26 | test/test_descriptor.jl:826-854 | "the deployment body is flat" | Key order and the value of `h_initial`; absent by default. | required | — |
| 27 | test/test_descriptor.jl:361 (testset 352), 721 (testset 718) | format-version asserts | Change to `minor = 1`. These are forced by #16. | required | — |
| 28 | test/test_diagnostics.jl:509-525 and the rendering testset at 855 | occurrences / rendering | Add the `:h_initial` range and inexact cases, and assert the message names the bound. Only this catches #11. | optional (yes) | — |
| 29 | test/test_trace.jl:259-297 | header-comparison sweep | Add an `h_initial` mismatch. Its comment already says "seven" (stale). | optional | — |

### Decoys
- src/deployment.jl:150-175 (`_lattice`, least gap): `h_initial ≥ h_min`, so the clock's resolution is unchanged.
- src/show.jl:313-328 (`_steps_line`): the "x to y, as proposed" range comes from `h_max` and `h_min`. It does not change.
- src/stepper.jl:278-285 (`bind_stepper`, `reset_stepper!`): the backend never reads the parameter. Seeding `proposal` with `h_initial` would break the `starting` test at stepper.jl:296 and 325, which keys on `Inf`.
- src/model.jl:134-135, src/sim.jl:395-397 (sugar forms): `kw...` passes through, so no code change.
- src/precompile.jl:52 and test/test_show.jl:331: default deployments; output unchanged.
- src/trace.jl: the header is an in-memory `Checkpoint`. Nothing is serialized field by field.

### Spec and log edits (not scored)
§9.2 (the parameter, door, equality), §10.2 (first attempt), §12.7 (compared parameters), §13.9 (format 4.1), Appendix B (the three signatures), Appendix C (`DeploymentInvalid` parameter set), a new log entry, and annotations on D-460 and D-461.

### How the key was derived, and where you are unsure
I grepped `attempt_budget` and `h_min` repo-wide and checked against the diffs of 4367fa55 and 44d52cce. Those commits also touched precompile.jl, test_lattices.jl and test_stepper.jl, but for the new backend, not the parameter. Unsure: #7 could be read as optional. #8 has two correct homes. #16: an implementer might argue the field is optional and so needs no bump. The spec's bind rule says otherwise.

## Task 2: `Char` as a leaf kind
### Brief
<<<BRIEF
Make `Char` a leaf kind of the leaf walk. Today a `Char` is a primitive type with no leaf kind: placement refuses it as `IllegalPortType` `:primitive`, and a port carries a character as its code point. We are reversing that ruling for `Char` alone, so that a keyboard or panel device can stage a key press into a root input declared `Char`. Every other primitive type that is neither a `Real` nor an enum stays refused as `:primitive`, and that refusal's advice stops telling the author to carry a character as its code point.

A `Char` is one leaf of its own eltype, pinned: it never follows the activation's scalar, and the walk never looks inside it, as for an enum. It may stand wherever an enum may in a port value or a root input: the whole entry, a field of a walked struct or `NamedTuple`, an element of an `SArray` or a tuple. Its leaf name is its position, and a leaf address takes no step into it. A root input declared `Char`, or holding one, has its `Char` leaves synthesized as `'\0'`. A `Char` field in `x_init` is refused as `IllegalStateLeaf` `:mode_value`, as an integer or an enum is, and the message names characters among the values that belong in `m_init`. A `Char` leaf takes no part in `linearize` or `trim!`, as an enum leaf takes none.

The descriptor marks a `Char` face, at any depth where a kind marker is written, with a kind of its own, `{"kind": "char"}`.
BRIEF>>>
### Answer key
| # | file:line | construct | change and why | req/opt | silent? |
|---|---|---|---|---|---|
| 1 | src/leaves.jl:28 | `_atom` | Add `P === Char`. Every walk builder gates on it (`_leaf_names!`, `_reconstruct_expr`, `_flatten_expr`, the `_m*` builders, `_misnamed_position`, `_unstorable_position`). | required | no |
| 2 | src/leaves.jl:37-39 | `nleaves` | The generic method counts 0 leaves for a fieldless `Char`. Add a method, or route through `_atom`. | required | no |
| 3 | src/leaves.jl:49-53 | `leaf_types` | Return `Type[Char]`. Without it `place!` refuses `:no_leaves` (build.jl:413-417). | required | no |
| 4 | src/leaves.jl:103 | `_unstored_primitive` | Exempt `Char`. | required | no |
| 5 | src/leaves.jl:379-388 | `_leaf_values` | Add `_leaf_values(value::Char) = (value,)`. The generic arm flattens 0 fields, so a `Char` yields no value. This breaks `_embed` (build.jl:156-159), `retype_value` and `_drop_partials` (model.jl:208) through a zip that truncates. | required | **partly**: search for `Enum` finds it, but the failure is far away (`reconstruct`), and no test fails |
| 6 | src/declare.jl:1039 (comment 1005-1013) | `probe_value` | Add `probe_value(::Type{Char}) = '\0'`. Otherwise `Char` is not a singleton, and the result is `ProbeValueMiss` → `MissingProbeValue`. | required | partly (beside the Enum method) |
| 7 | src/assembly.jl:704 | `check_state_leaves` | `Union{Integer,Enum}`: add `Char`, giving `:mode_value`. Today a `Char` x_init gets `:wrapper`. | required | partly (search finds it; no test fails) |
| 8 | src/diagnostics.jl:1059-1063 | `message(::IllegalStateLeaf)` `:mode_value` | Name characters among what belongs in `m_init`. | required (brief) | yes |
| 9 | src/diagnostics.jl:1008-1015 | `message(::IllegalPortType)` `:primitive` | Drop "a character as its code point `UInt32(c)`" and say what the walk stores. | required (brief) | **yes**: the test at test_diagnostics.jl:1465 uses a static string and keeps passing |
| 10 | src/diagnostics.jl:969; src/leaves.jl:105-110 | `IllegalPortType` and `unstorable_position` docstrings | "neither a real nor an enum" becomes "…nor a `Char`". | optional (yes) | yes |
| 11 | src/descriptor.jl:304-317 | `_kind_marker` (+ comment) | Add `face_type === Char && return (kind = "char",)`. Today `Char` falls through to opaque. `SVector{N,Char}` recurses through it. | required | no |
| 12 | src/descriptor.json:314 (desc. 309) | `KindMarker` | Add `"char"` to the kind enum, or a new `oneOf` arm, and to the description. `round_trip` validates against the schema. | required | no |
| 13 | src/descriptor.jl:10 | `DESCRIPTOR_FORMAT` | Bump the major version to `(major = 5, minor = 0)`. Precedent D-512: a reader that knows no new kind reads it as opaque, so the bump is major. D-513 kept the version only because it added no kind. | required | **yes** |
| 14 | src/descriptor.json:40 | `FormatVersion.major` | `"const": 4` → `5`. Forced by #13, because `round_trip` fails otherwise. | required | yes if #13 is also missed |
| 15 | src/readers.jl:473 | `resolve_leaf` | Add `Char` to `Union{Real,Enum,SArray}`. Today the fall-through already gives `:no_such_field`, with an empty candidate list. | optional (yes, consistency) | — |
| 16 | src/leaves.jl:1-21, 369-373; src/declare.jl:56; src/build.jl:151-154, 387-392, 456-463 | comments and docstrings | Each lists the leaf kinds or "an isbits real or an enum, which has a synthesis". `declare.jl:56` (the `x_init` docstring) says "Integers, `Bool`s and enums belong in `m_init`". | optional (declare.jl:56 recommended) | yes |
| 17 | test/test_leaves.jl:72-76, 242-246 (testset 140) | `CharTagged` fixture and asserts | `unstorable_position(Char) == ("", Char)` and the next two now fail. Replace with another primitive (`Bits16`, a `Ptr`). Add `Char` assertions for `nleaves`, `leaf_types`, `leaf_names` and `_leaf_values`. | required (forced) | — |
| 18 | test/test_build.jl:829-834, 1225-1233 | `CharTag` fixture and the `:primitive` refusal testset | All four cases use `Char` and now build. Swap in another primitive. | required (forced) | — |
| 19 | test/test_build.jl:2993-2996, 3038-3046 | `OddChar` fixture and the identifier testset | `OddChar` becomes storable but misnamed. The `IllegalName` list gains one entry and `only(... !IllegalName)` fails. | required (forced) | — |
| 20 | test/test_diagnostics.jl:430-431 (testset 308); 1459-1467 (testset 855) | occurrences / rendering | `Tuple{Float64,Char}` `:primitive`: the message calls `unstorable_position`, which now returns `nothing`, so `last(nothing)` throws. Swap the type and update the expected remedy text. | required (forced) | — |
| 21 | test/test_build.jl (new) | new testset | A `Char` port, a `Char` root input synthesized `'\0'`, a struct or `SVector` holding one, and x_init → `:mode_value`. | required | — |
| 22 | test/test_descriptor.jl:588-610; 361, 721 | kind-marker testset; version asserts | Add a `"char"` marker case. Versions become 5.0, forced. | required | — |

### Decoys
- src/leaves.jl:22-24 (`_opaque`): `Char` is isbits and not a `Function`, so it is not opaque. No change.
- src/assembly.jl:761-771 (`check_stores`) and the s/m stores: those stores hold whole values in `Ref`s (build.jl:1419), and `Char` is isbits, so it is admitted today.
- src/build.jl:1503 (store fill): `Vector{L}(undef, n)` serves a `Char` as it serves an enum.
- src/leaves.jl:327-332, 413-422 (`retype`, `_accepts`): `Char` has no parameters, and identity decides.
- src/linearize.jl, src/trim.jl, diagnostics.jl:2353 (`TapResolution`): these act on `Real`/`Float64` leaves only, so a `Char` falls out like an enum.
- src/library/junctions.jl:345 (`Select{V,K<:Enum}`): specific to enums.

### Spec and log edits (not scored)
§4.3 (spec ~1013-1016 says "`Char` is one… A port carries a character as its code point"), §8.2, §9.3 (synthesis), §13.9 (kind table, format 5.0), Appendix C (`IllegalPortType :primitive` row, ~16624), and a log entry amending D-507's bullet and the D-512 version line.

### How the key was derived, and where you are unsure
I grepped `Enum`, `<: Real`, `_atom`, `_leaf_values`, `probe_value` and `Char` across src/ and test/. I checked against 6d9f7c47, d042debe and 0293b0fa. Unsure: #13 major vs minor. A plan that bumps the minor version should get partial credit. Also unsure whether conditions.jl or the GUI write path convert per kind. I found no leaf-kind branch there and believe they are generic.

## Task 3: a runtime kind, `NonfiniteTrial`
### Brief
<<<BRIEF
Add a runtime warning kind, `NonfiniteTrial`. Under an adaptive method an attempt whose trial state holds a `NaN` or an infinity is rejected by the backend and retried shorter. Today that happens in silence, and a user only learns of it if the step later reaches the floor and throws `NonfiniteState`. The user should see it in the status.

When an attempt is rejected and the `Model` does not accept it at the floor, the `Model` checks the rejected trial state. If any leaf is not finite, it reports one `NonfiniteTrial` into the model's own frame diagnostic cell, where `StepFloor` goes. At most one `NonfiniteTrial` is reported per frame; the frame's later ones go unreported, as for `StepFloor`. An attempt the `Model` accepts at the floor is never reported: its trial is checked as today and a nonfinite one still throws `NonfiniteState`. A fixed-step method always accepts and never reports. The check must not allocate when every trial is finite.

The payload is `path` and `leaf`, the component whose state holds the first nonfinite leaf in flat order and that leaf's dotted spelling, both as `NonfiniteState` names them; `t`, the step's start, and `h`, the attempt's length, both in seconds as `Float64`; and `attempt`, the attempt's ordinal within its step. The diagnostic is attributed to `path`. It is a warning and a member of the closed runtime kind set: the published status counts it per writer under `nonfinite_trial`, placed in the kind order right after `step_floor`, and it renders, logs and folds into a termination record's residue as every runtime kind does.
BRIEF>>>
### Answer key
| # | file:line | construct | change and why | req/opt | silent? |
|---|---|---|---|---|---|
| 1 | src/diagnostics.jl:1749-1762 (after) | new `struct NonfiniteTrial` | Fields `path::String`, `leaf::String`, `t`, `h`, `attempt`, with a docstring. | required | no |
| 2 | src/diagnostics.jl:1833-1845 | `severity` list | `severity(::NonfiniteTrial) = :warning`. The default is `:error` (diagnostics.jl:59). | required | partly: test_diagnostics:801-808 catches it only if the implementer also adds the kind to `warning_kinds` |
| 3 | src/diagnostics.jl:1847-1848 | `path(d)` methods | `path(d::NonfiniteTrial) = d.path`. The default `""` passes the sweep's `path(d) isa String`. | required | **yes** |
| 4 | src/diagnostics.jl:1869-1876 | `message` | A didactic message with §10.2. There is no default `message`, so the sweep fails if missed. | required | no |
| 5 | src/diagnostics.jl:1676-1681 | section comment listing the framework's kinds | Already stale (it omits `StepFloor`). Add the new kind. | optional | yes |
| 6 | src/dataplane.jl:36-38 | `KINDS` | Insert after `StepFloor`. Otherwise `report_cell!` cannot take it, because the `DiagValue` union excludes it. | required | no |
| 7 | src/dataplane.jl:50-66 | `KindCounts` field and zero constructor | Add `nonfinite_trial::Int` after `step_floor`, and one more `0` at 66. | required | no (arity; test_diagnostics:248) |
| 8 | src/dataplane.jl:70-83 | `_kind` | `_kind(::Type{NonfiniteTrial}) = :nonfinite_trial`. | required | no (test:248) |
| 9 | src/model.jl:97-106, 128 | `Model` struct and constructor | Add a per-frame latch (e.g. `trial_reported::Bool`) and one more `false` in the positional construction. | required (or an equivalent latch) | no |
| 10 | src/model.jl:60-76 | `Model` docstring | "A model holds seven values" becomes eight. Document the latch, and add the kind to the `frame_diag` list (67-70). | required if #9 is a Model field | **yes**: the count has no identifier and no test |
| 11 | src/frame.jl:119 | `_frame_steps!` | Clear the latch with `floor_reported` at each frame's start. | required | partly (beside `floor_reported`; no test fails) |
| 12 | src/model.jl:862-898 (888-896) | `integrate_step!` | On the rejected path not accepted at the floor, scan `exec.xnext` and report on the first nonfinite leaf, before `copyto!(xbuf, startpoint)`. It must allocate nothing (the testset at test_adaptive:181). | required | no |
| 13 | src/model.jl:940-948 | `_report_floor!` | Add a sibling `@noinline` reporter on the cold path. | optional (yes) | — |
| 14 | src/model.jl:984-1004 | `_nonfinite` | Factor out the owner and leaf lookup (`xblocks`, `leaf_names`) and share it. Trap: `_nonfinite` writes the cursor for a throw, and the warning must not. | optional (share) | — |
| 15 | src/stepper.jl:61-75 | `attempt!` docstring | The seam must now guarantee that a rejected attempt leaves its trial in `xnext`, because the Model reads it. | required (contract), moderate confidence | yes |
| 16 | src/deployment.jl:387-421, 521-523 | `BS3` and `Deployment` docstrings | Mention the warning beside `StepFloor`. | optional | yes |
| 17 | test/test_diagnostics.jl:788-789, 801-806 (testset 308) | `occurrences`, `warning_kinds` | Add an occurrence, because the coverage check at 843 forces one, and add the kind to `warning_kinds`. | required (forced) | — |
| 18 | test/test_diagnostics.jl:1013-1016 (testset 855) | rendering | Add a message assertion. | optional | — |
| 19 | test/imports.jl:7 | `import Redstone:` | Add `NonfiniteTrial`. Kinds are not exported. | required | — |
| 20 | test/test_adaptive.jl:300-303 | Cliff testset | `@test_logs (:warn, r"^StepFloor")` will also see a NonfiniteTrial residue warning (sim.jl:2004). Overshoot rejections with NaN trials happen in the failing frame. Update the logs pattern and assert the report. | required (forced) | — |
| 21 | test/test_adaptive.jl (new, or extend 300) | new testset | Payload, once per frame, folded into `totals.nonfinite_trial`, no report under RK4, none for the floor's acceptance. | required | — |
| 22 | test/test_adaptive.jl:337 | Kepler `@test_logs min_level = Warn` | **Unsure.** It fails only if the first 2 s attempt's trial is nonfinite. Probably finite. | unsure | — |

### Decoys
- src/show.jl:462-490 (`_kind_lines`, `_writer_lines`): these walk `KINDS`. No change.
- src/sim.jl:2001-2011 (`_present_residue`) and src/dataplane.jl:141-150 (`report_cell!`): generic over kinds.
- src/descriptor.jl and descriptor.json `Diagnostic`: runtime kinds never reach a descriptor, and `kind` is a free string.
- src/stepper.jl:321-326 (BS3 `attempt!`): it already rejects a nonfinite trial. The backend keeps its Bool-only answer (D-460).
- src/model.jl:974-979 (`_check_finite!`): the accepted path is unchanged.
- test/test_diagnostics.jl:240-248: generic over `KindCounts`, and passes once #6-8 are done.

### Spec and log edits (not scored)
Appendix C needs a new entry (per Appendix C, adding a kind is a decision-log entry), §10.2, §11.8 (the frame cell's kinds), and a log entry.

### How the key was derived, and where you are unsure
I grepped `StepFloor`, `floor_reported`, `KINDS`, `KindCounts` and `report_cell!`, read the residue path, and checked against 4367fa55. Unsure: #15 (a judgment on the contract), #22 (unverified without a run), and whether the latch must sit on `Model`.

## Notes for the experimenter
1. **Task 2 amends a ratified ruling.** D-507 and §4.3 say `Char` is refused and carried as a code point. The brief states the reversal as the maintainer's decision, as D-513 amended D-237. If that breaks your "no design rule broken" condition, a fallback is to drop the descriptor kind and the reversal. I found no other leaf-walk change of similar depth that contradicts nothing.
2. **Task 3 is under your five-file bar** unless you count tests. Its source footprint is diagnostics.jl, dataplane.jl, model.jl, frame.jl, plus stepper.jl if #15 counts. With tests it reaches eight files.
3. **The tasks overlap.** Tasks 1 and 2 both bump `DESCRIPTOR_FORMAT` (1 to 4.1, 2 to 5.0) and both edit test_descriptor.jl:361/721. Tasks 1 and 3 both touch the stepping code in model.jl or frame.jl and test_adaptive.jl, at different lines.
4. **Where each task is hard.** Task 1 is hardest on silent sites (the counting message, the generic `:range` arm, the format bump). Task 2 is hardest on forced test edits: existing tests use `Char` as the standard example of a refused primitive in four files. Task 3 is hardest on the latch and the existing log assertion at test_adaptive.jl:303.
5. **Changes to the seeds.** Seed 1's tenth parameter is `h_initial`. A plain integer budget would have had no time-door paths and no runtime site. Seed 3: a stop-request warning was rejected because §13.5 rules the log as the record of ignored requests. `NonfiniteTrial` follows the `StepFloor` pattern.
