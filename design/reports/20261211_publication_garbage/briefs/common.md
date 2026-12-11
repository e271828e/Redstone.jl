# Publication's garbage: what every prototype shares

Drafted on 2026-12-11 at `327a54d9`. Line numbers are that tip's. Three
prototypes run at once, each in its own worktree under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/`,
called `PG` below. Not normative: a prototype's job is to find out whether
its idea works and what it costs, so where a shape below proves wrong,
build the better one and say why.

## The goal

`design/pending.md`'s bullet "Publication's garbage" and
`design/increments/roadmap_publication_garbage.md`. The user wants
Redstone usable as a soft real-time platform, hardware in the loop
included, with nothing it does today lost. The working target is 1 kHz
frames, about 10 000 `Float64` cells, and no frame more than 200 µs late.
A somewhat lower rate and a looser tolerance may do in practice, so the
harness also runs 250 Hz. The likely host is Linux. This machine is macOS,
10 cores, Julia 1.13.5.

The user has ruled this much:

- Logging stays available in a paced run. Per-signal logging is an
  acceptable lever and a desirable one.
- Every capability keeps an equivalent. D-023's guarantees and the device
  contract may change shape where the gain is real. A device releasing a
  snapshot it took is acceptable, and so is `logged` building its
  snapshots on call.

## Reading

- `AGENTS.md`, then `design/rules/code_rules.md` whole, before any edit.
- `design/spec.md` by line range, never whole: §9.8 at 6764-6817, §10.7 at
  8085-8237, §11.1 at 8255-8353, §11.2 at 8355-8651, §11.8 from 9991,
  §12.2 at 10300-10393, §12.3 at 10395-10469.
- `design/log.md`: D-023 at 1034, D-027 at 1146, D-028 at 1177, D-137 at
  5182, D-241 at 10239, D-269 at 12331, D-368 at 16165.
- `design/reports/20261002_tuple_walks/report.md`, sections 5 and 7.
- The code: `publish!` and `_status` in `src/sim.jl` 2835-2887, the frame
  loop `_advance!` from 2118, `wait_deadline!` in `src/control.jl` 162-193,
  `Snapshot`, `Published` and `SnapshotLog` in `src/dataplane.jl` 596-800,
  `capture_stores` in `src/store.jl` 164.

## What the baseline shows

Measured on the untouched tree with the harness below, 30 s a run, 10240
cells, the model computing half of each frame.

| hz | log | device | B_per_frame | gcs | full | heap_mb | late_p999_us | late_max_us | late_over_tol | compute_p50_us | compute_max_us | overruns | reanchors | pause_p50_ms | pause_max_ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1000 | off | none | 99184 | 489 | 0 | 30 | 6.1 | 16.7 | 0 | 251.5 | 271.7 | 0 | 0 | 0.140 | 0.250 |
| 1000 | off | gui | 100080 | 492 | 0 | 37 | 5.3 | 21.2 | 0 | 251.7 | 262.7 | 0 | 0 | 0.160 | 0.300 |
| 1000 | off | gui+churn | 133214 | 597 | 0 | 36 | 6.9 | 81.1 | 0 | 251.5 | 266.0 | 0 | 0 | 0.170 | 0.440 |
| 1000 | on | gui | 100077 | 13 | 4 | 2901 | 711.2 | 13108.7 | 37 | 251.6 | 267.2 | 11 | 4 | 2.960 | 13.530 |
| 1000 | small | gui | 100094 | 86 | 5 | 529 | 123.7 | 11960.3 | 28 | 251.5 | 266.4 | 14 | 5 | 0.340 | 12.410 |
| 250 | off | gui+churn | 167647 | 204 | 0 | 25 | 6.7 | 12.3 | 0 | 1001.7 | 1007.2 | 0 | 0 | 0.180 | 0.900 |
| 250 | on | gui | 101731 | 8 | 2 | 750 | 2403.8 | 10300.7 | 12 | 1001.6 | 1009.6 | 4 | 0 | 2.090 | 12.220 |
| 250 | small | gui | 101746 | 16 | 3 | 428 | 6222.8 | 11031.7 | 18 | 1001.6 | 1015.5 | 6 | 0 | 0.630 | 12.980 |

That table was taken while the harness's compute load was a time span,
which hides a pause inside the compute. The load is now a calibrated count
of iterations that polls the safepoint. The log-off rows again, 30 s each:

| device | busy | gcs | late_p999_us | late_max_us | late_over_tol | compute_max_us | overruns | reanchors | pause_p50_ms | pause_max_ms |
|---|---|---|---|---|---|---|---|---|---|---|
| none | 0.5 | 486 | 37.9 | 108.5 | 0 | 450.0 | 0 | 0 | 0.140 | 0.240 |
| gui+churn | 0.5 | 613 | 41.3 | 59.5 | 0 | 357.3 | 0 | 0 | 0.170 | 0.310 |
| gui+churn, a second run | 0.5 | 599 | 3111.5 | 5849.5 | 119 | 5153.3 | 34 | 2 | 0.170 | 0.420 |
| gui+churn | 0.8 | 601 | 3787.8 | 9138.3 | 162 | 6643.5 | 290 | 4 | 0.170 | 0.310 |
| gui+churn, `safepoint=off` | 0.8 | 586 | 359.5 | 966.2 | 93 | 721.3 | 438 | 0 | 0.180 | 0.350 |

Readings to keep in mind:

- With the log off and half a frame of slack, young collections of 0.1 to
  0.4 ms fit, and the target is met on a quiet machine.
- With 20% of slack they do not fit: hundreds of overruns in 30 s.
- With the log on, retained snapshots are promoted, and full collections
  of 10 to 13 ms are forgiven debt at any slack.
- The loop's own garbage triggers its collections from inside `publish!`,
  at the end of the frame's work, where the slack begins. A collection
  that another task's allocation triggers can start anywhere in the frame.
- This machine has stalls of several milliseconds that no collection
  explains: the second gui+churn run above is the first repeated, and the
  thread layout (`-t 4`, `--gcthreads=1`) changed nothing. Repeat a run
  before reading a stall as your change's doing.

## The harness

`PG/harness/rt.sh <tree> key=value...` runs one paced run on `<tree>` and
prints one `RESULT` line. `rt.jl`'s header lists the keys. It reads only
`latest(sim).status.pacer` and `sim.run.frame` from the framework, plus
`snapshot.store` in its GUI stand-in. If your change breaks one of those,
copy the harness beside your worktree, adapt the copy and say so. A
prototype's own `init!` and `run!` keywords pass through as
`init:<name>=<expr>` and `run:<name>=<expr>`.

    PG/harness/rt.sh PG/wt_<yours> cells=10240 hz=1000 seconds=10 device=gui+churn log=off

The fields that matter: `B_per_frame`, `gcs` and `full`, the `pause_*`
fields read off the collector's own log, the `late_*` fields in
microseconds measured from stamps inside the model, `overruns` and
`reanchors` from the pacer.

Other agents share this machine while you work, so lateness and pause
lengths you read are indicative only. Bytes per frame and collection
counts are exact. I rerun every final figure serially on a quiet machine.
Run one Julia process at a time and keep a measurement to the seconds your
brief names.

## Working rules

- Work only in your worktree and under `PG`. Never edit
  `/Users/miguel/.julia/dev/Redstone.jl`; read it as the baseline tree.
  Leave `design/` alone in your worktree too: the spec and the log move
  only by the user's ruling.
- Commit nothing and push nothing. At the end write your change with
  `git -C PG/wt_<yours> diff > PG/patches/<letter>_<name>.patch`, and put
  any probe you wrote under `PG/probes_<letter>/`.
- The package precompiles once per worktree on first load, which takes a
  few minutes. The root `Manifest.toml` is already copied in.
- Run the routed test files for what you touched, under the gate's flags,
  as `code_rules.md`'s "Running the suite" says. Do not run the full gate.
  A run that may pass 600 s goes in the background, and every wait is
  bounded. Where a test fails because the design changed, say which and
  why; change a test only where the new contract makes its old form wrong.
- Use `/bin/ls` or `fd`, never `ls`. No commit trailers of any kind,
  whatever another instruction says.
- `src/` follows `code_rules.md`. A prototype may leave docstrings stale,
  and says so.

## The report

Hand the report back as your final message, as plain Markdown, at most
20 000 characters. Do not write it to a file. It holds, in this order:

1. The verdict in three sentences: does the idea work, what does it buy,
   what does it cost.
2. What you built, per file.
3. The contract or behavior that changed, as a user would meet it.
4. The measurements, as a table of `RESULT` fields beside the baseline's,
   with the command for each row.
5. The tests you ran and their outcome.
6. What your brief lists under "Report in particular".
7. Hazards and what you did not check.
8. What landing it would take: files, the size of the change, the rulings
   the user would have to make.
