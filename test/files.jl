# The suite's file names, the costliest first: the order `runall` runs them in
# and the queue `runtests.jl` hands its workers. The order is each file's mean
# time in the four CI jobs of 2026-12-25, at four workers; a stale order costs
# wall time, never a test.
# Shared by `RedstoneTests.jl` and the driver, which never loads Redstone.
const FILES = (
    "build", "show", "trace", "stepper", "descriptor", "library_continuous",
    "library_controllers", "linearize", "devices", "failures", "discrete",
    "adaptive", "rosenbrock", "lifecycle", "readers", "log", "trim", "diagnostics",
    "lattices", "assembly", "dataplane", "library_linear", "conditions",
    "library", "executor", "library_junctions", "library_discrete", "events",
    "localization", "roster", "library_sources", "library_discontinuities",
    "bindings", "table", "precompile", "leaves", "jacobian", "continuous", "declare",
)
