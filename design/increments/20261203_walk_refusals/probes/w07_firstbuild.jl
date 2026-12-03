# The first build of a fresh process through the real entry point, run with
# `--startup-file=no`: `build` of the aircraft at `(Float64, ProbeDual)`, the
# process's first call into the build, timed alone.
using Redstone, RedstoneExamples
import Redstone: build, ProbeDual
import RedstoneExamples: Longitudinal
model = Longitudinal()
t = @elapsed build(model; activations = (Float64, ProbeDual))
println("first build: ", round(t; digits = 3), " s")
