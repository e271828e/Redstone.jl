# Retiring signals that are not bits types, 2026-12-14

Start with the **[report](report.md)**. It records the user's ruling of
2026-12-14 that a signal is a bits type, the discussion behind it, and
what an implementer needs: the rulings still open, the inventory at
`dae56a98`, the machinery that gets simpler and the measurements.

- `probes/` holds three probes and their outputs, which section 7 of the
  report describes. Each file's header gives its command, run from the
  repository root.
  - `terrain_table.jl` prints the signal table of the suite's terrain
    fixture.
  - `reference_pages_gc.jl` times collections over a log's heap pages of
    reference cells. It takes the cell count, `frozen` or `fresh`, and
    optionally the rows per page.
  - `byte_table.jl` times a cell's gather and scatter through the real
    table against a byte buffer.

The patterns that replace a reference signal are in
`../../companions/bits_only_signals.md`. The work is the first item of
`../../pending.md`'s work order.
