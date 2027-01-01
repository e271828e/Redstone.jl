# Coinage inventory

The working list of the design document's coined terms. It governs the first-use
gloss + glossary link per section and feeds `tools/check_glossary.jl`. A working
document: the initial list came from the Appendix D extraction plus a heuristic
head-noun sweep of the body ("the X rule/sweep/law/…"), and it grows as later
reading uncovers coinages the sweep missed.

**Triage rule.** A coinage used in three or more places, or used far from its
definition, gets a glossary entry (bucket C until approved). A one- or two-use
local coinage gets an inline gloss at the use site only (bucket D). Aliases of
an existing entry link to that entry (bucket B).

## A. Canonical terms

The bold entries of Appendix D. Not duplicated here —
`check_glossary.jl` extracts them live from the design document, so the glossary
remains the single home. Multi-alias entries ("stage function / two-stage
outputs") split on "/" for matching.

## B. Aliases — link to the owning entry

Coined spellings that name an existing glossary concept. They link to the
owning entry's anchor; no new entries needed.

| Coinage in body | Owning entry |
|---|---|
| un-pause drain | drain |
| frozen roster | roster |
| stepper seam, backend seam | seam |
| honest priors | prior |
| interior sweep, boundary sweep, arrival sweep | sweep (each is bold-defined inside that one entry) |
| event round | quiescence (a sub-term of the entry) |
| terminal snapshot | snapshot (a sub-term of the entry) |
| probe chain | probe (a sub-term of the entry) |
| nominal evaluation | nominal (a sub-term of the entry) |
| published-boundary ordinal | boundary counter (a sub-term of the entry) |
| graceful entry, abnormal entry | tail (sub-terms of the entry) |
| bundle law | bundle (the entry states the law: a name is present iff the store exists) |
| name-transparent container | container children (the entry states the naming opt-out `transparent_container` declares) |
| signal log, status log | log (the entry names the two parts) |

Compositional uses of the §D.10 meta-vocabulary ("device contract", "face
contract", "authoring contract", "mid-run mutation doctrine") are ordinary
compositions of *contract* / *doctrine* with a qualifier, not separate
coinages: link the meta-term or the owning section, whichever the
context wants.

## C. Promoted coinages — settled

| Term | Uses | Notes |
|---|---|---|
| handler return law | 3 | §5.2; never defined in glossary prose |
| termination record | 13 | defined in §13.5; also §11.8, §12.1, §12.4, §12.6, §13.2, §13.6 and Appendix C |
| scratch | 45 | promoted to an Appendix D entry (`g-scratch`) with D-213; bucket A from here on |
| `Structure` | — | D-253's structure-step artifact; Appendix D entry `g-structure`, bucket A from here on |
| `Outputs` | — | D-253's nominal-evaluation artifact, `Dataflow` until D-261's 2026-09-21 extension; Appendix D entry `g-outputs`, bucket A from here on |
| `Events` | — | D-253's other nominal-evaluation artifact; Appendix D entry `g-events`, bucket A from here on |
| `Deployment` | — | D-254's artifact between the build and the simulation; Appendix D entry `g-deployment`, bucket A |
| `Schedule` | — | D-254's typed tick timing; folded into the existing `g-schedule` entry rather than given one of its own |
| `Run` | — | D-255's run state; Appendix D entry `g-run`, bucket A from here on |
| `StopPolicy` | — | D-255's per-advance policy value; Appendix D entry `g-stop-policy`, bucket A |
| grid report | 6 | defined in §9.2; also §13.9 and Appendix D's `Structure` entry, the third place since D-467; Appendix D entry `g-grid-report`, bucket A from here on |
| leaf address | 7 | D-276's selector argument; §4.2, §4.3, §14.4, §14.7, §14.10, Appendix B; Appendix D entry `g-leaf-address`, bucket A from here on |
| signal | 31 | the value a cell holds, an entry since D-487 named the value read after it; glossed at first use in every section that uses the word in that sense, 2026-11-30; Appendix D entry `g-signal`, bucket A from here on |
| value read | 4 | D-488's name for `signal`, `state` and `modes`; §14.4, Appendix B, Appendix C, Appendix D's stopped-sim entry; Appendix D entry `g-value-read`, bucket A from here on |
| bare store | 11 | D-435's store declared as one leaf; §5.2, §7.1, §7.3, §8.2, §9.1, §9.5, §14.1, §14.3, §14.4, Appendix B, Appendix C; Appendix D entry `g-bare-store`, bucket A from here on |
| bare contract | — | D-436's contract declared as one type; §4.3, §5.2, §6.1, §8.2, §8.6, §8.8, §9.1, §9.5, §13.3, §13.9, §14.4, Appendix B, Appendix C; Appendix D entry `g-bare-contract`, bucket A from here on |
| descriptor | — | D-432's rendering of an artifact to data; §9.2, §13.9, Appendix B; Appendix D entry `g-descriptor`, bucket A from here on |
| kind marker | — | D-432's per-face marker in a descriptor; §13.9; Appendix D entry `g-kind-marker`, bucket A from here on |
| local wire | 11 | D-303's child-to-child wire, named by D-314, defined in §6.1; nine body uses in §3.3, §6.1, §8.6, §8.8, §11.7 and §14.2, two in Appendix D; Appendix D entry `g-local-wire`, bucket A from here on |
| Appendix D's gap check | — | promoted by Appendix D's gap check of 2026-10-21, each a coined name used in three or more sections: auto-bubbling, bound law / walk clause, branch-shape rule, export chain, locality law / one-level rule, opaque leaf, fused idiom, hand-down, hop / dead hop, boundary sequence / macro-sequence, trial evaluation, shadowing check, door, heartbeat, inspection read / integration read, levels doctrine, tail, fingerprint, read set, stopped-sim; bucket A from here on |
| artifact | — | D-250's criterion word; Appendix D entry `g-artifact` in D.10, bucket A |
| state | — | D-250's other criterion word; Appendix D entry `g-state-single-owner` in D.10, bucket A |
| step point | — | D-444's instant of the method's lattice, `j·h` into a period of the loop; retired with its Appendix D entry `g-step-point` when D-449 removed the step points |
| mandatory instant | — | D-449's instant that no step crosses; retired with its Appendix D entry `g-mandatory-instant` when D-577 left the due instants as the only ones. The next two rows replace it |
| due instant | — | D-577's instant at which a discrete component is scheduled to run, which no step crosses; Appendix D entry `g-due-instant`, bucket A from here on |
| span | — | the stretch between two due instants, which a fixed-step method takes in equal steps; Appendix D entry `g-span`, bucket A from here on |
| step, substep | — | D-577's pass of the loop, and what the integrator advances in one accepted attempt; one Appendix D entry, `g-step`, bucket A from here on |
| episode | — | D-583's run of consecutive steps with a fault, reported once; §10.2, §10.4, §10.6, §11.8, Appendix C, and Appendix D entry `g-episode`, bucket A from here on |
| attempt | — | D-452's try at a substep, which the backend accepts or rejects, with the backend's **proposal**; §10.2, §13.4, Appendix D; Appendix D entry `g-attempt`, bucket A from here on |
| starting estimate | — | D-590's length for a run's first step, which an adaptive backend proposes from two evaluations of the model; §10.2, §10.3, §13.4, Appendix B, Appendix C, Appendix D; Appendix D entry `g-starting-estimate`, bucket A from here on |
| discontinuity notice | — | D-452's word from the `Model` to the backend that the next substep starts at a discontinuity; §10.2, §12.6, Appendix B, Appendix D; Appendix D entry `g-discontinuity-notice`, bucket A from here on |
| floor | 31 | D-460's shortest step the shaping rule allows a proposing method, the deployment's `h_min`, read by count; §2.4, §9.2, §10.2, §10.5, §10.7, §11.5, §12.7, Appendix B, Appendix C; Appendix D entry `g-floor`, bucket A from here on |
| divisor (`D`) | 21 | a discrete component's period in ticks, the phase's partner, written `Dₛ`, `Dₐ` or `D₀` by its reference lattice under D-478; §6.3, §9.1, §9.2, §9.7, §10.5, §14.5, Appendix C; Appendix D entry `g-divisor`, bucket A from here on |
| `Δt_unit` | — | D-479's name for the loop's exact unit; retired with its Appendix D entry `g-dt_unit` when D-578 made the unit `Δt_base`, or `h_max` with nothing discrete |

The nine rows above are the pipeline redesign's coinages (D-250 through
D-258). Each went straight to an Appendix D entry, because each names a type
or a criterion the design document states in several chapters. `Schedule` is the
one exception: the glossary's existing "schedule" entry now names the type, so
the coinage has no entry of its own.

Two entries were **retired** by the same commit. "auto-published port" went
with the port class D-252 removed. "warning streams" went with the two streams
D-250 replaced by the artifact criterion; its content is now the two D.10
entries above.

The handler return law is a §5.2 hand-off law, sibling of the bundle law
(bucket B). Settled the third way: it got its own `####` sub-heading in §5.2,
and the body cites the section rather than a glossary anchor.

The termination record went the ordinary way: promoted by D-203 to an
Appendix D entry (`g-termination-record`), so it is bucket A from here on and
this row is the record of the promotion.

## D. Low-frequency coinages — inline gloss only

One or two uses each; promote to bucket C only if usage grows:
post-transition sweep, sampling seam, getfield walk, active-widget contract,
the by-allocation convention, misplaced pin, and the epoch rule (§10.6's,
which is not the input epoch). Appendix D's gap check of 2026-10-21 left
these here too, each local to one or two sections: the gate form, blocked
event, constraint pool, canonical residue, grid diagnostics, pairing by name,
convert-on-write, store form, probe-scoped, deliberate stripping, hybrid
sleep-then-spin, event registers, the FFI door, fan-out meet, step barrier,
framing, service walk, guarded sequence, pre-sweep doctrine, probe-value
barrier, committed-state residuals, shim, port view, unmask point, state
what-if, tail residue, run's-end sweep, sticky stopped status and the
re-anchor; and the remedy ladder and the granularity guideline, at three uses
each. D-471 added the joint period, in §9.2's chart paragraph and §13.9's
parity sentence. D-500 added the no-feedthrough input, with a glossary entry
from the start. It also restated §5.4's remedies by case, so the remedy
ladder there is no coinage of the design document any more, and §10's ladder for
stiffness is another.
