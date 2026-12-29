# The suite's file names, the costliest first: the order `runall` runs them in
# and the queue `runtests.jl` hands its workers. The order is each file's mean
# time in the eight CI jobs of 2026-12-29, at four workers; a stale order costs
# wall time, never a test.
# Shared by `RedstoneTests.jl` and the driver, which never loads Redstone.
const FILES = (
    "adaptive", "trace", "rosenbrock", "stepper", "build", "devices",
    "lifecycle", "descriptor", "discrete", "library_controllers", "diagnostics",
    "linearize", "lattices", "library_continuous", "failures", "readers",
    "dataplane", "trim", "conditions", "log", "show", "assembly",
    "library_linear", "library", "executor", "jacobian", "library_junctions",
    "localization", "library_sources", "roster", "precompile",
    "library_discrete", "events", "library_discontinuities", "table",
    "bindings", "leaves", "continuous", "declare",
)
