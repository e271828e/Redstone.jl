using Redstone, StaticArrays
import Redstone: Group, build, u_types, y_types
import Redstone.Library: Pack, Constant
p = try Pack{Float64, (:h, :V)}() catch e; println("refused: ", sprint(showerror, e)); nothing end
if p !== nothing
    println("constructs: ", typeof(p)); println("y_types: ", y_types(p))
    m = Group((; a = Constant(1.0), b = Constant(2.0), p = p); local_wires = ("a/y" => "p/h", "b/y" => "p/V"))
    try build(m); println("builds") catch e; println("build: ", first(sprint(showerror, e), 500)) end
end
