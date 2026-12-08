# The discrete controllers' saturation code, stored against fresh, 2026-12-08

`DiscretePID` and `DiscreteLQRTracker` wrote their saturation code to the
store at the tick and published it from stage 1 at the next (D-383). The
pending item asked whether they should publish it from `y_feedthrough`
instead, off the tick's own `u_raw`. This report records the probe behind the
ruling, D-515, which took the second form.

Pinned: Redstone at `b9d8bcb9`, Julia 1.13.3 on macOS aarch64. The library
there holds the stored code. After D-515 it holds the fresh one, so the
scripts compare nothing on a later tree.

## Summary

**No flight of the tutorial puts an inner loop on its limit.** Chapter 5's
climb, chapter 6's engagement, chapter 7's approach, and chapter 9's step and
tour come out the same to the bit under either code.

**Every model of the tutorial builds with the fresh code**, the standby ones
included. The hold's `saturation` is `NoFeedthrough` (D-500), so the wire
closes no cycle.

**The stored code costs one period of the outer loop where the outer loop's
own step saturates the inner one.** The onset then falls on a tick the two
loops share, and the outer update of that tick reads the code of the tick
before.

**The effect on the flight is small.** On a 50 m descent the largest altitude
gap is 0.0001 m with the sensors' noise off and 0.17 m with it on.

## The probe

The tutorial's cascade is four `DiscretePID`s. The pitch-rate loop ticks at
200 Hz, the attitude loop at 50 Hz, and the altitude and airspeed loops at
10 Hz. The altitude loop holds on the attitude loop's code, and the attitude
loop on the pitch-rate loop's.

The scripts redefine `RedstoneExamples.cascade` in their own process. With
the flag off it is the package's. With it on, each hold wire comes from an
`Fn` that returns `saturation_code` of the inner controller's `u_raw` against
its limits. That is the fresh code spelled outside the library, so the
library was not touched. Each flight runs once per form at
`Δt_frame = 1//400`, `Δt_base = 1//200`, and the two logs are compared
snapshot by snapshot.

- `probes/p01_flights.jl`, output `probes/p01_flights.out`: chapter 5's
  climb, descents of 50 m and 200 m, chapter 6's engagement, and the first
  ticks of the quiet descent.
- `probes/p02_approach_and_tour.jl`, output
  `probes/p02_approach_and_tour.out`: chapter 7's approach to its touchdown,
  chapter 9's tour and its step under the cascade.

## The figures

The limit counts are snapshots, of two per base tick. No flight puts the
pitch-rate loop on its limit.

| flight | attitude loop on its limit | largest altitude gap |
|---|---|---|
| climb of 50 m, noise off | 0 | 0 |
| climb of 50 m, noise on | 0 | 0 |
| descent of 50 m, noise off | 56 | 9.8e-5 m |
| descent of 50 m, noise on | 56 | 0.165 m |
| descent of 200 m, noise off | 56 | 0 |
| engagement at 30 s, noise off | 0 | 0 |
| engagement at 30 s, noise on | 0 | 0 |
| engagement at 30 s with the reference 50 m below, noise off | 16 | 0 |
| chapter 9's tour, noise on | 0 | 0 |
| chapter 9's step under the cascade | 0 | 0 |

The approach touches down at 726.6468115368581 s after 6667 writes of the
reference, in the same plant state, under either code.

The 200 m descent differs by 0.02 rad in the altitude loop's `u_raw` and by
nothing in the flight. The altitude loop sits on its own limit there, and its
correction at `Tt = 0.02` s removes the difference within a tick. Why the
noise widens the 50 m descent's gap was not looked into.

## The onset in detail

The quiet 50 m descent starts with the attitude loop's `u_raw` at -0.560,
past its limit of -0.5. That tick is one the altitude loop shares. The stored
code still reads 0 there, so the altitude loop integrates one more step of
its own period, `Δt Ki e = 0.1 × 0.001 × 50 = 0.005` rad.

| t (s) | attitude `u_raw` | stored code | altitude `u_raw`, stored | altitude `u_raw`, fresh |
|---|---|---|---|---|
| 0.0 | -0.559860 | 0 | -0.48006980 | -0.48006980 |
| 0.1 | -0.502858 | -1 | -0.26648214 | -0.26148214 |
| 0.2 | -0.488945 | 0 | -0.26001528 | -0.25998159 |
| 0.3 | -0.451807 | 0 | -0.26480889 | -0.26479037 |

## What the pending item had wrong

The item expected a fresh code to move the tutorial's results and the tables
of `companions/pid_anti_windup.md`. Neither moves. The tutorial's flights
never saturate an inner loop, as above. The companion's tables in its
section 7 were probed on the continuous `PID` with a `LimitedIntegrator`'s
code, which D-515 does not touch.

## After the ruling

D-515 landed as `1527e331` and `5acb3040`. The gate passed at 12380
assertions, 58 more than before, all in `test_library_controllers.jl`. The
examples' 344 assertions passed with no pin changed. Two pins of that test
file moved, since the hold now engages a tick sooner: the PID cascade's gap
in the seventh digit, and the tracker cascade's from 0.2139 to 0.2792.
