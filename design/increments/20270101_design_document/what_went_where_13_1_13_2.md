# §13.1 and §13.2, where everything went

The old text is in `design/design.md` at `4e895890`, 3,197 words. The new one is about 2,250. "Kept" means the new
text still states it. A removed fact lists the place that states it today.

## The rulings

All are kept.

| Ruling | Entry | In the new text |
|---|---|---|
| Checks collect, user code fails fast | D-057 | §13.1 |
| Each step of the build is a barrier | D-259 | §13.1, now bold |
| A pass runs if what it reads is clean, and the passes throw together | D-229 | §13.1 |
| A wire declaration that is no collection of pairs stops the step | D-477 | §13.1 |
| A check that stops the step reports every violation in its unit | D-431 | §13.1 |
| No error is held back for another | D-057 | §13.1 |
| Outside the build the unit is the call | D-229 | §13.1 |
| The four policies | D-214 | §13.1, with their meaning from Appendix C, now bold |
| A diagnostic is a plain value from a closed set | D-058 | The diagnostic and its carrier |
| Tests match on kind and payload | D-058 | the same, now bold |
| Severity belongs to the kind | D-214 | the same |
| The carrier's type parameter spells the policy | D-222 | the same |
| The carrier keeps the `Structure` | D-432, D-434 | the same, citing D-434 |
| Paths and names, never instances | D-058 | What a message owes its reader, now bold |
| The didactic style is policy | D-058 | the same, now bold. See finding 2 |
| A kind that many checks raise carries a text | D-563 | the same |
| Every method of the author's is framed | D-248 | Exceptions from user code |
| A probe value's and a conversion's frame | D-501, D-509 | the same |
| An invariant failure is no diagnostic | D-215 | the same |
| A `FieldError` on the bundle is recognized | D-341 | the same |
| A read of a marked input has the reason `:no_feedthrough` | D-500 | the same |
| Warnings live on the artifact or in the state's status | D-250 | Where warnings live, as two bold rulings |
| A device's failure after the last take is only logged | D-567 | the same |
| No switch turns warnings into errors | D-250 | the same |

## The facts removed

| Fact | Where it lives |
|---|---|
| The list of the checks that collect | §9.1 |
| The example of the engine's `:throtle` | §8.4. The tank takes its place |
| Which checks the nominal evaluation stops at | D-229, D-431 |
| The units one by one, and the return that is no NamedTuple | D-431 |
| No machinery carries partial results past a failure | D-229, its Rationale |
| The fields *raised* and *policy* of Appendix C | Appendix C, D-214 |
| The code of the carrier, and who fills `structure` | `DiagnosticError`, `src/diagnostics.jl`; comments in `build`, `src/build.jl`; §13.9 |
| A collection is shown by kind, sorted by path | `_groups` and `showerror`, `src/diagnostics.jl` |
| The names of the six kinds with a text | D-563 |
| A value whose own `show` throws replaces the refusal | D-563 |
| The single accessor that frames every call | D-248; comment above `invoke_declaration`, `src/declare.jl` |
| What the frame of a probe value or a conversion holds | field comments of `UserCodeFraming`, `src/diagnostics.jl`; D-501, D-509 |
| The match is by type at the probe and by names during a run | D-248; comments in `src/declare.jl` and `src/model.jl` |
| A bundle with every input marked has no `u` | D-500; docstring of `bundle_read_reason`, `src/declare.jl` |
| No message text is scraped, and the wrapper that was the fallback | D-341 |
| Which names belong to which tier | §5.2, D-195 |
| How the build's warnings are gathered, and `FrozenOutput` | §9.2 |
| No warning for an output that nobody reads | §6.1, D-084 |
| The three warnings of `trim!` | §14.8 |
| The ring, the suppressed counts, the heartbeat and the pacer's record | §11.8, §10.7 |
| The 18 warnings of a run, one by one | §11.8 by writer, except `ReplayDiscardedStaging`, which is in §12.7; their docstrings; Appendix C; the section of each |
| `DeviceJoinTimeout` comes after the final snapshot | §11.8, §12.4, D-201 |
| The glosses in parentheses | the glossary, by the link on each term |
| A tuple of the author's own with the bundle's names is taken for the bundle | nowhere, dropped. A comment in `src/model.jl` could hold it |
| The hint "return `zero(x.ω)`, not `0`" as an example | nowhere, dropped. It was no message of the code |

## Findings

1. **"Never component types" was not exact.** Several messages print a type's bare name, as in "`ctrl` (`Controller`)
   declares no store". What never appears is the component or its type with its parameters. The new text and the opening
   of the chapter say so.
2. **One message breaks the rule that a message states the fix or the right names.** `WireTypeMismatch` says
   "`tank/drain_open` declared Bool, fed from `pump/flow`::Float64" and no more. The rule is a ruling (D-058), so
   the code is presumed wrong, and the new text keeps the rule. A search of the other errors by their wording found
   no second one, apart from `UserCodeFraming`, whose cause is the user's. The user approved a remedy in the message
   on 2027-01-01, and it lands as a commit of its own.
3. **A build step throws at more than one place.** The old text spoke of one throw at the barrier. In the first
   step the types at the two ends of a wire are compared only if everything before came out clean, so a second
   list can follow the first. §9.1 does not say so either. The new text does.
4. **A list of one is headed "DiagnosticError: 1 diagnostics".** It is F29 of `roadmap_api_audit.md`, and is corrected
   in the same commit as the message of finding 2.
5. **`diagnostics` and `severity` have no docstring, and `kinds` has one line.** The new text shows all three. That belongs to
   the API audit, as `DiagnosticError` does.

## Changes beside the text

- Eight glossary entries have a new first sentence: carrier exception, collect the checks, did-you-mean, kind, payload,
  state, diagnostic cell and framework status.
- §11.8 no longer quotes §13.2 on rate limiting, since the phrase is gone.
- Appendix C is unchanged, and its policies are now explained in both places until its own rewrite.
