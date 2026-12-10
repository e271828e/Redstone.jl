# Notes: the tutorial's second review pass

The user's second pass over the nine chapters of `../roadmap_tutorial.md`,
before increment 5. The user reads each chapter closely and runs every
block by hand, the notes are discussed, and the chapter is edited where
they call for it. This file takes each ruling as it is made, with its
reason. Section 1 is the workflow. The friction the pass finds goes to
the friction review's list in `../roadmap_api_audit.md`, under the source
`P`. The pass's bullet in `../../pending.md` holds the stage reached.

## 1. The workflow

The pass compares two trees, a baseline and the real tree. The paths below
are read from the repository's root.

- **The baseline** is `../Redstone.jl-worktrees/tutorial_baseline`, a
  worktree detached at the commit the pending bullet names, `9f860e02` at
  the start, with the root `Manifest.toml` copied in and the whole site
  built in its `docs/build`. Its outputs and figures matched the real
  tree's on all nine chapters, at the start and after each move. It moves by
  `git checkout --detach` and a rebuild after each chapter, and it goes by
  `git worktree remove` when the pass ends. It also moves when another
  unit's code lands on master, as it did to `5f12b4d6` on 2026-12-09, so
  that a chapter's diff shows the pass's edits alone.
- **The baseline's server.** `python3 -m http.server`, bound to
  `127.0.0.1`, serves that `docs/build` on port 8001, since a browser
  extension may not run on a page opened from disk. It reads the folder
  at each request, so it outlives a rebuild.
- **The watcher.** In the real tree the agent starts one Julia session
  under `--project=docs` as a background task, and it runs
  `LiveServer.servedocs`, which the docs environment does not list. With
  the chapter's name pushed to `ARGS`, it builds that page into
  `docs/build_pages`, serves it on port 8000 and rebuilds it on each save,
  in 2 s against 30 s for a fresh process. The call is
  `servedocs(; buildfoldername = "build_pages", skip_files, port = 8000)`,
  where `skip_files` names `index.md`, `glossary.md` and `descriptor.json`
  under `docs/src`, since `make.jl` rewrites them on every build and the
  watcher would take them for edits.
- **The watcher's log.** Its output goes through a pipe to
  `../Redstone.jl-worktrees/tutorial_watcher.log`, since Julia holds a
  stream redirected to a file until the process ends. Makie's
  `Error while freeing scene` there is the cleanup of an earlier build's
  figure, not a failed block.
- **Stale code.** The session keeps the packages it loaded at its start,
  so an edit under `src/` or `examples/` takes a restart, and so does a
  change of chapter.
- **The checks of an edit** are three: the two built pages side by side in
  a browser, `design/tools/page_outputs.jl` run on both with its texts
  diffed, and `git diff` of the chapter's source against the baseline's
  commit. A page build only warns on a failing block and leaves the
  glossary's, the API's and the other chapters' links unresolved, so the
  whole site's build runs before each commit, by rule 25 of
  `../roadmap_tutorial.md`.

- **A chapter's image.** By R41 of `../roadmap_tutorial.md` a page shows
  the inspector's hosted image, linked to its hosted example. An image is
  drawn at an inspector release only, so a chapter that wants one of
  another level notes the wish as it closes and carries the link meanwhile,
  which opens any level of a hosted example by its hash, as in
  `?example=autopilot_deployment#level=cascade`. One inspector release
  then draws the gathered images, and each page takes its image line when
  that release is out.

## 2. Rulings, by chapter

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
   list of inputs and "nothing was written". Landed as `4c1a8c06`. The
   wider habit is F31 of `../roadmap_api_audit.md`.
3. **The message keeps `(s)`.** The user asked for "root input" or "root
   inputs" by the count. Eleven sites write a plural that way, and some
   need their verb to agree, so a helper for the noun alone does not
   cover them. The user ruled that this one then waits with the others,
   which went to the pending pass over diagnostic messages as `398573d4`
   and are now F44 of `../roadmap_api_audit.md`.
4. **Chapter 1 says nothing on the status line's two writers.** The run's
   summary prints `FrameworkStatus(2 writers, no occurrences, unpaced)`
   and the chapter does not explain it. The user ruled that the prose
   stays and that the naming is recorded as friction. It is F35 of
   `../roadmap_api_audit.md`.

The user closed the chapter the same day, and the baseline moved to
`fa93ee0d`.

The chapter was reopened on 2026-12-10 by R39 to R42 of
`../roadmap_tutorial.md`, which bring the inspector and the deployment
into it. Its rulings from 5 on are the reopening's.

#### The reopening's state, 2026-12-10

Neither page is edited. The user takes the Introduction's change and
chapter 1's passage to a fresh session, to be written there with the user
and not from a draft.

What the pages can rely on:

- The inspector's v0.1.8 hosts chapter 1's image at
  `https://e271828e.github.io/RedstoneInspector.jl/img/longitudinal.png`
  and its example at
  `https://e271828e.github.io/RedstoneInspector.jl/?example=longitudinal_deployment`.
  The user approved the six images that day. The example's label reads
  `Longitudinal`, as a reader's own `inspect(deployment)` labels it.
- The install block's lines, with the inspector's, were run in a fresh
  environment on 2026-12-10, at the inspector's v0.1.6
  (`../../reports/20261210_inspector_in_docs/report.md`, section 3.6).
- `Deployment(build(Longitudinal()); Δt_frame = 1//100)` prints the frame,
  `h_max = 1//100`, `RK4()`, four budgets and tolerances that no chapter
  sets, `steps per frame: 1`, the build's line, `schedule: no rows` and
  `warnings: none`.

Three facts for the user to weigh when the passage is written:

- The deployment's first line carries four budgets and tolerances that no
  chapter explains.
- The image's type reads `RedstoneExamples.Longitudinal`, where the
  reader's own tab reads `Main.Longitudinal`.
- The image folds the tree, and a reader's first tab shows it open.
