# Other packages discard the image: the increment's notes

The prototype is the implementation, so this file is the increment's record and
there is no brief. It holds the rulings and what the spec and the log do not
carry. The code changes no behaviour that the spec describes, so there is no log
entry.

## State, 2026-12-25

Stage reached: the prototype is finished and measured on `704ddb74`, and the user
has read this record. It is committed to the branch `precompile-invalidation`,
this record first and the code after it. The cold review follows. Nothing is
merged or pushed.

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
  protects the calls that use a value and not the one that makes it.

## The coordinator's readings, open to change

- The wider count found six more packages with small losses. Their causes are of
  the same kind, and they are fixed here too.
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

`patches/prototype.patch`, 26 files, on `704ddb74`.

- A value whose type inference lost gets it back by an assertion, a typed
  comprehension or a typed argument.
- A call on a value whose type cannot be known goes through `invokelatest`, with
  its result asserted.
- New helpers: `_as_type` and `@diagnostic` (`diagnostics.jl`), `_method`
  (`roster.jl`) for `which` by signature, `_initial_block` (`build.jl`),
  `_array_dims` (`leaves.jl`) and the constructor `CellAddr{P}(offsets)`
  (`table.jl`).
- A trap met on the way: `dense!` and `_stage_findings!` keep their loose
  signatures. A typed one made a stepper's own `dense!` ambiguous, and
  `_stage_findings!` is called with no layout.

## Measurements

Apple M4, Julia 1.13.5.

- **Losses.** 71 packages were tried on the final source, and none of them
  discards a Redstone function (`probes/packages.out`). Seven tuned the first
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
- **The four figures**, `704ddb74` against the final source (`probes/bench.out`).

| figure | result |
|---|---|
| first run | 2 to 4 % shorter on the four models, three of them marked, not repeated |
| a frame's time | no mark. The one mark of a first pass, 100 event units 2 % slower, did not repeat |
| a frame's bytes | 0 in all rows of `frame` |
| lateness | no mark on busy time, late frames or worst delay |

- Two marks remain in `lateness`. The first run of a process allocates 145 kB
  more, once. Its bytes a frame halve as the run doubles, on both trees. The
  `allocating` row collects 70 times and not 69, with the same bytes a frame.
- One `staging` run of the final source had 24 late frames and a delay of 23.8 ms.
  Its other five had none above 0.3 ms.
- A first lateness pass is discarded, since the display woke during it. One of
  its runs had a delay of 137 ms. A later run in which the display woke had 92 ms.

## Tests

- `test_precompile.jl` defines one stand-in for each kind of method that has
  discarded code, and runs the workload and a session on a new model beside them.
  A third testset loads ComponentArrays itself.
- The final source passes the suite with 14 505 assertions in 37 files, under the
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

## The cold review's charter

- Read the patch cold, with an open mind. An empty list of findings is
  acceptable.
- Run the gate on the Julia floor of `Project.toml`.
- Revert each fix alone. `probes/mutants.py` covers the 22 later ones. The mix's
  own were reverted by group on `c200f374`, under stand-ins since merged into one
  list, so recheck those one by one.
- Look for a changed behaviour: an assertion that a legal user value fails, an
  error whose type or text moved, and a call through `invokelatest` that a frame
  reaches.
- Check `dense!` in `stepper.jl` by name. Its default method now asserts that
  what a stepper stores has the element type of `x̂`, where the assignment
  converted before. Settle whether a stepper that a user may legally write, one
  that stores `Float32` for example, fails there. It was not tested.
- Try packages this record does not name.
