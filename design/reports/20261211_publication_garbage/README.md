# Publication's garbage, 2026-12-11

Start with the **[report](report.md)**. It is the analysis `pending.md`'s
bullet "Publication's garbage" calls for: the untouched tree measured at
10 240 cells and 1 kHz, where its collection pauses come from, three
prototypes and their combination, and what a ruling would decide. All of it
is at `327a54d9`.

- `harness/` is the measurement. `rt.sh <tree> key=value...` runs one paced
  run on a tree and prints one `RESULT` line, and `rt.jl`'s header lists
  the keys. `matrix.sh` ran the first baseline, `measure.sh` the final
  matrix, and `tabulate.py` makes the report's tables from its output.
- `results/` holds the raw output: `baseline_10k.txt`, taken with a load
  that hid a pause inside the compute, `baseline_churn.txt` and
  `baseline_threads.txt` with the load of record, `final_matrix.txt`, and
  `final_matrix_tables.md`.
- `patches/` holds the four prototypes, each a `git diff` against
  `327a54d9`: `a_gc_pacing`, `b_flat_log`, `c_leased`, and `d_combined`,
  which carries all three with A off by default.
- `prototypes/` holds the four agents' reports, one per patch, and
  `briefs/` what each was asked.
- `probes/` holds each agent's own probes and raw output, by letter, and
  `first_baseline.jl`, the first look of section 2.1.

## Measuring again

Make one detached worktree per variant, copy the root `Manifest.toml` into
each, and apply its patch.

    git worktree add --detach <scratch>/wt_combined 327a54d9
    cp Manifest.toml <scratch>/wt_combined/
    git -C <scratch>/wt_combined apply <dir>/patches/d_combined.patch

One run, then the whole matrix:

    <dir>/harness/rt.sh <scratch>/wt_combined cells=10240 hz=1000 seconds=20 device=gui log=small busy=0.8
    PG=<scratch> <dir>/harness/measure.sh <out>.txt 20 3
    python3 <dir>/harness/tabulate.py <out>.txt

`measure.sh` expects the worktrees under `$PG` as `wt_gc_pacing`,
`wt_flat_log`, `wt_leased` and `wt_combined`, and the harness under
`$PG/harness`. It reads the untouched tree at
`/Users/miguel/.julia/dev/Redstone.jl`, so edit that line on another
machine. `REDSTONE_GC_PACING=gate` switches prototype A on in a tree that
carries it. Run alone on the machine: lateness follows its load.
