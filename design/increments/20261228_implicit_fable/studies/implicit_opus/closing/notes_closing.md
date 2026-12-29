# Closing check, probes (run from the worktree with --project=test)
- c1_equal.jl: rows lost where two states are equal; persistent lost row at tight tolerances.
- c2_cure.jl (c2_defs.jl, c6_override.jl): which displacement costs the steps, and the cure (unequal states, time at 1e-8 h).
- c3_dual.jl: Dual twin, allocations, cursor, frames, clocks, magnitudes, cost of the throws.
- c4_frame.jl, c5_floorframe.jl: frames after a caught throw; displaced into a contact.
- c6_mutants.jl: the `implicit` file with the time not displaced (300 pass, so a survivor) and with the cure (300 pass).
- c7_pinned.jl: the 17067 / 195 figure. c8_rest.jl: two bodies at rest. pair.py: ratios to Rodas5P by weight.
