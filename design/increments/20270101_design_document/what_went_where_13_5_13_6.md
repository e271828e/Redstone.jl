# §13.5 and §13.6, where everything went

The old text is in `design/design.md` at `a0205132`, 3,208 words. The new one is about 1,900. "Kept" means the new
text still states it. A removed fact lists the place that states it today.

## The rulings

All are kept but one, D-547, a detail of the code.

| Ruling | Entry | In the new text |
|---|---|---|
| Graceful termination is model state, never an exception | D-060 | opening |
| An exception from model code is always a failure | D-060 | opening |
| No exception type for termination | D-060 | opening, unmarked beside the first |
| A port of type `StopFlag` is a stop request | D-316 | How a model asks for the end |
| `StopRequest` is the library spelling | D-316 | the same |
| The two refused placements | D-316 | the same |
| The build's list of requesters | D-316 | the same, no longer bold |
| A request is looked for after every boundary | D-316 | When the loop listens |
| The check before the first step | D-413 | the same |
| The order of the sources | D-203 | the same |
| Every request is honoured unless ignored | D-316 | Ignoring a request |
| The policy belongs to one call | D-255 | the same, now bold |
| What a model does after its end is its own job | D-060 | the same, now bold |
| The reason tells the two uses apart | D-412 | the same, now bold |
| An unbounded run is allowed | D-255 | the same |
| What a run acts on is declared by the model | D-409 | the same, now bold |
| The time is always in the record | D-233 | Why a run ended |
| The source is a typed value | D-203 | the same |
| Ctrl-C is an ordinary stop | D-203 | the same |
| A departure is a source of its own | D-570 | the same |
| The failed boundary is discarded | D-408 | §13.6 |
| `errored` is final | D-059 | §13.6, now bold |
| A failure is reproduced by a replay | D-387 | §13.6, now bold |
| The loop reads the ignored paths off the policy | D-547 | gone. The entry and `_stop_hit`, `src/sim.jl`, state it |

## The facts removed

| Fact | Where it lives |
|---|---|
| The code of `StopRequest` | `src/library/junctions.jl`, linked from the text |
| An enum is one leaf, and all flags share one block | §4.3, §9.7 |
| An output that nobody reads is allowed | §6.1, D-084 |
| `StopRequest` may stand in any rate scope | §6.3, D-019 |
| The reasons `:stop_flag_nested` and `:stop_flag_at_root` | D-316; `IllegalPortType`, `src/diagnostics.jl` |
| An input port of type `StopFlag` is left alone | docstring of `StopFlag`; §8.2 |
| How the list of requesters lines up with the block of flags | D-316; comment in `Layout`, `src/build.jl` |
| One reason serves all the requests of a component | D-316 |
| A requester with one bare port names it `y` | D-437 |
| The trace holds no stop policy | §11.5, D-255 |
| Repeated paths collapse, and every bad path is reported at once | D-316; docstring of `_ignored_requests`, `src/sim.jl` |
| A bad `t_end` is refused before the ignore list is read | D-413 |
| How a stop inside a step travels back to the loop | D-261, D-317; comment above `_advance!`, `src/sim.jl` |
| The final snapshot carries the run's diagnostic counters | §11.8, §12.4 |
| `UnboundedRun` goes to the loop's own diagnostic cell | §11.8, §13.2 |
| A step is cut at `t_end`, or ends within 4 ulps of it | §10.5, §12.4 |
| A call whose clock is already past `t_end` ends at once | docstring of `run!` |
| How a device left, `:returned` to `:unavailable` | docstring of `DeviceDeparted` |
| A `LoopError` holds a `StepError`, or the raw exception | docstring of `LoopError` |
| The mechanisms that were rejected, one by one | D-060, D-316 |
| An output device's reads are inspection, resolved strictly | §11.2, §13.3, D-406 |
| How waiters are woken | §12.3, §12.4 |
| No timeout covers `unblock!` | docstring of `unblock!` |
| A refusal by a service is `ServiceLifecycle` | §12.6, §14, D-560 |
| The glosses in parentheses | the glossary, by the link on each term |

## Findings

1. **§13.6 had an error.** It said that the published record, the trace included, ends at the last complete
   boundary. A run that failed in the step from 0.4 s left a trace with that step's inputs in it, and §13.4
   relies on this. The new text says so.
2. **§13.5 had another.** It said that a fault in the tail is recorded as `LoopError`. In `_run_body!` only a
   fault of the loop is. A hook that throws is reported as `DeviceHookFailure`. Anything else that the tail
   throws leaves `run!` as it is, and the record keeps the source that had ended the run. No entry rules on
   it, and no test was found. The new text says nothing about it. The user confirmed the behaviour on
   2027-01-01, and it stays as it is.
3. **Older Positions are out of date, and only their annotations say so.** D-203 has an absent time and a
   face as the payload, and D-316 has the mask that D-547 removed.

## Changes beside the text

- Five glossary entries have a new first sentence: stop request, `StopPolicy`, termination record, `required`
  and snapshot.
- `check_refs.jl` now accepts a source link to a name defined by `@enum`.
