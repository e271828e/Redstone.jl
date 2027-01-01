# The design document: from spec to explanation

The spec became the design document on 2027-01-01, by the user's rulings below. This file is the
handover of the work, now with its second session done, and it holds what is left. The next step is the
rewrite of §13.1 and §13.2. The rules themselves are in
`design/rules/design_rules.md`, and this file does not repeat them.

## Read first, in this order

1. `AGENTS.md`, then `design/rules/design_rules.md`, whole.
2. §13.4 to §13.6 of `design/design.md`, the sections rewritten so far. §13.4 is the model for the rest.
3. `what_went_where_13_4.md` and `what_went_where_13_5_13_6.md` beside this file, the lists that a
   rewrite comes with.
4. "How a section is rewritten" and "§13.1 and §13.2" below.

## What landed

In this repository, pushed on 2027-01-01 after the gate passed in its three runs on `4fb51159`. CI passed
on it too, in all eight jobs, with the docs site and the PDF:

- `8fb6d6cc`, the rename;
- `67fd8fdd`, the role and the rules;
- `4fb51159`, the new §13.4, its glossary entries, the check of source links in `check_refs.jl`, the
  source links of the PDF, and the annotation on D-502.

Pushed later, each after the gate passed in its three runs on the tip:

- `22594610`, the web pages, with CI green and the live pages compared with the local build;
- `a05e52e4`, the README's links and the end of the published PDF, with CI green. The release
  `design-pdf` and its tag are deleted on GitHub. The clone on this Mac still has the tag;
- `f3bbda7a`, §13.5 and §13.6, with the rulings on Appendices B and C before it. Its CI was running at
  the handover, as runs 53202914402, 53202914227, 53202914252 and 53202914237. Nobody has looked at the
  live pages since. Check both first.

In `RedstoneInspector.jl`, `c33b10b`, the same rename and role. It is committed on master and not
pushed. A push would also publish `53fb889` and `202a0e6`, which are another session's.

## What the user ruled

- The main reader of the document is a human. The user turns to it for "a human-readable explanation
  of a feature or mechanism that cannot easily be checked by looking at a single location in the code".
- The rule for disagreements between ruling, document, log and code (`design_rules.md`, "Authority").
- Of the trial on §13.4: "The experiment has been a success", the new text "much more readable and
  helpful than the old version".
- Glosses go, and links to the glossary take their place. Of the pop-ups: "awesome".
- The web version replaces the PDF as the hosted form, and the README links to it. The user wants
  "to keep the possibility of generating the standalone PDFs as today, even if it's only on demand,
  not as a commit hook".
- The names, the log's Sections field and the same change in the inspector, as recommended.

- The details of the web version, a search of our own and titles alone on citations among them.
- Appendices B and C, as item 3 of the next section says.
- On the draft of §13.5 and §13.6 they were asked whether the style of §13.4 works for a section of
  several topics, and whether the behaviour of a fault in the shutdown sequence is what they want. "Yes
  to both."
- This handover, since the context of the second session had grown large.

They rejected nothing. The name first agreed, `description.md`, fell to the clash with *descriptor*.

## What is left, in order

1. **The web version.** The user approved its details on 2027-01-01, and it is built. `docs/design.jl`
   generates it, with its style and its script in `docs/design/`, and `docs/make.jl` deploys it under
   `design/`. What was settled:
   - a page per chapter and appendix and a page per 50 log entries, with the Parts' introductions on
     the contents page, and short addresses built from the numbers, as in `13.html#s13-4`;
   - a search of our own in place of Pagefind. Pagefind ranks whole pages, and a search for §13.4 did
     not show it among the first results. Over one record per heading, entry and term it does, but it
     seems to ignore the `!` of `step!`, and it needs Node and a web server. Ours finds letters, not
     word forms, and loads 900 kB at the first search;
   - a citation shows a title alone, and "superseded" where that applies. It does not show the
     Position, since some are out of date and only their annotations say so.

   The user tried the pages on their phone, packed in one file, and found that all of it works. They are
   live since `22594610`, at <https://e271828e.github.io/Redstone.jl/dev/design/>.
2. **The published PDF.** Done. The README links to the pages, `DesignPDF.yml` is gone and the user
   approved the deletion of the `design-pdf` release. The Makefile stays, and `AGENTS.md` has it run
   before each release.
3. **The other sections, one at a time, and §13.1 with §13.2 next**, each with its list. The user reads
   each one. The suggestion made to them, and not ruled, was to go on with the rest of §13 and Appendix C. Parts II to IV are
   about 131,000 words, and Part I about 21,000, which already suits its reader.

   §13.5 and §13.6 are done, with their list in `what_went_where_13_5_13_6.md`. The user
   agreed that the style of §13.4 works for a section with several topics too. The order proposed
   for the rest is §13.1 with §13.2, Appendix C, then §13.3 and §13.7 to §13.9. The user put the rewrite
   first in the work order on 2027-01-01.

   *Appendix B, ruled on 2027-01-01.* The API page defines what is public. "A name is public if the API
   page lists it. Its docstring says what it promises." The promise binds from the first release. B's
   rewrite amends D-226, whose Position has a name public by standing on B, and the user sees the entry's
   text first. B keeps its heading, what "public" means and a link to the page. Before that, each line of
   B is compared with the docstring it repeats. The page lacks `StepError` and `DiagnosticError`. The
   `public` list in the code waits for the API audit (`design/increments/roadmap_api_audit.md`).

   *Appendix C, proposed and not ruled.* C keeps its heading, that the set is closed, that tests match on
   kind and payload, and a link to a new docs page of the kinds, generated from their docstrings. All 87
   kinds have one. What the policies mean goes to §13.1 and §13.2, so C comes after them. Where a kind is
   raised and under which policy goes to its docstring, which is a change in `src/`, proposed first.

   *Their retirement, ruled on 2027-01-01.* Both appendices go once every section that links to them is
   rewritten. Until then each is the short introduction above. What "public" means goes to the opening of
   the API page. That the set of kinds is closed, and that tests match on kind and payload, goes to
   §13.2. One sweep repoints `src/` and `test/`, which mentioned B 38 times and C 51 times that day. The
   old entries of the log keep their words. The tools treat B and C as retired names, so an old link to C
   leads to §13.2 and one to B to the API page, and `check_refs.jl` refuses both names outside the log
   and the older records. A and D keep their letters.

   *Appendix A, open.* It calls itself an index too, of the rules that an author follows. Whether it
   belongs in the user guide is to be looked at, and nobody has yet.
4. **The mechanism companions.** Whether walkthroughs such as `step_walkthrough.md` move into the
   document was raised and left for after the trial. The user has not ruled.
5. **The inspector** gets the same web version, if the user wants it, once this one works.

## How a section is rewritten

These steps served for §13.5 and §13.6.

1. Read the section, every log entry that it cites, annotations included, and the code it describes.
   Doubt each sentence. Both sections so far had errors, and a run of a small model settled them.
2. Choose one example that carries the whole section, and run it. Every output shown is a real one.
3. Work in a worktree with `Manifest.toml` copied in, since the tools rewrite files and other sessions
   edit the main checkout. Write plain `§12.4` and `D-316`, and `linkify.jl` makes the links.
4. Rewrite the first sentence of each glossary entry that the section links to, where a newcomer could
   not follow it.
5. Write the list, and check by a search that each removed fact is stated where the list says. Search
   `design/` and `src/` for the section's number, to see who relies on what goes.
6. Run the battery. `check_rows.jl` names each decision that the document no longer cites. Cite it, or
   drop it on purpose, with a line in the list and `--rebaseline`.
7. Build the pages with `docs/design.jl` and pack them for the user's phone with `page/bundle.py`, the
   list as `list.md` and the old text as `old.md` in a folder of their own. Look at it at a phone's
   width, and send the one file with `SendUserFile`. The user reads drafts there. An artifact needs every file read whole before it
   is published, and the pages are 3 MB.
8. Once the user is content, land it on master, with the list beside this file, and update item 3
   and the bullet in `pending.md`. Ask before a push. `page/check_pages.mjs` checks the pages in Chrome,
   the live ones too.

## §13.1 and §13.2

Nothing is drafted. They have 779 and 2,418 words. §13.1 says which errors are collected and which one
stops everything, and §13.2 what a diagnostic is.

- They take over the meaning of Appendix C's four policies, *collected*, *fail-fast*, *logged* and
  *rate-limited*. §13.2 takes over that the set of kinds is closed, and that tests match on kind and
  payload and never on message text. Appendix C itself stays as it is for now. Its rewrite is the next
  unit, and the user has not ruled on its plan.
- D-057 is cited in §13.1 alone, and D-214 and D-222 in §13.2 alone, so `check_rows.jl` fails if they go.
- The code is `src/diagnostics.jl`, and the channel of the runtime warnings is in `src/dataplane.jl`.
- "Where warnings live" in §13.2 lists the runtime warnings. That is an inventory in the sense of the
  rules.

## Decisions taken without the user

- `check_refs.jl` accepts a source link to a name that `@enum` defines, and the row baseline no longer has
  D-547.
- Five glossary entries took a new first sentence with §13.5 and §13.6.
- `pandoc_jll` is a dependency of the docs, held to 3.15, the one version that was tried.

- 16 glossary entries took a new first sentence with §13.4, under the rule on glossary entries.
- `descriptor.json` still says "spec §13.9", since the inspector holds a copy. It changes with the next
  change of format.
- `roadmap_variable_step.md` and `roadmap_frame_removal.md` keep the old name, as finished records.
- `design/tools/gloss_table.md` stays, with a note that only unrewritten sections still need it. It can
  go with the last gloss.
- The word "normative" stays in a few sections where it marks a promise, until each is rewritten.

## Traps

- `linkify.jl` rewrites files. Run it in a worktree while another session edits `design/`.
- A script that replaces "the spec" across lines must keep the line break. The first one did not.
- An old log entry or annotation may say that a section states something which its rewrite removes, as
  D-502 did of §13.4. Grep the log for the section's number before a rewrite lands.
- The Positions of D-203, D-223, D-316, D-441 and D-561 are out of date, and only their annotations say so.
- The gate runs in a clean worktree at the tip, with both manifests copied in, when another session has
  edits open in the main checkout. Push that commit by its hash, as in `git push origin <hash>:master`.
- Another session may commit to master at any time. Name whose commits a push would publish when asking.
- A screenshot by headless Chrome of a page scrolled by script comes out blank.

## Not tested

- The inspector's whole gate. Its docs check, type check, unit tests, build and the browser tests of
  the help page passed. The package's suite, the other browser tests and the live check did not run.
- The PDFs beyond that they build and that their source links lead to GitHub.

## Around this work

- The user approved the removal of this repository's post-commit hook, and it is gone. The inspector has
  the same hook, left in place since it was not discussed. It now runs on a commit to the log alone. The
  user was told and has not said what to do with it.
- The user was asked nothing else that is still open. Items 4 and 5 and Appendix A wait for them.
- This handover is committed after the push of `f3bbda7a` and is not pushed.
- No process, branch or worktree of this work is left. `tutorial_baseline` under
  `../Redstone.jl-worktrees/` is the tutorial's. The session `chapter-4-opus-2` works on the tutorial in the main
  checkout. Nothing was promised to any session.
- The second session's scratch folder holds nothing that is needed.
