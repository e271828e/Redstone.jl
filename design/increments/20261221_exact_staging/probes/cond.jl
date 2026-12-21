using Redstone
import Redstone: TableBinding, map_input
b = TableBinding(x=(face="a",deadzone=0.1), e=(face="a",expo=0.5), t=(face="b",))
for v in (0.05f0, 0.5f0, 1, 0.5), c in (:x,:e,:t)
    r = map_input(NamedTuple{(c,)}((v,)), b)
    println(c, " ", repr(v), " -> ", repr(r[1].second), " inferred ", Base.return_types(map_input, (NamedTuple{(c,),Tuple{typeof(v)}}, typeof(b)))[1])
end
