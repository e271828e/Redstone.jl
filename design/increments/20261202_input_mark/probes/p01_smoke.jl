# Smoke probe: the standby siblings with no delay build for PID and DiscretePID.
# Run from the worktree: julia --project=test ../input_mark_probes/p01_smoke.jl
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests
const R = RedstoneTests
using Redstone: build, LinearizeDual
using Redstone.Library: PID, DiscretePID, Integrator, DiscreteIntegrator

gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1)
for (c, plant) in ((DiscretePID(; gains..., Tt = 0.1, hold = true, tracking = true), DiscreteIntegrator()),
                   (PID(; gains..., Tt = 0.1, hold = true, tracking = true), Integrator()))
    b = build(R.standby_siblings(c, c, plant; delay = false); activations = (Float64, LinearizeDual))
    println(typeof(c).name.name, ": ", b)
    show(stdout, MIME"text/plain"(), b); println()
end
