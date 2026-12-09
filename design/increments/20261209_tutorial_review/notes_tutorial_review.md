# Notes: the tutorial's second review pass

The user's second pass over the nine chapters of `../roadmap_tutorial.md`,
before increment 5. The user reads each chapter closely and runs every
block by hand, the notes are discussed, and the chapter is edited where
they call for it. This file takes each ruling as it is made, with its
reason, and the friction the pass finds. The pass's bullet in
`../../pending.md` holds the stage reached and the workflow: the baseline
worktree, the watcher and the three checks of an edit.

## 1. Rulings, by chapter

### Chapter 1, the aircraft, 2026-12-09

1. **`x_deriv` unpacks the component's parameters and its inputs.** The
   equations read cleaner without a `plant.` or a `u.` before each name.
   The chapter and `examples/src/longitudinal.jl` change together, since
   the chapter says the examples package ships its component. The
   arithmetic is the same, and no output or figure of any chapter moved.
   Chapter 2 reads `plant.ρ` and others at top level, on an object it
   builds itself, and stays. Landed as `c8d601c5`.
2. **`UninitializedInputs`'s message loses its explanatory clause.** The
   user found it verbose and odd to read. The clause paraphrased the spec
   on why a root input has no default, and the chapter's prose gives that
   reason right after the block. The message keeps the shortfall, the
   list of inputs and "nothing was written". Landed as `4c1a8c06`.
3. **The message keeps `(s)`.** The user asked for "root input" or "root
   inputs" by the count. Eleven sites write a plural that way, and some
   need their verb to agree, so a helper for the noun alone does not
   cover them. The user ruled that this one then waits with the others,
   which went to the pending pass over diagnostic messages as `398573d4`.
4. **Chapter 1 says nothing on the status line's two writers.** The run's
   summary prints `FrameworkStatus(2 writers, no occurrences, unpaced)`
   and the chapter does not explain it. The user ruled that the prose
   stays and that the naming is recorded as friction, item 2 of section 2.

## 2. Friction, for the API audit's friction review

1. **Diagnostic messages are verbose and lean on the spec's vocabulary.**
   The call was `init!(sim)` on chapter 1's simulation. Before ruling 2
   its message ran to 269 characters and called a root input "the one
   initialized datum with no declared default". Three messages that
   chapter 4 shows share the habit. Its two `TapResolution`s run to 325
   and 292 characters, and one calls a root input "unseedable by tier".
   A `ConditionResolution` ends on two stacked citations. The pending pass
   over the messages' section references rewrites every message and
   could take this on.
2. **The status counts the loop as a writer.** The call was `sim` after
   `run!(sim; t_end = 120.0)` in chapter 1, on a simulation with no
   device. The two writers are the harness writer, the path behind
   `stage!`, and the loop. The loop writes no input and holds a record
   only for the diagnostics it reports. Chapter 8 reads the trace of the
   same kind of run and finds one writer, since the trace's schemas leave
   the loop out. A reader meets 2 in one place and 1 in the other.

## 3. Open

- `DiagnosticError` opens with `1 diagnostics` when it carries one
  (`src/diagnostics.jl`, in its `showerror`). Chapters 3, 4 and 5 show
  it. `show.jl`'s `_count` already prints "1 anchor" and "4 components".
  Found on 2026-12-09 and not yet ruled.
