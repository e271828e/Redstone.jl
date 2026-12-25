# Other packages discard the image: the increment's notes

The prototype is the implementation, so this file is the increment's record and
there is no brief. It holds the rulings and what the spec and the log do not
carry. The code changes no behaviour that the spec describes, so there is no log
entry.

## State, 2026-12-25

Stage reached: reviewed, and the review's findings fixed. On the branch
`precompile-invalidation`, over `704ddb74`: this record (`73869544`), the code
(`46ed91e1`), the rule (`535dc32f`) and the fixes (`e27d2823`). The reviewer
has checked them and found nothing to change in `src/`. `9f42fe46` is a small edit
after that check, with `show` and `precompile` run on it and the same losses
beside 11 packages. The user's reading follows. Nothing is merged or pushed.

## The problem

Loading a package that adds a method to a Base function discards every compiled
Redstone function whose compiler could not rule that method out. Beside
ComponentArrays a first session compiled for 5.1 s and not 0.3 s.

A call is exposed where Julia does not know an argument's type and three methods
or fewer match what it does know. `==` between a `Symbol` and an untyped value is
exposed. `==` between two untyped values is not, since too many methods match.
The caller of an exposed call goes, and then every compiled caller above it.

## Rulings of the user, 2026-12-25

- **R1. The two prototypes are mixed.** Two sessions built one each. The mix is
  `precompile-fable`'s version with the four display fixes, the treatment of
  untyped calls and the stand-ins of `precompile-opus`'s.
  - Neither alone held. The first lost 88 functions beside CairoMakie, the second
    189 beside DataFrames (`probes/sessions_versions.out`).
- **R2. No code relies on another package's internals.** `_n_parts` asks an
  `SArray` type for its `length` and does not read its inner field.
- **R3. Code that is not obvious, such as `invokelatest`, takes a comment.** One
  comment holds the reason, above `_as_type`, and the sites point to it.
- **R4. The causes found beside NLopt and MonteCarloMeasurements are fixed in
  this increment**, and the packages not yet tried are downloaded and counted.
- **R5. The rule in `code_rules.md` covers other packages and warns of the
  cost.** It was shortened before the commit, on the user's word. It no longer
  says when `Base.@nospecializeinfer` does protect a call, which is where more
  than three methods match what Julia still knows, nor that an assertion
  protects the calls that use a value and not the one that makes it. `535dc32f`
  rewrote it to R6.

- **R6. An expression keeps its natural shape where the loss is small.** Ruled
  after the review, on the figures of "What the reshaped code bought" below. The
  code cannot be protected from every package, and a loss costs compile time once
  a session, never a result.
  - A type assertion and a call through `invokelatest` are patterns that repeat,
    so a reader pays for each once. A reshaped expression is a surprise of its own.
  - All 13 `invokelatest` sites stay, with the two named locals of `_accepts`. The
    other 12 reshaped expressions went back. `_name_column` was the last, in
    `9f42fe46`, since its inner vector typed as `String[…]` loses no more.
  - `dense!` and three `(layout::Layout)` went back too. The first had changed
    what a stepper may store, and nothing showed that the second protected a call.

## The coordinator's readings, open to change

- The wider count found six more packages with small losses. Their causes are of
  the same kind, and they are fixed here too.
- After R6, no more packages are searched for causes to fix.
- The diagnostics convert in their constructor, through the macro `@diagnostic`.
  Rejected: assertions at the call sites, which a new call can forget.
- `Model` bounds its executor's type, `E<:Executor{T}`. Rejected: assertions
  where the loop reads through an abstract `Model{Float64}`.
- `invoke_probed` calls a stage through `invokelatest`, as `invoke_declaration`
  does.
- Rejected: `Base.Experimental.@max_methods 1` for the module. It is
  experimental, and it does not protect a call that one method matches.
- Rejected: an `invokelatest` at the run's door. It would save about 0.1 s for a
  script inside one function and make each `step!` allocate 48 bytes.

## The shape built

The code is `46ed91e1`, `e27d2823` and `9f42fe46`. `patches/prototype.patch` is the first
alone, with the rule, so it no longer matches the tree.

- A value whose type inference lost gets it back by an assertion, a typed
  comprehension or a typed argument.
- A call on a value whose type cannot be known goes through `invokelatest`, with
  its result asserted.
- New helpers: `_as_type` and `@diagnostic` (`diagnostics.jl`), `_method`
  (`roster.jl`) for a `which` that leaves no edge, `_initial_block` (`build.jl`),
  `_array_dims` (`leaves.jl`) and the constructor `CellAddr{P}(offsets)`
  (`table.jl`).
- A trap met on the way: `dense!` and `_stage_findings!` keep their loose
  signatures. A typed one made a stepper's own `dense!` ambiguous, and
  `_stage_findings!` is called with no layout.

## What the reshaped code bought

Each version was counted beside the packages that could lose anything, 101 of
145. The cost is what the workload's statements compile one by one beside
ComponentArrays, where a session with no package compiles for 0.29 s.

| version | packages that lose code | that lose 100 functions or more | cost |
|---|---|---|---|
| `46ed91e1` | 18 | 6 | 0.29 s |
| 11 reshaped expressions undone, as ruled | 91 | 6 | 0.60 s |
| all 26 one-site edits undone | 97 | 56 | 4.81 s |

Six of the 26 do most of the work: `_n_parts`, `_array_dims`, `_accepts`,
`initial_blocks`, `_compare!` and `_typespell`. With them and eight assertions
kept, and the other one-site edits undone, 9 packages lose 100 functions or more
and not 56 (`probes/versions.out`).

## Measurements

Apple M4, Julia 1.13.5.

- **Losses on the final source, `e27d2823`.** Of 145 packages, 91 discard a
  function (`probes/packages_final.out`). Eight discard more than 55: GeometryTypes
  670, MultiFloats 519, Intervals 497, SaferIntegers 359, SymPyPythonCall 240,
  CategoricalArrays 216, and Symbolics and ModelingToolkit 61 each.
- **Sessions on the final source.** Beside nine common packages a session
  compiles for 0.04 to 0.66 s more than it did on `46ed91e1`, and for 0.29 s alone
  (`probes/sessions_final.out`). They were timed before `dense!` went back. A
  repeat after it, on a busier machine, showed the same differences within 0.1 s.
- The bullets and the table below were measured on `46ed91e1` or before it.
- **Losses on `46ed91e1`.** 71 packages were tried, and none of them discards a
  Redstone function (`probes/packages.out`). The review tried 74 more, and 18 of
  those do (`probes/packages_review.out`). Seven tuned the first
  version, 52 were on the machine and 12 were downloaded. Of those 64, 49
  discard between 5 and 828 functions on `c200f374`
  (`probes/packages_base.out`). PythonCall did not load and is not counted.
- **Order.** On an earlier state, loading ComponentArrays, CairoMakie or
  DataFrames before Redstone cost 0.14 s more than after it. The base's 4.3 to
  5.6 s are the same either way. The 0.14 s compiles `iterate` over named tuples
  of `ReadSelector`s. Its cause was not traced.
- **Sessions.** The workload's statements one by one compile for 0.28 to 0.42 s
  beside every package timed, and 0.29 s alone. Most were timed on an earlier
  state.
- **The four figures**, `704ddb74` against `46ed91e1` (`probes/bench.out`).

| figure | result |
|---|---|
| first run | 2 to 4 % shorter on the four models, three of them marked, not repeated |
| a frame's time | no mark. The one mark of a first pass, 100 event units 2 % slower, did not repeat |
| a frame's bytes | 0 in all rows of `frame` |
| lateness | no mark on busy time, late frames or worst delay |

- Two marks remain in `lateness`. The first run of a process allocates 145 kB
  more, once. Its bytes a frame halve as the run doubles, on both trees. The
  `allocating` row collects 70 times and not 69, with the same bytes a frame.
- One `staging` run of `46ed91e1` had 24 late frames and a delay of 23.8 ms.
  Its other five had none above 0.3 ms.
- A first lateness pass is discarded, since the display woke during it. One of
  its runs had a delay of 137 ms. A later run in which the display woke had 92 ms.

## Tests

On `e27d2823`:

- The gate passes with 14 515 assertions in 37 files, under the default flags and
  under `--check-bounds=yes`, and the examples with 344. Julia 1.13.5.
- The stand-ins that also reached the restored expressions are gone, or stand in
  the session's testset alone. Beside ComponentArrays only `workload` itself may
  compile again. That testset goes red with `_n_parts`, `_accepts` or
  `_initial_block` undone, each alone.
- Each kept edit was undone alone (`probes/mutants_final.out`). Three of the 15
  that R6 names survive: `_exact`, `RKStepper` and `_name_column`. Their loss
  falls inside `workload`, which compiles again anyway. The edits
  `series_lines`, `slot_bytes`, `walk_scope` and the `output_wires` faces lost
  their guard too. All are accepted, since a loss there costs compile time alone.
- Six more edits have no guard, as in the review: the `isfinite` half of the
  tolerance check, `Ns::Tuple` in `gather_group`, `S::Int` in `attempt!`, `String[…]`
  in `_fixed_part`, `comp::AbstractComponent` in `_walk!` and the face in `_wire!`.
- The `input_wires` faces have no guard. A stand-in for `push!` would need three
  assertions more, in `_field_names`, `defined_names` and `foreign_declarations`,
  against a method that no package tried has.
- New tests pin the two errors that the review found worse.

On `46ed91e1`:

- `test_precompile.jl` defines one stand-in for each kind of method that has
  discarded code, and runs the workload and a session on a new model beside them.
  A third testset loads ComponentArrays itself.
- It passes the suite with 14 505 assertions in 37 files, under the
  default flags and under `--check-bounds=yes`, and the examples with 344.
- `kinds.jl` builds every diagnostic from exact, loose and wrong values. The mix
  matched `c200f374` line by line. On `704ddb74` only `GuardForm` differs, whose
  field that commit changed.
- Each of the 22 fixes added after the mix was reverted alone
  (`probes/mutants.out`). The test goes red for 19.
- Three survive: the annotations in the generators of `make_bundle`,
  `scatter_group!` and `resolve_names`. No count the test reads shows a generator
  that is lost.

## Out of scope

- The additions to the workload: the descriptor, `Discretized` with discrete
  blocks, the LQR trackers, `StateSpace` and the first error as the REPL prints
  it. They follow this increment, since anything added was lost the same way.
- A rule on when an increment adds to the workload.
- A tool that counts what packages discard, on the work order of
  `../../pending.md`. The user chose it on 2026-12-25 over a trial of JET. JET
  reports calls dispatched at run time, and an exposed call need not be one. It
  was not run on Redstone.
- About 500 calls remain that a new method could in theory reach
  (`probes/edges.jl`). A miss costs compile time once a session and never a
  result.

## The cold review, of `46ed91e1`

Both gate passes and the examples were green. 74 of 86 reversions went red.

| finding | outcome |
|---|---|
| A refused value whose `string` is no `String`, such as an InlineStrings value, raised a `TypeError` | fixed at three sites with `sprint` and `print`, tested at two |
| An ambiguous `loop`, `claims`, `reads` or `unblock!` no longer named its candidates | fixed in `_method`, tested |
| `dense!` refused a stepper that stores another element type | undone |
| `realize`'s matrix and the `input_wires` faces had no guard | the first undone, the second accepted |
| Two locals in `@diagnostic` broke the naming rule | none: the rule was narrowed on `master` the same day |
| `probes/mutants.out` lacks the row of `tier_names`, which goes red | noted here |
| 18 of 74 further packages discard code | a limit, by R6 |
