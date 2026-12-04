# The fix's second branch of `pinning_consumers` over this patch's walk: a
# `SizedVector` over a `Vector` root input, which no type walks from once the
# static-array clause is gone. Run from the worktree root:
#   JULIA_LOAD_PATH="@" julia --startup-file=no --project=test <this file>
module RbSeam
using Test
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests
const R = RedstoneTests
import Redstone
for (label, model) in (("Pinned continuous", R.fed(R.Probed{Redstone.Pinned{R.SizedPair}}(), :q)),
                       ("discrete", R.fed(R.DProbed{R.SizedPair}(), :q)),
                       ("PinnedProbed", R.fed(R.PinnedProbed{R.SizedPair}(), :q)))
    err = R.failure(() -> Redstone.build(model))
    println(label, ": ", [(typeof(d), getfield(d, :reason)) for d in Redstone.diagnostics(err)])
    println("  root_types = ", err.structure.root_types,
            "  walked = ", Redstone._walked_type(Redstone.ProbeDual, only(err.structure.root_types)))
    println("  pinning_consumers = ", Redstone.pinning_consumers(err.structure))
end
end
