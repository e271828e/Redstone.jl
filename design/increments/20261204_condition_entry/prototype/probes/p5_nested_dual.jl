# Probe 5 (R2b's unprobed case): at a nested-`Dual` activation, a value carrying
# only the inner tag's `Dual` enters a root input and a state field, on both
# paths. Run from the worktree root:
#   julia --startup-file=no --project=test ../condition_entry_probes/p5_nested_dual.jl
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
include(joinpath(pwd(), "test", "imports.jl"))
using .RedstoneTests, ForwardDiff, StaticArrays, Redstone, Test
const RT = RedstoneTests
import Redstone: _conversion_target, _accepts
struct OuterTag end
struct InnerTag end
const DI = ForwardDiff.Dual{InnerTag,Float64,1}
const TN = ForwardDiff.Dual{OuterTag,DI,1}
inner = ForwardDiff.Dual{InnerTag}(1.5, 2.0)
println("ForwardDiff alone: convert(TN, inner) = ", convert(TN, inner))
world = RT.held_world(0.0, SVector(0.0, 0.0))
model = try
    Model(world, TN; Δt_frame = 1//10, Δt_base = 1//10)
catch err
    println("Model at TN THROWS: ", sprint(showerror, err)[1:min(end, 600)]); nothing
end
if model !== nothing
    println("step for u: ", _conversion_target(TN, Float64, DI, TN), "   step for x: ",
            _conversion_target(SVector{2,TN}, SVector{2,Float64}, SVector{2,DI}, TN))
    for (home, v) in ((:u, inner), (:x, SVector(inner, ForwardDiff.Dual{InnerTag}(0.5, 0.0))))
        tree = RT.held_homes(v, v)[home]
        landed = try
            RT.held_landed(RT.both_ways(world, tree, TN), home)
        catch err
            println(home, " THROWS: ", sprint(showerror, err)[1:min(end, 600)]); continue
        end
        a, b = landed
        leaves(x) = x isa Number ? (x,) : Tuple(x)
        ok = a === b && all(zip(leaves(a), leaves(v))) do (cell, authored)
            ForwardDiff.value(cell) === authored && all(iszero, ForwardDiff.partials(cell))
        end
        println(home, ": both ways === ", a === b, "; outer partials zero and inner Dual kept: ", ok,
                "\n   landed ", a)
    end
end
