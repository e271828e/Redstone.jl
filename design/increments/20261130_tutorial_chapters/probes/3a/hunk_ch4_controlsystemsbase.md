Alternative for loop.md, "The margins from `A` and `B`": ControlSystemsBase in place of the grid.
Rejected (see the report). Probe: p03_csb.jl (examples env), output in the report.
docs/Project.toml gains `ControlSystemsBase = "aaaaaaaa-a6ca-5380-bf3e-84a91bcd477e"` (already in the
root Manifest through the examples), docs/src/tutorial/index.md's install lines gain
`Pkg.add("ControlSystemsBase")`, and the margins block becomes:

```@example loop
import ControlSystemsBase: ss, tf, margin, delaymargin

loop_transfer = tf([Kp, Ki], [1.0, 0.0]) * ss(A, b, c, 0)
(margin(loop_transfer), delay_margin = delaymargin(loop_transfer))
```

Output (probe): `(wgm = [NaN;;], gm = [Inf;;], wpm = [7.383446961725386;;], pm = [38.7394345074251;;])`,
delay margin 0.09157385243237064. Its crossover is 0.03% off the bisection's 7.38090 rad/s.
