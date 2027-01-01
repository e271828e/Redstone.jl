# Increment rules

How a unit of work on this repo is built, from the opening to the push: an
increment of the code, a docs sweep or an audit alike. A coordinating
session runs the pipeline; the agents it launches do the large builds and
every review. The pipeline stops for the user twice, at the opening and at
the report. The code's rules are `code_rules.md`.

A change takes one of three routes, by what it needs. A loose local fix needs
no ruling and lands as its own small commit. A change that needs a ruling but
no prototype takes the light path. Anything else is an increment and takes the
pipeline, which the rest of this file describes.

## The light path

- **It is for a change that needs a ruling of the user, or an explanation of the
  design document rewritten, and whose shape needs no prototype to settle.**
- Once the user has ruled, the log, the code, the docstrings, the tests and
  whatever the design document has to change land as one commit, after the
  routed tests and the docs battery pass. It takes no worktree, no folder and no
  notes file. The log entry carries the ruling, or the commit message where the
  ruling earns no entry.
- A cold review follows where the change touches the public API, the run loop
  or more than one layer. It reads the commit as step 4 of the pipeline says,
  the gate included, and its fixes land as step 5 says.
- The change becomes an increment when an open design question turns up on the
  way, or when it could worsen one of the four figures of `code_rules.md`'s
  "Performance".

## The pipeline

1. **The opening.** The user and the coordinator settle the main decisions.
   The coordinator creates a branch, its worktree and, on the branch, the
   increment's folder, `design/increments/<yyyymmdd>_<name>/`, named by the
   day it is created. The notes file there takes each decision as one or two
   sentences that state the behaviour, as a log entry's Position does, with
   the reason. It also takes each question left to experiment, with the rule
   that will judge it. The `pending.md` bullet on master names the branch.
   The design document and the log stay untouched until step 6.
2. **The prototype.** A high-tier agent builds the whole increment on the
   branch and passes the routed tests. For each new pin it writes the mutant
   that should turn it red into a set for `design/tools/mutants`, in the
   increment's folder, and runs none yet. Its report states each choice that
   the notes leave open in one form: the seam, the reading taken, the
   alternative rejected, the probe behind the choice, and the hunks that
   change under the alternative. Work too large for one prototype is split
   into increments, in a roadmap.
3. **The coordinator's rulings.** The coordinator rules on those choices
   without the user, except where "When to interrupt the user" below says to
   stop. Each ruling enters the notes with its reason, the rejected
   alternative and what a reversal would touch. The checks and changes a
   round of rulings asks for go to the prototyper in one message, resumed
   with its context intact, and come back as a verdict and a figure each,
   never a log. The coordinator checks nothing itself beyond a grep and never
   edits the code. After the last round the prototyper runs its set of mutants,
   once. A surviving mutant is a missing test, or an acceptable survivor named
   with its reason. The performance comparison of `code_rules.md` runs here,
   since it can still change the shape.
4. **The cold review.** An independent high-tier agent reviews the whole
   increment, with an open mind, its probe scripts outside the tree, and "empty
   is acceptable". It checks what the increment changes against the notes, and
   the rest against the log's rulings and the design document. It runs the gate,
   and the mutants of its own, in a second set for the same tool. It reads the
   prototyper's set and its verdicts, and does not run it again.
5. **The fixes.** The coordinator adjudicates the findings, and the
   prototyper, resumed, lands the fixes as one "Fix the <name> increment's
   review findings" commit. A fresh agent does it where the prototyper is
   near its context limit.
6. **The docs.** Once the code is final, the coordinator, or an agent it
   launches, writes the log's entries first, then the companions and the
   inventory rows, from the notes and the code. It changes the design document
   only where an explanation would otherwise be wrong or incomplete, by
   `design_rules.md`, "What belongs in the document". It retires the
   `pending.md` bullet. A decision that fell on the way becomes an item of its
   entry's Rejected list, with the evidence. The new `D-nnn` numbers are taken
   here, and the comments and test names cite them from here on. A hole in the
   design that the writing exposes goes back to step 5.
7. **The closing check.** The reviewer, resumed, reads the fixes and the
   docs. A fix of a few lines is read as any other, with its tests' stand-ins
   checked against the real thing. Of the mutants, only the survivors and
   those of changed code run again. Then the docs battery and the gate run on
   the branch's tip.
8. **The report.** The user gets a short description of the shape built, the
   decisions taken without them, the doubtful ones first, the performance
   figures, the defects and doubtful patterns found on the way, and what is
   open. It lists every commit that the push would publish, and names those
   of other work.
9. **Merge and push, on one clearance.** The clearance covers the tip the
   report names. Where master has not moved, that tip has passed the gate,
   and the coordinator merges and pushes it. Where it has, the coordinator
   merges master into the branch, renumbers a new log entry whose number
   master has taken since, and runs the battery and the gate again first. A
   conflict that needs judgement, or a gate that fails, goes back to the
   user. The coordinator then watches CI.
10. **The scratch is cleared** once the push is done. The worktree folder is
    not in the repository, so what the record still rests on, such as a
    probe, a set of mutants or a figure, is committed to the increment's
    folder before the report. Then the unit's worktrees go by
    `git worktree remove`, never `--force` before reading what is uncommitted, and its
    branches, probes, logs and agents' notes are deleted by explicit path.
    Another unit's scratch stays. The unit is closed when none of its own is
    left.

## When to interrupt the user

Between the opening and the report, the coordinator stops for the user only
when one of these holds:

- a finding contradicts a decision of the opening;
- a new choice changes the public API or the semantics of a model beyond what
  the opening discussed;
- the work is blocked, and no part of it can go on without an answer.

Everything else waits for the report, a defect that was there before the
increment included. The question comes with a recommendation, and the work that
does not hang on it goes on.

The coordinator sends the user a notification when it stops so, when the report
is ready, and when CI fails after the push. The other agents report to the
coordinator alone.

## The notes

- The notes file is a `notes_*.md` in the increment's folder. It holds the
  decisions and the rulings with their reasons, a description of the shape
  built in half a page at most, the figures, the accepted survivors, what is
  out of scope and what is open. It repeats nothing that the diff shows.
- The coordinator corrects a decision in the notes as soon as it falls, since
  the reviewer and the docs work from them.
- A library component lands with its companion and its inventory rows.

## The prototype and its probes

- The worktree is a `git worktree` of the increment's branch under
  `../Redstone.jl-worktrees/`, beside the repository, with the probes and the
  prototyper's notes beside it there, never in a session's temporary
  directory, which does not last. The root's two manifests are copied in,
  since a worktree lacks those untracked files, and the `examples/test`
  environment needs one `Pkg.instantiate()`. The gate runs there unchanged,
  and every pin and figure in the notes comes from there. A prototype that
  needs an increment not yet merged branches from that increment's branch.
- Probe read-only against the real tree only while no agent runs on it, in
  a `module` under `Main` with `test/repl.jl` and `test/utils.jl`, the second
  after `using Test`. A probe of a device paces its run, since a short run
  ends before the device's task is scheduled, and bounds every wait. `@allocated`
  can read 0 on a dynamic call whose result goes unused, so use the result.
- Set the rule that judges a measurement before the numbers arrive, and write
  it in the notes. Two trees compared by timing take turns to go first.
- Measure allocations through `phase_bodies`, and build under `(Float64,
  ServiceDual)`, before a number enters the record. Measure compile latency
  through the real entry point in a fresh process with `--startup-file=no`:
  a startup file that loads Revise, or a probe that calls a resolver's
  per-item helper, hides the per-call-shape recompile the real path pays.
- A developed dependency's `[sources]` path is honored by Pkg, but a
  package reached only through it is not `using`-able from `Main`; a
  temporary environment develops both. A new test dependency needs the
  real tree's untracked `Manifest.toml` resolved (`Pkg.resolve()` under
  `--project=test`) before any runner there. A new dependency's version is
  what Pkg resolves in the worktree, not the depot's newest copy. A macro
  that reads a file at expansion (`artifact"name"`) fails at load when the
  entry is missing: probe the load, not only the call.

## Scope and counts

- Before renaming a function, grep the log and the design document for it as a
  bare name, since a name that a ruling uses is part of it. The quick start of
  `README.md` is a component file, so a change to the declaration surface
  reaches it too.
- When a ruling states a principle, the same increment greps for its other
  instances, and the reviewer's prompt names the sweep. A `@nospecialize`
  ruling follows the value into every callee that takes it.
- Every count and every claim about runtime is checked against the tree or a
  REPL before it enters a record or an entry. None is derived from a signature
  or a roadmap.
- A design procedure that a companion states, signs included, is checked
  numerically before it lands. An event design is probed first against
  the shapes that section 2 of `companions/library_inventory.md` lists as
  failed.

## Running agents

- A prompt names the routed runners and the files to commit, since an omitted
  file silently defers the item. It cites `code_rules.md` by path, restates
  nothing from it and overrides no ruling.
- A mid-tier agent reads a list of examples as exhaustive. State the principle
  and say "every instance".
- The prompt that the agents of a sweep or an audit share is a file in its
  folder.
- An agent that stopped on a design conflict is resumed with the ruling, its
  context intact, never replaced.
- While an agent runs a gate on a tree, nobody edits there.
- A mid-tier agent reads a frozen copy (`git show <tip>:file`) of
  any file the coordinator is editing.
- Several sessions may share one working tree: list the peers before
  launching, run arcs that touch the same files serially, and stage
  explicit paths only, so that a peer's uncommitted hunk is neither
  committed nor reverted.
- If an agent stops without a report, check `git stash list`.

## Context limits

- **The coordinator keeps its context for decisions.** It gives sub-agents,
  as it sees fit, the work that would fill it: reading across many files,
  looking into a finding, reading long logs, drafting the docs of step 6. A
  sub-agent returns its conclusion with the files and lines it rests on,
  never the material itself. The coordinator opens those lines where a ruling
  depends on them.
- **The ceiling is 500k tokens and the stopping point 450k**, for the
  coordinator and for every long agent, as a whole-increment prototype or
  review is.
- A long agent's prompt states both figures. At the stopping point the agent
  writes its notes, lists the rest as handed on and reports, and a successor
  continues from the worktree and the notes. The prompt also says to read
  with grep and line ranges, to send test output through `tail`, to append to
  a notes file outside the tree at each milestone, and to run the costly
  probes last.
- An agent cannot see its own context, so the coordinator sends it its reading
  as it nears the stop. Flat context with near-zero output per turn means
  stuck.
- The coordinator reads its own context at every agent report, round of
  rulings and commit. Past 400k when the cold review is due, it hands over
  before launching it. Elsewhere it hands over at 450k, once every running
  agent has reported.
- An agent answers only the session that launched it. After a handover, a
  fresh agent therefore makes the fixes or the closing check, launched from the
  notes, the review's findings and the commits.
- The handover is the notes file, brought up to date and committed: the state
  at the tip, where each ruling lives, the rulings recorded nowhere else, what
  is open, and the worktrees, logs and agents' notes by absolute path. The
  `pending.md` bullet takes the stage reached. The user gets the successor's
  first prompt, which names the notes, the bullet and the tip hash. The
  successor reads those and the rules, never the old transcript.
