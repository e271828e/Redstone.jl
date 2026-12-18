# Successor's prompt: the measurements the prototyper handed on

Launched on 2026-12-18 by the session `Publication garbage roadmap step 2`,
which coordinates. The prototyper of publication into pooled snapshots
stopped at its context limit with the build complete and six measurements
not run. You run them. You build nothing.

## Where things are

Everything is under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/`:

- `wt/`, the prototype's worktree. Its uncommitted diff is the increment's
  patch. `base/`, the untouched tree at the same commit, `a9d566fd`;
- `probes/`, the probes and their outputs, and `logs/`;
- `notes_prototyper.md`, the prototyper's notes. **Read it whole first.**
  Its last section, "Handed on", gives each command.

The prototyper's own instructions are
`/Users/miguel/.julia/dev/Redstone.jl/design/increments/20261217_pooled_snapshots/prototype/prompt.md`.
Read its sections "The accepting figures" and "What to settle and measure",
items 2 and 6 to 8, for what each figure is for.

## Rules

- Never edit, stage or commit anything in the real tree,
  `/Users/miguel/.julia/dev/Redstone.jl`, and never run Julia there. Never
  commit in either worktree. Never push. No commit trailers.
- Do not edit `wt/src`, `wt/test` or `wt/design`. One exception: if the
  docs build fails on a docstring or on `docs/src/api.md` that the
  prototype changed, make the smallest fix there and report the hunk.
  Anything else that looks wrong in the prototype is a finding you report.
- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Bound every Julia run that could hang with
  `perl -e 'alarm N; exec @ARGV' julia ...`, as the prototyper did. A probe
  hung earlier today on a device loop with no safepoint.
- Launch any run longer than a few minutes with `run_in_background`, its
  output to a file under `logs/`, end the wait and let the completion notice
  bring you back. No polling loops and no foreground `sleep`.
- One Julia job at a time. Nothing runs beside the paced matrix.
- Append each figure to `notes_prototyper.md` under a new heading
  "Milestone 5: the successor's figures", with the command that gave it.

## The work, in this order

1. **Inference and allocation on both trees.** `probes/infer.jl` on `base`,
   `probes/alloc.jl` on `base` and on `wt`. Report where the trees differ.
2. **Trajectories.** `probes/bitid.jl` on both trees, then `cmp`. The
   prototype must move no number. A difference is a finding: report the
   first differing lines.
3. **The docs build**, from `wt`, as the repo's docs workflow runs it (see
   `docs/make.jl` and `.github/workflows/`). Report pass or fail and any
   warning that names a changed docstring.
4. **What `show(sim)` pays.** The prototyper read 2.5 µs on both trees and
   distrusted it. Say whether `show(sim)` calls `latest(sim)`, and measure
   one `show` after a new boundary, in bytes and time, on both trees.
5. **First use and precompile time.** `zsh probes/firstuse.sh` and
   `zsh probes/precompile_time.sh` as the notes give them. Ten fresh
   processes a tree, medians with extremes.
6. **The paced matrix, last and alone.** Copy
   `/Users/miguel/.julia/dev/Redstone.jl/design/increments/20261214_run_log/harness/`
   (`rt.jl`, `rt.sh`, `summ.py`) to `probes/harness/` and write a
   `matrix.sh` after its `measure_r2.sh`. Both trees take `api=new`.
   - Five configurations at `cells=10240 hz=1000 seconds=20`, three repeats,
     `base` and `wt` interleaved inside each repeat, serially:
     `log=off device=none busy=0.5`, `log=off device=gui+churn busy=0.8`,
     `log=on device=gui busy=0.5`, `log=small device=gui busy=0.8`,
     `log=small device=gui+churn busy=0.8`.
   - Record the load average before and after each run, and mark a run with
     no `RESULT` line as failed, as `measure_r2.sh` does.
   - The GUI stand-in sleeps between takes and keeps the snapshot it draws.
     Under the prototype that is its handle's own snapshot. Check that it
     still renders, and change the harness only if a run fails. Report any
     change.
   - Do one short run of each tree first (`seconds=5`) to see that the
     harness works, then the matrix.
   - The user has closed everything on the machine but a terminal, a browser
     and a music stream. Check `ps` for other Julia processes before you
     start, and report the load averages.
   - Per configuration and tree, as min/median/max over the repeats: bytes a
     frame, collections, full collections, longest pause, live heap,
     lateness p99.9, worst lateness, frames over 200 µs, overruns and
     re-anchors. `design/reports/20261211_publication_garbage/harness/tabulate.py`
     in the real tree made such tables for the report. Adapt it under
     `probes/harness/` if it saves time.
   - The accepting figure: in the three configurations whose devices are
     none or the GUI stand-in, the prototype runs **no collection at all**.
     State pass or fail per row. If a row shows a collection, say what
     allocated: the bytes a frame and the device are the first suspects.

## The report

Your final message is the report, under 15 000 characters, read by the
coordinating session. In the order of the six items: a verdict and a figure
each, with the output file's path. Then the matrix's tables, the third
accepting figure as pass or fail, and anything you found on the way. Do not
write a report file.
