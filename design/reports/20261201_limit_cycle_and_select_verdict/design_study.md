# Design study: a robust tracker for chapter 9, 2026-12-01

The weights alone suffice. The investigator recommends design B: the two angles at 0.1 rad and the pitch rate at 0.5 rad/s, everything else as today. No file under `examples/src/` was edited and nothing was pinned. Scripts and outputs are in `probes/` beside this file, under the `h` prefix. The study follows `report.md` here, whose finding 1 the user answered by ruling that the design be made robust, K11 of the increment's notes. The coordinator verified none of its figures.

## The earlier 46° and 42 ms

Both were computed with the actuator's lag in the loop and the throttle channel closed, on the continuous law, with no sample-and-hold and no limiter. With the hold the present design reads 43.3° and 40 ms at 200 Hz, and 35.3° and 33 ms at 50 Hz.

## What "robust" should mean

The coordinator's target is the right measure. The investigator proposes three bars, the first two binding.

1. **Classical margins, one loop broken at the actuator's input, lag and hold in the loop**: at least 6 dB and 45° at the slowest rate the page offers, 50 Hz. The present design fails this at 50 Hz.
2. **Delay margin against the rate-limit cycle**: steps of 50, 100 and 200 m settle with at least 20 ms of added command delay, on the built model at the chapter's rates, and for a 50 Hz tracker behind a near-continuous limiter. Twenty milliseconds is one frame of a 50 Hz computer. It is also twice the 10 ms that the limiter's discretization can hide at 50 Hz, so the verdict no longer depends on how the limiter ticks. The linear delay margin does not measure this: today it reads 42 ms where the loop tolerates 5.
3. **Crossover three to five times below the actuator's 20 rad/s**. This rule protects a design that leaves the actuator out. Margins computed with the actuator in the loop already carry its lag, so the investigator treats it as desirable, not binding.

## Candidates

Bryson excursions; only the entries shown differ from today's (γ and θ 0.05 rad, q 0.2 rad/s, δe 0.2 rad).

- **P** present.
- **A** γ, θ = 0.1.
- **B** γ, θ = 0.1; q = 0.5.
- **C** γ, θ = 0.1; q = 0.5; δe = 0.15.
- **D** δe = 0.1.
- **E** δe = 0.07; q = 0.5.

### Margins

Linear figures from `h04_linear_margins.jl`. Delay margins are the largest added command delay under which 50, 100 and 200 m all settle. "Built" is the framework on the built model, measured state and noise on, with a `Delay` of K base ticks before `actuators` (`h03_framework.jl`). "Near-continuous" is the plain loop with the sensors' holds, no noise, limiter at 1600 Hz (`h02_margins.jl`).

| | fastest pole | crossover, rad/s | actuator / crossover | PM: no hold, 200 Hz, 50 Hz | GM: 200 Hz, 50 Hz, dB | built: 200 Hz, 50 Hz tracker, ms | near-continuous: 200 Hz, 50 Hz, ms |
|---|---|---|---|---|---|---|---|
| P | -23.5 | 19.0 | 1.1 | 46.0°, 43.3°, 35.3° | 24.0, 12.3 | 5, cycles | 0, cycles |
| A | -23.8 | 17.9 | 1.1 | 53.7°, 51.1°, 43.6° | 25.5, 13.9 | 30, 15 | 20, 10 |
| B | -6.7 | 10.5 | 1.9 | 62.5°, 61.0°, 56.5° | 31.3, 19.6 | 80, 60 | 80, 60 |
| C | -5.6 | 8.4 | 2.4 | 71.5°, 70.3°, 66.7° | 34.0, 22.3 | ≥100, ≥100 | 140, 130 |
| D | -9.1 | 11.6 | 1.7 | 62.9°, 61.2°, 56.3° | 30.3, 18.7 | 60, 60 | 70, 60 |
| E | -4.4 | 6.5 | 3.1 | 73.5°, 72.6°, 69.8° | 36.7, 25.0 | ≥100, ≥100 | ≥150, ≥150 |

The gain margin is infinite without the hold in every row: the loop's phase never reaches -180°. No row has a downward gain margin.

Against the industry floor: P passes 6 dB and sits at the 45° floor, below it once the hold is counted. A passes at 200 Hz and misses 45° at 50 Hz. B, C, D and E pass at every rate with at least 11° and 12 dB to spare. Against the separation rule: only E reaches a factor of three.

### What the chapter keeps

Framework, built model, measured state, noise on (`h03_framework.jl`). The 50 m climb under the tracker; the cascade on the same flight reads 1050.063 m, 24.4 s, 3.90 m/s, command change 0.0031 rad, actuator 0.00015.

| | peak, m | within 1 m after | airspeed excursion, m/s | δe command change | behind the actuator | C→T jump in δe: steady, mid-climb |
|---|---|---|---|---|---|---|
| P | 1052.278 | 39.7 s | 1.23 | 0.0207 | 0.00098 | 0.0038, 0.0215 |
| A | 1052.723 | 31.2 s | 1.00 | 0.0154 | 0.00076 | 0.0035, 0.0144 |
| B | 1052.642 | 31.1 s | 1.32 | 0.0139 | 0.00066 | 0.0037, 0.0135 |
| C | 1054.668 | 32.1 s | 2.13 | 0.0104 | 0.00047 | 0.0029, 0.0098 |
| D | 1057.955 | 40.4 s | 1.29 | 0.0100 | 0.00050 | 0.0022, 0.0101 |
| E | 1060.067 | 40.5 s | 1.65 | 0.0066 | 0.00030 | 0.0018, 0.0065 |

The command changes are over [90, 100) s of the step flight, not the tour's window, so P reads 0.0207 and 0.00098 where the chapter pins 0.0157 and 0.0007. Compare rows; do not pin from this column. The throttle's jump at the handover is 0.0024 to 0.0027 steady and 0.0177 to 0.0183 mid-climb in every row.

## Recommendation: B

```julia
lqr_gains(linearization;
          qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),
          qξ = map(e -> 1 / e^2, (h = 100.0, V = 25.0)),
          r  = map(e -> 1 / e^2, (δe = 0.2, δt = 0.3)))
```

Only `qx` changes, in three entries. The elevator row becomes K_q -0.433, K_θ -1.923, K_h -0.0181, from -1.019, -4.203 and -0.0236.

- **Margins.** 56.5° and 19.6 dB with the 50 Hz hold. Delay margin 80 ms at the chapter's rates on the built model, sixteen times today's. A 50 Hz tracker settles with 60 ms to spare, behind the base-tick limiter and behind a near-continuous one. The limiter's rate no longer decides anything.
- **The chapter's point survives and improves.** The peak moves 0.36 m. The climb stays within 1 m 8.6 s sooner. The airspeed excursion is 1.32 m/s against the cascade's 3.90. The command is a third quieter, and the mid-climb handover jump falls from 0.0215 to 0.0135 rad.
- **Eigenvalues.** -6.71 ± 3.48i, -2.97, -0.203 ± 0.095i, -0.117 ± 0.088i, against today's -23.53, -3.67 ± 0.99i, -0.159 ± 0.096i, -0.097 ± 0.079i. The continuous `LQRTracker` on the plant, linearized, matches the design's to 1.9e-14, with identity DC gain (`h05_eigen_B.jl`, the prototyper's `p07` with B's weights).
- **What B misses.** The crossover sits a factor 1.9 below the actuator, not three.

**The alternative is E**, if the user wants the separation rule met. It reaches a factor 3.1 with 69.8° at 50 Hz and no cycle found up to 150 ms. It costs a 10 m overshoot on the 50 m step, where B has 2.6 m, and settles no faster than today. The airspeed point holds at 1.65 m/s.

C sits between them and buys little that B lacks, for 2 m more overshoot and 0.8 m/s more airspeed excursion. A changes least but leaves the 50 Hz tracker under the 45° floor and the fast pole at -23.8. D doubles the overshoot for no gain over B.

## A design that knows the actuator

Not needed, and not built. It would add the 50 ms lag's state to the design model. The gain then has a column for the elevator's position, which the tracker does not measure, so the model would need a wire from `actuators` or an internal model of the lag, and the page a paragraph on the augmented state. B reaches the bars without it.

## Not verified

- The sweep covered the elevator's excursion, the angles' and the pitch rate's, 30 designs (`h01_sweep.jl`). The weights on `V`, `h`, the integrals and the throttle were left alone. E's overshoot might yield to them.
- The built-model margins use one noise seed, a delay grid of 0, 5, 10, 15, 20, 30, 40, 60, 80, 100 ms, and stop at 100 ms.
- The near-continuous rows have the sensors' holds and no noise, on a 10 ms grid.
- Only the cascade-to-tracker handover was measured.
- Every pin of chapter 9 moves under B. The applying agent must re-derive them, the tour's figures and the standby gaps included.
