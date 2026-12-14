# §13.9 names "an `SArray` whose size is a free parameter" as `abstract`; the
# suite's free-size fixture declares `StaticVector`, which is no `SArray`.
using Redstone, StaticArrays
import Redstone: _kind_marker
for P in (SVector{N,Float64} where N, SArray{S,Float64} where S, StaticVector)
    println(P, " <: SArray = ", P <: SArray, "  => ", _kind_marker(P))
end
