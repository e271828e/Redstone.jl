# The suite's file names, the costliest first: the order `runall` runs them in
# and the queue `runtests.jl` hands its workers. The order is the 2026-12-06
# audit's per-file times; a stale order costs wall time, never a test. Shared by
# `RedstoneTests.jl` and the driver, which never loads Redstone.
const FILES = (
    "library", "build", "trim", "linearize", "executor", "conditions",
    "failures", "trace", "stepper", "readers", "show", "adaptive", "assembly",
    "discrete", "localization", "devices", "descriptor", "log", "lattices",
    "events", "lifecycle", "store", "diagnostics", "dataplane", "roster",
    "continuous", "bindings", "leaves", "precompile", "declare",
)
