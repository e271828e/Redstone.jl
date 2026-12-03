using Redstone, StaticArrays
import Redstone: u_types, y_types, y_feedthrough
import Redstone.Library: Junction, SumJunction, Or, And, Pack, Unpack
@show typeof(Pack{Float64, 2}()) typeof(Pack{Float64}(:h, :V)) typeof(Unpack{Float64}(:δe, :δt))
@show u_types(Pack{Float64}(:h, :V)) u_types(Or(:a, :b)) u_types(SumJunction{Float64, 2}()) y_types(Unpack{Float64, 2}())
@show y_feedthrough(Unpack{Float64}(:δe, :δt), (; u = SVector(1.0, 2.0)))
@show isconcretetype(Unpack{Float64, 2}) isconcretetype(Pack{Float64, 2}) Redstone._alias(typeof(Pack{Float64}(:h, :V))) Redstone._alias(typeof(SumJunction{Float64}(:a, :b)))
for c in (() -> SumJunction{Float64, 0}(), () -> Or(), () -> Pack{Float64}(:h, :h), () -> Junction{Float64, Float64, 2.0}(+),
          () -> Unpack{Float64, 0}(), () -> Unpack{Float64}(), () -> Unpack{Float64}(:a, :a), () -> SumJunction{Float64, :a}())
    try c(); println("CONSTRUCTED") catch e; println(sprint(showerror, e)) end
end
println(methods(Redstone.Library.resolve_names))
