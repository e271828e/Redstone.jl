# The probes

The Python scripts need an environment with `pathsim==0.33.0`. The Julia ones
run with `julia --startup-file=no --project=<Redstone.jl>`.

| File | What it shows |
|---|---|
| `timings.sh`, `timings.out` | every timing, run in sequence |
| `bench_pathsim.py`, `bench_redstone.jl` | loops, multi-rate, heat equation, Van der Pol |
| `more_pathsim.py`, `robertson.jl` | Robertson, issue 273's loop, a deterministic checkpoint, bounce energy |
| `ttfr.py`, `ttfr.jl`, `ttfr_import.py` | a fresh process to its first result |
| `scale.jl` | Redstone's first run and rebuild by model size |
| `semantics_pathsim.py`, `semantics_redstone.jl` and their `.out` | feedthrough, events, mistakes, clock, Jacobian, noise |
| `zeno.py`, `zeno.jl`, `tunnel.py` | the ball on the floor; `zeno.jl` also checks restore and replay |
| `trim_loop.jl` | `trim!` on the loop of PathSim's issue 242 |

`timings.out` is the run of 2026-12-10 on an Apple M4, at a load average of
2 to 3.
