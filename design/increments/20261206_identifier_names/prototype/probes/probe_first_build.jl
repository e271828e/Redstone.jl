# The first build of a fresh process through the real entry point, `build`, and a
# second build of the same model. Run with --startup-file=no from the tree measured:
#   julia --startup-file=no --project=test probe_first_build.jl
using Redstone
import Redstone: Group, build, output_passthrough
import Redstone.Library: UnitDelay, Constant

inner = Group((; hold = UnitDelay(0.0)); input_wires = "u" => "hold/u", output_wires = "hold/y" => "y")
outer = Group((; inner, c = Constant(1.0)); local_wires = "c/y" => "inner/u",
              output_wires = g -> output_passthrough(g, "inner"))
first_build = @elapsed build(outer)
second_build = @elapsed build(outer)
println("first_build_s=", round(first_build; digits = 3), " second_build_s=", round(second_build; digits = 4))
