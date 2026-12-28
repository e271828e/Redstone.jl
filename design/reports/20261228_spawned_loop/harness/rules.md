# Which pool serves a spawned paced run: the design and the rules, written before any run

Tree ad4e70a4, Julia 1.13.5, 1 kHz, compute at 50% of a step (12 300 iterations x 4, as r3), 10 240 cells, no log,
two devices that wait for each boundary and one that reads `latest` in a hot loop, as r3. 10 s of wall time a run.

Placements: root (-t auto), default pool (-t auto), interactive with 1 thread (-t auto), interactive with 2
(-t auto,2), and a sticky task on a default-pool thread other than 2. Root task idle, or 200 ms of compute and a
50 ms sleep in turn. `lead` 0 and 10 ms. 0, 3 and 6 busy processes. 6 runs a row, each in its own process, the
rows of each repeat shuffled.
Left out, since the first probe settled them: interactive with 1 thread under a busy root task, and lead = 10 ms
under a busy root task. Sticky at lead 0 only.

Late: a step that starts more than 200 us after its own deadline, the debt given up at it included.
A row's figure is its runs' share of late steps. A run counts only if no other Julia process ran at its start or end.

1. Two rows differ when, of the 36 pairs of runs, at most 2 go the other way (rank-sum, p < 0.01, two-sided).
2. Pool to advise for a spawned run: compare the default pool with two interactive threads at lead = 0, over the
   six cells {root idle, root busy} x {0, 3, 6}. Advise one if it is better in at least one cell and worse in none.
   Otherwise advise none.
3. `lead = 0` keeps the pace in a cell if the median share of late steps is under 1% and no run gave up debt.
