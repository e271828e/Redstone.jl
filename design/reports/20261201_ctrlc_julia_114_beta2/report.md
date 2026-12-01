# Ctrl-C on Julia 1.14.0-beta2, 2026-12-01

The report of 2026-10-16 (`../20261016_ctrlc_julia_114/report.md`) read
Julia's master branch, then labelled 1.14.0-DEV, and found Ctrl-C delivered
as a cancellation. This report records what the 1.14 branch ships instead,
what ran on it, and where the cancellation work stands.

Pinned: 1.14.0-beta2 at `ae67d51790a` (2026-11-30), Julia master at
`d21b4df2e7` (2026-12-01, `1.15.0-DEV`), Redstone at `2e956939`. Every claim
about the beta was run on macOS aarch64. Every claim about master comes from
reading the source, except section 3's, run on the nightly build
`1.15.0-DEV.1089` at `97010bc2b68` (2026-12-01).

## Summary

**Julia 1.14 delivers Ctrl-C as 1.13 does.** The 1.14 branch reverted the
cancellation work, which moved to 1.15.

**§12.4's mechanism works on the beta unchanged.** The real-signal tests
pass. Nothing in the spec or in `src/` owes anything to 1.14 on this account.

**One file of the suite crashes on the beta, unrelated to Ctrl-C.**
`test_trim` dies with an illegal instruction. The cause is a wrong inference
in Julia, reduced to plain Julia in section 3 and present on master too.
It is reported upstream as JuliaLang/julia#65408.

## 1. What happened upstream

- The 1.14 branch left master at `08e5253dc0` (2026-10-17), one day after
  the first report's pin, with the cancellation work in it.
- JuliaLang/julia#64651, merged 2026-11-05, reverted that work on the branch,
  one commit per pull request. Master keeps it.
- The designer of the work proposed the revert, so that the release date
  would not force its remaining tradeoffs. The revert names what was open: a
  memory regression (#64405), performance regressions (#62856), cleanup calls
  that throw in a cancelled scope (#64404), a `CancellationRequest` that
  escapes existing `InterruptException` handlers, and an API with no settled
  or public names (#64025). All are on the 1.15 milestone.
- `Base.SignalCondition` (#63344) stays in 1.14 and is public. It waits for
  a signal or runs a callback on it. It observes SIGINT and refuses to
  intercept it: `SignalCondition(SIGINT; intercept = true)` throws an
  `ArgumentError`.

## 2. What ran on the beta

**The names.** `Base` defines none of `CANCEL_TOKEN`, `CancellationRequest`,
`CancellationToken`, `iscancelled` or `@cancel_check`. The C global
`jl_signal_pending`, which the suite's real-signal fixtures read, exists.

**The delivery.** `probes/sigint_semantics.jl` sends the process a real
SIGINT under `exit_on_sigint(false)`. It gives the same lines on 1.13.3 and
on the beta at `-t auto`:

| case | result on both |
| --- | --- |
| `masked` | the signal is recorded, a masked loop runs to its end, `sigatomic_end` throws `InterruptException` |
| `unmasked` | plain computation throws `InterruptException` at a safepoint |
| `forced` | repeated signals print `WARNING: Force throwing a SIGINT` and throw through the mask |

The probe's two `observe` cases open a `SignalCondition` on SIGINT, on the
beta alone. The throw still comes. With the sender masked and yielding, the
`InterruptException` lands on another task, at `-t auto` the callback's own.
That is the delivery to whichever task runs on thread 1 that §12.4 already
records (D-268). The cases settle nothing about a design.

**The suite.** The gate's flags, on the beta, in a worktree at the tip with
the manifest resolved again under 1.14:

| run | files | result | log |
| --- | --- | --- | --- |
| the files with real-signal tests | `failures`, `devices`, `lifecycle` | 1126 of 1126 pass | `logs/beta2_interrupt_files.log` |
| `trim` alone | `trim` | illegal instruction, exit 133 | `logs/beta2_trim.log` |
| every other file | 26 files | 9837 of 9837 pass | `logs/beta2_rest.log` |

These are three partial runs. One full gate ran first and died at `trim`
with the same trace, losing the summaries of the files before it.

## 3. The crash in `test_trim`

The process dies with signal 4 inside the testset that opens at
`test/test_trim.jl:976`, "the seeded decisions are free past 32 of them", at
its first read of `seeded.d7`. It did so twice, once inside the full gate
and once with `trim` alone. CI last completed the gate green on 1.13 at
`585cf341` (2026-11-30).

**The beta infers that the field read never returns.** The testset builds
its 33 names with `Symbol(:d, i)`, so inference does not know them. It types
the result of `_seeded` as a partially known `NamedTuple{_A, NTuple{33, Dual}}
where _A`, then types `seeded.d7` as `Union{}`. The compiler emits a trap
after the read, and the read returns. `probes/seeded_body.jl` runs the body
alone and crashes. `probes/seeded_typed.jl` prints the typed code with
ForwardDiff alone and no Redstone.

**Plain Julia reproduces it.** `probes/partialstruct_namedtuple.jl`:

```julia
@noinline opaque(x) = Base.inferencebarrier(x)::Tuple{Symbol,Symbol}

function a()
    names = opaque((:d1, :d2))                 # names inference cannot see
    s = NamedTuple{names}((rand(), 1.0))       # one field a constant
    s.d1                                       # inferred Union{}
end
```

| Julia | flags | inferred return of `a()` | calling it |
| --- | --- | --- | --- |
| 1.14.0-beta2 | default | `Union{}` | illegal instruction |
| 1.14.0-beta2 | `--check-bounds=yes` | `Union{}` | illegal instruction |
| 1.14.0-beta2 | `--check-bounds=no` | `Float64` | returns |
| nightly | default | `Union{}` | illegal instruction |
| nightly | `--check-bounds=yes` | `Union{}` | illegal instruction |
| nightly | `--check-bounds=no` | `Float64` | returns |
| 1.13.3 | any of the three | `Float64` | returns |

With no constant among the fields the beta infers `Float64`.

**`--check-bounds=no` avoids it by accident.** The flag changes which
constant analysis inference runs on the constructor call, and only one of
the two forms the partial knowledge. An agent's investigation found this,
and its probes are `probes/route.jl` and `probes/ctor_ir.jl`.

- The constructor, `NamedTuple{names}(args::Tuple)`, is written with
  `splatnew`. The optimizer rewrites that to `new` over the tuple's fields.
- By default the call takes semi-concrete evaluation, which walks the
  optimized code again and so meets `new`. Since JuliaLang/julia#61719
  (2026-05-05) the rule for `new` forms a `PartialStruct` over a type that
  is not concrete. 1.13.3 lacks that change.
- Under `--check-bounds=no`, `_concrete_eval_eligible` refuses concrete and
  semi-concrete evaluation for a call not proven free of throws, and this
  constructor can throw. The call takes ordinary constant propagation, which
  infers the source again and so meets `splatnew`. Its rule forms a
  `PartialStruct` for a concrete type alone.
- `route.jl` runs a custom interpreter that overrides that one decision for
  that one call. Denying semi-concrete evaluation under the default turns
  the result into `Float64`. Granting it under `--check-bounds=no` turns it
  into `Union{}`. The beta and nightly agree.

Native inference was not instrumented. Its results match the custom
interpreter's in every run without an override.

**The cause** is in `Compiler/src/tfuncs.jl`, in the method of
`_getfield_tfunc` for the `PartialsLattice`. For a `PartialStruct` it looks
the field's index up in the unwrapped type and returns `Bottom` when the
index is below 1. A `NamedTuple` whose names are a free type variable has no
field names yet, so the lookup returns 0 for every name.
`probes/tfunc_direct.jl` calls the rule by hand on
`NamedTuple{N, Tuple{Float64, Float64}} where N`. On the plain type it
answers `Float64`. On a `PartialStruct` of that type it answers `Union{}`,
on 1.13.3, the beta and nightly alike.

**The rule's fault is old, and 1.14 exposes it.** 1.13.3 types the result of
`NamedTuple{names}((rand(), 1.0))` as the plain type, so the faulty branch is
never reached. The beta and nightly type it as a `PartialStruct` over the
same type with its names unknown.

**Redstone's exposure is this one testset.** Every other test passes on the
beta, 10963 of them. `trim!` takes its decision names from the problem's
type, so `_seeded` there is compiled with the names known. The test differs
because it builds the names and reads the field in one function.

## 4. Where the cancellation work stands on master

The first report's sections 2 to 4 still describe the model. Three things
changed since its pin, and its candidate design predates them.

- **Severities.** A token is cancelled at a severity, and a later request
  can raise it: `CANCEL_REQUEST_SAFE`, `CANCEL_REQUEST_ABANDON_EXTERNAL` and
  `CANCEL_REQUEST_ABANDON_ALL`. The last freezes the tasks that have not
  responded and never schedules them again. `cancel_severity(tok)` reads the
  level. A second press may therefore be readable, the first report's first
  open question. The ladder that ties presses to severities is still an open
  pull request (#62663).
- **A check that unwinds.** The docstring of `Core.cancellation_point!`,
  which `@cancel_check` wraps, lets the runtime "asynchronously unwind
  execution to the nearest preceding cancellation point" once the source is
  cancelled. A loop that polled with it could lose a frame mid-sweep. The
  plain read `iscancelled` sets up no such point.
- **`disable_sigint` shields.** Since #64586 (2026-11-02) it scopes
  `CANCEL_TOKEN => nothing` over its region and no longer warns.

No cancellation name is public or exported. #64025 asks for settled names
and public status before 1.15.0.
