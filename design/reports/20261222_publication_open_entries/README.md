# Probes on the open entries of publication's garbage

Run on 2026-12-22 at `3b741746`, under Julia 1.13.5 on macOS, to order the
entries under "Open after both" of
`../../increments/roadmap_publication_garbage.md`. That section states what
they show. Each output stands beside its probe.

| probe | what it reads |
|---|---|
| `probes/order_consecutive.jl` | the unbounded log's index list, in 16 runs |
| `probes/step_and_growth.jl` | the bytes of `step!(sim)`, and the stalls of a plain vector as it grows |
| `probes/step_sites.jl` | the sites of those bytes |

The machine was not held quiet, so the stalls are rough.
