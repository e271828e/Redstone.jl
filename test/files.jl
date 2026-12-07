# The suite's file names, the costliest first: the order `runall` runs them in
# and the queue `runtests.jl` hands its workers. The order is the 2026-12-06
# audit's per-file times, with the library's group files placed by the gate of
# 2026-12-07 that first ran them; a stale order costs wall time, never a test.
# Shared by `RedstoneTests.jl` and the driver, which never loads Redstone.
const FILES = (
    "library", "build", "library_continuous", "library_controllers", "trim",
    "linearize", "executor", "conditions", "failures", "trace", "stepper",
    "readers", "library_junctions", "library_linear", "library_discrete",
    "show", "adaptive", "assembly", "discrete", "localization",
    "library_discontinuities", "library_sources", "devices", "descriptor",
    "log", "lattices", "events", "lifecycle", "store", "diagnostics",
    "dataplane", "roster", "continuous", "bindings", "leaves", "precompile",
    "declare",
)
