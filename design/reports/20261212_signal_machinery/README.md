# The signal machinery before B and C, 2026-12-12

Start with the **[report](report.md)**. It is a read-only audit, at
`3f1349e5`, of the code that stores, publishes, logs and reads signals, on
the baseline and on the publication-garbage prototypes. It proposes what
to simplify before and inside the B and C increments of
`../../increments/roadmap_publication_garbage.md`, and lists what it
examined and would leave alone.

- `brief.md` is what the agent was asked.
- `probes/` holds the agent's five probes, which section 7 of the report
  describes, and `matrix_pages.jl`, the check behind the roadmap's note on
  matrix pages. Run one with
  `julia --startup-file=no --project=<tree> probes/<script>`.
  `selection_compile.jl` runs on B's worktree, and the others on the
  untouched tree.

The session that filed the report ran `subtable_log.jl` and
`device_gather_box.jl` again and got the report's figures.
