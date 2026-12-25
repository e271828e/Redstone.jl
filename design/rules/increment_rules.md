# Increment rules

How a unit of work on this repo is built, from prototype to push: an
increment of the code, a docs sweep or an audit alike. A coordinating
session runs the pipeline; the agents it launches do the large builds and
every review. The pipeline stops for the user three times: at the readings
round, at the record before anything lands, and at the diff check before the
push. It stops elsewhere only for a design decision. The code's rules are
`code_rules.md`.

A change takes one of three routes, by what it needs. A loose local fix needs
no ruling and lands as its own small commit. A change that needs a ruling but
no prototype takes the light path. Anything else is an increment and takes the
pipeline, which the rest of this file describes.

## The light path

- **It is for a change that needs a ruling of the user or touches the spec, and
  whose shape needs no prototype to settle.**
- Once the user has ruled, the spec, the log, the code and the tests land as
  one commit, after the routed tests and the docs battery pass. It takes no
  worktree, no folder and no notes file. The log entry carries the ruling, or
  the commit message where the ruling earns no entry.
- A cold review follows where the change touches the public API, the run loop
  or more than one layer. It reads the commit as step 5 of the pipeline says,
  the gate included, and its fixes land as step 6 says.
- The change becomes an increment when an open design question turns up on the
  way, or when it could worsen one of the four figures of `code_rules.md`'s
  "Performance".

## The pipeline

1. **Prototype first.** A high-tier agent prototypes the whole increment
   in a scratch worktree, by the rules below. Its report states each
   reading on an unruled seam in one form: the seam, the reading taken,
   the alternative rejected, the probe behind the choice, and the hunks
   that change under the alternative.
2. **The readings round.** The coordinator puts the readings to the user
   in one message, with recommendations. The checks a round of rulings
   asks for go to the prototyper in one message, resumed with its context
   intact, and come back as a verdict and a figure each, never a log. A
   ruling that changes the shape goes the same way: the prototyper revises
   the worktree and runs the gate again. The coordinator checks nothing
   itself beyond a grep and never edits the prototype. Each ruling enters
   the increment's notes file as it is made, with its reason.
3. **The record, once.** The notes file is the increment's record. Beside its
   rulings it takes the shape built, the measurements, what the tests pin
   with the mutant that turns each pin red, the bookkeeping, what is out of
   scope, and the cold review's charter. The coordinator shows the record to
   the user before anything lands, and commits it to the increment's folder
   under `design/increments/` with the prototype's patch. The folder is named
   `<yyyymmdd>_<name>`, by the day it is created.
4. **The coordinator lands the prototype.** It applies the patch to the real
   tree, runs the routed runners and commits, whatever the size. Work too
   large for one prototype is split into increments, in a roadmap.
5. **One cold review** by an independent high-tier agent over the whole
   increment: an open-mind stance, probe scripts outside the tree, and "empty
   is acceptable". It runs the gate on the Julia floor `Project.toml`
   declares, and reverts each fix alone on a scratch copy to show a test goes
   red; a surviving mutant is a missing test, or an acceptable survivor named
   with its reason.
6. **The coordinator adjudicates and a fixer lands the fixes** as one
   "Fix the <name> increment's review findings" commit, a
   docstring-sized fix excepted. A fixer that stops on a
   survivor is resumed with a ruling.
   A fix of a few lines is reviewed as any other, with its tests' stand-ins
   checked against the real thing.
7. **The reviewer verifies the delta**, resumed with its context intact,
   and runs the gate again unless the fixer did. The user diff-verifies the
   arc once; then the push.
8. **The coordinator clears the scratch** once the push is done. The worktree
   folder is not in the repository. So what the record still rests on, such
   as a probe, a mutant script or a figure, is first committed to the
   increment's folder, and the record cites it there. Then the unit's
   worktrees go by `git worktree remove`, never `--force` before reading what
   is uncommitted, and its branches, probes, logs and agents' notes are
   deleted by explicit path. Another unit's scratch stays. The unit is closed
   when none of its own is left.

## Docs and code

- A doc amendment of an increment lands as its own commit first, and the code
  conforms to it. The readings the user ratifies land as a docs commit
  before the code commit.
- A library component lands as a companion plus its inventory rows, one docs
  commit.
- The notes file is a `notes_*.md` in the increment's folder. It takes
  every ruling the spec and the log do not carry, with its
  reason: the user's as they are made, and the coordinator's own when the
  user delegates overnight. Nothing is pushed overnight.

## The prototype and its probes

- The worktree is a scratch `git worktree` under `../Redstone.jl-worktrees/`,
  beside the repository, with its probes and the prototyper's notes beside it
  there, never in a session's temporary directory, which does not last. The
  root `Manifest.toml` is copied in: a worktree lacks that untracked file,
  and the `examples/test` environment needs one `Pkg.instantiate()`. The gate
  runs there unchanged, the worktree's `git diff` is the increment's patch,
  applied with `git apply` once the docs commit lands, and every pin and
  figure in the record comes from the prototype. The worktree carries the
  previous increment's patch when the next prototype needs it, and the notes
  name which hunks are its own.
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

- Before renaming a function, grep the spec for it as a bare name, since a
  name the spec uses is a ruling. The quick start of `README.md` is a component
  file, so a change to the declaration surface reaches it too.
- When a ruling states a principle, the same increment greps for its other
  instances, and the review's charter names the sweep. A `@nospecialize`
  ruling follows the value into every callee that takes it.
- Every count and every claim about runtime is checked against the tree or a
  REPL before it enters a record or an entry. None is derived from a signature
  or a roadmap.
- A design procedure that a companion states, signs included, is checked
  numerically before the docs commit. An event design is probed first against
  the shapes that section 2 of `companions/library_inventory.md` lists as
  failed.

## Running agents

- A prompt names the routed runners and the files to commit, checked against
  the record's bookkeeping, since an omitted file silently defers the item. It
  cites `code_rules.md` by path, restates nothing from it and overrides no
  ruling.
- A mid-tier agent reads a list of examples as exhaustive. State the principle
  and say "every instance".
- The prompt that the agents of a sweep or an audit share is a file in its
  folder.
- An agent that stopped on a design conflict is resumed with the ruling, its
  context intact, never replaced.
- While an agent runs its gate on the real tree, nobody edits there.
- A mid-tier agent reads a frozen copy (`git show <tip>:file`) of
  any file the coordinator is editing.
- Several sessions may share one working tree: list the peers before
  launching, run arcs that touch the same files serially, and stage
  explicit paths only, so that a peer's uncommitted hunk is neither
  committed nor reverted.
- If an agent stops without a report, check `git stash list`.

## Context limits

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
  rulings and commit. Past 400k at the record's commit, a fresh session lands
  the increment, and no agent is resumed across that commit. Elsewhere the
  coordinator hands over at 450k, once every running agent has reported.
- An agent answers only the session that launched it. A handover between the
  review and the delta check therefore costs a fresh reviewer, launched from
  the review's record and the fix commit.
- The handover is the notes file, brought up to date and committed: the state
  at the tip, where each ruling lives, the rulings recorded nowhere else, what
  is open, and the worktrees, logs and agents' notes by absolute path. The
  `pending.md` bullet takes the stage reached. The user gets the successor's
  first prompt, which names the notes, the bullet and the tip hash. The
  successor reads those and the rules, never the old transcript.
