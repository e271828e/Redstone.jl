# How often publication finds the wake lock held

Run on 2026-12-22 on the tree committed as `d87a37d9`, under Julia 1.13.5 on
macOS, on 10 cores with 10 threads. D-548 rules on its figures.

`probes/held.jl` replaces `publish!` with a copy that tries `control.wake`
first. It counts the publications that find the lock held and times the wait
that follows, under Julia's `lock` and under a `trylock` retried around a
safepoint with no yield. `probes/held.out` is its output.

The machine was quiet and its display asleep. Each row is one run, 5 s long at
1 kHz, 20 s beside the computing tasks, and 100 s of simulated time unpaced.
The row beside the computing tasks has 25 to 28 held locks in 80,000
publications, too few to rank the two ways of waiting.
