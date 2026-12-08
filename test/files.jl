# The suite's file names, the costliest first: the order `runall` runs them in
# and the queue `runtests.jl` hands its workers. The order is each file's time
# in the gate of 2026-12-08, at four workers, once the library's allocation
# checks sat in its group files; a stale order costs wall time, never a test.
# Shared by `RedstoneTests.jl` and the driver, which never loads Redstone.
const FILES = (
    "build", "linearize", "library_continuous", "library_controllers",
    "trim", "failures", "trace", "conditions", "stepper", "executor",
    "library_linear", "library_junctions", "readers",
    "library_discrete", "descriptor", "adaptive", "discrete",
    "library_sources", "events", "library_discontinuities", "store",
    "lifecycle", "lattices", "show", "library", "localization",
    "devices", "log", "assembly", "diagnostics", "continuous",
    "dataplane", "roster", "precompile", "bindings", "leaves",
    "declare",
)
